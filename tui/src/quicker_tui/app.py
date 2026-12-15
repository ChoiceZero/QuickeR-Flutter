"""QuickeR in the terminal: the library, a code's details and the toolbar."""

from __future__ import annotations

import argparse
import os
import shutil
import sys
from pathlib import Path

from rich.cells import cell_len
from rich.text import Text
from textual import work
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.theme import Theme
from textual.widgets import (
    Button,
    Collapsible,
    Footer,
    Header,
    Input,
    Label,
    OptionList,
    Select,
    Static,
)
from textual.widgets.option_list import Option

from . import i18n
from .content import (
    KIND_ICONS,
    QrEditError,
    can_open,
    edit_qr_content,
    parse_qr_content,
    qr_detail_rows,
)
from .creator import CreateForm
from .i18n import tr
from .library import Library, QrEntry
from .qrimage import StlBuilder, hex_of, matrix_from_image, parse_color
from .screens import (
    INVALID_CHARS_MSG,
    CreateScreen,
    ExportDialog,
    ScanScreen,
    SettingsScreen,
    TutorialScreen,
)
from .storage import ACCEPTED_FILETYPES, AppPaths, Settings, default_browse_dir, pictures_folder
from .system import app_version, newer_release, open_external, open_qr, write_crash_log
from .widgets import ChoiceDialog, ConfirmDialog, MessageDialog, PathPicker, PromptDialog, QrGrid

CSS = """
Screen { background: $background; }
Button { background: $panel; border-top: tall $panel-lighten-1; border-bottom: tall $panel-darken-2; }
Button.-textual-compact { border: none; padding: 0 1; }
Button.-textual-compact:hover { background: $primary 30%; }
Button.-textual-compact:focus { background: $primary 40%; text-style: bold; }
Button.-primary { background: $primary; color: $text; }
Button.-error { background: $error; color: $text; }
#body { height: 1fr; }
#library-pane { width: 34%; max-width: 48; min-width: 34; padding: 0 1; border-right: vkey $foreground 15%; }
#search { margin-top: 1; }
#filters { height: auto; }
#filter { width: 1fr; }
#order { min-width: 14; }
#entries, #rows { border: round $foreground 15%; background: $surface; padding: 0 1; }
#entries { height: 1fr; }
#entries:focus, #rows:focus { border: round $primary; }
#entries > .option-list--separator, #rows > .option-list--separator { color: $foreground 10%; }
#results { color: $text-muted; height: 1; padding: 0 1; }
#details-pane { width: 1fr; padding: 1 2 0 2; }
#placeholder { color: $text-muted; margin-top: 2; text-align: center; width: 100%; }
#details { height: auto; }
#detail-title { text-style: bold; color: $primary; }
#detail-sub { color: $text-muted; }
#detail-actions { height: auto; margin-top: 1; }
#detail-actions Button { margin: 0 1 0 0; min-width: 6; }
#detail-body { height: auto; margin-top: 1; }
#detail-qr-box { width: auto; height: auto; margin-right: 2; }
#detail-info { width: 1fr; min-width: 30; height: auto; }
Screen.-narrow #detail-body { layout: vertical; }
#detail-actions.-wrap { layout: grid; grid-size: 3; grid-columns: auto; grid-gutter: 1 1; }
#detail-actions.-wrap Button { width: 100%; margin: 0; }
Screen.-narrow #detail-qr-box { width: 100%; align-horizontal: center; margin: 0 0 1 0; }
.section-title { color: $primary; text-style: bold; }
#rows { height: auto; }
#tech-box, #colors-box { margin-top: 1; }
#tech, #colors { height: auto; }
#tech-actions, #color-actions { height: auto; margin-top: 1; }
#tech-actions Button, #color-actions Button { margin-right: 1; }
#toolbar { height: auto; align-horizontal: center; padding: 1 1; background: $panel; }
#toolbar Button { margin: 0 1; }
"""


