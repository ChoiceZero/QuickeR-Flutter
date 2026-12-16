// Drives the real app on a real engine (desktop window or device): create a
// QR, open it, pin it, search for it, export the library and import it back.
//
//   flutter test integration_test -d linux     (or windows / macos / an Android device)
//
// Set SHOT_DIR to also save screenshots of each step.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:quicker/src/app_state.dart';
import 'package:quicker/src/crash_log.dart';
import 'package:quicker/src/i18n.dart';
import 'package:quicker/src/library.dart';
import 'package:quicker/src/qr_image.dart';
import 'package:quicker/src/storage.dart';
import 'package:quicker/src/ui/app.dart';
import 'package:quicker/src/ui/home.dart';
import 'package:quicker/src/ui/scan.dart';

Future<void> shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOT_DIR'];
  if (dir == null) return;
  await tester.pumpAndSettle();
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  final size = view.size;
  final image = await layer.toImage(Offset.zero & size, pixelRatio: 1);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
}

/// Waits on the real clock until [finder] shows up.
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('create, open, pin, search, export and import', (tester) async {
    final dir = Directory.systemTemp.createTempSync('quicker_it');
    addTearDown(() => dir.deleteSync(recursive: true));
    final paths = AppPaths(dir.path)..ensure();
    Settings(paths.settingsPath).set('First_run', false);
    Settings(paths.settingsPath).set('Check_updates', false);
    Settings(paths.settingsPath).set('Theme_color', '#ff43a047');

    I18n.load(await rootBundle.loadString('assets/translations.json'));
    final state = AppState(paths, CrashLog(paths.logDir, 'it'));
    state.library.svgRasterizer = rasterizeSvg;
    await state.library.load();
    await tester.pumpWidget(QuickerApp(state: state));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('empty-tip')), findsOneWidget);

    // Create a QR.
    await tester.tap(find.byKey(const ValueKey('create-fab')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('content-input')),
      'https://quicker.example/it',
    );
    await tester.enterText(
      find.byKey(const ValueKey('tag-input')),
      'Integration',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, '1_create');
    await tester.ensureVisible(find.byKey(const ValueKey('save-qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-qr')));
    await waitFor(tester, find.byKey(const ValueKey('tile-Integration')));
    await tester.pumpAndSettle();
    final saved = File('${paths.qrDir}/Integration.png');
    expect(saved.existsSync(), isTrue);
    expect(
      decodeQrImage(decodeImageOrThrow(saved)),
      'https://quicker.example/it',
    );
    await shot(tester, '2_library');

    // Open it: the image must actually decode and paint.
    await tester.tap(find.byKey(const ValueKey('tile-Integration')));
    await tester.pumpAndSettle();
    bool painted() => find
        .byType(RawImage)
        .evaluate()
        .any(
          (e) =>
              (e.widget as RawImage).image != null &&
              (e.widget as RawImage).width != 20,
        );
    for (var i = 0; i < 50 && !painted(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(painted(), isTrue, reason: 'the QR image is decoded and painted');
    expect(find.text('https://quicker.example/it'), findsWidgets);
    await shot(tester, '3_details');

    // Pin it.
    await tester.tap(find.byKey(const ValueKey('pin-qr')).first);
    await tester.pumpAndSettle();
    expect(File('${paths.pinnedDir}/Integration.png').existsSync(), isTrue);
    if (Navigator.of(tester.element(find.byType(HomeView))).canPop()) {
      Navigator.of(tester.element(find.byType(HomeView))).pop();
      await tester.pumpAndSettle();
    }

    // Export the library and import it back: the copy gets a suffix.
    final zip = await state.library.exportZip(dir.path);
    final skipped = await state.library.importZip(zip);
    expect(skipped, isEmpty);
    await tester.pumpAndSettle();
    expect(File('${paths.pinnedDir}/Integration_1.png').existsSync(), isTrue);

    // Search.
    await tester.tap(find.byKey(const ValueKey('search-fab')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('search-input')),
      'quicker.example',
    );
    await tester.pumpAndSettle();
    expect(find.text('Results: 2'), findsOneWidget);
    await shot(tester, '4_search');
  });

  testWidgets('a background picture covers the details sheet', (tester) async {
    final dir = Directory.systemTemp.createTempSync('quicker_it_bg');
    addTearDown(() => dir.deleteSync(recursive: true));
    final paths = AppPaths(dir.path)..ensure();
    Settings(paths.settingsPath).set('First_run', false);
    Settings(paths.settingsPath).set('Check_updates', false);
    final qr = renderQr(
      QrRenderRequest(
        data: 'https://quicker.example/bg',
        level: errorCorrectionLevels['M (15%)']!,
        fill: 0xFF000000,
        back: 0xFFFFFFFF,
      ),
    ).png;
    File('${paths.qrDir}/Poster.png').writeAsBytesSync(qr);
    // A picture to use as the background: a diagonal gradient.
    final picture = img.Image(width: 600, height: 900);
    for (final px in picture) {
      final t = (px.x + px.y) / (600 + 900);
      px
        ..r = (255 * (1 - t)).round()
        ..g = (120 + 100 * t).round()
        ..b = (255 * t).round();
    }
    final source = File('${dir.path}/sunset.png')
      ..writeAsBytesSync(img.encodePng(picture));
    final broken = File('${paths.resourcesDir}/broken.png')
      ..writeAsStringSync('not a picture');

    I18n.load(await rootBundle.loadString('assets/translations.json'));
    final state = AppState(paths, CrashLog(paths.logDir, 'it'));
    await state.library.load();
    final name = state.library.backgrounds.addResource(source.path);
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(QuickerApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tile-Poster')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('set-background')));
    await tester.pumpAndSettle();
    await waitFor(tester, find.byKey(ValueKey('background-$name')));
    await shot(tester, '5_background_picker');
    await tester.tap(find.byKey(ValueKey('background-$name')));
    await tester.pumpAndSettle();
    final background = find.byKey(const ValueKey('details-background'));
    await waitFor(tester, background);
    expect(
      tester.getRect(background),
      tester.getRect(find.byType(BottomSheet)),
      reason: 'the picture covers the whole sheet',
    );
    expect(File('${paths.resourcesDir}/$name').existsSync(), isTrue);
    await shot(tester, '6_background');

    // A picture that can't load is reported.
    state.library.backgrounds.set('Poster', p.basename(broken.path));
    await waitFor(tester, find.byKey(const ValueKey('background-error')));
    expect(background, findsNothing);
    await shot(tester, '7_background_error');
  });

  testWidgets('toolbar, editing in place and saving a scan', (tester) async {
    final dir = Directory.systemTemp.createTempSync('quicker_it_edit');
    addTearDown(() => dir.deleteSync(recursive: true));
    addTearDown(() => debugScanOverride = null);
    final paths = AppPaths(dir.path)..ensure();
    Settings(paths.settingsPath).set('First_run', false);
    Settings(paths.settingsPath).set('Check_updates', false);
    Settings(paths.settingsPath).set('Theme_color', '#ff43a047');
    for (final (name, data) in [
      ('Cafe wifi', 'WIFI:S:Cafe;T:WPA;P:latte;;'),
      ('Ada', 'MECARD:N:Lovelace,Ada;TEL:+44 111;EMAIL:ada@example.com;;'),
    ]) {
      File('${paths.qrDir}/$name.png').writeAsBytesSync(
        renderQr(
          QrRenderRequest(
            data: data,
            level: errorCorrectionLevels['M (15%)']!,
            fill: 0xFF000000,
            back: 0xFFFFFFFF,
          ),
        ).png,
      );
    }

    I18n.load(await rootBundle.loadString('assets/translations.json'));
    final state = AppState(paths, CrashLog(paths.logDir, 'it'));
    await state.library.load();
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(QuickerApp(state: state));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('toolbar')), findsOneWidget);
    await shot(tester, '8_toolbar');

    // Change the Wi-Fi password right in its row.
    await tester.tap(find.byKey(const ValueKey('tile-Cafe wifi')));
    await tester.pumpAndSettle();
    final edit = find.byKey(const ValueKey('edit-password-0'));
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('edit-input')),
      'cappuccino',
    );
    await tester.pumpAndSettle();
    await shot(tester, '9_editing');
    await tester.tap(find.byKey(const ValueKey('save-edit')));
    await waitFor(tester, find.text('QR code updated.'));
    const wifi = 'WIFI:S:Cafe;T:WPA;P:cappuccino;;';
    final file = File('${paths.qrDir}/Cafe wifi.png');
    expect(decodeQrImage(decodeImageOrThrow(file)), wifi);
    expect(find.text('cappuccino'), findsWidgets);
    Navigator.of(tester.element(find.byType(HomeView))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tile-Cafe wifi')));
    await tester.pumpAndSettle();
    await waitFor(tester, find.byKey(const ValueKey('details-image')));
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '10_edited');
    Navigator.of(tester.element(find.byType(HomeView))).pop();
    await tester.pumpAndSettle();

    // Scan (the camera's answer stands in here) and save.
    debugScanOverride = (_) async =>
        'MEBKM:TITLE:QuickeR;URL:https\\://github.com/ChoiceZero;;';
    await tester.tap(find.byKey(const ValueKey('scan-fab')));
    await tester.pumpAndSettle();
    await shot(tester, '11_scan_result');
    await tester.tap(find.byKey(const ValueKey('scan-save')));
    await waitFor(tester, find.byKey(const ValueKey('tile-QuickeR')));
    await tester.pumpAndSettle();
    expect(
      decodeQrImage(decodeImageOrThrow(File('${paths.qrDir}/QuickeR.png'))),
      'MEBKM:TITLE:QuickeR;URL:https\\://github.com/ChoiceZero;;',
    );
    await shot(tester, '12_scan_saved');

    // Scanning an image decodes it on a real background isolate.
    expect(
      await decodeInBackground(file.readAsBytesSync()),
      'WIFI:S:Cafe;T:WPA;P:cappuccino;;',
    );
  });

  testWidgets('tags from the details, the creator and the tags sheet', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('quicker_it_tags');
    addTearDown(() => dir.deleteSync(recursive: true));
    final paths = AppPaths(dir.path)..ensure();
    Settings(paths.settingsPath).set('First_run', false);
    Settings(paths.settingsPath).set('Check_updates', false);
    Settings(paths.settingsPath).set('Theme_color', '#ff43a047');
    for (final (name, data) in [
      ('Office wifi', 'WIFI:S:Office;T:WPA;P:secret;;'),
      ('Menu', 'https://example.com/menu'),
    ]) {
      File('${paths.qrDir}/$name.png').writeAsBytesSync(
        renderQr(
          QrRenderRequest(
            data: data,
            level: errorCorrectionLevels['M (15%)']!,
            fill: 0xFF000000,
            back: 0xFFFFFFFF,
          ),
        ).png,
      );
    }

    I18n.load(await rootBundle.loadString('assets/translations.json'));
    final state = AppState(paths, CrashLog(paths.logDir, 'it'));
    await state.library.load();
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(QuickerApp(state: state));
    await tester.pumpAndSettle();

    Future<void> newTag(String name) async {
      await tester.tap(find.byKey(const ValueKey('new-tag-chip')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('tag-name-input')),
        name,
      );
      await tester.tap(find.byKey(const ValueKey('tag-name-save')));
      await tester.pumpAndSettle();
    }

    // Tag a code from its details.
    await tester.tap(find.byKey(const ValueKey('tile-Office wifi')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('details-tags')));
    await tester.pumpAndSettle();
    await newTag('Work');
    await newTag('Home');
    await tester.tap(find.byKey(const ValueKey('tag-chip-Home')));
    await tester.pumpAndSettle();
    expect(state.library.tags.of('Office wifi'), {'Work'});
    await shot(tester, '13_details_tags');
    Navigator.of(tester.element(find.byType(HomeView))).pop();
    await tester.pumpAndSettle();

    // The creator offers the same tags.
    await tester.tap(find.byKey(const ValueKey('create-fab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-chip-Work')));
    await tester.pumpAndSettle();
    await shot(tester, '14_create_tags');
    Navigator.of(tester.element(find.byType(HomeView))).pop();
    await tester.pumpAndSettle();

    // The tags sheet, a tag's menu and a tag's codes.
    await tester.tap(find.byKey(const ValueKey('tags-fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-Work')), findsOneWidget);
    await shot(tester, '15_tags_sheet');
    await tester.tap(find.byKey(const ValueKey('tag-menu-Work')));
    await tester.pumpAndSettle();
    await shot(tester, '16_tag_menu');
    await tester.tap(find.byKey(const ValueKey('tag-rename')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('tag-name-input')),
      'Office',
    );
    await tester.tap(find.byKey(const ValueKey('tag-name-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-Office')));
    await tester.pumpAndSettle();
    Finder inSheet(String key) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byKey(ValueKey(key)),
    );
    expect(inSheet('tile-Office wifi'), findsOneWidget);
    expect(inSheet('tile-Menu'), findsNothing);
    await shot(tester, '17_tag_codes');
    expect(
      File(paths.tagsPath).readAsStringSync(),
      contains('"Office wifi":["Office"]'),
    );
  });

  testWidgets('present a QR in every look, with colors and a wallpaper', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('quicker_it_present');
    addTearDown(() => dir.deleteSync(recursive: true));
    final paths = AppPaths(dir.path)..ensure();
    Settings(paths.settingsPath).set('First_run', false);
    Settings(paths.settingsPath).set('Check_updates', false);
    File('${paths.qrDir}/Wifi at home.png').writeAsBytesSync(
      renderQr(
        QrRenderRequest(
          data: 'WIFI:S:Home;T:WPA2;P:secret;;',
          level: errorCorrectionLevels['M (15%)']!,
          fill: 0xFF000000,
          back: 0xFFFFFFFF,
        ),
      ).png,
    );
    // A wallpaper: a diagonal gradient in the resources folder.
    final picture = img.Image(width: 800, height: 500);
    for (final px in picture) {
      final t = (px.x + px.y) / (800 + 500);
      px
        ..r = (40 + 200 * t).round()
        ..g = (30 + 60 * (1 - t)).round()
        ..b = (120 + 100 * (1 - t)).round();
    }
    Directory(paths.resourcesDir).createSync(recursive: true);
    File(
      '${paths.resourcesDir}/wall.png',
    ).writeAsBytesSync(img.encodePng(picture));

    I18n.load(await rootBundle.loadString('assets/translations.json'));
    final state = AppState(paths, CrashLog(paths.logDir, 'it'));
    await state.library.load();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(QuickerApp(state: state));
    await tester.pumpAndSettle();

    /// Lets the real engine decode the pictures before a shot.
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await tester.pumpAndSettle();
    }

    Future<void> tap(String key) async {
      final f = find.byKey(ValueKey(key));
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await settle();
    }

    await tap('tile-Wifi at home');
    await tap('present-qr');
    await waitFor(tester, find.byKey(const ValueKey('present-badge')));
    for (var i = 0; i < 7; i++) {
      await tap('present-preset-$i');
      await shot(tester, '18_present_$i');
    }
    expect(find.byKey(const ValueKey('present-decor-halftone')), findsNothing);

    // Pop: its own drawing, then a pink accent and a wallpaper over it.
    await tap('present-preset-5');
    expect(find.byKey(const ValueKey('present-decor-halftone')), findsOne);
    await tap('present-customize');
    await tap('present-accent-12');
    await tap('present-wallpaper-wall.png');
    await shot(tester, '19_present_customize');
    expect(find.byKey(const ValueKey('present-background')), findsOne);
    expect(find.byKey(const ValueKey('present-decor-halftone')), findsNothing);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await settle();
    await shot(tester, '20_present_custom');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle();
    expect(find.byKey(const ValueKey('present-stage')), findsNothing);
    final saved = Settings(paths.settingsPath).read()['Presentation'] as Map;
    expect(saved['look'], 'pop');
    expect(saved['custom'], {
      'pop': {'accent': '#ff9c27b0', 'wallpaper': 'wall.png'},
    });
  });
}

img.Image decodeImageOrThrow(File f) {
  final bytes = f.readAsBytesSync();
  // Read the pixels only: drop QuickeR's text chunk.
  final stripped = <int>[...bytes.sublist(0, 8)];
  var pos = 8;
  while (pos + 8 <= bytes.length) {
    final len =
        (bytes[pos] << 24) |
        (bytes[pos + 1] << 16) |
        (bytes[pos + 2] << 8) |
        bytes[pos + 3];
    final type = String.fromCharCodes(bytes.sublist(pos + 4, pos + 8));
    final end = pos + 12 + len;
    if (type != 'tEXt') stripped.addAll(bytes.sublist(pos, end));
    pos = end;
  }
  return img.decodePng(Uint8List.fromList(stripped))!;
}
