// Image, 3D and contact encoding, checked by reading the output back.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';
import 'package:quicker/src/qr_content.dart';
import 'package:quicker/src/qr_image.dart';

Uint8List render(
  String data, {
  int fill = 0xFF000000,
  int back = 0xFFFFFFFF,
  Uint8List? logo,
  QrErrorCorrectLevel level = QrErrorCorrectLevel.medium,
}) => renderQr(
  QrRenderRequest(data: data, level: level, fill: fill, back: back, logo: logo),
).png;

/// Decodes the pixels only, ignoring QuickeR's text chunk.
String decodePixels(Uint8List png) => decodeQrImage(img.decodeImage(png)!);

void main() {
  test('a rendered QR scans and carries its content', () {
    final png = render('https://example.com/hello');
    expect(decodePixels(png), 'https://example.com/hello');
    expect(readEmbeddedContent(png), 'https://example.com/hello');
    final image = img.decodePng(png)!;
    expect(image.width % boxSize, 0);
  });

  test('unicode content survives', () {
    const text = 'Pérez — 東京 🎉';
    expect(decodePixels(render(text)), text);
    expect(readEmbeddedContent(render(text)), text);
  });

  test('a QR with a logo still scans', () {
    final logo = img.Image(width: 64, height: 64);
    img.fill(logo, color: img.ColorRgb8(220, 30, 30));
    final png = render(
      'https://example.com/with-logo',
      logo: img.encodePng(logo),
    );
    expect(decodePixels(png), 'https://example.com/with-logo');
  });

  test('inverted colors are read', () {
    // Light modules on a dark background, written without the swap.
    final m = qrMatrix('light on dark');
    final image = img.Image(width: m.length * 10, height: m.length * 10);
    img.fill(image, color: img.ColorRgb8(0, 0, 0));
    for (var y = 0; y < m.length; y++) {
      for (var x = 0; x < m.length; x++) {
        if (m[y][x]) {
          img.fillRect(
            image,
            x1: x * 10,
            y1: y * 10,
            x2: x * 10 + 9,
            y2: y * 10 + 9,
            color: img.ColorRgb8(255, 255, 255),
          );
        }
      }
    }
    expect(decodeQrImage(image), 'light on dark');
  });

  test(
    'unreadable colors are swapped, equal ones fall back to black on white',
    () {
      expect(readableColors('x', 0xFFFFFFFF, 0xFF000000), (
        0xFF000000,
        0xFFFFFFFF,
      ));
      expect(readableColors('x', 0xFF777777, 0xFF777777), (
        0xFF000000,
        0xFFFFFFFF,
      ));
      expect(readableColors('x', 0xFF1E3A8A, 0xFFFDE68A), (
        0xFF1E3A8A,
        0xFFFDE68A,
      ));
    },
  );

  test('contrast warnings', () {
    expect(qrContrastWarning(0xFF000000, 0xFFFFFFFF), isNull);
    expect(qrContrastWarning(0xFF777777, 0xFF888888), 1);
  });

  test('colors are read back from the image', () {
    final png = render('colors', fill: 0xFF1E3A8A, back: 0xFFFDE68A);
    expect(qrColorsOf(img.decodePng(png)), ('#1e3a8a', '#fde68a'));
  });

  test('codes made by the Python version and other apps are decoded', () {
    String read(String name) =>
        decodeQrBytes(File('test/fixtures/$name').readAsBytesSync());
    expect(read('python_wifi.png'), 'WIFI:T:WPA;S:Guest Net;P:hunter22;;');
    expect(read('colored.jpg'), 'https://example.com/jpg');
    expect(read('plain.webp'), 'webp content');
    expect(read('python_made.png'), isNotEmpty);
  });

  test('a contact survives a round trip through a QR', () {
    final card = buildVcard(
      first: 'Ana',
      last: 'Pérez; Ruiz',
      org: 'Cafe, Bar & Co',
      phone: '+34 600 000 000',
    );
    final decoded = decodePixels(render(card));
    expect(isVcard(decoded), isTrue);
    expect(parseVcard(decoded)['name'], 'Ana Pérez; Ruiz');
  });

  group('STL export', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('stl'));
    tearDown(() => tmp.deleteSync(recursive: true));

    String modelPng(List<List<bool>> m) {
      final image = img.Image(width: m.length, height: m.length);
      for (var y = 0; y < m.length; y++) {
        for (var x = 0; x < m.length; x++) {
          final v = m[y][x] ? 0 : 255;
          image.setPixelRgb(x, y, v, v, v);
        }
      }
      final path = '${tmp.path}/model.png';
      File(path).writeAsBytesSync(img.encodePng(image));
      return path;
    }

    test('builds a closed model of the QR', () async {
      final m = qrMatrix('3D', quietZone: 1);
      final dark = m.expand((r) => r).where((v) => v).length;
      final out = await StlBuilder(
        baseHeight: 2,
        pillarHeight: 1,
        pixelSize: 0.5,
      ).generate(modelPng(m), '${tmp.path}/model.stl');
      final text = File(out).readAsStringSync();
      expect(
        text.startsWith('solid qr_code\n') &&
            text.endsWith('endsolid qr_code\n'),
        isTrue,
      );
      expect('facet normal'.allMatches(text).length, 2 * (6 + 5 * dark));
      final heights = RegExp(
        r'vertex \S+ \S+ (\S+)',
      ).allMatches(text).map((x) => double.parse(x.group(1)!)).toSet();
      expect(heights, {0.0, 2.0, 3.0});
    });

    test('inverted raises the light modules', () async {
      final m = qrMatrix('3D', quietZone: 1);
      final light = m.expand((r) => r).where((v) => !v).length;
      final out = await StlBuilder(
        invert: true,
      ).generate(modelPng(m), '${tmp.path}/inv.stl');
      expect(
        'facet normal'.allMatches(File(out).readAsStringSync()).length,
        2 * (6 + 5 * light),
      );
    });

    test('a missing QR cannot be exported', () async {
      await expectLater(
        StlBuilder().generate('${tmp.path}/nope.png', '${tmp.path}/x.stl'),
        throwsA(isA<FileSystemException>()),
      );
      expect(File('${tmp.path}/x.stl').existsSync(), isFalse);
    });
  });
}