class EntryList(OptionList):
    """The library list; names are clipped to its width, so redraw on resize."""

    def on_resize(self) -> None:
        app = self.app
        if isinstance(app, QuickeRApp) and app.library.loaded:
            app.call_after_refresh(app.library_changed)


def _clip(text: str, width: int) -> str:
    return text if len(text) <= width else text[: width - 1] + "…"


def system_is_dark() -> bool:
    """Best guess at the terminal's background from COLORFGBG (dark by default)."""
    v = os.environ.get("COLORFGBG", "")
    try:
        bg = int(v.split(";")[-1])
        return bg in (0, 1, 2, 3, 4, 5, 6, 8)
    except ValueError:
        return True


def make_theme(seed: int, dark: bool) -> Theme:
    primary = hex_of(seed)
    return Theme(
        name=f"quicker-{primary[1:]}-{'dark' if dark else 'light'}",
        primary=primary,
        secondary=primary,
        accent=primary,
        background="#101418" if dark else "#f6f8fb",
        surface="#191d22" if dark else "#ffffff",
        panel="#232830" if dark else "#e6eaf0",
        foreground="#e2e6ec" if dark else "#191c20",
        error="#e5534b" if dark else "#c62828",
        warning="#e0a030",
        success="#57ab5a" if dark else "#2e7d32",
        dark=dark,
    )


