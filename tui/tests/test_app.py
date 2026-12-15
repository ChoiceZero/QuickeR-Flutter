"""Drives the real Textual app headlessly: create, edit, rename, pin, delete,
search, scan, export and settings."""

import json
import os
from pathlib import Path

import pytest
from textual.widgets import Input, OptionList, Select, TextArea

from quicker_tui import i18n
from quicker_tui.app import QuickeRApp
from quicker_tui.library import Library
from quicker_tui.qrimage import read_embedded_content, render_qr
from quicker_tui.screens import CreateScreen, ScanScreen, SettingsScreen, TutorialScreen
from quicker_tui.storage import AppPaths
from quicker_tui.widgets import ConfirmDialog, MessageDialog, PromptDialog, QrGrid

os.environ["QUICKER_NO_UPDATE_CHECK"] = "1"
SIZE = (140, 46)


@pytest.fixture
def paths(tmp_path):
    p = AppPaths(tmp_path / "data")
    p.ensure()
    s = json.loads(p.settings_path.read_text())
    s["First_run"] = False
    p.settings_path.write_text(json.dumps(s))
    yield p
    i18n.set_language("en")


def seed(paths, *codes):
    lib = Library(paths)
    lib.load()
    for tag, content in codes:
        lib.create_from_content(tag, content)


async def settle(pilot, t=0.15):
    # Don't wait for every worker: one awaiting a dialog only ends when the
    # dialog closes. Give thread workers (load, scan, regenerate) time instead.
    await pilot.pause(t)
    await pilot.pause()


async def test_first_run_shows_tutorial_and_remembers(tmp_path):
    p = AppPaths(tmp_path / "d")
    p.ensure()
    app = QuickeRApp(p)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        assert isinstance(app.screen, TutorialScreen)
        for _ in range(6):
            await pilot.press("right")
        await settle(pilot)
        assert not isinstance(app.screen, TutorialScreen)
    assert json.loads(p.settings_path.read_text())["First_run"] is False


async def test_library_shows_codes_and_a_themed_grid(paths):
    seed(paths, ("Site", "https://example.com"), ("Wifi", "WIFI:S:Home;T:WPA;P:pw;;"))
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        entries = app.query_one("#entries", OptionList)
        assert entries.option_count == 2
        grid = app.query_one("#detail-qr", QrGrid)
        assert grid.matrix and len(grid.matrix) == len(grid.matrix[0])
        # The grid is drawn in two tints of the theme's primary color.
        styles = {seg.style.color.name for seg in grid.render().render(app.console) if seg.style}
        assert len(styles) == 2
        app.set_seed(0x43A047)
        styles2 = {seg.style.color.name for seg in grid.render().render(app.console) if seg.style}
        assert styles2 != styles


async def test_create_a_wifi_code(paths):
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        await pilot.press("c")
        await settle(pilot)
        screen = app.screen
        assert isinstance(screen, CreateScreen)
        screen.query_one("#type", Select).value = "WIFI"
        await settle(pilot)
        screen.query_one("#tag", Input).value = "Home"
        screen.query_one("#v-wifi_name", Input).value = "HomeNet"
        screen.query_one("#v-wifi_password", Input).value = "hunter22"
        await settle(pilot)
        assert screen.query_one("#preview", QrGrid).matrix
        await pilot.press("ctrl+s")
        await settle(pilot)
        assert not isinstance(app.screen, CreateScreen)
        e = app.library.entries[0]
        assert (e.id, e.content) == ("Home", "WIFI:S:HomeNet;T:WPA2;P:hunter22;;")
        assert read_embedded_content(e.path.read_bytes()) == e.content
        assert app.selected_id == "Home"


async def test_incomplete_form_is_refused(paths):
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        await pilot.press("c")
        await settle(pilot)
        await pilot.press("ctrl+s")
        await settle(pilot)
        assert isinstance(app.screen, MessageDialog)
        assert app.library.entries == []
        await pilot.press("escape")
        await settle(pilot)


async def test_edit_a_field_in_place(paths):
    seed(paths, ("Wifi", "WIFI:S:Home;T:WPA;P:pw;;"))
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        rows = app.query_one("#rows", OptionList)
        rows.focus()
        rows.highlighted = 0  # Network name
        await pilot.press("enter")
        await settle(pilot)
        assert isinstance(app.screen, PromptDialog)
        app.screen.query_one("#value", Input).value = "Office"
        await pilot.press("enter")
        await settle(pilot)
        assert app.library.entries[0].content == "WIFI:S:Office;T:WPA;P:pw;;"
        assert read_embedded_content(app.library.entries[0].path.read_bytes()).startswith(
            "WIFI:S:Office"
        )


async def test_edit_raw_data(paths):
    seed(paths, ("Note", "hello"))
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        app.edit_raw()
        await settle(pilot)
        app.screen.query_one("#value", TextArea).text = "two\nlines"
        await pilot.click("#save")
        await settle(pilot)
        assert app.library.entries[0].content == "two\nlines"


