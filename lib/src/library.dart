// The QR library: image files in qr_codes/ and pinned_qr_codes/, the same
// layout the Python version used, plus a cache of what each image holds.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'background.dart';
import 'backgrounds.dart';
import 'qr_content.dart';
import 'qr_image.dart';
import 'storage.dart';
import 'tags.dart';

/// Characters a tag name can't hold (it's used as a file name).
const invalidNameChars =
    r'\/:*"<>|'
    "'";

bool hasInvalidNameChars(String name) =>
    name.split('').any(invalidNameChars.contains);

/// A tag name for a code saved from a scan: what it is about (a link's
/// site, a contact's name...) without the characters a file name can't
/// hold. '' when nothing fits.
String suggestedTagFor(String content) {
  var name = displayNameOf(content);
  try {
    final q = parseQrContent(content);
    if (q.kind == 'link' && q.str('title').isEmpty) {
      final url = q.str('url');
      final host = Uri.tryParse(
        url.contains('://') ? url : 'https://$url',
      )?.host;
      if (host != null && host.isNotEmpty) {
        name = host.startsWith('www.') ? host.substring(4) : host;
      }
    }
  } catch (_) {}
  name = name
      .split('')
      .map((c) => invalidNameChars.contains(c) ? ' ' : c)
      .join()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return name.length > 40 ? name.substring(0, 40).trim() : name;
}

enum RenameProblem { empty, unchanged, invalidCharacters, taken }

class QrEntry {
  QrEntry({
    required this.id,
    required this.path,
    required this.content,
    required this.fill,
    required this.back,
    required this.created,
    required this.size,
  }) : displayName = displayNameOf(content),
       kind = _kindOf(content);

  /// Takes what a regenerated image holds.
  void _replaced(
    String path,
    String content,
    String fill,
    String back,
    int size,
  ) {
    this
      ..path = path
      ..content = content
      ..fill = fill
      ..back = back
      ..size = size
      ..displayName = displayNameOf(content)
      ..kind = _kindOf(content);
  }

  static String _kindOf(String content) {
    try {
      return parseQrContent(content).kind;
    } catch (_) {
      return 'text';
    }
  }

  /// The tag name, which is also the file name without its extension.
  String id;
  String path;
  String content;
  String fill;
  String back;
  final DateTime created;
  int size;
  String displayName;

  /// What the QR holds (see parseQrContent), for the row icon.
  String kind;
  bool pinned = false;

  String get ext => p.extension(path);

  String get sizeLabel {
    String r(double v) {
      final x = (v * 100).round() / 100;
      return x.toString();
    }

    if (size < 1024 * 1024) return '${r(size / 1024)} KB';
    return '${r(size / (1024 * 1024))} MB';
  }

  String get dateLabel => formatDate(created);
  String get dateTimeLabel => '${formatDate(created)} ${formatTime(created)}';

  bool matches(String query) =>
      id.toLowerCase().contains(query) ||
      displayName.toLowerCase().contains(query) ||
      content.toLowerCase().contains(query);
}

String _two(int v) => v.toString().padLeft(2, '0');
String formatDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String formatTime(DateTime d) =>
    '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

/// The time the library sorts a file by: its creation time where the OS
/// keeps one (Windows), else its modification time.
DateTime fileTime(FileStat st) => Platform.isWindows ? st.changed : st.modified;

/// Turns an SVG file into PNG bytes; needs the Flutter engine, so the UI
/// provides it.
typedef SvgRasterizer = Future<Uint8List?> Function(Uint8List svg);

class _Cached {
  _Cached(this.size, this.time, this.info);
  final int size;
  final int time;
  final QrFileInfo info;

  Map<String, Object> toJson() => {
    'size': size,
    'mtime': time,
    'content': info.content,
    'fill': info.fill,
    'back': info.back,
  };

  static _Cached? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return _Cached(
        j['size'] as int,
        j['mtime'] as int,
        QrFileInfo(
          j['content'] as String,
          j['fill'] as String,
          j['back'] as String,
        ),
      );
    } catch (_) {
      return null;
    }
  }
}

Future<List<QrFileInfo>> _inspectFiles(List<(String, Uint8List?)> files) =>
    background(() {
      return [
        for (final (path, bytes) in files)
          _safeInspect(bytes ?? File(path).readAsBytesSync()),
      ];
    });

QrFileInfo _safeInspect(Uint8List bytes) {
  try {
    return inspectQrBytes(bytes);
  } catch (_) {
    return const QrFileInfo('', '#000000', '#ffffff');
  }
}

