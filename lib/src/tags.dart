// Tags group QR codes. A code can have any number of them. They are kept in
// tags.json: {"names": [tag, ...], "codes": {qr id: [tag, ...]}}, so a tag
// with no codes yet still exists.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'storage.dart';

enum TagProblem { empty, taken }

class Tags extends ChangeNotifier {
  Tags(this.paths);

  final AppPaths paths;
  final Set<String> _names = {};
  Map<String, Set<String>> _byQr = {};

  void load() {
    _names.clear();
    _byQr = {};
    try {
      final j = jsonDecode(File(paths.tagsPath).readAsStringSync()) as Map;
      for (final n in j['names'] as List? ?? const []) {
        if (n is String && n.trim().isNotEmpty) _names.add(n);
      }
      for (final e in (j['codes'] as Map? ?? const {}).entries) {
        final tags = {
          for (final t in e.value as List? ?? const [])
            if (t is String && _names.contains(t)) t,
        };
        if (tags.isNotEmpty) _byQr[e.key as String] = tags;
      }
    } catch (_) {}
    notifyListeners();
  }

  void _save() {
    try {
      File(paths.tagsPath).writeAsStringSync(
        jsonEncode({
          'names': _names.toList(),
          'codes': {for (final e in _byQr.entries) e.key: e.value.toList()},
        }),
      );
    } catch (_) {}
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  /// Every tag, alphabetically.
  List<String> get names =>
      _names.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  /// The tags of a QR.
  Set<String> of(String qrId) => {...?_byQr[qrId]};

  /// The ids of the QRs that have [tag].
  Set<String> codesWith(String tag) => {
    for (final e in _byQr.entries)
      if (e.value.contains(tag)) e.key,
  };

  /// Why [name] can't be a new tag name (or [current]'s new name), or null.
  TagProblem? problem(String name, {String? current}) {
    final n = name.trim();
    if (n.isEmpty) return TagProblem.empty;
    final lower = n.toLowerCase();
    final clash = _names.any((t) => t != current && t.toLowerCase() == lower);
    return clash ? TagProblem.taken : null;
  }

  /// Adds a tag and returns its name as stored (trimmed).
  String add(String name) {
    final n = name.trim();
    if (_names.add(n)) _changed();
    return n;
  }

  void rename(String tag, String name) {
    final n = name.trim();
    if (!_names.contains(tag) || n == tag) return;
    // Keep the tag's place among the names; the list is shown sorted anyway.
    final names = [for (final t in _names) t == tag ? n : t];
    _names
      ..clear()
      ..addAll(names);
    for (final tags in _byQr.values) {
      if (tags.remove(tag)) tags.add(n);
    }
    _changed();
  }

  /// Removes a tag from every QR. The QRs stay.
  void delete(String tag) {
    if (!_names.remove(tag)) return;
    for (final tags in _byQr.values) {
      tags.remove(tag);
    }
    _byQr.removeWhere((_, tags) => tags.isEmpty);
    _changed();
  }

  /// Gives a QR exactly [tags] (names that don't exist are ignored).
  void setFor(String qrId, Iterable<String> tags) {
    final keep = {
      for (final t in tags)
        if (_names.contains(t)) t,
    };
    if (setEquals(keep, _byQr[qrId] ?? const {})) return;
    if (keep.isEmpty) {
      _byQr.remove(qrId);
    } else {
      _byQr[qrId] = keep;
    }
    _changed();
  }

  /// A QR was renamed: its tags follow it.
  void renamed(String oldId, String newId) {
    final tags = _byQr.remove(oldId);
    if (tags == null) return;
    _byQr[newId] = tags;
    _changed();
  }

  /// Forgets QRs that are no longer in the library. The tags stay.
  void keepOnly(Iterable<String> qrIds) {
    final keep = qrIds.toSet();
    final before = _byQr.length;
    _byQr.removeWhere((id, _) => !keep.contains(id));
    if (_byQr.length != before) _changed();
  }
}
