"""Starts the installed app headlessly, creates a code and checks it landed.

Used by CI against the built wheel (not the source tree).
"""

import asyncio
import json
import os
import sys
import tempfile
from pathlib import Path

os.environ["QUICKER_NO_UPDATE_CHECK"] = "1"

from textual.widgets import TextArea  # noqa: E402

import quicker_tui  # noqa: E402
from quicker_tui.app import QuickeRApp  # noqa: E402
from quicker_tui.qrimage import read_embedded_content  # noqa: E402
from quicker_tui.storage import AppPaths  # noqa: E402


async def main() -> None:
    paths = AppPaths(tempfile.mkdtemp())
    paths.ensure()
    paths.settings_path.write_text(json.dumps({"First_run": False, "Language": "es"}))
    app = QuickeRApp(paths)
    async with app.run_test(size=(120, 40)) as pilot:
        await pilot.pause(0.3)
        await pilot.press("c")
        await pilot.pause(0.3)
        app.screen.query_one("#v-url", TextArea).text = "https://example.com/smoke"
        await pilot.pause(0.3)
        await pilot.press("ctrl+s")
        await pilot.pause(0.5)
    files = list(paths.qr_dir.iterdir())
    assert len(files) == 1, files
    assert read_embedded_content(files[0].read_bytes()) == "https://example.com/smoke"
    print(f"smoke ok: {Path(quicker_tui.__file__).parent} -> {files[0].name}")


if __name__ == "__main__":
    asyncio.run(main())
    sys.exit(0)
