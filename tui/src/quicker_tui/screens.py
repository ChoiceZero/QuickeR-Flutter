"""Creator, scanner, settings, tutorial and export screens."""

from __future__ import annotations

from pathlib import Path
from typing import TYPE_CHECKING

from rich.text import Text
from textual import work
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen, Screen
from textual.widgets import (
    Button,
    Collapsible,
    Footer,
    Header,
    Input,
    Label,
    Select,
    Static,
    Switch,
    TextArea,
)

from . import i18n
from .content import KIND_ICONS, can_open, parse_qr_content, qr_detail_rows
from .creator import QR_TYPES, CreateForm, fields_for, qr_type_label
from .i18n import tr
from .library import has_invalid_name_chars, suggested_tag_for
from .qrimage import (
    ERROR_CORRECTION_LEVELS,
    decode_qr_bytes,
    hex_of,
    parse_color,
    qr_contrast_warning,
    qr_matrix,
    render_qr,
)
from .storage import ACCEPTED_FILETYPES, THEME_COLORS, default_browse_dir
from .system import (
    AUTHOR_URL,
    COFFEE_URL,
    ISSUES_URL,
    LICENSE_URL,
    REPO_URL,
    SPONSORS_URL,
    WEB_APP_URL,
    app_version,
    list_logs,
    open_external,
    open_qr,
)
from .widgets import ConfirmDialog, MessageDialog, PathPicker, PromptDialog, QrGrid

if TYPE_CHECKING:
    from .app import QuickeRApp

INVALID_CHARS_MSG = " (\\ / : * \\ < > | ' \")"
LOGO_TYPES = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp")


def rows_text(content: str) -> str:
    """The details rows of a QR as plain 'Label: value' lines."""
    try:
        q = parse_qr_content(content)
    except Exception:
        return content
    lines = [f"{KIND_ICONS.get(q.kind, '📝')}  {r.label}\n   {r.value}" for r in qr_detail_rows(q)]
    return "\n".join(lines) if lines else content


# ---------------------------------------------------------------------------
# Creator
# ---------------------------------------------------------------------------