/// Renders on a background isolate. Top level, so the closure can't capture
/// anything unsendable from a caller (a State, a BuildContext...).
Future<QrRenderResult> renderInBackground(QrRenderRequest req) =>
    background(() => renderQr(req));

/// Reads the QR in an image's bytes on a background isolate ('' if none).
Future<String> decodeInBackground(Uint8List bytes) =>
    background(() => decodeQrBytes(bytes));

class Library extends ChangeNotifier {
  Library(this.paths, {this.svgRasterizer})
    : backgrounds = Backgrounds(paths),
      tags = Tags(paths);

  final AppPaths paths;

  /// The background picture of each QR's details.
  final Backgrounds backgrounds;

  /// The tags grouping the QRs.
  final Tags tags;
  SvgRasterizer? svgRasterizer;

  List<QrEntry> _entries = [];
  bool newestFirst = true;
  bool loaded = false;
  Map<String, _Cached> _cache = {};

  /// Every QR, in the current order.
  List<QrEntry> get entries => _entries;

  String _key(String path) =>
      '${p.basename(p.dirname(path))}/${p.basename(path)}';

  void _loadCache() {
    try {
      final j = jsonDecode(File(paths.indexPath).readAsStringSync()) as Map;
      _cache = {
        for (final e in j.entries) e.key as String: ?_Cached.fromJson(e.value),
      };
    } catch (_) {
      _cache = {};
    }
  }

  void _saveCache() {
    try {
      File(paths.indexPath).writeAsStringSync(
        jsonEncode({for (final e in _cache.entries) e.key: e.value.toJson()}),
      );
    } catch (_) {}
  }

  /// Reads the whole library from disk. Images already seen are taken from
  /// the cache; new ones are decoded in background isolates.
  Future<void> load() async {
    paths.ensure();
    _loadCache();
    final found = <(String, bool, FileStat)>[];
    for (final (dir, pinned) in [
      (paths.pinnedDir, true),
      (paths.qrDir, false),
    ]) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      for (final f in d.listSync()) {
        if (f is! File) continue;
        if (!acceptedFiletypes.contains(p.extension(f.path).toLowerCase())) {
          continue;
        }
        found.add((f.path, pinned, f.statSync()));
      }
    }

    final missing = <String>[];
    for (final (path, _, st) in found) {
      final c = _cache[_key(path)];
      if (c == null ||
          c.size != st.size ||
          c.time != fileTime(st).millisecondsSinceEpoch) {
        missing.add(path);
      }
    }
    if (missing.isNotEmpty) {
      final infos = await _inspectAll(missing);
      for (var i = 0; i < missing.length; i++) {
        final st = File(missing[i]).statSync();
        _cache[_key(missing[i])] = _Cached(
          st.size,
          fileTime(st).millisecondsSinceEpoch,
          infos[i],
        );
      }
    }
    final keys = found.map((f) => _key(f.$1)).toSet();
    final stale = _cache.keys.where((k) => !keys.contains(k)).toList();
    stale.forEach(_cache.remove);
    if (missing.isNotEmpty || stale.isNotEmpty) _saveCache();

