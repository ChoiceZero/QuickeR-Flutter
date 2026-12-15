"""Shared widgets: the themed QR grid, dialogs and a path picker."""

from __future__ import annotations

from collections.abc import Iterable
from pathlib import Path

from rich.style import Style
from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.reactive import reactive
from textual.screen import ModalScreen
from textual.widget import Widget
from textual.widgets import Button, DirectoryTree, Input, Label, Select, Static, TextArea

from .i18n import tr
from .qrimage import half_block_rows

# ---------------------------------------------------------------------------
# Colors
# ---------------------------------------------------------------------------


def _hex_to_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")[-6:]
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def _mix(a: str, b: str, t: float) -> str:
    ra, ga, ba = _hex_to_rgb(a)
    rb, gb, bb = _hex_to_rgb(b)
    return f"#{round(ra + (rb - ra) * t):02x}{round(ga + (gb - ga) * t):02x}{round(ba + (bb - ba) * t):02x}"


def qr_palette(primary: str) -> tuple[str, str]:
    """(light, dark) module colors tinted with the theme's primary color.

    Dark modules always stay darker than light ones so a phone can scan the
    code straight off the terminal, in light and dark themes alike.
    """
    return _mix(primary, "#ffffff", 0.86), _mix(primary, "#000000", 0.78)


# ---------------------------------------------------------------------------
# QR grid
# ---------------------------------------------------------------------------


class QrGrid(Widget):
    """A QR as a monochrome grid in the theme's colors (two modules per cell)."""

    DEFAULT_CSS = """
    QrGrid { width: auto; height: auto; }
    """

    matrix: reactive[list[list[bool]] | None] = reactive(None, layout=True)

    def __init__(self, matrix: list[list[bool]] | None = None, **kwargs):
        super().__init__(**kwargs)
        self.set_reactive(QrGrid.matrix, matrix)

    def on_mount(self) -> None:
        self.watch(self.app, "theme", lambda _: self.refresh(), init=False)

    def _colors(self) -> tuple[str, str]:
        theme = self.app.current_theme
        return qr_palette(theme.primary if theme else "#1e88e5")

    def get_content_width(self, container, viewport) -> int:
        return len(self.matrix[0]) if self.matrix else 0

    def get_content_height(self, container, viewport, width) -> int:
        return (len(self.matrix) + 1) // 2 if self.matrix else 0

    def render(self) -> Text:
        if not self.matrix:
            return Text("")
        light, dark = self._colors()
        styles = {
            (t, b): Style(color=dark if t else light, bgcolor=dark if b else light)
            for t in (False, True)
            for b in (False, True)
        }
        text = Text(no_wrap=True, overflow="crop")
        rows = half_block_rows(self.matrix)
        for i, row in enumerate(rows):
            for cell in row:
                text.append("▀", styles[cell])
            if i < len(rows) - 1:
                text.append("\n")
        return text


# ---------------------------------------------------------------------------
# Dialogs
# ---------------------------------------------------------------------------

DIALOG_CSS = """
.dialog {
    width: 72;
    max-width: 95%;
    height: auto;
    max-height: 90%;
    padding: 1 2;
    border: round $primary;
    background: $surface;
}
.dialog .title { text-style: bold; color: $primary; margin-bottom: 1; }
.dialog .message { margin-bottom: 1; }
.dialog VerticalScroll { height: auto; max-height: 24; }
.dialog .buttons { height: auto; align-horizontal: right; margin-top: 1; }
.dialog .buttons Button { margin-left: 1; min-width: 10; }
"""


