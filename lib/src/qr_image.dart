// QR images: rendering, reading back, colors and 3D (STL) export.
//
// Everything here is plain Dart on bytes, so it can run in a background
// isolate and keep the UI smooth.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';
import 'package:zxing2/qrcode.dart';

/// Error correction levels as the UI lists them.
const errorCorrectionLevels = {
  'L (7%)': QrErrorCorrectLevel.low,
  'M (15%)': QrErrorCorrectLevel.medium,
  'Q (25%)': QrErrorCorrectLevel.quartile,
  'H (30%)': QrErrorCorrectLevel.high,
};

/// PNG text chunk that stores what a QR made by QuickeR holds, so the
/// library never has to decode its own codes again.
const _textKey = 'QuickeR';

const boxSize = 10;
const border = 4;

// ---------------------------------------------------------------------------
// Colors
// ---------------------------------------------------------------------------

/// '#rrggbb' for an ARGB int.
String hexOf(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Parses '#rgb', '#rrggbb', '#aarrggbb' or a few names into ARGB.
int? parseColor(String? s) {
  if (s == null) return null;
  final v = s.trim().toLowerCase();
  const names = {'black': 0xFF000000, 'white': 0xFFFFFFFF};
  if (names.containsKey(v)) return names[v];
  if (!v.startsWith('#')) return null;
  var h = v.substring(1);
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) h = 'ff$h';
  if (h.length != 8) return null;
  return int.tryParse(h, radix: 16);
}

double relativeLuminance(int argb) {
  double lin(int c) {
    final v = c / 255;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4) * 1.0;
  }

  return 0.2126 * lin((argb >> 16) & 0xFF) +
      0.7152 * lin((argb >> 8) & 0xFF) +
      0.0722 * lin(argb & 0xFF);
}

