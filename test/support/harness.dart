// Starts the real app against a throwaway data folder.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/app_state.dart';
import 'package:quicker/src/background.dart';
import 'package:quicker/src/crash_log.dart';
import 'package:quicker/src/i18n.dart';
import 'package:quicker/src/qr_image.dart';
import 'package:quicker/src/storage.dart';
import 'package:quicker/src/ui/app.dart';
import 'package:quicker/src/ui/home.dart';

class TestApp {
  TestApp(this.dir) : paths = AppPaths(dir.path) {
    paths.ensure();
    settings(firstRun: false);
  }

  final Directory dir;
  final AppPaths paths;
  late AppState state;

  void settings({bool? firstRun, String? language}) {
    final f = File(paths.settingsPath);
    final data = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    if (firstRun != null) data['First_run'] = firstRun ? 'True' : false;
    if (language != null) data['Language'] = language;
    f.writeAsStringSync(jsonEncode(data));
  }

  /// A QR image as another app (no QuickeR text chunk) would write it.
  void saveQr(String folder, String name, String data) {
    final png = renderQr(
      QrRenderRequest(
        data: data,
        level: errorCorrectionLevels['M (15%)']!,
        fill: 0xFF000000,
        back: 0xFFFFFFFF,
      ),
    ).png;
    File('${dir.path}/$folder/$name.png').writeAsBytesSync(stripText(png));
  }

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    runInBackground = false;
    I18n.load(File('assets/translations.json').readAsStringSync());
    state = AppState(paths, CrashLog(paths.logDir, 'test'));
    state.updateChecked = true; // no network in tests
    await tester.runAsync(() => state.library.load());
    await tester.pumpWidget(QuickerApp(state: state));
    await tester.pumpAndSettle();
  }

  List<String> files(String folder) => Directory(
    '${dir.path}/$folder',
  ).listSync().map((e) => e.uri.pathSegments.last).toList()..sort();

  String decode(String folder, String name) =>
      decodeQrImageFile('${dir.path}/$folder/$name');
}

/// Removes PNG text chunks, so the content can only come from the pixels.
List<int> stripText(List<int> png) {
  final out = <int>[...png.sublist(0, 8)];
  var pos = 8;
  while (pos + 8 <= png.length) {
    final len =
        (png[pos] << 24) |
        (png[pos + 1] << 16) |
        (png[pos + 2] << 8) |
        png[pos + 3];
    final type = String.fromCharCodes(png.sublist(pos + 4, pos + 8));
    final end = pos + 12 + len;
    if (type != 'tEXt') out.addAll(png.sublist(pos, end));
    pos = end;
  }
  return out;
}

/// The content of a QR image, read from its pixels only.
String decodeQrImageFile(String path) {
  final bytes = File(path).readAsBytesSync();
  return decodeQrBytes(Uint8List.fromList(stripText(bytes)));
}

Future<TestApp> makeApp() async {
  final dir = Directory.systemTemp.createTempSync('quicker_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  return TestApp(dir);
}

List<String> libraryTitles(WidgetTester tester) => tester
    .widgetList<QrTile>(find.byType(QrTile))
    .map((t) => t.entry.id)
    .toList();

Future<void> enter(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pumpAndSettle();
}