class QuickeRApp(App):
    TITLE = "QuickeR"
    AUTO_FOCUS = "#entries"
    HORIZONTAL_BREAKPOINTS = [(0, "-narrow"), (128, "-wide")]
    CSS = CSS
    BINDINGS = [
        Binding("c", "create", "Create", show=False),
        Binding("s", "scan", "Scan", show=False),
        Binding("i", "import_image", "Import", show=False),
        Binding("comma", "settings", "Settings", show=False),
        Binding("slash", "search", "Search"),
        Binding("o", "order", "Order", show=False),
        Binding("p", "pin", "Pin"),
        Binding("r", "rename", "Rename"),
        Binding("x", "export", "Export"),
        Binding("y", "copy", "Copy", show=False),
        Binding("g", "open", "Open", show=False),
        Binding("delete", "delete", "Delete"),
        Binding("f1", "tutorial", "Tutorial", show=False),
        Binding("q", "quit", "Quit"),
    ]

    def __init__(self, paths: AppPaths | None = None, scan_path: str = ""):
        super().__init__()
        self.paths = paths or AppPaths.resolve()
        self.paths.ensure()
        self.settings = Settings(self.paths.settings_path)
        self.library = Library(self.paths)
        s = self.settings.read()
        self.seed = parse_color(str(s.get("Theme_color") or "")) or 0x1E88E5
        self.appearance = str(s.get("Appearance") or "System")
        i18n.set_language(s.get("Language"))
        self.check_updates = self.settings.check_updates
        self.show_tutorial = self.settings.first_run
        self.form = CreateForm()
        self.filter = "all"
        self.query_text = ""
        self.selected_id: str | None = None
        self._visible: list[QrEntry] = []
        self._rows = []
        self._scan_path = scan_path

    # -- theme --------------------------------------------------------------

    def _apply_theme(self) -> None:
        dark = self.appearance == "Dark" or (self.appearance == "System" and system_is_dark())
        theme = make_theme(self.seed, dark)
        self.register_theme(theme)
        self.theme = theme.name

    def set_seed(self, seed: int) -> None:
        self.seed = seed
        self.settings.set("Theme_color", f"#ff{seed:06x}")
        self._apply_theme()

    def set_appearance(self, value: str) -> None:
        self.appearance = value
        self.settings.set("Appearance", value)
        self._apply_theme()

    def set_language(self, code: str) -> None:
        self.settings.set("Language", code)
        i18n.set_language(code)
        self.call_later(self._reload_ui)

    async def _reload_ui(self) -> None:
        while len(self.screen_stack) > 1:
            self.pop_screen()
        await self.recompose()
        self.library_changed(select=self.selected_id)
        self.push_screen(SettingsScreen())

    def set_check_updates(self, value: bool) -> None:
        self.check_updates = value
        self.settings.set("Check_updates", value)

    def finish_tutorial(self) -> None:
        self.settings.set("First_run", False)
        self.show_tutorial = False

    # -- layout -------------------------------------------------------------

    def compose(self) -> ComposeResult:
        yield Header()
        with Horizontal(id="body"):
            with Vertical(id="library-pane"):
                yield Input(placeholder=tr("Search QR codes"), id="search", value=self.query_text)
                with Horizontal(id="filters"):
                    yield Select(
                        [
                            (tr("All"), "all"),
                            (tr("Pinned"), "pinned"),
                            (tr("Unpinned"), "unpinned"),
                        ],
                        value=self.filter,
                        allow_blank=False,
                        id="filter",
                    )
                    yield Button(self._order_label(), id="order")
                yield EntryList(id="entries")
                yield Static("", id="results")
            with VerticalScroll(id="details-pane"):
                yield Static(tr("Click on an item to view details!"), id="placeholder")
                with Vertical(id="details"):
                    yield Label("", id="detail-title")
                    yield Static("", id="detail-sub", markup=False)
                    with Horizontal(id="detail-actions"):
                        yield Button("↗ " + tr("Open"), id="act-open", compact=True)
                        yield Button("📌", id="act-pin", compact=True)
                        yield Button("✎ " + tr("Edit tag name"), id="act-rename", compact=True)
                        yield Button("⇩ " + tr("Export"), id="act-export", compact=True)
                        yield Button("⧉ " + tr("Copy"), id="act-copy", compact=True)
                        yield Button(
                            "✕ " + tr("Delete"), variant="error", id="act-delete", compact=True
                        )
                    with Horizontal(id="detail-body"):
                        with Vertical(id="detail-qr-box"):
                            yield QrGrid(id="detail-qr")
                        with Vertical(id="detail-info"):
                            yield Label(tr("Content"), classes="section-title")
                            yield OptionList(id="rows")
                            with Collapsible(title=tr("QR technical details"), id="tech-box"):
                                yield Static("", id="tech", markup=False)
                                with Horizontal(id="tech-actions"):
                                    yield Button("✎ " + tr("Raw data"), id="edit-raw", compact=True)
                            with Collapsible(title=tr("Color scheme"), id="colors-box"):
                                yield Static("", id="colors")
                                with Horizontal(id="color-actions"):
                                    yield Button(
                                        "✎ " + tr("Primary:"), id="edit-fill", compact=True
                                    )
                                    yield Button(
                                        "✎ " + tr("Background:"), id="edit-back", compact=True
                                    )
        with Horizontal(id="toolbar"):
            yield Button(
                self._tool_label("＋", "Create QR code", "c"),
                variant="primary",
                id="tb-create",
                compact=True,
            )
            yield Button(self._tool_label("⌖", "Scan QR code", "s"), id="tb-scan", compact=True)
            yield Button(self._tool_label("▣", "Import image", "i"), id="tb-import", compact=True)
            yield Button(self._tool_label("⚙", "Settings", ","), id="tb-settings", compact=True)
        yield Footer()

    def on_mount(self) -> None:
        self._apply_theme()
        self.sub_title = tr("Loading content...")
        self.load_library()
        if self.show_tutorial:
            self.push_screen(TutorialScreen())
        if self.check_updates and not os.environ.get("QUICKER_NO_UPDATE_CHECK"):
            self.update_check()
        if self._scan_path:
            self.push_screen(ScanScreen(self._scan_path))

    @work(thread=True, exclusive=True, group="load")
    def load_library(self) -> None:
        self.library.load()
        self.call_from_thread(self.library_changed)

    # -- library list -------------------------------------------------------

    @staticmethod
    def _tool_label(icon: str, text: str, key: str) -> Text:
        return Text.assemble(f"{icon} {tr(text)}  ", (key, "dim"))

    def _order_label(self) -> str:
        return "↓ " + tr("Newest") if self.library.newest_first else "↑ " + tr("Oldest")

    def _filtered(self) -> list[QrEntry]:
        entries = self.library.entries
        if self.filter == "pinned":
            entries = [e for e in entries if e.pinned]
        elif self.filter == "unpinned":
            entries = [e for e in entries if not e.pinned]
        q = self.query_text.strip().lower()
        if q:
            entries = [e for e in entries if e.matches(q)]
        return entries

    def library_changed(self, select: str | None = None) -> None:
        """Redraws the list (keeping or moving the selection) and the details."""
        if select is not None:
            self.selected_id = select
        self._visible = self._filtered()
        ol = self.query_one("#entries", OptionList)
        ol.clear_options()
        # Long names would wrap onto extra lines; keep each to one line.
        width = max(12, (ol.content_size.width or 40) - 7)
        for n, e in enumerate(self._visible):
            if n:
                ol.add_option(None)
            prompt = Text()
            prompt.append(f"{KIND_ICONS.get(e.kind, '📝')} ")
            prompt.append(_clip(e.display_name.replace("\n", " "), width), style="bold")
            if e.pinned:
                prompt.append("  📌")
            prompt.append(f"\n   {e.id} · {e.date_label}", style="dim")
            ol.add_option(Option(prompt, id=e.id))
        n = len(self.library.entries)
        self.sub_title = f"{n} QR" if self.library.loaded else tr("Loading content...")
        results = self.query_one("#results", Static)
        if self.query_text.strip():
            results.update(
                tr("Results: {count}", {"count": len(self._visible)})
                if self._visible
                else tr("No QR codes match your search.")
            )
        else:
            results.update("")
        ids = [e.id for e in self._visible]
        if self.selected_id in ids:
            ol.highlighted = ids.index(self.selected_id)
        elif ids:
            ol.highlighted = 0
            self.selected_id = ids[0]
        else:
            self.selected_id = None
        self.query_one("#order", Button).label = self._order_label()
        self.show_details()

    @property
    def current(self) -> QrEntry | None:
        for e in self.library.entries:
            if e.id == self.selected_id:
                return e
        return None

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id == "entries" and event.option.id != self.selected_id:
            self.selected_id = event.option.id
            self.show_details()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id == "entries":
            self.query_one("#rows", OptionList).focus()
        elif event.option_list.id == "rows":
            self.edit_row(event.option_index)

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id == "search":
            self.query_text = event.value
            self.library_changed()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "search":
            self.query_one("#entries").focus()

    def on_select_changed(self, event: Select.Changed) -> None:
        if event.select.id == "filter" and event.value != self.filter:
            self.filter = str(event.value)
            self.library_changed()

    # -- details ------------------------------------------------------------

    def show_details(self) -> None:
        e = self.current
        details = self.query_one("#details")
        self.query_one("#placeholder").display = e is None
        details.display = e is not None
        if e is None:
            return
        self.query_one("#detail-qr", QrGrid).matrix = matrix_from_image(str(e.path))
        self.query_one("#detail-title", Label).update(
            f"{KIND_ICONS.get(e.kind, '📝')}  {e.display_name.splitlines()[0][:80] if e.display_name else e.id}"
        )
        self.query_one("#detail-sub", Static).update(
            f"{e.id} · {e.date_time_label} · {tr('Pinned') if e.pinned else tr('Unpinned')}"
        )
        self.query_one("#act-pin", Button).label = "📌 " + (tr("Unpin") if e.pinned else tr("Pin"))
        self.query_one("#act-open", Button).disabled = not can_open(e.content)
        self.call_after_refresh(self._fit_actions)
        rows = self.query_one("#rows", OptionList)
        rows.clear_options()
        try:
            self._rows = qr_detail_rows(parse_qr_content(e.content))
        except Exception:
            self._rows = []
        for n, r in enumerate(self._rows):
            if n:
                rows.add_option(None)
            t = Text()
            t.append(r.label, style="dim")
            t.append("  ✎" if r.editable else "", style="dim")
            t.append("\n" + r.value)
            rows.add_option(Option(t))
        self.query_one("#tech", Static).update(
            f"{tr('Raw data')}:\n{e.content}\n\n{tr('Internal path')}:\n{e.path}\n\n"
            f"{tr('Creation date')}: {e.date_time_label}\n{e.size_label} · {e.ext}"
        )
        self.query_one("#colors", Static).update(
            Text.assemble(
                (f"{tr('Primary:')} ", ""),
                ("  ", f"on {e.fill}" if parse_color(e.fill) is not None else ""),
                f" {e.fill or tr('Unknown')}    ",
                (f"{tr('Background:')} ", ""),
                ("  ", f"on {e.back}" if parse_color(e.back) is not None else ""),
                f" {e.back or tr('Unknown')}",
            )
        )

    def _fit_actions(self) -> None:
        """Lays the action buttons out in a grid when one row can't hold them."""
        row = self.query_one("#detail-actions", Horizontal)
        width = self.query_one("#details-pane").content_size.width
        if width:
            need = sum(cell_len(str(b.label)) + 3 for b in row.query(Button))
            row.set_class(need > width, "-wrap")

    # -- editing ------------------------------------------------------------

    @work
    async def edit_row(self, index: int) -> None:
        e = self.current
        if e is None or index >= len(self._rows):
            return
        row = self._rows[index]
        if not row.editable:
            return
        value = await self.push_screen_wait(
            PromptDialog(
                row.label,
                row.edit_value or "",
                multiline=row.editor == "multiline",
                choices=row.choices if row.editor == "choice" else None,
                hint=row.hint,
            )
        )
        if value is None or value == row.edit_value:
            return
        try:
            content = edit_qr_content(e.content, row.field, value, index=row.index)
        except QrEditError as ex:
            await self.push_screen_wait(MessageDialog(tr("Error"), str(ex)))
            return
        await self._regenerate(e, content=content)

    async def _regenerate(self, e: QrEntry, **changes) -> None:
        try:
            self.library.regenerate(e, **changes)
        except Exception as ex:
            await self.push_screen_wait(
                MessageDialog(
                    tr("Error"), tr("The QR code could not be regenerated: {e}", {"e": ex})
                )
            )
            return
        self.library_changed(select=e.id)
        self.notify(tr("QR code updated."))

    @work
    async def edit_raw(self) -> None:
        e = self.current
        if e is None:
            return
        value = await self.push_screen_wait(PromptDialog(tr("Raw data"), e.content, multiline=True))
        if value is None or value == e.content:
            return
        if not value.strip():
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("This field cannot be empty."))
            )
            return
        await self._regenerate(e, content=value)

    @work
    async def edit_color(self, which: str) -> None:
        e = self.current
        if e is None:
            return
        current = e.fill if which == "fill" else e.back
        label = tr("Primary:") if which == "fill" else tr("Background:")
        value = await self.push_screen_wait(PromptDialog(label, current, hint="#1e88e5"))
        if value is None or value.strip() == current:
            return
        if parse_color(value) is None:
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("Please enter a color like #1e88e5."))
            )
            return
        await self._regenerate(e, **{which: value.strip()})

    # -- actions ------------------------------------------------------------

    def on_button_pressed(self, event: Button.Pressed) -> None:
        actions = {
            "tb-create": self.action_create,
            "tb-scan": self.action_scan,
            "tb-import": self.action_import_image,
            "tb-settings": self.action_settings,
            "order": self.action_order,
            "act-open": self.action_open,
            "act-pin": self.action_pin,
            "act-rename": self.action_rename,
            "act-export": self.action_export,
            "act-copy": self.action_copy,
            "act-delete": self.action_delete,
            "edit-raw": self.edit_raw,
            "edit-fill": lambda: self.edit_color("fill"),
            "edit-back": lambda: self.edit_color("back"),
        }
        fn = actions.get(event.button.id or "")
        if fn:
            fn()

    def check_action(self, action: str, parameters) -> bool | None:
        # Single-key library actions only make sense on the home screen.
        if action in {
            "create",
            "scan",
            "import_image",
            "settings",
            "search",
            "order",
            "pin",
            "rename",
            "export",
            "copy",
            "open",
            "delete",
        }:
            return len(self.screen_stack) == 1
        return True

    def action_create(self) -> None:
        self.push_screen(CreateScreen(self.form))

    def action_scan(self) -> None:
        self.push_screen(ScanScreen())

    def action_settings(self) -> None:
        self.push_screen(SettingsScreen())

    def action_tutorial(self) -> None:
        self.push_screen(TutorialScreen())

    def action_search(self) -> None:
        self.query_one("#search").focus()

    def action_order(self) -> None:
        self.library.toggle_order()
        self.library_changed()

    def action_pin(self) -> None:
        e = self.current
        if e is None:
            return
        self.library.toggle_pin(e)
        self.library_changed(select=e.id)

    def action_copy(self) -> None:
        e = self.current
        if e is None:
            return
        self.copy_to_clipboard(e.content)
        self.notify(tr("The text has been copied to the clipboard."), title=tr("Text copied"))

    def action_open(self) -> None:
        e = self.current
        if e is None or not can_open(e.content):
            return
        if not open_qr(e.content):
            self.push_screen(
                MessageDialog(tr("Error"), tr("No app on this device can open this QR code."))
            )

    def action_import_image(self) -> None:
        self._import_image_flow()

    @work
    async def _import_image_flow(self) -> None:
        path = await self.push_screen_wait(
            PathPicker(tr("Import image"), default_browse_dir(), extensions=ACCEPTED_FILETYPES)
        )
        if not path:
            return
        try:
            entry = self.library.import_image(path)
        except ValueError:
            await self.push_screen_wait(MessageDialog(tr("Error"), tr("Unsupported file type.")))
            return
        except Exception as ex:
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": ex}))
            )
            return
        if entry is None:
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("No QR code was found in this image."))
            )
            return
        self.library_changed(select=entry.id)
        self.notify(tr("QR code imported successfully."))

    def action_rename(self) -> None:
        self._rename_flow()

    @work
    async def _rename_flow(self) -> None:
        e = self.current
        if e is None:
            return
        name = await self.push_screen_wait(
            PromptDialog(tr("Edit tag name"), e.id, label=tr("New tag name"))
        )
        if name is None:
            return
        problem = self.library.rename_problem(e, name)
        if problem is not None:
            msg = {
                "empty": tr("Tag name cannot be empty"),
                "unchanged": tr("Please enter a different tag name"),
                "invalid": tr("The name contains invalid characters.") + INVALID_CHARS_MSG,
                "taken": tr("A QR with this tag name already exists"),
            }[problem]
            await self.push_screen_wait(MessageDialog(tr("Error"), msg))
            return
        try:
            self.library.rename(e, name)
        except Exception as ex:
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("Failed to rename QR: {e}", {"e": ex}))
            )
            return
        self.library_changed(select=name)

    def action_delete(self) -> None:
        self._delete_flow()

    @work
    async def _delete_flow(self) -> None:
        e = self.current
        if e is None:
            return
        go = await self.push_screen_wait(
            ConfirmDialog(
                tr("Are you sure you want to delete this QR code?"),
                confirm_label=tr("Delete"),
                destructive=True,
            )
        )
        if go:
            self.library.delete(e)
            self.selected_id = None
            self.library_changed()

    def action_export(self) -> None:
        self._export_flow()

    @work
    async def _export_flow(self) -> None:
        e = self.current
        if e is None:
            return
        result = await self.push_screen_wait(ExportDialog(e.id))
        if result is None:
            return
        choice, name = result
        if not name:
            await self.push_screen_wait(
                MessageDialog(tr("Filename required"), tr("Please enter a filename first"))
            )
            return
        if not e.path.exists():
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("QR file not found in app data"))
            )
            return
        if choice == "gallery":
            folder: str | None = str(pictures_folder())
            Path(folder).mkdir(parents=True, exist_ok=True)
        elif choice == "folder":
            folder = await self.push_screen_wait(
                PathPicker(
                    tr("Select folder to export QR"), default_browse_dir(), folders_only=True
                )
            )
        else:
            invert = await self.push_screen_wait(
                ChoiceDialog(
                    tr("Invert 3D model?"),
                    tr(
                        "By default, the dark squares of the QR are raised, thus the dark area protrudes.\nInvert this so the light modules are raised and the dark areas are indented instead?"
                    ),
                    [("keep", tr("No, keep as is")), ("invert", tr("Yes, invert"))],
                )
            )
            if invert is None:
                return
            folder = await self.push_screen_wait(
                PathPicker(
                    tr("Select folder to export STL"), default_browse_dir(), folders_only=True
                )
            )
            if not folder:
                return
            dest = Path(folder) / (name if name.endswith(".stl") else f"{name}.stl")
            self.notify(tr("Exporting STL..."))
            self.export_stl(str(e.path), str(dest), invert == "invert")
            return
        if not folder:
            return
        try:
            shutil.copyfile(e.path, Path(folder) / f"{name}{e.ext}")
        except Exception as ex:
            await self.push_screen_wait(
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": ex}))
            )
            return
        await self.push_screen_wait(
            MessageDialog(
                tr("Export Complete!"),
                tr("Success!"),
                tr("QR exported to {folder_path}", {"folder_path": folder}),
            )
        )

    @work(thread=True)
    def export_stl(self, src: str, dest: str, invert: bool) -> None:
        try:
            StlBuilder(invert=invert).generate(src, dest)
        except Exception as ex:
            self.call_from_thread(
                self.push_screen,
                MessageDialog(tr("Error"), tr("Error: {exception}", {"exception": ex})),
            )
            return
        self.call_from_thread(
            self.push_screen,
            MessageDialog(
                tr("STL Complete!"),
                tr("Success!"),
                tr("STL exported to {destination_path}", {"destination_path": dest}),
            ),
        )

    @work(thread=True, exclusive=True, group="update")
    def update_check(self) -> None:
        try:
            release = newer_release(app_version())
        except Exception:
            return
        if release is None:
            return
        _, version, url = release

        async def ask() -> None:
            go = await self.push_screen_wait(
                ConfirmDialog(
                    tr("Update available"),
                    tr(
                        "A new version of QuickeR is available: v{latest} (you have v{current}). Do you want to download it?",
                        {"latest": version, "current": app_version()},
                    ),
                    confirm_label=tr("Download"),
                    cancel_label=tr("Later"),
                )
            )
            if go:
                open_external(url)

        self.call_from_thread(lambda: self.run_worker(ask()))


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(prog="quicker-tui", description="QuickeR in the terminal.")
    parser.add_argument(
        "--data-dir", help="use this folder instead of the shared QuickeR data folder"
    )
    parser.add_argument("--scan", metavar="IMAGE", help="open the scanner on this image")
    parser.add_argument("--version", action="version", version=f"QuickeR TUI {app_version()}")
    args = parser.parse_args(argv)
    paths = AppPaths(args.data_dir) if args.data_dir else AppPaths.resolve()
    app = QuickeRApp(paths, scan_path=args.scan or "")
    try:
        app.run()
    except Exception as ex:  # pragma: no cover - last resort
        log = write_crash_log(paths.log_dir, ex)
        print(f"QuickeR crashed: {ex}" + (f" (log: {log})" if log else ""), file=sys.stderr)
        raise


if __name__ == "__main__":
    main()
