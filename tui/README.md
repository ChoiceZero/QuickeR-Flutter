# QuickeR TUI

QuickeR in the terminal, built with [Textual](https://textual.textualize.io/). Codes are drawn as monochrome grids in your theme's colours, and you can scan them with a phone straight off the screen.

<img src="../docs/screenshots/tui_library_blue_dark.png" alt="The library with a contact's QR code drawn in the terminal" width="720">

It reads and writes **the same data folder as the desktop app**, so both apps see the same library, pins and settings. Codes made here open in the Flutter app without being decoded again, and the other way around.

## Install

You need Python 3.10 or newer.

```sh
# The wheel attached to every release (quicker_tui-<version>-py3-none-any.whl):
uv tool install ./quicker_tui-*.whl        # or: pipx install ./quicker_tui-*.whl

# Or straight from the repository:
uv tool install "git+https://github.com/ChoiceZero/QuickeR-Flutter#subdirectory=tui"
```

Then run `quicker-tui`. Options:

| Option | What it does |
| --- | --- |
| `--data-dir DIR` | Use another library folder instead of the shared one |
| `--scan IMAGE` | Open the scanner on an image |
| `--version` | Print the version |

## What it does

The terminal app has the same features as the desktop app wherever a terminal allows them:

- **Create** every type the app supports: text and links, Wi-Fi, e-mail, SMS, phone, location, event, contact (vCard), 2FA, crypto and SEPA payments. The preview updates as you type. You can name the code and pick the error correction level, colours and a centre logo.
- **Library**: newest or oldest first, a pinned/unpinned filter, and search by name or content. Pin, rename, delete, copy the content, or open it (link, call, message, e-mail, map, contact or event).
- **Edit in place**: press <kbd>Enter</kbd> on any field to change it. The code keeps its structure and every field the app doesn't show, then it is drawn again. You can also edit its raw data and colours.
- **Scan and import** PNG, JPG, JPEG, WEBP or SVG images. SVG needs the optional `cairosvg` package. Codes from other apps are recognised the same way: MECARD, BIZCARD, MATMSG, MEBKM, Swiss QR-bill and the rest.
- **Export** a `.png` to your Pictures folder or any folder, or a 3D model (`.stl`) with the dark modules raised or inset.
- **Settings**: light, dark or system theme, the 11 accent colours, all 7 languages, the update check, library `.zip` import/export, clearing the data, crash logs and the tutorial.

<img src="../docs/screenshots/tui_create_green_dark.png" alt="Creating a Wi-Fi code" width="360"> <img src="../docs/screenshots/tui_library_pink_light.png" alt="Light theme" width="360">

Some things don't exist in a terminal. The camera scanner is replaced by scanning an image. Sharing is replaced by copying the content. The background pictures chosen in the desktop app are kept when you rename or delete a code, but they are not shown.

## Keys

| Key | Action | Key | Action |
| --- | --- | --- | --- |
| <kbd>c</kbd> | Create a code | <kbd>p</kbd> | Pin / unpin |
| <kbd>s</kbd> | Scan an image | <kbd>r</kbd> | Rename |
| <kbd>i</kbd> | Import an image | <kbd>x</kbd> | Export |
| <kbd>,</kbd> | Settings | <kbd>y</kbd> | Copy content |
| <kbd>/</kbd> | Search | <kbd>g</kbd> | Open |
| <kbd>o</kbd> | Reverse the order | <kbd>Del</kbd> | Delete |
| <kbd>Ctrl</kbd>+<kbd>S</kbd> | Save (creator) | <kbd>F1</kbd> | Tutorial |

## Development

```sh
cd tui
uv sync
uv run quicker-tui --data-dir /tmp/quicker-dev
uv run pytest                 # parser, editor, images, library and the UI driven headlessly
uv run ruff check . && uv run ruff format --check .
uv run python scripts/screenshots.py ../docs/screenshots   # README screenshots (SVG)
```

`src/quicker_tui/content.py` is a line-for-line port of `lib/src/qr_content.dart` and `qr_edit.dart`, and `tests/test_content.py` and `tests/test_edit.py` port their Dart tests case by case. A change to one side should go to the other as well. UI strings come from `assets/translations.json`, the same file the Flutter app uses. The few strings only the terminal uses are in `src/quicker_tui/tui_translations.json`. A test fails if any string is missing a language.