class MessageDialog(ModalScreen[None]):
    DEFAULT_CSS = "MessageDialog { align: center middle; }" + DIALOG_CSS
    BINDINGS = [Binding("escape,enter", "close", show=False)]

    def __init__(self, title: str, message: str, detail: str = ""):
        super().__init__()
        self._title, self._message, self._detail = title, message, detail

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(self._title, classes="title")
            with VerticalScroll():
                yield Static(self._message, classes="message", markup=False)
                if self._detail:
                    yield Static(self._detail, markup=False)
            with Horizontal(classes="buttons"):
                yield Button(tr("OK"), variant="primary", id="ok")

    def on_button_pressed(self, event: Button.Pressed) -> None:
        self.dismiss(None)

    def action_close(self) -> None:
        self.dismiss(None)


class ConfirmDialog(ModalScreen[bool]):
    DEFAULT_CSS = "ConfirmDialog { align: center middle; }" + DIALOG_CSS
    BINDINGS = [Binding("escape", "cancel", show=False)]

    def __init__(
        self,
        title: str,
        message: str = "",
        confirm_label: str | None = None,
        cancel_label: str | None = None,
        destructive: bool = False,
    ):
        super().__init__()
        self._title, self._message = title, message
        self._confirm = confirm_label or tr("Continue")
        self._cancel = cancel_label or tr("Cancel")
        self._destructive = destructive

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(self._title, classes="title")
            if self._message:
                yield Static(self._message, classes="message", markup=False)
            with Horizontal(classes="buttons"):
                yield Button(self._cancel, id="cancel")
                yield Button(
                    self._confirm, variant="error" if self._destructive else "primary", id="confirm"
                )

    def on_mount(self) -> None:
        self.query_one("#confirm", Button).focus()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        self.dismiss(event.button.id == "confirm")

    def action_cancel(self) -> None:
        self.dismiss(False)


class ChoiceDialog(ModalScreen[str | None]):
    """A title, a message and one button per choice."""

    DEFAULT_CSS = "ChoiceDialog { align: center middle; }" + DIALOG_CSS
    BINDINGS = [Binding("escape", "cancel", show=False)]

    def __init__(self, title: str, message: str, choices: list[tuple[str, str]]):
        super().__init__()
        self._title, self._message, self._choices = title, message, choices

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(self._title, classes="title")
            if self._message:
                yield Static(self._message, classes="message", markup=False)
            with Horizontal(classes="buttons"):
                yield Button(tr("Cancel"), id="cancel")
                for value, label in self._choices:
                    yield Button(label, variant="primary", name=value)

    def on_button_pressed(self, event: Button.Pressed) -> None:
        self.dismiss(None if event.button.id == "cancel" else event.button.name)

    def action_cancel(self) -> None:
        self.dismiss(None)


class PromptDialog(ModalScreen[str | None]):
    """Asks for one value: a line, several lines or a pick from choices."""

    DEFAULT_CSS = (
        "PromptDialog { align: center middle; } PromptDialog TextArea { height: 8; }"
        " PromptDialog .hint { color: $text-muted; }" + DIALOG_CSS
    )
    BINDINGS = [Binding("escape", "cancel", show=False)]

    def __init__(
        self,
        title: str,
        value: str = "",
        label: str = "",
        multiline: bool = False,
        choices: list[tuple[str, str]] | None = None,
        hint: str | None = None,
        confirm_label: str | None = None,
    ):
        super().__init__()
        self._title, self._value, self._label = title, value, label
        self._multiline, self._choices, self._hint = multiline, choices, hint
        self._confirm = confirm_label or tr("Save")

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(self._title, classes="title")
            if self._label:
                yield Label(self._label)
            if self._choices:
                values = [v for v, _ in self._choices]
                yield Select(
                    [(label, v) for v, label in self._choices],
                    value=self._value if self._value in values else values[0],
                    allow_blank=False,
                    id="value",
                )
            elif self._multiline:
                yield TextArea(self._value, id="value", soft_wrap=True)
            else:
                yield Input(self._value, placeholder=self._hint or self._label, id="value")
            if self._hint:
                yield Label(self._hint, classes="hint")
            with Horizontal(classes="buttons"):
                yield Button(tr("Cancel"), id="cancel")
                yield Button(self._confirm, variant="primary", id="save")

    def on_mount(self) -> None:
        self.query_one("#value").focus()

    def _current(self) -> str:
        w = self.query_one("#value")
        if isinstance(w, Select):
            return str(w.value)
        if isinstance(w, TextArea):
            return w.text
        return w.value

    def on_input_submitted(self, event: Input.Submitted) -> None:
        self.dismiss(self._current())

    def on_button_pressed(self, event: Button.Pressed) -> None:
        self.dismiss(self._current() if event.button.id == "save" else None)

    def action_cancel(self) -> None:
        self.dismiss(None)