class CreateScreen(Screen):
    """The creator: type, fields, customization and a live preview."""

    TITLE = "QuickeR"
    AUTO_FOCUS = "#tag"
    BINDINGS = [
        Binding("escape", "close", "Close"),
        Binding("ctrl+s", "save", "Save QR", priority=True),
    ]

    DEFAULT_CSS = """
    CreateScreen #create-body { height: 1fr; }
    CreateScreen #create-form { width: 1fr; min-width: 40; padding: 0 2; }
    CreateScreen #create-preview {
        width: auto; min-width: 44; padding: 1 2; align-horizontal: center;
        border-left: vkey $foreground 15%;
    }
    CreateScreen .section-title { color: $primary; text-style: bold; margin-top: 1; }
    CreateScreen .field { height: auto; }
    CreateScreen #type-fields { height: auto; }
    CreateScreen .field Label, CreateScreen .field-label { margin-top: 1; color: $text-muted; }
    CreateScreen .field TextArea { height: 5; }
    CreateScreen .field Switch { margin-top: 1; }
    CreateScreen #preview-info { margin-top: 1; width: 40; }
    CreateScreen #save { margin-top: 1; width: 100%; }
    CreateScreen .row { height: auto; }
    CreateScreen .row Input { width: 1fr; }
    CreateScreen #preview-box { height: auto; width: auto; align-horizontal: center; }
    """

    def __init__(self, form: CreateForm):
        super().__init__()
        self.form = form
        self._timer = None
        self._building = False

    @property
    def qapp(self) -> QuickeRApp:
        return self.app  # type: ignore[return-value]

    def compose(self) -> ComposeResult:
        f = self.form
        yield Header()
        with Horizontal(id="create-body"):
            with VerticalScroll(id="create-form"):
                yield Label(tr("Create QR code"), classes="section-title")
                yield Label(tr("Name your QR code"), classes="field-label")
                yield Input(f.tag, placeholder=tr("Name your QR code"), id="tag")
                yield Label(tr("Main content"), classes="section-title")
                yield Label(tr("QR Type"), classes="field-label")
                yield Select(
                    [(qr_type_label(t), t) for t in QR_TYPES],
                    value=f.type,
                    allow_blank=False,
                    id="type",
                )
                yield Vertical(id="type-fields")
                with Collapsible(title=tr("Customization"), id="customization"):
                    yield Label(tr("Error correction level"), classes="field-label")
                    yield Select(
                        [(k, k) for k in ERROR_CORRECTION_LEVELS],
                        value=f.error_correction,
                        allow_blank=False,
                        id="ecc",
                    )
                    yield Label(tr("Primary color:"), classes="field-label")
                    yield Input(f.fill, placeholder="#000000", id="fill")
                    yield Label(tr("Background color:"), classes="field-label")
                    yield Input(f.back, placeholder="#ffffff", id="back")
                    yield Label(tr("Logo/Branding"), classes="field-label")
                    with Horizontal(classes="row"):
                        yield Input(f.logo_path, placeholder="/path/to/logo.png", id="logo")
                        yield Button(tr("Pick Logo"), id="pick-logo")
            with Vertical(id="create-preview"):
                with Vertical(id="preview-box"):
                    yield QrGrid(id="preview")
                yield Static("", id="preview-info")
                yield Button(tr("Save QR"), variant="primary", id="save")
        yield Footer()

    async def on_mount(self) -> None:
        await self._build_fields()
        self._render_preview()

    async def _build_fields(self) -> None:
        self._building = True
        container = self.query_one("#type-fields", Vertical)
        await container.remove_children()
        widgets = []
        for spec in fields_for(self.form.type):
            wid = f"v-{spec.key}"
            val = self.form.values.get(spec.key, "")
            if spec.kind == "select":
                w = Select(
                    [(label, value) for value, label in spec.choices],
                    value=val or spec.choices[0][0],
                    allow_blank=False,
                    id=wid,
                )
            elif spec.kind == "switch":
                w = Switch(value=bool(val), id=wid)
            elif spec.kind == "multiline":
                w = TextArea(str(val), id=wid, soft_wrap=True)
            else:
                w = Input(str(val), placeholder=spec.placeholder, id=wid)
            box = Vertical(Label(spec.label), w, classes="field", id=f"f-{spec.key}")
            box.display = self.form.visible(spec)
            widgets.append(box)
        await container.mount_all(widgets)
        self._building = False

    def _update_visibility(self) -> None:
        for spec in fields_for(self.form.type):
            for box in self.query(f"#f-{spec.key}"):
                box.display = self.form.visible(spec)

    def _changed(self) -> None:
        self._update_visibility()
        if self._timer is not None:
            self._timer.stop()
        self._timer = self.set_timer(0.1, self._render_preview)

    def _render_preview(self) -> None:
        f = self.form
        content = (
            f.build_content()
            if any(
                v
                for k, v in f.values.items()
                if k not in ("wifi_protocol", "crypto_scheme", "email_advanced")
            )
            else "https://"
        )
        level = "h" if f.logo_path else ERROR_CORRECTION_LEVELS[f.error_correction]
        info = self.query_one("#preview-info", Static)
        try:
            self.query_one("#preview", QrGrid).matrix = qr_matrix(content, level)
        except Exception as e:  # too long for a QR, for instance
            info.update(tr("Error: {exception}", {"exception": e}))
            return
        info.update(self._preview_text())

    def _preview_text(self) -> Text:
        f = self.form
        theme = self.app.current_theme
        text = Text()

        def line(label: str, value: str | Text) -> None:
            text.append(f"{label}\n", style="dim")
            text.append(value)
            text.append("\n\n")

        line(tr("QR Type"), qr_type_label(f.type))
        line(tr("Error correction level"), "H (30%)" if f.logo_path else f.error_correction)
        for label, raw in ((tr("Primary color:"), f.fill), (tr("Background color:"), f.back)):
            c = parse_color(raw)
            if c is None:
                line(label.rstrip(":"), Text(tr("Please enter a color like #1e88e5."), "italic"))
            else:
                line(label.rstrip(":"), Text.assemble(("  ", f"on {hex_of(c)}"), f" {hex_of(c)}"))
        if not f.is_complete:
            text.append("• ", style=f"bold {theme.warning if theme else 'yellow'}")
            text.append(tr("Missing required fields"))
        text.rstrip()
        return text

    # -- events -------------------------------------------------------------

    async def on_select_changed(self, event: Select.Changed) -> None:
        wid = event.select.id or ""
        if wid == "type":
            if event.value != self.form.type:
                self.form.set_type(str(event.value))
                await self._build_fields()
                self._changed()
        elif wid == "ecc":
            self.form.error_correction = str(event.value)
            self._changed()
        elif wid.startswith("v-") and not self._building:
            self.form.values[wid[2:]] = event.value
            self._changed()

    def on_input_changed(self, event: Input.Changed) -> None:
        wid = event.input.id or ""
        if wid.startswith("v-"):
            self.form.values[wid[2:]] = event.value
        elif wid == "tag":
            self.form.tag = event.value
            return
        elif wid in ("fill", "back", "logo"):
            setattr(self.form, "logo_path" if wid == "logo" else wid, event.value.strip())
        else:
            return
        self._changed()

    def on_text_area_changed(self, event: TextArea.Changed) -> None:
        wid = event.text_area.id or ""
        if wid.startswith("v-"):
            self.form.values[wid[2:]] = event.text_area.text
            self._changed()

    def on_switch_changed(self, event: Switch.Changed) -> None:
        wid = event.switch.id or ""
        if wid.startswith("v-"):
            self.form.values[wid[2:]] = event.value
            self._changed()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "save":
            self.action_save()
        elif event.button.id == "pick-logo":
            self.pick_logo()

    @work
    async def pick_logo(self) -> None:
        path = await self.app.push_screen_wait(
            PathPicker(tr("Pick Logo"), default_browse_dir(), extensions=LOGO_TYPES)
        )
        if path:
            self.query_one("#logo", Input).value = path

    def action_close(self) -> None:
        self.app.pop_screen()

    def action_save(self) -> None:
        self._save_flow()

    @work
    async def _save_flow(self) -> None:
        f = self.form
        if not f.is_complete:
            await self.app.push_screen_wait(
                MessageDialog(
                    tr("Missing required fields"),
                    tr("Please fill in all required fields for the selected QR type."),
                )
            )
            return
        if has_invalid_name_chars(f.tag):
            await self.app.push_screen_wait(
                MessageDialog(
                    tr("Error"), tr("The name contains invalid characters.") + INVALID_CHARS_MSG
                )
            )
            return
        fill, back = parse_color(f.fill), parse_color(f.back)
        if fill is None or back is None:
            await self.app.push_screen_wait(
                MessageDialog(tr("Error"), tr("Please enter a color like #1e88e5."))
            )
            return
        warning = qr_contrast_warning(fill, back)
        if warning is not None:
            low = warning == 1
            go = await self.app.push_screen_wait(
                ConfirmDialog(
                    tr("Low contrast") if low else tr("Moderate contrast"),
                    tr(
                        "The selected colors have low contrast. This may result in a QR code that is difficult to scan. Do you want to continue?"
                        if low
                        else "The selected colors have moderate contrast. This may result in a QR code that is difficult to scan. Do you want to continue?"
                    ),
                    confirm_label=tr("Continue"),
                )
            )
            if not go:
                return
        logo = None
        if f.logo_path:
            try:
                logo = Path(f.logo_path).expanduser().read_bytes()
            except OSError as e:
                await self.app.push_screen_wait(
                    MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": e}))
                )
                return
        content = f.build_content()
        try:
            result = render_qr(
                content, ERROR_CORRECTION_LEVELS[f.error_correction], fill, back, logo
            )
        except Exception as e:
            await self.app.push_screen_wait(
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": e}))
            )
            return
        entry = self.qapp.library.create(f.tag, result.png, content, hex_of(fill), hex_of(back))
        f.reset()
        self.app.pop_screen()
        self.qapp.library_changed(select=entry.id)
        self.notify(tr("¡QR code generated!"))