    _entries = [
      for (final (path, pinned, st) in found)
        if (_cache[_key(path)]!.info.content.isNotEmpty)
          _entryOf(path, pinned, st, _cache[_key(path)]!.info),
    ];
    _sort();
    backgrounds
      ..load()
      ..keepOnly(_entries.map((e) => e.id));
    tags
      ..load()
      ..keepOnly(_entries.map((e) => e.id));
    loaded = true;
    notifyListeners();
  }

  QrEntry _entryOf(String path, bool pinned, FileStat st, QrFileInfo info) =>
      QrEntry(
        id: p.basenameWithoutExtension(path),
        path: path,
        content: info.content,
        fill: info.fill,
        back: info.back,
        created: fileTime(st),
        size: st.size,
      )..pinned = pinned;

  /// Inspects files on up to 4 isolates. SVGs are rasterized here first.
  Future<List<QrFileInfo>> _inspectAll(List<String> files) async {
    final inputs = <(String, Uint8List?)>[];
    for (final f in files) {
      Uint8List? bytes;
      if (p.extension(f).toLowerCase() == '.svg') {
        try {
          bytes = await svgRasterizer?.call(File(f).readAsBytesSync());
        } catch (_) {}
        bytes ??= Uint8List(0);
      }
      inputs.add((f, bytes));
    }
    final workers = math.max(
      1,
      math.min(4, math.min(Platform.numberOfProcessors, inputs.length)),
    );
    final chunk = (inputs.length / workers).ceil();
    final parts = await Future.wait([
      for (var i = 0; i < inputs.length; i += chunk)
        _inspectFiles(inputs.sublist(i, math.min(i + chunk, inputs.length))),
    ]);
    return parts.expand((x) => x).toList();
  }

  void _sort() {
    _entries.sort(
      (a, b) => newestFirst
          ? b.created.compareTo(a.created)
          : a.created.compareTo(b.created),
    );
  }

  void toggleOrder() {
    newestFirst = !newestFirst;
    _sort();
    notifyListeners();
  }

  void _remember(QrEntry e) {
    final st = File(e.path).statSync();
    _cache[_key(e.path)] = _Cached(
      st.size,
      fileTime(st).millisecondsSinceEpoch,
      QrFileInfo(e.content, e.fill, e.back),
    );
    _saveCache();
  }

  /// A file name that is free in both folders: base, base_1, base_2...
  String freeId(String base, {String? ext}) {
    var id = base;
    var counter = 1;
    bool taken(String id) => ext == null
        ? paths.imagePathOf(id) != null
        : File(p.join(paths.qrDir, '$id$ext')).existsSync() ||
              File(p.join(paths.pinnedDir, '$id$ext')).existsSync();
    while (taken(id)) {
      id = '${base}_$counter';
      counter++;
    }
    return id;
  }

  /// A new id from the current time, like the Python version's.
  static String timeId([DateTime? now]) {
    final t = now ?? DateTime.now();
    return '${t.year}${t.month}${t.day}${t.hour}${t.minute}${t.second}';
  }

  /// Saves a newly made QR image and adds it to the library.
  QrEntry create({
    required String tag,
    required Uint8List png,
    required String content,
    required String fill,
    required String back,
  }) {
    final id = freeId(tag.isEmpty ? timeId() : tag);
    final path = p.join(paths.qrDir, '$id.png');
    File(path).writeAsBytesSync(png);
    final st = File(path).statSync();
    final entry = QrEntry(
      id: id,
      path: path,
      content: content,
      fill: fill,
      back: back,
      created: fileTime(st),
      size: st.size,
    );
    _entries.add(entry);
    _sort();
    _remember(entry);
    notifyListeners();
    return entry;
  }

  /// Draws [e] again holding [content] (and in [fill] and [back], when
  /// given) and saves it over the old image. Codes imported as JPEG, WebP or
  /// SVG become PNG. The creation date stays, so the code keeps its place.
  Future<void> regenerate(
    QrEntry e, {
    String? content,
    String? fill,
    String? back,
  }) async {
    final data = content ?? e.content;
    final req = QrRenderRequest(
      data: data,
      level: errorCorrectionLevels['M (15%)']!,
      fill: parseColor(fill ?? e.fill) ?? 0xFF000000,
      back: parseColor(back ?? e.back) ?? 0xFFFFFFFF,
    );
    final result = await renderInBackground(req);
    final oldPath = e.path;
    final newPath = p.join(p.dirname(oldPath), '${e.id}.png');
    final file = File(newPath)..writeAsBytesSync(result.png);
    try {
      file.setLastModifiedSync(e.created);
    } catch (_) {}
    if (newPath != oldPath) {
      try {
        File(oldPath).deleteSync();
      } catch (_) {}
    }
    _cache.remove(_key(oldPath));
    e._replaced(
      newPath,
      data,
      hexOf(result.fill),
      hexOf(result.back),
      file.statSync().size,
    );
    _remember(e);
    notifyListeners();
  }

  /// Draws a new black on white code holding [content] and adds it, like
  /// a scanned one.
  Future<QrEntry> createFromContent({
    required String tag,
    required String content,
  }) async {
    final result = await renderInBackground(
      QrRenderRequest(
        data: content,
        level: errorCorrectionLevels['M (15%)']!,
        fill: 0xFF000000,
        back: 0xFFFFFFFF,
      ),
    );
    return create(
      tag: tag,
      png: result.png,
      content: content,
      fill: hexOf(result.fill),
      back: hexOf(result.back),
    );
  }

  /// Moves a QR between qr_codes/ and pinned_qr_codes/.
  void togglePin(QrEntry e) {
    final target = e.pinned ? paths.qrDir : paths.pinnedDir;
    Directory(target).createSync(recursive: true);
    final oldKey = _key(e.path);
    final newPath = p.join(target, p.basename(e.path));
    File(e.path).renameSync(newPath);
    e.path = newPath;
    e.pinned = !e.pinned;
    _cache.remove(oldKey);
    _remember(e);
    notifyListeners();
  }

  /// Why a new tag name can't be used, or null when it can.
  RenameProblem? renameProblem(QrEntry e, String name) {
    if (name.isEmpty) return RenameProblem.empty;
    if (name == e.id) return RenameProblem.unchanged;
    if (hasInvalidNameChars(name)) return RenameProblem.invalidCharacters;
    if (paths.imagePathOf(name) != null) return RenameProblem.taken;
    return null;
  }

  void rename(QrEntry e, String name) {
    final oldKey = _key(e.path);
    final oldId = e.id;
    final newPath = p.join(p.dirname(e.path), '$name${e.ext}');
    File(e.path).renameSync(newPath);
    e
      ..id = name
      ..path = newPath;
    backgrounds.renamed(oldId, name);
    tags.renamed(oldId, name);
    _cache.remove(oldKey);
    _remember(e);
    notifyListeners();
  }

  void delete(QrEntry e) {
    final f = File(e.path);
    if (f.existsSync()) f.deleteSync();
    _entries.remove(e);
    _cache.remove(_key(e.path));
    _saveCache();
    backgrounds.set(e.id, null);
    tags.setFor(e.id, const []);
    notifyListeners();
  }

  void clear() {
    for (final dir in [paths.qrDir, paths.pinnedDir]) {
      final d = Directory(dir);
      if (d.existsSync()) d.deleteSync(recursive: true);
      d.createSync(recursive: true);
    }
    _entries = [];
    _cache = {};
    _saveCache();
    backgrounds.keepOnly(const []);
    tags.keepOnly(const []);
    notifyListeners();
  }

  /// Copies an image from outside the app into the library. Returns null
  /// when it holds no readable QR (the copy is removed again).
  Future<QrEntry?> importImage(String srcPath) async {
    final ext = p.extension(srcPath).toLowerCase();
    if (!acceptedFiletypes.contains(ext)) {
      throw const FormatException('Unsupported file type.');
    }
    final id = freeId(p.basenameWithoutExtension(srcPath), ext: ext);
    final dest = p.join(paths.qrDir, '$id$ext');
    File(srcPath).copySync(dest);
    final info = (await _inspectAll([dest])).first;
    if (info.content.isEmpty) {
      File(dest).deleteSync();
      return null;
    }
    final st = File(dest).statSync();
    final entry = _entryOf(dest, false, st, info);
    _entries.add(entry);
    _sort();
    _remember(entry);
    notifyListeners();
    return entry;
  }

  /// Adds every image in a library .zip. Returns the names it skipped.
  Future<List<String>> importZip(String zipPath) async {
    final skipped = <String>[];
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      for (final file in archive) {
        if (!file.isFile) continue;
        final name = file.name;
        final ext = p.extension(name).toLowerCase();
        if (!acceptedFiletypes.contains(ext)) {
          skipped.add(name);
          continue;
        }
        final dir = name.startsWith('pinned_qr_codes/')
            ? paths.pinnedDir
            : paths.qrDir;
        final base = p.basenameWithoutExtension(p.posix.basename(name));
        final realExt = p.extension(name);
        var dest = p.join(dir, '$base$realExt');
        var counter = 1;
        while (File(dest).existsSync()) {
          dest = p.join(dir, '${base}_$counter$realExt');
          counter++;
        }
        File(dest).writeAsBytesSync(file.readBytes() ?? Uint8List(0));
      }
    } finally {
      await input.close();
    }
    await load();
    return skipped;
  }

  /// Writes QuickeR_Library.zip into [folder] and returns its path.
  Future<String> exportZip(String folder) async {
    final zipPath = p.join(folder, 'QuickeR_Library.zip');
    final encoder = ZipFileEncoder()..create(zipPath);
    try {
      for (final (dir, arc) in [
        (paths.qrDir, 'qr_codes'),
        (paths.pinnedDir, 'pinned_qr_codes'),
      ]) {
        final d = Directory(dir);
        if (!d.existsSync()) continue;
        for (final f in d.listSync().whereType<File>()) {
          if (acceptedFiletypes.contains(p.extension(f.path).toLowerCase())) {
            await encoder.addFile(f, '$arc/${p.basename(f.path)}');
          }
        }
      }
    } finally {
      await encoder.close();
    }
    return zipPath;
  }
}
