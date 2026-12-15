// Renders the main screens with the real fonts to PNG files, for the README
// and for comparing against the Python version's screenshots.
//
//   flutter test tool/screenshots/screenshots_test.dart --update-goldens
//
// Output: tool/screenshots/out/*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/app_state.dart';

import '../../test/support/harness.dart';

Future<void> loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(f).readAsBytesSync())),
    );
  }
  await loader.load();
}

String flutterRoot() {
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null) return env;
  return File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
}

Future<void> setUpFonts() async {
  await loadFont('MaterialRounded', ['assets/fonts/GoogleSansFlex.ttf']);
  await loadFont('MaterialRoundedBold', [
    'assets/fonts/GoogleSansFlex-Bold.ttf',
  ]);
  await loadFont('MaterialRoundedLight', [
    'assets/fonts/GoogleSansFlex-Light.ttf',
  ]);
  await loadFont('MaterialIcons', [
    '${flutterRoot()}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
  final pub =
      Platform.environment['PUB_CACHE'] ??
      '${Platform.environment['HOME']}/.pub-cache';
  final cupertino = Directory('$pub/hosted/pub.dev')
      .listSync()
      .where((d) => d.path.contains('cupertino_icons-'))
      .map((d) => '${d.path}/assets/CupertinoIcons.ttf')
      .firstWhere((f) => File(f).existsSync());
  await loadFont('packages/cupertino_icons/CupertinoIcons', [cupertino]);
}

Future<void> precacheImages(WidgetTester tester) async {
  // Let image decoding finish on the real clock, then repaint.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump(const Duration(seconds: 1));
}

Future<TestApp> library(String seed, String appearance) async {
  final app = await makeApp();
  app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
  app.saveQr(
    'pinned_qr_codes',
    'Wifi at home',
    'WIFI:S:Home;T:WPA2;P:secret;;',
  );
  app.saveQr(
    'qr_codes',
    'Ana Pérez',
    'BEGIN:VCARD\r\nVERSION:3.0\r\nN:Pérez;Ana;;;\r\nFN:Ana Pérez\r\nORG:Cafe Bilbao\r\nTEL;TYPE=CELL:+34600000000\r\nEMAIL;TYPE=INTERNET:ana@example.com\r\nEND:VCARD',
  );
  app.saveQr('qr_codes', 'Museum', 'geo:43.26,-2.93?q=Guggenheim+Bilbao');
  final f = File(app.paths.settingsPath);
  f.writeAsStringSync(
    f
        .readAsStringSync()
        .replaceAll('"System"', '"$appearance"')
        .replaceAll('#ff1e88e5', seed),
  );
  return app;
}

Future<void> shot(WidgetTester tester, String name) async {
  debugDisableShadows = false; // real elevation shadows
  try {
    await precacheImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('out/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

void main() {
  setUpAll(setUpFonts);
  const desktop = Size(1920, 1080);
  const mobile = Size(430, 932);

  testWidgets('desktop library', (tester) async {
    final app = await library(colorToSetting(themeColors[1]), 'Light');
    await app.start(tester, size: desktop);
    await shot(tester, 'desktop_library_green_light');
    await tester.tap(find.byKey(const ValueKey('tile-Ana Pérez')));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop_details_green_light');
    // Hold the pull bar mid-drag so it shows its active state.
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('split-handle'))),
    );
    await g.moveBy(const Offset(-260, 0));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop_resized_green_light');
    await g.up();
  });

  testWidgets('desktop details dark', (tester) async {
    final app = await library(colorToSetting(themeColors[0]), 'Dark');
    await app.start(tester, size: desktop);
    await tester.tap(find.byKey(const ValueKey('tile-Wifi at home')));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop_details_blue_dark');
  });

  testWidgets('desktop creator', (tester) async {
    final app = await library(colorToSetting(themeColors[5]), 'Dark');
    await app.start(tester, size: desktop);
    await tester.tap(find.byKey(const ValueKey('create-fab')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('content-input')),
      'https://example.com',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop_create_purple_dark');
  });

  testWidgets('desktop settings', (tester) async {
    final app = await library(colorToSetting(themeColors[3]), 'Light');
    await app.start(tester, size: desktop);
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop_settings_orange_light');
  });

  testWidgets('mobile', (tester) async {
    final app = await library(colorToSetting(themeColors[6]), 'Dark');
    await app.start(tester, size: mobile);
    await shot(tester, 'mobile_library_pink_dark');
    await tester.tap(find.byKey(const ValueKey('tile-Shop')));
    await tester.pumpAndSettle();
    await shot(tester, 'mobile_details_pink_dark');
  });

  testWidgets('mobile sheets', (tester) async {
    final app = await library(colorToSetting(themeColors[1]), 'Light');
    File(app.paths.tagsPath).writeAsStringSync(
      '{"names":["Work","Home","Travel"],"codes":{"Shop":["Work"],"Museum":["Travel"]}}',
    );
    await app.start(tester, size: mobile);
    await shot(tester, 'mobile_library_green_light');
    Future<void> sheet(
      String fab,
      String name,
      Future<void> Function() then,
    ) async {
      await tester.tap(find.byKey(ValueKey(fab)));
      await tester.pumpAndSettle();
      await then();
      await shot(tester, name);
      Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
      await tester.pumpAndSettle();
    }

    await sheet('tags-fab', 'mobile_tags_green_light', () async {});
    await sheet('search-fab', 'mobile_search_green_light', () async {
      await tester.enterText(find.byKey(const ValueKey('search-input')), 'e');
      await tester.pumpAndSettle();
    });
    await sheet('create-fab', 'mobile_create_green_light', () async {});
    await tester.tap(find.byKey(const ValueKey('tile-Museum')));
    await tester.pumpAndSettle();
    await shot(tester, 'mobile_details_green_light');
  });

  testWidgets('mobile tutorial', (tester) async {
    final app = await library(colorToSetting(themeColors[8]), 'Light');
    app.settings(firstRun: true);
    await app.start(tester, size: mobile);
    await shot(tester, 'mobile_tutorial_indigo_light');
    await tester.tap(find.byKey(const ValueKey('tutorial-start')));
    await tester.pumpAndSettle();
    await shot(tester, 'mobile_tutorial_customization');
  });
}