# ---------------------------------------------------------------------------
# Scanner
# ---------------------------------------------------------------------------


class ScanScreen(Screen):
    """Reads a code from an image, shows what it holds, then opens or saves it."""

    TITLE = "QuickeR"
    AUTO_FOCUS = "#scan-path"
    BINDINGS = [Binding("escape", "close", "Close")]
    DEFAULT_CSS = """
    ScanScreen #scan-body { padding: 1 2; }
    ScanScreen .row { height: auto; }
    ScanScreen .row Input { width: 1fr; }
    ScanScreen .section-title { color: $primary; text-style: bold; margin-top: 1; }
    ScanScreen #scan-result { height: auto; }
    ScanScreen #scan-top { height: auto; }
    ScanScreen #scan-result Input { width: 100%; }
    ScanScreen #scan-rows { width: 1fr; padding: 0 2; }
    ScanScreen #scan-actions { height: auto; margin-top: 1; }
    ScanScreen #scan-actions Button { margin-right: 1; }
    ScanScreen #scan-note { color: $text-muted; }
    ScanScreen .field-label { margin-top: 1; color: $text-muted; }
    ScanScreen #scan-qr { margin-right: 2; }
    ScanScreen #browse { min-width: 8; margin: 0 1; }
    """

    def __init__(self, path: str = ""):
        super().__init__()
        self._initial = path
        self.content = ""

    @property
    def qapp(self) -> QuickeRApp:
        return self.app  # type: ignore[return-value]

    def compose(self) -> ComposeResult:
        yield Header()
        with VerticalScroll(id="scan-body"):
            yield Label(tr("Scan QR code"), classes="section-title")
            yield Label(tr("Scan an image"), classes="field-label")
            with Horizontal(classes="row"):
                yield Input(self._initial, placeholder="/path/to/image.png", id="scan-path")
                yield Button("📂", id="browse")
                yield Button(tr("Scan QR code"), variant="primary", id="scan")
            yield Static(tr("Camera scanning isn't available in the terminal."), id="scan-note")
            with Vertical(id="scan-result"):
                yield Label(tr("Scanned QR code"), classes="section-title")
                with Horizontal(id="scan-top"):
                    yield QrGrid(id="scan-qr")
                    yield Static("", id="scan-rows", markup=False)
                yield Label(tr("Name your QR code"), classes="field-label")
                yield Input(placeholder=tr("Name your QR code"), id="scan-tag")
                with Horizontal(id="scan-actions"):
                    yield Button(tr("Open"), id="open")
                    yield Button(tr("Edit"), id="edit")
                    yield Button(tr("Save to library"), variant="primary", id="save")
                    yield Button(tr("Close"), id="close")
        yield Footer()

    def on_mount(self) -> None:
        self.query_one("#scan-result").display = False
        if self._initial:
            self.scan(self._initial)
        else:
            self.query_one("#scan-path").focus()

    def _show(self, content: str) -> None:
        self.content = content
        self.query_one("#scan-result").display = True
        try:
            self.query_one("#scan-qr", QrGrid).matrix = qr_matrix(content)
        except Exception:
            self.query_one("#scan-qr", QrGrid).matrix = None
        self.query_one("#scan-rows", Static).update(rows_text(content))
        self.query_one("#scan-tag", Input).value = suggested_tag_for(content)
        self.query_one("#open", Button).disabled = not can_open(content)

    @work(thread=True)
    def scan(self, path: str) -> None:
        try:
            data = Path(path).expanduser().read_bytes()
            content = decode_qr_bytes(data, path)
        except Exception as e:
            self.app.call_from_thread(
                self.app.push_screen,
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": e})),
            )
            return
        if not content:
            self.app.call_from_thread(
                self.app.push_screen,
                MessageDialog(tr("Error"), tr("No QR code was found in this image.")),
            )
            return
        self.app.call_from_thread(self._show, content)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "scan-path" and event.value.strip():
            self.scan(event.value.strip())

    def on_button_pressed(self, event: Button.Pressed) -> None:
        bid = event.button.id
        if bid == "scan":
            path = self.query_one("#scan-path", Input).value.strip()
            if path:
                self.scan(path)
        elif bid == "browse":
            self.browse()
        elif bid == "open":
            if not open_qr(self.content):
                self.app.push_screen(
                    MessageDialog(tr("Error"), tr("No app on this device can open this QR code."))
                )
        elif bid == "edit":
            self.edit()
        elif bid == "save":
            self.save()
        elif bid == "close":
            self.action_close()

    @work
    async def browse(self) -> None:
        path = await self.app.push_screen_wait(
            PathPicker(tr("Scan an image"), default_browse_dir(), extensions=ACCEPTED_FILETYPES)
        )
        if path:
            self.query_one("#scan-path", Input).value = path
            self.scan(path)

    @work
    async def edit(self) -> None:
        value = await self.app.push_screen_wait(
            PromptDialog(tr("Raw data"), self.content, multiline=True)
        )
        if value:
            self._show(value)

    def save(self) -> None:
        tag = self.query_one("#scan-tag", Input).value
        if has_invalid_name_chars(tag):
            self.app.push_screen(
                MessageDialog(
                    tr("Error"), tr("The name contains invalid characters.") + INVALID_CHARS_MSG
                )
            )
            return
        entry = self.qapp.library.create_from_content(tag, self.content)
        self.qapp.library_changed(select=entry.id)
        self.notify(tr("QR code saved to the library."))
        self.app.pop_screen()

    def action_close(self) -> None:
        self.app.pop_screen()


# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------


class ExportDialog(ModalScreen[tuple[str, str] | None]):
    """Filename plus Gallery / Folder / .STL, like the Flutter export sheet."""

    DEFAULT_CSS = """
    ExportDialog { align: center middle; }
    ExportDialog .dialog { width: 70; height: auto; padding: 1 2; border: round $primary; background: $surface; }
    ExportDialog .title { text-style: bold; color: $primary; margin-bottom: 1; }
    ExportDialog .buttons { height: auto; margin-top: 1; }
    ExportDialog .buttons Button { margin-right: 1; }
    """
    BINDINGS = [Binding("escape", "cancel", show=False)]

    def __init__(self, filename: str):
        super().__init__()
        self._filename = filename

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(tr("Export Options"), classes="title")
            yield Label(tr("Filename"))
            yield Input(self._filename, placeholder=tr("Enter filename here"), id="filename")
            with Horizontal(classes="buttons"):
                yield Button(tr("Gallery"), variant="primary", name="gallery", id="exp-gallery")
                yield Button(tr("Folder"), variant="primary", name="folder", id="exp-folder")
                yield Button(tr(".STL"), variant="primary", name="stl", id="exp-stl")
                yield Button(tr("Cancel"), id="cancel")

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "cancel":
            self.dismiss(None)
            return
        self.dismiss((event.button.name or "", self.query_one("#filename", Input).value))

    def action_cancel(self) -> None:
        self.dismiss(None)


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------


