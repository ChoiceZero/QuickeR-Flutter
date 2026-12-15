"""Renders the README screenshots of the terminal app as SVG files.

    uv run python scripts/screenshots.py ../docs/screenshots

Convert them to PNG with e.g. `rsvg-convert -z 1.2 x.svg -o x.png`.
"""

from __future__ import annotations

import asyncio
import json
import os
import sys
import tempfile
from pathlib import Path

from textual.widgets import Input, Select

os.environ["QUICKER_NO_UPDATE_CHECK"] = "1"

from quicker_tui.app import QuickeRApp  # noqa: E402
from quicker_tui.content import build_vcard  # noqa: E402
from quicker_tui.library import Library  # noqa: E402
from quicker_tui.qrimage import render_qr  # noqa: E402
from quicker_tui.storage import AppPaths  # noqa: E402

SIZE = (150, 48)
CODES = [
    ("Website", "https://github.com/ChoiceZero/QuickeR-Flutter"),
    ("Home WiFi", "WIFI:S:Home;T:WPA2;P:hunter22;;"),
    (
        "Ada",
        build_vcard(
            first="Ada",
            last="Lovelace",
            org="Analytical Engines",
            phone="+44 20 7946 0000",
            email="ada@example.com",
        ),
    ),
    (
        "Meetup",
        "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Flutter meetup\r\n"
        "LOCATION:Bilbao\r\nDTSTART:20261231T180000\r\nDTEND:20261231T200000\r\n"
        "END:VEVENT\r\nEND:VCALENDAR",
    ),
    ("Donation", "BCD\n002\n1\nSCT\n\nRed Cross\nBE72000000001616\nEUR12.50\n\n\nThanks"),
]


def data_dir(seed: str, appearance: str) -> AppPaths:
    paths = AppPaths(tempfile.mkdtemp())
    paths.ensure()
    paths.settings_path.write_text(
        json.dumps({"First_run": False, "Theme_color": seed, "Appearance": appearance})
    )
    lib = Library(paths)
    lib.load()
    for tag, content in CODES:
        lib.create_from_content(tag, content)
    lib.toggle_pin(next(e for e in lib.entries if e.id == "Home WiFi"))
    return paths


async def shoot(out: Path) -> None:
    app = QuickeRApp(data_dir("#ff1e88e5", "Dark"))
    async with app.run_test(size=SIZE) as pilot:
        await pilot.pause(0.5)
        app.selected_id = "Ada"
        app.library_changed()
        await pilot.pause(0.2)
        app.save_screenshot(str(out / "tui_library_blue_dark.svg"))

    app = QuickeRApp(data_dir("#ff43a047", "Dark"))
    async with app.run_test(size=SIZE) as pilot:
        await pilot.pause(0.5)
        await pilot.press("c")
        await pilot.pause(0.3)
        app.screen.query_one("#type", Select).value = "WIFI"
        await pilot.pause(0.3)
        app.screen.query_one("#tag", Input).value = "Office"
        app.screen.query_one("#v-wifi_name", Input).value = "QuickeR Office"
        app.screen.query_one("#v-wifi_password", Input).value = "correct horse"
        await pilot.pause(0.4)
        app.save_screenshot(str(out / "tui_create_green_dark.svg"))

    app = QuickeRApp(data_dir("#ffc2185b", "Light"))
    async with app.run_test(size=SIZE) as pilot:
        await pilot.pause(0.5)
        app.selected_id = "Meetup"
        app.library_changed()
        await pilot.pause(0.2)
        app.save_screenshot(str(out / "tui_library_pink_light.svg"))
        await pilot.press("comma")
        await pilot.pause(0.3)
        app.save_screenshot(str(out / "tui_settings_pink_light.svg"))

    img = Path(tempfile.mkdtemp()) / "poster.png"
    img.write_bytes(render_qr("https://choicezero.github.io/QuickeR-Site/", fill=0x5C6BC0).png)
    app = QuickeRApp(data_dir("#ffff9800", "Dark"), scan_path=str(img))
    async with app.run_test(size=SIZE) as pilot:
        await pilot.pause(1.0)
        app.save_screenshot(str(out / "tui_scan_orange_dark.svg"))


if __name__ == "__main__":
    target = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    target.mkdir(parents=True, exist_ok=True)
    asyncio.run(shoot(target))
