import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app_info.dart';
import 'src/app_state.dart';
import 'src/crash_log.dart';
import 'src/i18n.dart';
import 'src/storage.dart';
import 'src/ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final paths = await AppPaths.resolve();
  final crashLog = CrashLog(paths.logDir, appVersion);
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    crashLog.record(details.exception, details.stack, source: 'flutter');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    crashLog.record(error, stack, source: 'async');
    if (kDebugMode) debugPrint('$error\n$stack');
    return true;
  };
  I18n.load(await rootBundle.loadString('assets/translations.json'));
  final state = AppState(paths, crashLog);
  state.library
    ..svgRasterizer = rasterizeSvg
    ..load();
  runApp(QuickerApp(state: state));
}