double contrastRatio(int a, int b) {
  final l1 = relativeLuminance(a), l2 = relativeLuminance(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

/// 1 for low contrast, 2 for moderate, null when the colors are fine.
int? qrContrastWarning(int fill, int back) {
  final ratio = contrastRatio(fill, back);
  if (ratio < 2.0) return 1;
  if (ratio < 2.5) return 2;
  return null;
}

/// Scanners need dark modules on a light background. Like the Python version
/// did (it test-decoded the image), colors that can't be read are swapped,
/// and black on white is the last resort.
(int, int) readableColors(String data, int fill, int back) {
  bool readable(int f, int b) =>
      relativeLuminance(f) < relativeLuminance(b) && contrastRatio(f, b) > 1.15;
  if (readable(fill, back) || data.isEmpty) return (fill, back);
  if (readable(back, fill)) return (back, fill);
  return (0xFF000000, 0xFFFFFFFF);
}

// ---------------------------------------------------------------------------
// Rendering
// ---------------------------------------------------------------------------

class QrRenderRequest {
  const QrRenderRequest({
    required this.data,
    required this.level,
    required this.fill,
    required this.back,
    this.logo,
  });

  final String data;
  final QrErrorCorrectLevel level;
  final int fill;
  final int back;

  /// Encoded logo image (png/jpg). When set, level H is used.
  final Uint8List? logo;
}

class QrRenderResult {
  const QrRenderResult(this.png, this.fill, this.back);
  final Uint8List png;
  final int fill;
  final int back;
}

img.ColorRgb8 _rgb(int argb) =>
    img.ColorRgb8((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);

/// The module matrix of [data] with a [border]-module quiet zone.
List<List<bool>> qrMatrix(
  String data, {
  QrErrorCorrectLevel level = QrErrorCorrectLevel.medium,
  int quietZone = border,
}) {
  final code = QrCode(
    payload: QrPayload.fromString(data),
    errorCorrectLevel: level,
  );
  final image = QrImage(code);
  final n = image.moduleCount + 2 * quietZone;
  return List.generate(n, (y) {
    return List.generate(n, (x) {
      final r = y - quietZone, c = x - quietZone;
      if (r < 0 || c < 0 || r >= image.moduleCount || c >= image.moduleCount) {
        return false;
      }
      return image.isDark(r, c);
    });
  });
}

/// Draws the QR (10 px per module, 4-module border), pastes the logo on a
/// white square aligned to the module grid and returns the PNG.
QrRenderResult renderQr(QrRenderRequest req) {
  final level = req.logo != null ? QrErrorCorrectLevel.high : req.level;
  final (fill, back) = readableColors(req.data, req.fill, req.back);
  final matrix = qrMatrix(req.data, level: level);
  final n = matrix.length;
  final size = n * boxSize;
  final image = img.Image(width: size, height: size);
  img.fill(image, color: _rgb(back));
  final fillColor = _rgb(fill);
  for (var y = 0; y < n; y++) {
    final row = matrix[y];
    for (var x = 0; x < n; x++) {
      if (!row[x]) continue;
      img.fillRect(
        image,
        x1: x * boxSize,
        y1: y * boxSize,
        x2: (x + 1) * boxSize - 1,
        y2: (y + 1) * boxSize - 1,
        color: fillColor,
      );
    }
  }
  if (req.logo != null) _addLogo(image, req.logo!, n, 0.22);
  image.textData = {_textKey: base64.encode(utf8.encode(req.data))};
  return QrRenderResult(img.encodePng(image, level: 6), fill, back);
}

/// Pastes a logo centered and aligned to the QR grid.
void _addLogo(img.Image qr, Uint8List logoBytes, int modules, double ratio) {
  var logoModules = (modules * ratio).floor();
  if (logoModules % 2 == 0) logoModules -= 1;
  logoModules = math.max(logoModules, 1);
  final px = logoModules * boxSize;
  final decoded = img.decodeImage(logoBytes);
  if (decoded == null) return;
  final logo = img.copyResize(
    decoded.convert(numChannels: 4),
    width: px,
    height: px,
    interpolation: img.Interpolation.linear,
  );
  final x = (qr.width - px) ~/ 2, y = (qr.height - px) ~/ 2;
  img.fillRect(
    qr,
    x1: x,
    y1: y,
    x2: x + px - 1,
    y2: y + px - 1,
    color: img.ColorRgb8(255, 255, 255),
  );
  img.compositeImage(qr, logo, dstX: x, dstY: y);
}

// ---------------------------------------------------------------------------
// Reading back
// ---------------------------------------------------------------------------

/// The content QuickeR stored in a PNG it made, read from the chunk list
/// without decoding the pixels. Null for other images.
String? readEmbeddedContent(Uint8List bytes) {
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 8) return null;
  for (var i = 0; i < 8; i++) {
    if (bytes[i] != sig[i]) return null;
  }
  final data = ByteData.sublistView(bytes);
  var pos = 8;
  while (pos + 8 <= bytes.length) {
    final len = data.getUint32(pos);
    final type = String.fromCharCodes(bytes, pos + 4, pos + 8);
    final start = pos + 8;
    if (start + len > bytes.length) return null;
    if (type == 'tEXt') {
      final zero = bytes.indexOf(0, start);
      if (zero > 0 && zero < start + len) {
        final key = latin1.decode(bytes.sublist(start, zero));
        if (key == _textKey) {
          try {
            return utf8.decode(
              base64.decode(
                latin1.decode(bytes.sublist(zero + 1, start + len)),
              ),
            );
          } catch (_) {
            return null;
          }
        }
      }
    }
    if (type == 'IDAT' || type == 'IEND') return null; // text comes first
    pos = start + len + 4;
  }
  return null;
}

/// 8-bit RGB with transparency flattened onto white. 1-bit and paletted
/// images (what Python's qrcode writes) come out as plain RGB too.
img.Image _opaque(img.Image src) {
  if (src.format != img.Format.uint8 || src.hasPalette) {
    src = src.convert(
      format: img.Format.uint8,
      numChannels: src.hasAlpha ? 4 : 3,
    );
  }
  if (!src.hasAlpha) return src;
  final out = img.Image(width: src.width, height: src.height);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(out, src);
  return out;
}

/// zxing2 decodes byte segments from signed bytes, which turns every
/// non-ASCII character into U+FFFD. Rebuild the text from the raw segments.
String _textOf(Result r) {
  if (!r.text.contains('\uFFFD')) return r.text;
  final segments = r.resultMetadata[ResultMetadataType.byteSegments];
  if (segments is! List || segments.isEmpty) return r.text;
  final bytes = <int>[
    for (final seg in segments)
      for (final b in (seg as List<int>)) b & 0xFF,
  ];
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

/// PIL's "L" conversion.
int _gray(num r, num g, num b) =>
    (r.toInt() * 19595 + g.toInt() * 38470 + b.toInt() * 7471 + 0x8000) >> 16;

String? _tryDecode(LuminanceSource source, {bool hard = false}) {
  final reader = QRCodeReader();
  final hints = DecodeHints();
  if (hard) hints.put(DecodeHintType.tryHarder);
  for (final binarizer in [
    HybridBinarizer(source),
    GlobalHistogramBinarizer(source),
  ]) {
    try {
      final text = _textOf(
        reader.decode(BinaryBitmap(binarizer), hints: hints),
      );
      if (text.isNotEmpty) return text;
    } catch (_) {}
  }
  return null;
}

/// Decodes the QR in an image, trying several preprocessing steps (plain,
/// inverted colors, harder search). Returns '' if none of them work.
String decodeQrImage(img.Image image) {
  var src = _opaque(image);
  const maxSide = 1600;
  if (math.max(src.width, src.height) > maxSide) {
    src = img.copyResize(
      src,
      width: src.width >= src.height ? maxSide : null,
      height: src.height > src.width ? maxSide : null,
    );
  }
  final pixels = Int32List(src.width * src.height);
  var i = 0;
  for (final p in src) {
    final g = _gray(p.r, p.g, p.b);
    pixels[i++] = 0xFF000000 | (g << 16) | (g << 8) | g;
  }
  final source = RGBLuminanceSource(src.width, src.height, pixels);
  return _tryDecode(source) ??
      _tryDecode(InvertedLuminanceSource(source)) ??
      _tryDecode(source, hard: true) ??
      _tryDecode(InvertedLuminanceSource(source), hard: true) ??
      '';
}

/// What a raster image file holds: QuickeR's own chunk if present, else a
/// decode. Returns '' when it isn't a readable QR.
String decodeQrBytes(Uint8List bytes) {
  final embedded = readEmbeddedContent(bytes);
  if (embedded != null) return embedded;
  final image = img.decodeImage(bytes);
  if (image == null) return '';
  return decodeQrImage(image);
}

/// (fill, background) as '#rrggbb': the two most common colors, falling
/// back to black/white.
(String, String) qrColorsOf(img.Image? image) {
  if (image == null) return ('#000000', '#ffffff');
  final counts = <int, int>{};
  final src = _opaque(image);
  for (final p in src) {
    final key = (p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt();
    counts[key] = (counts[key] ?? 0) + 1;
  }
  if (counts.length < 2) return ('#000000', '#ffffff');
  final sorted = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return (hexOf(sorted[1].key), hexOf(sorted[0].key));
}

/// Content and colors of an image file, for the library.
class QrFileInfo {
  const QrFileInfo(this.content, this.fill, this.back);
  final String content;
  final String fill;
  final String back;
}

QrFileInfo inspectQrBytes(Uint8List bytes) {
  final embedded = readEmbeddedContent(bytes);
  final image = img.decodeImage(bytes);
  final content = embedded ?? (image == null ? '' : decodeQrImage(image));
  final (fill, back) = qrColorsOf(image);
  return QrFileInfo(content, fill, back);
}

// ---------------------------------------------------------------------------
// STL export
// ---------------------------------------------------------------------------

/// Builds an ASCII STL of a QR image: a base slab with one raised block per
/// dark pixel (or per light pixel when [invert] is set).
class StlBuilder {
  StlBuilder({
    this.baseHeight = 2,
    this.pillarHeight = 2,
    this.pixelSize = 0.2,
    this.threshold = 128,
    this.invert = false,
  });

  final double baseHeight;
  final double pillarHeight;
  final double pixelSize;
  final int threshold;
  final bool invert;

  /// true = raised.
  List<List<bool>> matrixOf(img.Image image) {
    final src = _opaque(image);
    return List.generate(src.height, (y) {
      return List.generate(src.width, (x) {
        final p = src.getPixel(x, y);
        final dark = _gray(p.r, p.g, p.b) < threshold;
        return invert ? !dark : dark;
      });
    });
  }

  /// Writes the model of the image at [imagePath] to [outputPath].
  Future<String> generate(String imagePath, String outputPath) async {
    final file = File(imagePath);
    if (!file.existsSync()) {
      throw FileSystemException('QR code image not found', imagePath);
    }
    final image = img.decodeImage(await file.readAsBytes());
    if (image == null) {
      throw FileSystemException('Not an image', imagePath);
    }
    final sink = File(outputPath).openWrite();
    try {
      final buf = StringBuffer();
      writeStl(
        matrixOf(image),
        buf,
        flush: () {
          sink.write(buf.toString());
          buf.clear();
        },
      );
      sink.write(buf.toString());
      await sink.flush();
    } finally {
      await sink.close();
    }
    return outputPath;
  }

  static String _f(double v) => v.toStringAsFixed(6);

  void _facet(
    StringBuffer f,
    List<double> n,
    List<double> a,
    List<double> b,
    List<double> c,
  ) {
    f
      ..write('  facet normal ${_f(n[0])} ${_f(n[1])} ${_f(n[2])}\n')
      ..write('    outer loop\n')
      ..write('      vertex ${_f(a[0])} ${_f(a[1])} ${_f(a[2])}\n')
      ..write('      vertex ${_f(b[0])} ${_f(b[1])} ${_f(b[2])}\n')
      ..write('      vertex ${_f(c[0])} ${_f(c[1])} ${_f(c[2])}\n')
      ..write('    endloop\n')
      ..write('  endfacet\n');
  }

  void _quad(
    StringBuffer f,
    List<double> p0,
    List<double> p1,
    List<double> p2,
    List<double> p3,
  ) {
    final u = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]];
    final v = [p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]];
    var n = [
      u[1] * v[2] - u[2] * v[1],
      u[2] * v[0] - u[0] * v[2],
      u[0] * v[1] - u[1] * v[0],
    ];
    final len = math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
    if (len != 0) n = [n[0] / len, n[1] / len, n[2] / len];
    _facet(f, n, p0, p1, p2);
    _facet(f, n, p0, p2, p3);
  }

  /// Writes the STL text for [bw] into [f]. [flush] is called now and then
  /// so a big model doesn't sit in memory as one string.
  void writeStl(List<List<bool>> bw, StringBuffer f, {void Function()? flush}) {
    final h = bw.length, w = h == 0 ? 0 : bw[0].length;
    final s = pixelSize, baseH = baseHeight, topH = baseHeight + pillarHeight;
    final W = w * s, H = h * s;
    f.write('solid qr_code\n');
    _quad(f, [0, 0, baseH], [W, 0, baseH], [W, H, baseH], [0, H, baseH]);
    _quad(f, [0, 0, 0], [0, H, 0], [W, H, 0], [W, 0, 0]);
    final outer = [
      [0.0, 0.0, W, 0.0],
      [W, 0.0, W, H],
      [W, H, 0.0, H],
      [0.0, H, 0.0, 0.0],
    ];
    for (final e in outer) {
      _quad(
        f,
        [e[0], e[1], 0],
        [e[2], e[3], 0],
        [e[2], e[3], baseH],
        [e[0], e[1], baseH],
      );
    }
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (!bw[y][x]) continue;
        final x0 = x * s, x1 = (x + 1) * s, y0 = y * s, y1 = (y + 1) * s;
        _quad(
          f,
          [x0, y0, topH],
          [x1, y0, topH],
          [x1, y1, topH],
          [x0, y1, topH],
        );
        _quad(
          f,
          [x0, y0, baseH],
          [x1, y0, baseH],
          [x1, y0, topH],
          [x0, y0, topH],
        );
        _quad(
          f,
          [x1, y0, baseH],
          [x1, y1, baseH],
          [x1, y1, topH],
          [x1, y0, topH],
        );
        _quad(
          f,
          [x1, y1, baseH],
          [x0, y1, baseH],
          [x0, y1, topH],
          [x1, y1, topH],
        );
        _quad(
          f,
          [x0, y1, baseH],
          [x0, y0, baseH],
          [x0, y0, topH],
          [x0, y1, topH],
        );
      }
      if (flush != null && f.length > 1 << 20) flush();
    }
    f.write('endsolid qr_code\n');
  }
}