class SettingsScreen(Screen):
    TITLE = "QuickeR"
    AUTO_FOCUS = "#appearance"
    BINDINGS = [Binding("escape", "close", "Close")]
    DEFAULT_CSS = """
    SettingsScreen #settings-body { padding: 0 2; }
    SettingsScreen .section-title { color: $primary; text-style: bold; margin-top: 1; }
    SettingsScreen .card {
        height: auto; padding: 0 1 1 1; margin-top: 1; border: round $foreground 15%;
        background: $surface;
    }
    SettingsScreen .card-title { text-style: bold; margin-top: 1; }
    SettingsScreen .muted { color: $text-muted; }
    SettingsScreen .row { height: auto; margin-top: 1; }
    SettingsScreen .row Button { margin-right: 1; }
    SettingsScreen .row > Label { padding-top: 1; }
    SettingsScreen #swatches { height: 3; margin-top: 1; }
    SettingsScreen .swatch { min-width: 6; width: 6; border: none; height: 3; margin-right: 1; color: white; text-style: bold; }
    SettingsScreen Select { width: 40; }
    """

    @property
    def qapp(self) -> QuickeRApp:
        return self.app  # type: ignore[return-value]

    def compose(self) -> ComposeResult:
        a = self.qapp
        yield Header()
        with VerticalScroll(id="settings-body"):
            yield Label(tr("Settings"), classes="section-title")
            with Vertical(classes="card"):
                yield Label(tr("Customization"), classes="card-title")
                yield Label(tr("Appearance"))
                yield Label(tr("Select the appearance mode of the app"), classes="muted")
                yield Select(
                    [(tr("System"), "System"), (tr("Light"), "Light"), (tr("Dark"), "Dark")],
                    value=a.appearance,
                    allow_blank=False,
                    id="appearance",
                )
                yield Label(tr("Color scheme"), classes="card-title")
                yield Label(tr("Select the colors of the app"), classes="muted")
                with Horizontal(id="swatches"):
                    for c in THEME_COLORS:
                        b = Button("✓" if c == a.seed else "", classes="swatch", name=hex_of(c))
                        b.styles.background = hex_of(c)
                        yield b
                yield Label(tr("Language"), classes="card-title")
                yield Label(tr("Select the language of the app"), classes="muted")
                yield Select(
                    [(name, code) for code, name in i18n.languages.items()],
                    value=i18n.code,
                    allow_blank=False,
                    id="language",
                )
            with Vertical(classes="card"):
                yield Label(tr("Updates"), classes="card-title")
                with Horizontal(classes="row"):
                    yield Switch(value=a.check_updates, id="check-updates")
                    yield Label(tr("Check for new stable releases on startup"))
            with Vertical(classes="card"):
                yield Label(tr("Import/Export"), classes="card-title")
                yield Label(tr("Export your QR code library to a .ZIP file."), classes="muted")
                with Horizontal(classes="row"):
                    yield Button(tr("Import Library"), id="import-zip")
                    yield Button(tr("Export Library"), id="export-zip")
            with Vertical(classes="card"):
                yield Label(tr("Clear data"), classes="card-title")
                with Horizontal(classes="row"):
                    yield Button(tr("Delete all data"), variant="error", id="clear")
            with Vertical(classes="card"):
                yield Label(tr("Tutorial"), classes="card-title")
                with Horizontal(classes="row"):
                    yield Button(tr("Go through the setup process again"), id="tutorial")
            with Vertical(classes="card"):
                yield Label(tr("Crash logs"), classes="card-title")
                yield Label(tr("View, copy or open the latest crash log"), classes="muted")
                with Horizontal(classes="row"):
                    yield Button(tr("View"), id="crash-logs")
            with Vertical(classes="card"):
                yield Label(tr("About"), classes="card-title")
                yield Label(f"QuickeR TUI v{app_version()} — {tr('Your QRs, made quicker.')}")
                yield Label(tr("Made with ❤️ in the Basque Country, Spain."), classes="muted")
                with Horizontal(classes="row"):
                    yield Button(tr("Github repository"), name=REPO_URL)
                    yield Button(tr("Report a bug"), name=ISSUES_URL)
                    yield Button(tr("MIT License"), name=LICENSE_URL)
                with Horizontal(classes="row"):
                    yield Button(tr("QuickeR Web"), name=WEB_APP_URL)
                    yield Button(tr("Support QuickeR"), name=COFFEE_URL)
                    yield Button("GitHub Sponsors", name=SPONSORS_URL)
                    yield Button(tr("Developer (aka ChoiceZero)"), name=AUTHOR_URL)
            with Vertical(classes="card"):
                yield Label(tr("Privacy"), classes="card-title")
                yield Label("• " + tr("No private data is collected or stored."))
                yield Label("• " + tr("No telemetry or analytics are used."))
                yield Label("• " + tr("Fully open source and auditable."))
        yield Footer()

    def on_select_changed(self, event: Select.Changed) -> None:
        if event.select.id == "appearance" and event.value != self.qapp.appearance:
            self.qapp.set_appearance(str(event.value))
        elif event.select.id == "language" and event.value != i18n.code:
            self.qapp.set_language(str(event.value))

    def on_switch_changed(self, event: Switch.Changed) -> None:
        if event.switch.id == "check-updates":
            self.qapp.set_check_updates(event.value)

    def on_button_pressed(self, event: Button.Pressed) -> None:
        b = event.button
        if "swatch" in b.classes:
            seed = parse_color(b.name)
            if seed is not None:
                self.qapp.set_seed(seed)
                for s in self.query(".swatch").results(Button):
                    s.label = "✓" if s.name == b.name else ""
            return
        if b.id == "import-zip":
            self.import_zip()
        elif b.id == "export-zip":
            self.export_zip()
        elif b.id == "clear":
            self.clear()
        elif b.id == "tutorial":
            self.app.push_screen(TutorialScreen())
        elif b.id == "crash-logs":
            self.crash_logs()
        elif b.name and b.name.startswith("http"):
            if not open_external(b.name):
                self.app.copy_to_clipboard(b.name)
                self.notify(tr("Text copied"))

    @work
    async def import_zip(self) -> None:
        path = await self.app.push_screen_wait(
            PathPicker(tr("Import Library"), default_browse_dir(), extensions=(".zip",))
        )
        if not path:
            return
        try:
            skipped = self.qapp.library.import_zip(path)
        except Exception as e:
            await self.app.push_screen_wait(
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": e}))
            )
            return
        self.qapp.library_changed()
        if skipped:
            await self.app.push_screen_wait(
                MessageDialog(
                    tr("Import Complete (with skipped files)!"),
                    tr("Success! Some files were skipped:\n{files}", {"files": "\n".join(skipped)}),
                )
            )
        else:
            await self.app.push_screen_wait(MessageDialog(tr("Import Complete!"), tr("Success!")))

    @work
    async def export_zip(self) -> None:
        folder = await self.app.push_screen_wait(
            PathPicker(
                tr("Select folder to export library"), default_browse_dir(), folders_only=True
            )
        )
        if not folder:
            return
        try:
            path = self.qapp.library.export_zip(folder)
        except Exception as e:
            await self.app.push_screen_wait(
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": e}))
            )
            return
        await self.app.push_screen_wait(
            MessageDialog(
                tr("Export Complete!"),
                tr("Success!"),
                tr("Library exported to {zip_path}", {"zip_path": path}),
            )
        )

    @work
    async def clear(self) -> None:
        go = await self.app.push_screen_wait(
            ConfirmDialog(
                tr("Clear Data"),
                tr("Are you sure you want to clear all data?"),
                confirm_label=tr("Clear data"),
                destructive=True,
            )
        )
        if not go:
            return
        self.qapp.library.clear()
        self.qapp.library_changed()
        self.notify(tr("All data cleared successfully."))

    @work
    async def crash_logs(self) -> None:
        logs = list_logs(self.qapp.paths.log_dir)
        if not logs:
            await self.app.push_screen_wait(
                MessageDialog(tr("No crash logs"), tr("QuickeR has not recorded any crash yet."))
            )
            return
        text = logs[0].read_text(encoding="utf-8", errors="replace")
        await self.app.push_screen_wait(MessageDialog(tr("Crash logs"), str(logs[0]), text))

    def action_close(self) -> None:
        self.app.pop_screen()