# ---------------------------------------------------------------------------
# Path picker
# ---------------------------------------------------------------------------


class _FilteredTree(DirectoryTree):
    def __init__(self, path, extensions: Iterable[str] | None, folders_only: bool, **kw):
        super().__init__(path, **kw)
        self._extensions = tuple(e.lower() for e in extensions) if extensions else None
        self._folders_only = folders_only

    def filter_paths(self, paths: Iterable[Path]) -> Iterable[Path]:
        out = []
        for p in paths:
            if p.name.startswith("."):
                continue
            try:
                if p.is_dir():
                    out.append(p)
                elif not self._folders_only and (
                    self._extensions is None or p.suffix.lower() in self._extensions
                ):
                    out.append(p)
            except OSError:
                continue
        return out


class PathPicker(ModalScreen[str | None]):
    """Pick a file (filtered by extension) or a folder; the path can be typed too."""

    DEFAULT_CSS = (
        """
    PathPicker { align: center middle; }
    PathPicker .dialog { width: 90; height: 80%; }
    PathPicker DirectoryTree { height: 1fr; border: round $panel-lighten-2; }
    PathPicker .row { height: auto; }
    PathPicker .row Input { width: 1fr; }
    """
        + DIALOG_CSS
    )
    BINDINGS = [Binding("escape", "cancel", show=False)]

    def __init__(
        self,
        title: str,
        start: Path | str,
        folders_only: bool = False,
        extensions: Iterable[str] | None = None,
    ):
        super().__init__()
        self._title = title
        start = Path(start).expanduser()
        self._start = start if start.is_dir() else Path.home()
        self._folders_only = folders_only
        self._extensions = extensions

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(self._title, classes="title")
            with Horizontal(classes="row"):
                yield Input(str(self._start), id="path")
                yield Button("⬆", id="up")
            yield _FilteredTree(self._start, self._extensions, self._folders_only, id="tree")
            with Horizontal(classes="buttons"):
                yield Button(tr("Cancel"), id="cancel")
                yield Button(tr("OK"), variant="primary", id="ok")

    def on_mount(self) -> None:
        self.query_one("#tree").focus()

    def on_directory_tree_file_selected(self, event: DirectoryTree.FileSelected) -> None:
        self.query_one("#path", Input).value = str(event.path)
        self._finish()

    def on_directory_tree_directory_selected(self, event: DirectoryTree.DirectorySelected) -> None:
        self.query_one("#path", Input).value = str(event.path)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        p = Path(event.value).expanduser()
        if p.is_dir() and not self._folders_only:
            self.query_one("#tree", DirectoryTree).path = p
        else:
            self._finish()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "ok":
            self._finish()
        elif event.button.id == "up":
            tree = self.query_one("#tree", DirectoryTree)
            parent = Path(tree.path).parent
            tree.path = parent
            self.query_one("#path", Input).value = str(parent)
        else:
            self.dismiss(None)

    def _finish(self) -> None:
        p = Path(self.query_one("#path", Input).value).expanduser()
        if self._folders_only and p.is_dir():
            self.dismiss(str(p))
        elif not self._folders_only and p.is_file():
            self.dismiss(str(p))
        else:
            self.notify(tr("Error"), severity="error")

    def action_cancel(self) -> None:
        self.dismiss(None)
