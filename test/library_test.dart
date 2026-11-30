import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:quicker/src/background.dart';
import 'package:quicker/src/library.dart';
import 'package:quicker/src/storage.dart';

void main() {
  late Directory dir;
  late Library lib;
  setUp(() async {
    runInBackground = false;
    dir = Directory.systemTemp.createTempSync('quicker_lib');
    lib = Library(AppPaths('${dir.path}/data'));
    await lib.load();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('importing an image without a QR adds nothing', () async {
    final photo = img.Image(width: 120, height: 80);
    img.fill(photo, color: img.ColorRgb8(200, 120, 40));
    final src = File('${dir.path}/photo.png')
      ..writeAsBytesSync(img.encodePng(photo));

    expect(await lib.importImage(src.path), isNull);
    expect(lib.entries, isEmpty);
    expect(Directory(lib.paths.qrDir).listSync(), isEmpty);
  });

  test('importing a QR image from another app adds it', () async {
    final e = await lib.importImage('test/fixtures/python_wifi.png');
    expect(e?.id, 'python_wifi');
    expect(e?.displayName, 'Guest Net');
    expect(lib.entries, [e]);
  });
}
