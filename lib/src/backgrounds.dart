// Background images for the QR details. Pictures are copied into the
// resources/ folder once and can then back any number of QRs; which QR uses
// which picture is kept in backgrounds.json ({qr id: file name}).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'storage.dart';

/// Picture types the details can show as a background.
const backgroundFiletypes = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'];

bool isBackgroundFile(String path) =>
    backgroundFiletypes.contains(p.extension(path).toLowerCase());

class Backgrounds extends ChangeNotifier {
  Backgrounds(this.paths);

  final AppPaths paths;
  Map<String, String> _byQr = {};

  void load() {
    try {
      final j = jsonDecode(File(paths.backgroundsPath).readAsStringSync());
      _byQr = {
        for (final e in (j as Map).entries)
          if (e.value is String) e.key as String: e.value as String,
      };
    } catch (_) {
      _byQr = {};
    }
    notifyListeners();
  }

  void _save() {
    try {
      File(paths.backgroundsPath).writeAsStringSync(jsonEncode(_byQr));
    } catch (_) {}
  }

  /// The resource file name the QR uses, or null.
  String? nameOf(String qrId) => _byQr[qrId];

  /// Where the QR's background picture should be, or null when it has none.
  /// The file may be missing; the UI reports that.
  String? pathOf(String qrId) {
    final name = _byQr[qrId];
    return name == null ? null : p.join(paths.resourcesDir, name);
  }

  /// The pictures in resources/ whose name contains [query] (any case),
  /// newest first.
  List<File> resources([String query = '']) {
    final dir = Directory(paths.resourcesDir);
    if (!dir.existsSync()) return [];
    final q = query.trim().toLowerCase();
    final found = [
      for (final f in dir.listSync().whereType<File>())
        if (isBackgroundFile(f.path) &&
            p.basename(f.path).toLowerCase().contains(q))
          (f, f.statSync().modified),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (f, _) in found) f];
  }

  /// Copies a picture into resources/ and returns its file name there. A
  /// picture already in resources/ is used as it is.
  String addResource(String srcPath) {
    if (!isBackgroundFile(srcPath)) {
      throw const FormatException('Unsupported file type.');
    }
    Directory(paths.resourcesDir).createSync(recursive: true);
    if (p.equals(p.dirname(p.absolute(srcPath)), paths.resourcesDir)) {
      return p.basename(srcPath);
    }
    final base = p.basenameWithoutExtension(srcPath);
    final ext = p.extension(srcPath);
    var name = '$base$ext';
    for (var i = 1; File(p.join(paths.resourcesDir, name)).existsSync(); i++) {
      name = '${base}_$i$ext';
    }
    File(srcPath).copySync(p.join(paths.resourcesDir, name));
    notifyListeners();
    return name;
  }

  /// Gives the QR a background from resources/, or removes it (null).
  void set(String qrId, String? name) {
    if (name == null) {
      if (_byQr.remove(qrId) == null) return;
    } else {
      _byQr[qrId] = name;
    }
    _save();
    notifyListeners();
  }

  void renamed(String oldId, String newId) {
    final name = _byQr.remove(oldId);
    if (name == null) return;
    _byQr[newId] = name;
    _save();
    notifyListeners();
  }

  /// Forgets QRs that are no longer in the library. The pictures stay in
  /// resources/ for other QRs.
  void keepOnly(Iterable<String> qrIds) {
    final keep = qrIds.toSet();
    final before = _byQr.length;
    _byQr.removeWhere((id, _) => !keep.contains(id));
    if (_byQr.length == before) return;
    _save();
    notifyListeners();
  }
}
