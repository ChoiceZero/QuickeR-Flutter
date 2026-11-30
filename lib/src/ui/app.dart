// The app shell: theme, fonts and which screen to show.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_state.dart';
import 'common.dart';
import 'home.dart';
import 'tutorial.dart';

ThemeData buildTheme(Color seed, Brightness brightness) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: brightness),
  fontFamily: fontRegular,
);

/// Draws an SVG to PNG bytes so its QR can be decoded.
Future<Uint8List?> rasterizeSvg(Uint8List svg) async {
  final info = await vg.loadPicture(SvgBytesLoader(svg), null);
  try {
    final w = info.size.width, h = info.size.height;
    if (w <= 0 || h <= 0) return null;
    final scale = 1024 / (w > h ? w : h);
    final width = (w * scale).round(), height = (h * scale).round();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawColor(const Color(0xffffffff), BlendMode.src)
      ..scale(scale);
    canvas.drawPicture(info.picture);
    final image = await recorder.endRecording().toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  } finally {
    info.picture.dispose();
  }
}

class QuickerApp extends StatelessWidget {
  const QuickerApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'QuickeR',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(state.seed, Brightness.light),
          darkTheme: buildTheme(state.seed, Brightness.dark),
          themeMode: state.themeMode,
          home: const RootView(),
        ),
      ),
    );
  }
}

class RootView extends StatelessWidget {
  const RootView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(10),
        child: SafeArea(
          child: state.showTutorial ? const TutorialView() : const HomeView(),
        ),
      ),
    );
  }
}