# ---------------------------------------------------------------------------
# Tutorial
# ---------------------------------------------------------------------------

TUTORIAL_PAGES = [
    ("QuickeR", "Your QRs, made quicker."),
    (
        "Creating a QR",
        "1. Press 'c' (or the Create QR code button).\n"
        "2. Pick the QR type and fill in the required data.\n"
        "3. Optionally name it and open 'Customization' for the error correction level, "
        "colors and a logo.\n4. Press Ctrl+S to save it.",
    ),
    (
        "Library",
        "Order: QRs are ordered from newest to oldest; press 'o' to reverse the order.\n"
        "Filter: choose All, Pinned or Unpinned next to the search box ('/').\n\n"
        "Select a code to see it and its details. Actions: Enter on a field edits it, "
        "'p' pins, 'r' renames, 'x' exports (folder, Pictures or .STL), 'y' copies the "
        "content, 'g' opens it and Delete removes it.",
    ),
    (
        "External codes",
        "Press 'i' to add an image (PNG, JPG, JPEG, WEBP or SVG) to the library, or 's' "
        "to scan an image and decide what to do with what it holds.",
    ),
    (
        "Settings",
        "Press ',' for the settings: theme mode and color, language, update checks, "
        "library import/export (.zip), clearing the data, crash logs and this tutorial.",
    ),
    ("That's it!", "No accounts, limits, ads, purchases or tracking."),
]


