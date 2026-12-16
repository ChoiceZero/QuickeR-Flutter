// Where QuickeR keeps its data, and the settings file.
//
// The folders are the same ones the Python (Flet) version used, so updating
// from it keeps the library and the settings:
//
// - Linux:   $XDG_DATA_HOME/QuickeR (or ~/.local/share/QuickeR). AppImage,
//            .deb and .rpm installs run from read-only locations.
// - Windows: %LOCALAPPDATA%\QuickeR. Program Files isn't writable.
// - macOS:   ~/Library/Application Support/QuickeR. The app bundle is
//            read-only once signed.
// - Android: <app support>/data, the folder Flet called FLET_APP_STORAGE_DATA.
//            It survives app updates.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const acceptedFiletypes = ['.png', '.jpg', '.jpeg', '.webp', '.svg'];

const defaultSettings = <String, Object>{
  'Theme_color': '#ff1e88e5',
  'Appearance': 'System',
  'First_run': 'True',
  'GridMode': 'True',
  'Check_updates': true,
  'Language': 'en',
};

class AppPaths {
  AppPaths(this.dataDir)
    : qrDir = p.join(dataDir, 'qr_codes'),
      pinnedDir = p.join(dataDir, 'pinned_qr_codes'),
      settingsPath = p.join(dataDir, 'settings.json'),
      logDir = p.join(dataDir, 'logs'),
      indexPath = p.join(dataDir, 'library_index.json'),
      resourcesDir = p.join(dataDir, 'resources'),
      backgroundsPath = p.join(dataDir, 'backgrounds.json'),
      tagsPath = p.join(dataDir, 'tags.json');

  final String dataDir;
  final String qrDir;
  final String pinnedDir;
  final String settingsPath;
  final String logDir;

  /// Cache of decoded QR contents, so the library opens without decoding
  /// every image again.
  final String indexPath;

  /// Pictures the user added as backgrounds for the QR details.
  final String resourcesDir;

  /// Which QR uses which picture in [resourcesDir] as its background.
  final String backgroundsPath;

  /// The tags and which QR has which (see Tags).
  final String tagsPath;

  static Future<AppPaths> resolve() async {
    final env = Platform.environment;
    String dir;
    if (Platform.isAndroid || Platform.isIOS) {
      dir = p.join((await getApplicationSupportDirectory()).path, 'data');
    } else if (Platform.isMacOS) {
      dir = p.join(
        env['HOME'] ?? (await getApplicationSupportDirectory()).path,
        'Library',
        'Application Support',
        'QuickeR',
      );
    } else if (Platform.isLinux) {
      final xdg = env['XDG_DATA_HOME'];
      final base = (xdg != null && xdg.isNotEmpty)
          ? xdg
          : p.join(env['HOME'] ?? '.', '.local', 'share');
      dir = p.join(base, 'QuickeR');
    } else if (Platform.isWindows) {
      final base =
          env['LOCALAPPDATA'] ?? env['APPDATA'] ?? env['USERPROFILE'] ?? '.';
      dir = p.join(base, 'QuickeR');
    } else {
      dir = (await getApplicationSupportDirectory()).path;
    }
    final paths = AppPaths(dir);
    paths.ensure();
    return paths;
  }

  void ensure() {
    Directory(qrDir).createSync(recursive: true);
    Directory(pinnedDir).createSync(recursive: true);
    Directory(resourcesDir).createSync(recursive: true);
    if (!File(settingsPath).existsSync()) {
      File(settingsPath).writeAsStringSync(jsonEncode(defaultSettings));
    }
  }

  /// The image path of a QR (pinned or normal) for any accepted filetype, or
  /// null if it doesn't exist.
  String? imagePathOf(String qrId) {
    for (final dir in [qrDir, pinnedDir]) {
      for (final ext in acceptedFiletypes) {
        final candidate = p.join(dir, '$qrId$ext');
        if (File(candidate).existsSync()) return candidate;
      }
    }
    return null;
  }

  bool isPinnedPath(String path) => p.equals(p.dirname(path), pinnedDir);
}

/// settings.json, read and written as a whole like the Python version did.
class Settings {
  Settings(this.path);
  final String path;

  Map<String, dynamic> read() {
    try {
      return Map<String, dynamic>.from(
        jsonDecode(File(path).readAsStringSync()) as Map,
      );
    } catch (_) {
      return Map<String, dynamic>.from(defaultSettings);
    }
  }

  void write(Map<String, dynamic> data) {
    File(
      path,
    ).writeAsStringSync(const JsonEncoder.withIndent('    ').convert(data));
  }

  void set(String key, Object? value) {
    final data = read();
    data[key] = value;
    write(data);
  }

  /// Python-style truthiness, since older files hold "True" as a string.
  static bool truthy(Object? v) {
    if (v == null || v == false) return false;
    if (v is String) return v.isNotEmpty;
    if (v is num) return v != 0;
    return true;
  }

  bool get firstRun => truthy(read()['First_run']);

  bool get checkUpdates {
    final v = read()['Check_updates'] ?? true;
    return !(v == false || v == 'False' || v == 'false');
  }
}

/// The folder to export pictures to.
String picturesFolder() {
  final home =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
  if (Platform.isAndroid) return '/storage/emulated/0/Pictures';
  if (Platform.isLinux) {
    try {
      final r = Process.runSync('xdg-user-dir', ['PICTURES']);
      final out = (r.stdout as String).trim();
      if (r.exitCode == 0 && out.isNotEmpty) return out;
    } catch (_) {}
  }
  return p.join(home, 'Pictures');
}

/// A sensible default directory to open file/folder pickers in.
String defaultBrowseDir() {
  if (Platform.isAndroid) return '/storage/emulated/0/Pictures';
  return Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      '.';
}
