// App-wide state: settings, the library and the crash log.
import 'package:flutter/material.dart';

import 'crash_log.dart';
import 'i18n.dart';
import 'library.dart';
import 'qr_image.dart';
import 'storage.dart';

const themeColors = [
  Color(0xff1e88e5),
  Color(0xff43a047),
  Color(0xffffd54c),
  Color(0xffff9800),
  Color(0xffef5350),
  Color(0xff9c27b0),
  Color(0xffc2185b),
  Color(0xff00acc1),
  Color(0xff5c6bc0),
  Color(0xff00897b),
  Color(0xff7cb342),
];

String colorToSetting(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0')}';

class AppState extends ChangeNotifier {
  AppState(this.paths, this.crashLog)
    : settings = Settings(paths.settingsPath),
      library = Library(paths) {
    final s = settings.read();
    seed = Color(parseColor(s['Theme_color'] as String?) ?? 0xff1e88e5);
    appearance = (s['Appearance'] as String?) ?? 'System';
    I18n.setLanguage(s['Language'] as String?);
    checkUpdates = settings.checkUpdates;
    showTutorial = settings.firstRun;
  }

  final AppPaths paths;
  final Settings settings;
  final Library library;
  final CrashLog crashLog;

  late Color seed;
  late String appearance;
  late bool checkUpdates;
  late bool showTutorial;

  /// The update check runs once per app run.
  bool updateChecked = false;

  String get language => I18n.code;

  ThemeMode get themeMode => switch (appearance) {
    'Dark' => ThemeMode.dark,
    'Light' => ThemeMode.light,
    _ => ThemeMode.system,
  };

  void setSeed(Color c) {
    seed = c;
    settings.set('Theme_color', colorToSetting(c));
    notifyListeners();
  }

  void setAppearance(String value) {
    appearance = value;
    settings.set('Appearance', value);
    notifyListeners();
  }

  /// Saves the language and rebuilds the whole UI in it.
  void setLanguage(String code) {
    if (code == I18n.code) return;
    settings.set('Language', code);
    I18n.setLanguage(code);
    notifyListeners();
  }

  void setCheckUpdates(bool value) {
    checkUpdates = value;
    settings.set('Check_updates', value);
    notifyListeners();
  }

  void startTutorial() {
    showTutorial = true;
    notifyListeners();
  }

  void finishTutorial() {
    settings.set('First_run', false);
    showTutorial = false;
    notifyListeners();
  }
}

/// Gives widgets below it access to the [AppState] and rebuilds them when
/// it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Without subscribing to changes.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