class TutorialScreen(ModalScreen[None]):
    DEFAULT_CSS = """
    TutorialScreen { align: center middle; }
    TutorialScreen .dialog { width: 76; height: auto; padding: 1 2; border: round $primary; background: $surface; }
    TutorialScreen #tut-title { text-style: bold; color: $primary; }
    TutorialScreen #tut-body { margin: 1 0; }
    TutorialScreen #tut-step { color: $text-muted; }
    TutorialScreen .buttons { height: auto; align-horizontal: right; }
    TutorialScreen .buttons Button { margin-left: 1; }
    """
    BINDINGS = [
        Binding("escape", "finish", "Close"),
        Binding("right", "next", show=False),
        Binding("left", "back", show=False),
    ]

    def __init__(self):
        super().__init__()
        self.page = 0

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label("", id="tut-title")
            yield Static("", id="tut-body", markup=False)
            yield Label("", id="tut-step")
            with Horizontal(classes="buttons"):
                yield Button(tr("Back"), id="back")
                yield Button(tr("Next"), variant="primary", id="next")

    def on_mount(self) -> None:
        self._show()

    def _show(self) -> None:
        title, body = TUTORIAL_PAGES[self.page]
        self.query_one("#tut-title", Label).update(title if title == "QuickeR" else tr(title))
        self.query_one("#tut-body", Static).update(tr(body))
        self.query_one("#tut-step", Label).update(f"{self.page + 1}/{len(TUTORIAL_PAGES)}")
        self.query_one("#back", Button).disabled = self.page == 0
        last = self.page == len(TUTORIAL_PAGES) - 1
        self.query_one("#next", Button).label = (
            tr("Proceed to app") if last else (tr("Get Started") if self.page == 0 else tr("Next"))
        )

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "back":
            self.action_back()
        else:
            self.action_next()

    def action_back(self) -> None:
        if self.page > 0:
            self.page -= 1
            self._show()

    def action_next(self) -> None:
        if self.page == len(TUTORIAL_PAGES) - 1:
            self.action_finish()
        else:
            self.page += 1
            self._show()

    def action_finish(self) -> None:
        self.app.finish_tutorial()  # type: ignore[attr-defined]
        self.dismiss(None)