async def test_rename_pin_search_and_delete(paths):
    seed(paths, ("A", "https://a.com"), ("B", "https://b.com"))
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        assert app.selected_id == "B"
        await pilot.press("r")
        await settle(pilot)
        app.screen.query_one("#value", Input).value = "Bee"
        await pilot.press("enter")
        await settle(pilot)
        assert (paths.qr_dir / "Bee.png").exists()

        await pilot.press("p")
        await settle(pilot)
        assert (paths.pinned_dir / "Bee.png").exists()
        app.query_one("#filter", Select).value = "pinned"
        await settle(pilot)
        assert app.query_one("#entries", OptionList).option_count == 1
        app.query_one("#filter", Select).value = "all"

        await pilot.press("slash")
        await pilot.press(*"a.com")
        await settle(pilot)
        assert [e.id for e in app._visible] == ["A"]
        await pilot.press("enter")  # back to the list
        app.query_one("#search", Input).value = ""
        await settle(pilot)

        app.selected_id = "A"
        app.library_changed()
        await pilot.press("delete")
        await settle(pilot)
        assert isinstance(app.screen, ConfirmDialog)
        await pilot.click("#confirm")
        await settle(pilot)
        assert [e.id for e in app.library.entries] == ["Bee"]


async def test_scan_an_image_and_save_it(paths, tmp_path):
    img = tmp_path / "scan.png"
    img.write_bytes(render_qr("https://www.example.org/x").png)
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        await pilot.press("s")
        await settle(pilot)
        assert isinstance(app.screen, ScanScreen)
        app.screen.query_one("#scan-path", Input).value = str(img)
        await pilot.click("#scan")
        await settle(pilot, 0.3)
        assert app.screen.content == "https://www.example.org/x"
        assert app.screen.query_one("#scan-tag", Input).value == "example.org"
        await pilot.click("#save")
        await settle(pilot)
        assert [e.id for e in app.library.entries] == ["example.org"]


async def test_export_png_to_a_folder(paths, tmp_path):
    seed(paths, ("Site", "https://example.com"))
    out = tmp_path / "out"
    out.mkdir()
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        await pilot.press("x")
        await settle(pilot)
        app.screen.query_one("#filename", Input).value = "mine"
        await pilot.click("#exp-folder")
        await settle(pilot)
        app.screen.query_one("#path", Input).value = str(out)
        await pilot.click("#ok")
        await settle(pilot)
        assert (out / "mine.png").exists()
        assert isinstance(app.screen, MessageDialog)
        await pilot.press("escape")
        await settle(pilot)


async def test_settings_theme_and_language(paths):
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot)
        await pilot.press("comma")
        await settle(pilot)
        assert isinstance(app.screen, SettingsScreen)
        app.screen.query_one("#appearance", Select).value = "Light"
        await settle(pilot)
        assert not app.current_theme.dark
        await pilot.click("Button.swatch")
        await settle(pilot)
        app.screen.query_one("#language", Select).value = "es"
        await settle(pilot, 0.4)
        assert i18n.code == "es"
        assert isinstance(app.screen, SettingsScreen)
    s = json.loads(paths.settings_path.read_text())
    assert (s["Appearance"], s["Language"], s["Theme_color"]) == ("Light", "es", "#ff1e88e5")


def test_every_ui_string_is_translated():
    """Like tool/check_translations.dart: no tr() string may lack translations."""
    import ast

    root = Path(__file__).resolve().parents[1] / "src" / "quicker_tui"
    found = set()
    for f in root.glob("*.py"):
        for node in ast.walk(ast.parse(f.read_text(encoding="utf-8"))):
            if isinstance(node, ast.Call) and getattr(node.func, "id", None) == "tr" and node.args:
                a = node.args[0]
                for c in (a.body, a.orelse) if isinstance(a, ast.IfExp) else (a,):
                    if isinstance(c, ast.Constant) and isinstance(c.value, str):
                        found.add(c.value)
    from quicker_tui.screens import TUTORIAL_PAGES

    found |= {t for page in TUTORIAL_PAGES for t in page} - {"QuickeR"}
    i18n.load()
    missing = []
    for lang in i18n.languages:
        if lang == "en":
            continue
        for text in found:
            if text not in i18n._strings or not i18n._strings[text].get(lang):
                missing.append((lang, text))
    assert not missing, missing[:10]


async def test_narrow_terminal_stacks_details_and_keeps_names_on_one_line(paths):
    url = "https://github.com/ChoiceZero/QuickeR-Flutter/releases/latest"
    seed(paths, ("Site", url))
    i18n.set_language("eu")  # long labels: "Editatu etiketaren izena"
    app = QuickeRApp(paths)
    async with app.run_test(size=SIZE) as pilot:
        await settle(pilot, 0.4)
        assert "-wide" in app.screen.classes
        entries = app.query_one("#entries", OptionList)
        wide = str(entries.get_option("Site").prompt).splitlines()[0]
        assert wide.endswith("…") and len(wide) <= entries.content_size.width

        await pilot.resize_terminal(100, 44)
        await settle(pilot, 0.3)
        assert "-narrow" in app.screen.classes
        narrow = str(entries.get_option("Site").prompt).splitlines()[0]
        assert len(narrow) < len(wide) and len(narrow) <= entries.content_size.width
        assert app.query_one("#detail-actions").has_class("-wrap")
