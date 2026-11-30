// Writes crash logs to files the user can view, copy or share from settings.
//
// Each app session that hits an unhandled error gets one file,
// crash-<timestamp>.log, in the logs folder. Flutter framework errors,
// uncaught async errors and errors from the root zone are recorded.
import 'dart:io';

import 'package:path/path.dart' as p;

const maxLogs = 10;

/// An error that repeats (say, on every frame) must not fill the disk.
const maxLogBytes = 1000000;
const _prefix = 'crash-';
const _suffix = '.log';

class CrashLog {
  CrashLog(this.logDir, this.appVersion);

  final String logDir;
  final String appVersion;
  String? _path;
  bool _full = false;

  String _two(int v, [int w = 2]) => v.toString().padLeft(w, '0');

  String _header(String title) {
    final now = DateTime.now();
    final iso =
        '${now.year}-${_two(now.month)}-${_two(now.day)}T'
        '${_two(now.hour)}:${_two(now.minute)}:${_two(now.second)}';
    return 'QuickeR $appVersion - $title\n'
        'Time: $iso\n'
        'OS: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n'
        'Dart: ${Platform.version.split(' ').first}\n'
        '${'-' * 60}\n';
  }

  String _newPath() {
    final n = DateTime.now();
    final stamp =
        '${n.year}${_two(n.month)}${_two(n.day)}-'
        '${_two(n.hour)}${_two(n.minute)}${_two(n.second)}-'
        '${_two(n.microsecond + n.millisecond * 1000, 6)}';
    return p.join(logDir, '$_prefix$stamp$_suffix');
  }

  void _prune() {
    for (final old in listLogs(logDir).skip(maxLogs)) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
  }

  /// Appends [text] to this session's crash log, creating it on first use.
  void write(String text) {
    try {
      Directory(logDir).createSync(recursive: true);
      if (_path == null) {
        _path = _newPath();
        File(_path!).writeAsStringSync(_header('crash log'));
        _prune();
      }
      if (_full) return;
      final f = File(_path!);
      if (f.lengthSync() + text.length >= maxLogBytes) {
        _full = true;
        f.writeAsStringSync(
          '[Log size limit reached; later errors are not recorded.]\n',
          mode: FileMode.append,
        );
      } else {
        f.writeAsStringSync('${text.trimRight()}\n\n', mode: FileMode.append);
      }
    } catch (_) {
      // Never let logging itself take the app down.
    }
  }

  void record(Object error, StackTrace? stack, {String source = 'quicker'}) {
    final now = DateTime.now();
    write('${now.toIso8601String()} ERROR [$source] $error\n${stack ?? ''}');
  }
}

/// The crash log paths, newest first.
List<String> listLogs(String logDir) {
  try {
    final names =
        Directory(logDir)
            .listSync()
            .map((e) => p.basename(e.path))
            .where((n) => n.startsWith(_prefix) && n.endsWith(_suffix))
            .toList()
          ..sort((a, b) => b.compareTo(a));
    return [for (final n in names) p.join(logDir, n)];
  } catch (_) {
    return [];
  }
}

/// The newest crash log path, or null.
String? latestLog(String logDir) {
  final logs = listLogs(logDir);
  return logs.isEmpty ? null : logs.first;
}
