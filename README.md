<div align="center">

<img width="1345" height="247" alt="QuickeR" src="https://github.com/user-attachments/assets/f661f708-ef80-4ae7-8e3b-78a397f6af3c" />

### Create QRs quicker, without accounts, limits, ads, purchases or tracking.

[![Latest release](https://img.shields.io/github/v/release/ChoiceZero/QuickeR-Flutter?style=for-the-badge&labelColor=101418&color=a6d1a0&label=release)](https://github.com/ChoiceZero/QuickeR-Flutter/releases/latest)
[![GitHub last commit](https://img.shields.io/github/last-commit/ChoiceZero/QuickeR-Flutter?style=for-the-badge&labelColor=101418&color=9ccbfb)](https://github.com/ChoiceZero/QuickeR-Flutter/commits)
[![GitHub Repo stars](https://img.shields.io/github/stars/ChoiceZero/QuickeR-Flutter?style=for-the-badge&labelColor=101418&color=b9c8da)](https://github.com/ChoiceZero/QuickeR-Flutter/stargazers)
[![License](https://img.shields.io/github/license/ChoiceZero/QuickeR-Flutter?style=for-the-badge&labelColor=101418&color=d3bfe6)](LICENSE)

**[Download](#download)** · **[Web version](https://choicezero.github.io/QuickeR-Web/)** · **[Website](https://choicezero.github.io/QuickeR-Site/)** · **[How to use](#how-to-use)** · **[Development](#development)**

<a href="docs/screenshots/desktop_create_green_light.png"><img src="docs/screenshots/desktop_create_green_light.png" alt="QuickeR creating a QR code on desktop" width="640"></a>
<a href="docs/screenshots/mobile_library_pink_dark.png"><img src="docs/screenshots/mobile_library_pink_dark.png" alt="QuickeR library on a phone, dark theme" width="166"></a>

</div>

> [!NOTE]
> This is QuickeR rebuilt natively in **Flutter (Dart)**: the same features and the same interface as the [original Python/Flet app](https://github.com/ChoiceZero/QuickeR), without an embedded Python runtime. The Linux app is about 30 MB instead of 130 MB, and the library opens without decoding every image again. It reads the same data folder, so installing it over the Python version keeps your library and settings.

## Why QuickeR?

Most QR websites lock your codes behind an account, expire them after a trial, cover the page in ads or sell your scans as analytics. QuickeR was built out of pure spite towards those practices: it is a free, open-source app that makes QR codes on your own device and never phones home. No personal data, analytics or telemetry is collected. The original core code was mostly written by hand; this Flutter port reproduces it screen for screen.

<a href="https://buymeacoffee.com/choicezero"><img src="bmac.png" alt="Buy me a coffee" width="180"></a>

## Features

**Create**
- Text and links, Wi-Fi, email, SMS, phone numbers, locations, calendar events, contacts (vCard), two-factor (2FA) setup, crypto payments and SEPA bank transfers.
- Live preview that updates on every change.
- Choose the error correction level.
- Custom colors and a logo in the center of the code.

**Scan**
- Scan codes with the camera on Android and macOS, or from an image on every platform.
- See what a scanned code holds before anything happens, then open it (link, call, message, e-mail, map, contact, event...), edit it or save it to the library.

**Organise**
- Every code is saved to a local library, newest first.
- Pin the ones you use most, filter by pinned state and reverse the order.
- Search the library by name or content.
- Group codes with tags: give a code its tags when you create it or from its details, and open the **Tags** tab in the toolbar to see each tag's codes, rename a tag or delete it.
- Edit any field of a saved code right where it is shown (or its raw data and colors); the code is generated again when you save, keeping its structure and the fields the app doesn't show.
- Import and export the whole library as a `.zip`. QR images made by other apps (PNG, JPG, JPEG, WEBP or SVG) are recognised and added too, including Wi-Fi, contact (vCard, MECARD, BIZCARD), e-mail (mailto, MATMSG, SMTP), SMS, event, location, bookmark (MEBKM), 2FA, crypto and payment (SEPA, Swiss QR-bill) codes.

**Export**
- Save as `.png` to your gallery or any folder, or share it straight from the app.
- Export a 3D model (`.stl`) for printing, with the dark modules raised or inset.

**Make it yours**
- Material 3 interface with light and dark themes and several accent colors.
- Separate layouts for desktop and phone screens.
- Available in English, Español, Euskara, Français, Deutsch, Português and Italiano. Switch in **Settings → Customization → Language**; it applies instantly.

<details>
<summary><b>Supported QR types</b></summary>

| Type                     | Supported |
| ------------------------ | :-------: |
| Plain text               | ✅ |
| URL / link               | ✅ |
| Wi-Fi                    | ✅ |
| Email                    | ✅ |
| SMS                      | ✅ |
| Phone number             | ✅ |
| Location                 | ✅ |
| Event                    | ✅ |
| Contact (vCard)          | ✅ |
| Social media & messenger | ❌ |

</details>

## Download

Grab the latest build from the **[Releases page](https://github.com/ChoiceZero/QuickeR-Flutter/releases/latest)**, or use the **[web version](https://choicezero.github.io/QuickeR-Web/)** with nothing to install.

| Platform | Status | Downloads |
| -------- | :----: | --------- |
| Android  | ✅ | `QuickeR.apk` (or install with [Obtainium](#android-with-obtainium)) |
| Windows  | ✅ | `QuickeR-windows-setup.exe` installer · portable `.zip` |
| Linux    | ✅ | `.AppImage` · `.deb` · `.rpm` · portable `.zip` |
| macOS    | ⚠️ | `.dmg` · portable `.zip` (untested) |
| iOS      | ❌ | Not built yet. Use the [web version](https://choicezero.github.io/QuickeR-Web/) |
| Terminal | ✅ | `quicker_tui-*.whl` for Linux, macOS and Windows ([terminal version](#terminal-version)) |

> [!WARNING]
> I don't own a Mac, so I can't reliably test the macOS build. It may contain errors.

> [!CAUTION]
> There is no iOS build: it would need an Apple developer account to sign. The [web version](https://choicezero.github.io/QuickeR-Web/) works perfectly on iPhone and iPad.

### Android with Obtainium

1. In [Obtainium](https://github.com/ImranR98/Obtainium), tap **Add App** and enter `https://github.com/ChoiceZero/QuickeR-Flutter`.
2. Keep GitHub as the source. Obtainium picks `QuickeR.apk` from the latest release (one APK for every CPU).
3. The app ID is `io.github.choicezero.quicker`, the same as the Python version, so it updates it in place when both are signed with the same key.

> [!NOTE]
> Builds up to v1.1.2 were each signed with a different throwaway key, so Android refuses to update over them. If installing fails with a conflict, uninstall the old QuickeR once. Every later build is signed with the same key and updates in place.

### Terminal version

<a href="tui/README.md"><img src="docs/screenshots/tui_library_blue_dark.png" alt="QuickeR in a terminal" width="560"></a>

QuickeR also runs in a terminal ([`tui/`](tui/README.md), Python + Textual). It has the same QR types, library, editing, import/export, settings and languages as the app, and it draws codes as grids you can scan off the screen. It shares the app's data folder.

```bash
uv tool install ./quicker_tui-*.whl   # or: pipx install ./quicker_tui-*.whl
quicker-tui
```

### Linux packages

```bash
# Debian / Ubuntu
sudo apt install ./quicker_*_amd64.deb

# Fedora / openSUSE
sudo dnf install ./quicker-*.x86_64.rpm
```

The app is installed to `/opt/quicker`, with a `quicker` command and a menu entry.

<details>
<summary><b>Verifying the package signature</b></summary>

When a release was built with a signing key, the packages are signed and the public key is attached as `QuickeR-signing-key.asc`.

```bash
# .rpm
sudo rpm --import QuickeR-signing-key.asc
rpm -K quicker-*.x86_64.rpm

# .deb (needs the dpkg-sig package)
gpg --import QuickeR-signing-key.asc
dpkg-sig --verify quicker_*_amd64.deb
```

**Maintainers:** to enable signing, set the `LINUX_PACKAGE_GPG_PRIVATE_KEY` repository secret to the output of `gpg --armor --export-secret-keys <KEYID>` and `LINUX_PACKAGE_GPG_PASSPHRASE` to its passphrase. Without them the packages are still built, unsigned. They are built by [`scripts/build-linux-packages.sh`](scripts/build-linux-packages.sh) with [nfpm](https://nfpm.goreleaser.com). Android updates likewise need every release signed with the same key, set by the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` secrets (use the Python version's key to update its installs).

</details>

## How to use

<details>
<summary><b>Step-by-step walkthrough</b> (click to expand)</summary>

#### Create a QR

| 1. Tap **+** in the library | 2. Open **Main content** |
| :---: | :---: |
| <img src="docs/screenshots/steps_01_library_plus.png" alt="Library with the + button" width="420"> | <img src="docs/screenshots/steps_02_main_content.png" alt="Main content section" width="420"> |
| **3. Pick the QR type** | **4. Fill in the content** |
| <img src="docs/screenshots/steps_03_qr_type.png" alt="QR type dropdown" width="420"> | <img src="docs/screenshots/steps_04_content.png" alt="Content field" width="420"> |
| **5. Customise colors and logo** | **6. Save it to your library** |
| <img src="docs/screenshots/steps_05_customization.png" alt="Customization section" width="420"> | <img src="docs/screenshots/steps_06_saved_qr.png" alt="Saved QR in the library" width="420"> |

#### Manage and export

| 7. Order and filter the library | 8. Open a QR to see its details |
| :---: | :---: |
| <img src="docs/screenshots/steps_07_order_filter.png" alt="Order and filter controls" width="420"> | <img src="docs/screenshots/steps_08_qr_details.png" alt="QR details" width="420"> |
| **9. Export to gallery, folder or STL** | **10. Choose raised or inset for the 3D model** |
| <img src="docs/screenshots/steps_09_export_options.png" alt="Export options" width="420"> | <img src="docs/screenshots/steps_10_stl_options.png" alt="STL options" width="420"> |
| **11. Import codes from other apps** | |
| <img src="docs/screenshots/steps_11_external_import.png" alt="Importing external QR codes" width="420"> | |

#### Settings

| 12. Language and customisation | 13. Light or dark theme |
| :---: | :---: |
| <img src="docs/screenshots/steps_12_settings_customization.png" alt="Customization settings" width="420"> | <img src="docs/screenshots/steps_13_settings_appearance.png" alt="Appearance settings" width="420"> |
| **14. Accent color** | **15. Library tools: export, import, clear** |
| <img src="docs/screenshots/steps_14_settings_color.png" alt="Color settings" width="420"> | <img src="docs/screenshots/steps_15_settings_tools.png" alt="Library tools" width="420"> |

</details>

<details>
<summary><b>More screenshots</b>: desktop, fullscreen and mobile in every theme</summary>

#### Desktop (1920×1080)

| Library · green / light | QR details · green / light |
| :---: | :---: |
| <a href="docs/screenshots/desktop_library_green_light.png"><img src="docs/screenshots/desktop_library_green_light.png" alt="Desktop library, green light theme" width="420"></a> | <a href="docs/screenshots/desktop_details_green_light.png"><img src="docs/screenshots/desktop_details_green_light.png" alt="Desktop QR details, green light theme" width="420"></a> |
| **Creator · purple / dark** | **QR details · blue / dark** |
| <a href="docs/screenshots/desktop_create_purple_dark.png"><img src="docs/screenshots/desktop_create_purple_dark.png" alt="Desktop QR creator, purple dark theme" width="420"></a> | <a href="docs/screenshots/desktop_details_blue_dark.png"><img src="docs/screenshots/desktop_details_blue_dark.png" alt="Desktop QR details, blue dark theme" width="420"></a> |
| **Settings · orange / light** | **Export dialog · pink / dark** |
| <a href="docs/screenshots/desktop_settings_orange_light.png"><img src="docs/screenshots/desktop_settings_orange_light.png" alt="Desktop settings, orange light theme" width="420"></a> | <a href="docs/screenshots/desktop_export_pink_dark.png"><img src="docs/screenshots/desktop_export_pink_dark.png" alt="Desktop export dialog, pink dark theme" width="420"></a> |

#### Fullscreen (2560×1440)

| QR details · green / light | Creator · blue / dark | Settings · orange / light |
| :---: | :---: | :---: |
| <a href="docs/screenshots/fullscreen_details_green_light.png"><img src="docs/screenshots/fullscreen_details_green_light.png" alt="Fullscreen QR details, green light theme" width="280"></a> | <a href="docs/screenshots/fullscreen_create_blue_dark.png"><img src="docs/screenshots/fullscreen_create_blue_dark.png" alt="Fullscreen QR creator, blue dark theme" width="280"></a> | <a href="docs/screenshots/fullscreen_settings_orange_light.png"><img src="docs/screenshots/fullscreen_settings_orange_light.png" alt="Fullscreen settings, orange light theme" width="280"></a> |

#### Mobile (430×932)

| Library · green / light | Creator · purple / light | QR details · blue / dark | Settings · teal / dark | Settings · indigo / light |
| :---: | :---: | :---: | :---: | :---: |
| <a href="docs/screenshots/mobile_library_green_light.png"><img src="docs/screenshots/mobile_library_green_light.png" alt="Mobile library, green light theme" width="150"></a> | <a href="docs/screenshots/mobile_create_purple_light.png"><img src="docs/screenshots/mobile_create_purple_light.png" alt="Mobile QR creator, purple light theme" width="150"></a> | <a href="docs/screenshots/mobile_details_blue_dark.png"><img src="docs/screenshots/mobile_details_blue_dark.png" alt="Mobile QR details, blue dark theme" width="150"></a> | <a href="docs/screenshots/mobile_settings_teal_dark.png"><img src="docs/screenshots/mobile_settings_teal_dark.png" alt="Mobile settings, teal dark theme" width="150"></a> | <a href="docs/screenshots/mobile_settings_indigo_light.png"><img src="docs/screenshots/mobile_settings_indigo_light.png" alt="Mobile settings, indigo light theme" width="150"></a> |

</details>

## Development

QuickeR is written in [Dart](https://dart.dev) with [Flutter](https://flutter.dev). QR codes are drawn with [`qr`](https://pub.dev/packages/qr) and [`image`](https://pub.dev/packages/image) and read back with [`zxing2`](https://pub.dev/packages/zxing2), all in pure Dart. Flutter 3.44 or newer is needed (CI uses the version in [`.github/workflows/pr.yml`](.github/workflows/pr.yml)).

### Run

```bash
flutter pub get
flutter run -d linux     # or windows, macos, or an Android device id
```

### Test

```bash
flutter test                                  # unit and widget tests
flutter test integration_test -d linux        # drives the real app in a window
```

The tests in [`test/`](test) cover the content parsers (Wi-Fi, vCard, MECARD, e-mail, SMS, events, 2FA, crypto, SEPA...), rendering and decoding QR images (including ones made by the Python version and other apps), the STL export and the main flows through the real UI: creating, saving, opening, renaming, pinning, searching and deleting QR codes, the tutorial and the language setting. [`integration_test/`](integration_test) runs a full session in a real window. Every pull request runs all of them, builds every platform and launches the packaged Linux app with [`scripts/smoke-test-linux.sh`](scripts/smoke-test-linux.sh) (see [`.github/workflows/pr.yml`](.github/workflows/pr.yml)).

### Build

| Target  | Command |
| ------- | ------- |
| Android | `flutter build apk --release $(scripts/version.sh)` |
| Windows | `flutter build windows --release $(scripts/version.sh)` |
| Linux   | `flutter build linux --release $(scripts/version.sh)` |
| macOS   | `flutter build macos --release $(scripts/version.sh)` |

[`scripts/version.sh`](scripts/version.sh) turns [`VERSION`](VERSION) into the build flags. Releases are made by the **Build & Publish** workflows: the release one bumps `x.y.Z`, the preview one bumps a 4th digit and publishes a `[Beta]` pre-release.

### How it is organised

| Path | What |
| ---- | ---- |
| [`lib/src/qr_content.dart`](lib/src/qr_content.dart) | Builds and parses QR payloads |
| [`lib/src/qr_edit.dart`](lib/src/qr_edit.dart) | Edits one field of a payload in its own structure; what opening a code launches |
| [`lib/src/qr_image.dart`](lib/src/qr_image.dart) | Renders, decodes and colours QR images; STL export |
| [`lib/src/library.dart`](lib/src/library.dart) | The library on disk: create, pin, rename, delete, import, export |
| [`lib/src/tags.dart`](lib/src/tags.dart) | Tags and which code has which (`tags.json`) |
| [`lib/src/storage.dart`](lib/src/storage.dart) | Data folders and `settings.json` |
| [`lib/src/ui/`](lib/src/ui) | Screens: library, scanner, creator, details, settings, tutorial |

It stays fast with large libraries: what each image holds is cached in `library_index.json`, so only new images are decoded, and decoding, rendering and STL export run on background isolates. Codes made by QuickeR also carry their content in a PNG text chunk, so they never need decoding.

### Translations

All UI texts live in [`assets/translations.json`](assets/translations.json). The English text is the key, and each entry holds the translation for every other language (a missing translation falls back to English). In the code, texts are written as `tr('Save QR')`, and texts with variables as `tr('Saved to {path}', {'path': path})`.

- **Fix a translation:** edit its entry in `assets/translations.json`.
- **Add a language:** add it to `languages` (code and native name) and add its translation to every entry in `strings`.
- **Add or change a text in the code:** wrap it in `tr(...)` and add it to `assets/translations.json`.

Run this before opening a PR. It fails if a text is missing a language or a placeholder doesn't match:

```bash
dart run tool/check_translations.dart
```

## Related

- [QuickeR](https://github.com/ChoiceZero/QuickeR): the original Python (Flet) version of this app.
- [QuickeR-Web](https://github.com/ChoiceZero/QuickeR-Web): the same app in the browser, no install needed ([open it](https://choicezero.github.io/QuickeR-Web/)).
- [QuickeR-Site](https://github.com/ChoiceZero/QuickeR-Site): the project's website ([visit](https://choicezero.github.io/QuickeR-Site/)).

## License

[MIT](LICENSE) © [ChoiceZero](https://github.com/ChoiceZero)
