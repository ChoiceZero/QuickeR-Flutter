// Full-screen presentation of one QR: the code large, with its name and main
// fields, over a chosen look (preset). Each look's colors and wallpaper can be
// changed, and the choices are kept in settings.json under "Presentation".
// Tap anywhere to hide the controls; on a keyboard, the arrows change the
// look and Esc closes.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../app_state.dart';
import '../i18n.dart';
import '../library.dart';
import '../qr_content.dart';
import '../qr_image.dart';
import '../storage.dart';
import 'backgrounds.dart';
import 'common.dart';
import 'detail_rows.dart';

/// One look of the presentation.
class PresentPreset {
  const PresentPreset({
    required this.id,
    required this.name,
    required this.base,
    this.gradient,
    required this.fg,
    required this.muted,
    required this.accent,
    required this.card,
    this.cardBorder,
    this.cardShadow = const [],
    this.radius = 36,
    this.glass = false,
    this.titleFont = fontBold,
    this.titleSpacing = 0,
    this.picture = false,
    this.decor = PresentDecor.none,
    this.tilt = 0,
    this.upperTitle = false,
    this.titleGlow = false,
    this.textShadow = false,
  });

  /// Stable key in the settings.
  final String id;
  final String name;
  final Color base;
  final Gradient? gradient;

  /// Text on the background, and its quieter form for labels.
  final Color fg;
  final Color muted;
  final Color accent;

  /// The panel the QR sits on.
  final Color card;
  final BoxBorder? cardBorder;
  final List<BoxShadow> cardShadow;
  final double radius;

  /// Blurs what is behind the panel (frosted glass).
  final bool glass;
  final String titleFont;
  final double titleSpacing;

  /// Shows the QR's background picture instead of [gradient].
  final bool picture;

  /// What is drawn on the background, in the look's colors.
  final PresentDecor decor;

  /// Turn of the QR panel, in radians.
  final double tilt;
  final bool upperTitle;

  /// A halo of the accent color around the title.
  final bool titleGlow;

  /// A soft dark shadow under the text, for busy backgrounds.
  final bool textShadow;

  /// This look with the user's changes ([LookCustom] keys) applied.
  PresentPreset customized(Map<String, String> custom) {
    Color? color(String key) {
      final argb = parseColor(custom[key]);
      return argb == null ? null : Color(argb);
    }

    final bg = color(LookCustom.background);
    final text = color(LookCustom.text);
    return PresentPreset(
      id: id,
      name: name,
      base: bg ?? base,
      gradient: bg == null
          ? gradient
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [bg, Color.lerp(bg, Colors.black, 0.3)!],
            ),
      fg: text ?? fg,
      muted: text?.withValues(alpha: 0.75) ?? muted,
      accent: color(LookCustom.accent) ?? accent,
      card: card,
      cardBorder: cardBorder,
      cardShadow: cardShadow,
      radius: radius,
      glass: glass,
      titleFont: titleFont,
      titleSpacing: titleSpacing,
      picture: picture,
      decor: decor,
      tilt: tilt,
      upperTitle: upperTitle,
      titleGlow: titleGlow,
      textShadow: textShadow,
    );
  }
}

/// The drawings behind a look.
enum PresentDecor {
  none,

  /// Big soft Material shapes in the corners.
  shapes,

  /// Glowing color clouds and stars.
  aurora,

  /// A striped retro sun over the horizon.
  sun,

  /// Ruled paper with a margin and print marks.
  paper,

  /// A neon perspective floor under a starry sky.
  grid,

  /// Comic halftone dots.
  halftone,
}

/// The keys of one look's changes.
abstract final class LookCustom {
  static const background = 'background';
  static const text = 'text';
  static const accent = 'accent';

  /// A picture file name in the resources folder.
  static const wallpaper = 'wallpaper';
}

/// The presentation choices: the look in use, whether the info shows and
/// what was changed in each look ({look id: {LookCustom key: value}}).
class PresentPrefs {
  PresentPrefs(this.settings) {
    final j = settings.read()['Presentation'];
    if (j is! Map) return;
    if (j['look'] is String) look = j['look'] as String;
    if (j['info'] is bool) info = j['info'] as bool;
    final c = j['custom'];
    if (c is Map) {
      for (final e in c.entries) {
        if (e.value is! Map) continue;
        custom['${e.key}'] = {
          for (final v in (e.value as Map).entries)
            if (v.value is String) '${v.key}': v.value as String,
        };
      }
    }
  }

  final Settings settings;
  String look = 'theme';
  bool info = true;
  final Map<String, Map<String, String>> custom = {};

  Map<String, String> of(String lookId) => custom[lookId] ?? const {};

  /// Sets one change of a look; null puts the look's own value back.
  void setCustom(String lookId, String key, String? value) {
    final c = custom.putIfAbsent(lookId, () => {});
    value == null ? c.remove(key) : c[key] = value;
    if (c.isEmpty) custom.remove(lookId);
    save();
  }

  void reset(String lookId) {
    custom.remove(lookId);
    save();
  }

  void save() => settings.set('Presentation', {
    'look': look,
    'info': info,
    'custom': custom,
  });
}

List<PresentPreset> presentPresets(ColorScheme cs) => [
  PresentPreset(
    id: 'theme',
    decor: PresentDecor.shapes,
    name: tr('App theme'),
    base: cs.primaryContainer,
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [cs.primaryContainer, cs.tertiaryContainer],
    ),
    fg: cs.onPrimaryContainer,
    muted: cs.onPrimaryContainer.withValues(alpha: 0.7),
    accent: cs.primary,
    card: cs.surface,
    radius: 44,
  ),
  PresentPreset(
    id: 'aurora',
    decor: PresentDecor.aurora,
    name: tr('Aurora'),
    base: const Color(0xff0b1026),
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xff0b1026), Color(0xff3a1c71), Color(0xff0e7c7b)],
    ),
    fg: Colors.white,
    muted: Colors.white70,
    accent: const Color(0xff7cf5e0),
    card: Colors.white.withValues(alpha: 0.14),
    cardBorder: Border.all(color: Colors.white.withValues(alpha: 0.3)),
    glass: true,
  ),
  PresentPreset(
    id: 'sunset',
    decor: PresentDecor.sun,
    textShadow: true,
    name: tr('Sunset'),
    base: const Color(0xffff5f6d),
    gradient: const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xff5b2a86), Color(0xffff5f6d), Color(0xffffc371)],
    ),
    fg: Colors.white,
    muted: const Color(0xddffffff),
    accent: const Color(0xffffe29a),
    card: Colors.white,
    cardShadow: const [
      BoxShadow(
        color: Color(0x553b0a2a),
        blurRadius: 40,
        offset: Offset(0, 20),
      ),
    ],
    radius: 32,
  ),
  PresentPreset(
    id: 'paper',
    decor: PresentDecor.paper,
    name: tr('Paper'),
    base: const Color(0xfff4efe6),
    fg: const Color(0xff1b1b1b),
    muted: const Color(0xff6b6459),
    accent: const Color(0xffd7263d),
    card: Colors.white,
    cardBorder: Border.all(color: const Color(0xff1b1b1b), width: 2),
    radius: 0,
    titleFont: fontLight,
    titleSpacing: -1,
  ),
  PresentPreset(
    id: 'midnight',
    decor: PresentDecor.grid,
    titleGlow: true,
    name: tr('Midnight'),
    base: const Color(0xff05060a),
    gradient: const RadialGradient(
      radius: 1.1,
      colors: [Color(0xff1a1f3a), Color(0xff05060a)],
    ),
    fg: Colors.white,
    muted: const Color(0xff8a93b8),
    accent: const Color(0xff00e5ff),
    card: const Color(0xff0b0d14),
    cardBorder: Border.all(color: const Color(0xff00e5ff), width: 2),
    cardShadow: const [
      BoxShadow(color: Color(0x8000e5ff), blurRadius: 48, spreadRadius: 2),
    ],
    radius: 28,
  ),
  PresentPreset(
    id: 'pop',
    decor: PresentDecor.halftone,
    tilt: -0.035,
    upperTitle: true,
    name: tr('Pop'),
    base: const Color(0xffffe14d),
    fg: Colors.black,
    muted: const Color(0xcc000000),
    accent: const Color(0xffff3ea5),
    card: Colors.white,
    cardBorder: Border.all(color: Colors.black, width: 4),
    cardShadow: const [BoxShadow(color: Colors.black, offset: Offset(12, 12))],
    radius: 20,
    titleSpacing: 1,
  ),
  PresentPreset(
    id: 'photo',
    name: tr('Photo'),
    base: const Color(0xff202124),
    gradient: const LinearGradient(
      colors: [Color(0xff3c4043), Color(0xff202124)],
    ),
    fg: Colors.white,
    muted: Colors.white70,
    accent: Colors.white,
    card: Colors.white.withValues(alpha: 0.16),
    cardBorder: Border.all(color: Colors.white.withValues(alpha: 0.35)),
    glass: true,
    picture: true,
  ),
];

/// Opens the presentation of [entry] over the whole window.
Future<void> openPresentation(BuildContext context, QrEntry entry) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => PresentationPage(entry: entry),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );

class PresentationPage extends StatefulWidget {
  const PresentationPage({super.key, required this.entry});
  final QrEntry entry;

  @override
  State<PresentationPage> createState() => _PresentationPageState();
}

class _PresentationPageState extends State<PresentationPage> {
  late final PresentPrefs _prefs = PresentPrefs(
    AppScope.read(context).settings,
  );
  bool _controls = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _select(List<PresentPreset> presets, int i) => setState(() {
    _prefs.look = presets[i % presets.length].id;
    _prefs.save();
  });

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.of(context).library;
    final presets = [
      for (final p in presentPresets(context.cs)) p.customized(_prefs.of(p.id)),
    ];
    final index = presets.indexWhere((p) => p.id == _prefs.look);
    final selected = index < 0 ? 0 : index;
    final preset = presets[selected];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _select(presets, selected + 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _select(presets, selected - 1 + presets.length),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: ListenableBuilder(
            listenable: lib.backgrounds,
            builder: (context, _) {
              final wallpaper = _prefs.of(preset.id)[LookCustom.wallpaper];
              final picture = wallpaper != null
                  ? p.join(lib.backgrounds.paths.resourcesDir, wallpaper)
                  : preset.picture
                  ? lib.backgrounds.pathOf(widget.entry.id)
                  : null;
              return GestureDetector(
                key: const ValueKey('present-stage'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _controls = !_controls),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Backdrop(preset: preset, picture: picture),
                    SafeArea(
                      child: Padding(
                        // Room for the controls, so they never cover the QR.
                        padding: const EdgeInsets.fromLTRB(32, 72, 32, 120),
                        child: _Stage(
                          entry: widget.entry,
                          preset: preset,
                          showInfo: _prefs.info,
                        ),
                      ),
                    ),
                    _controlsLayer(context, presets, selected, picture),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _controlsLayer(
    BuildContext context,
    List<PresentPreset> presets,
    int selected,
    String? picture,
  ) {
    final preset = presets[selected];
    final info = _prefs.info;
    return IgnorePointer(
      ignoring: !_controls,
      child: AnimatedOpacity(
        opacity: _controls ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    _GlassButton(
                      key: const ValueKey('present-close'),
                      icon: Icons.close_rounded,
                      tooltip: tr('Close'),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    if (preset.picture &&
                        _prefs.of(preset.id)[LookCustom.wallpaper] == null)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _GlassButton(
                          key: const ValueKey('present-picture'),
                          icon: Icons.wallpaper_rounded,
                          label: picture == null
                              ? tr('Background image')
                              : null,
                          tooltip: tr('Background image'),
                          onPressed: () =>
                              showBackgroundPicker(context, widget.entry.id),
                        ),
                      ),
                    _GlassButton(
                      key: const ValueKey('present-customize'),
                      icon: Icons.tune_rounded,
                      tooltip: tr('Customize'),
                      onPressed: () => _customize(preset),
                    ),
                    const SizedBox(width: 8),
                    _GlassButton(
                      key: const ValueKey('present-info'),
                      icon: info
                          ? Icons.subtitles_off_rounded
                          : Icons.subtitles_rounded,
                      tooltip: info ? tr('Hide info') : tr('Show info'),
                      onPressed: () => setState(() {
                        _prefs.info = !info;
                        _prefs.save();
                      }),
                    ),
                  ],
                ),
                const Spacer(),
                _PresetStrip(
                  presets: presets,
                  selected: selected,
                  onSelect: (i) => _select(presets, i),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The sheet that changes the colors and wallpaper of [preset]. Changes
  /// show at once behind it.
  Future<void> _customize(PresentPreset preset) => showModalBottomSheet<void>(
    context: context,
    barrierColor: Colors.transparent,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        void set(String key, String? value) {
          _prefs.setCustom(preset.id, key, value);
          setSheet(() {});
          setState(() {});
        }

        return _CustomizeSheet(
          name: preset.name,
          custom: _prefs.of(preset.id),
          onSet: set,
          onReset: () {
            _prefs.reset(preset.id);
            setSheet(() {});
            setState(() {});
          },
        );
      },
    ),
  );
}

/// Colors offered for a look, before "any color".
const _palette = [
  Color(0xffffffff),
  Color(0xff000000),
  Color(0xfff4efe6),
  Color(0xff263238),
  Color(0xff1e88e5),
  Color(0xff00acc1),
  Color(0xff7cf5e0),
  Color(0xff43a047),
  Color(0xffffd54c),
  Color(0xffff9800),
  Color(0xffef5350),
  Color(0xffc2185b),
  Color(0xff9c27b0),
  Color(0xff5c6bc0),
];

class _CustomizeSheet extends StatelessWidget {
  const _CustomizeSheet({
    required this.name,
    required this.custom,
    required this.onSet,
    required this.onReset,
  });

  final String name;
  final Map<String, String> custom;
  final void Function(String key, String? value) onSet;
  final VoidCallback onReset;

  Future<void> _anyColor(BuildContext context, String key) async {
    var color = Color(parseColor(custom[key]) ?? 0xff1e88e5);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Custom color')),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: color,
            onColorChanged: (c) => color = c,
            enableAlpha: false,
            hexInputBar: true,
            pickerAreaHeightPercent: 0.7,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            key: const ValueKey('present-color-ok'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (ok == true) onSet(key, colorToSetting(color));
  }

  Widget _colorRow(BuildContext context, String key, String label) {
    final cs = context.cs;
    final current = parseColor(custom[key]);
    Widget dot({
      required Key key,
      required VoidCallback onTap,
      required bool on,
      Color? color,
      Widget? child,
      String? tooltip,
    }) => Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        key: key,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color ?? cs.surfaceContainerHighest,
            shape: BoxShape.circle,
            border: Border.all(
              color: on ? cs.primary : cs.outlineVariant,
              width: on ? 3 : 1,
            ),
          ),
          child: child,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(label, style: const TextStyle(fontFamily: fontBold)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 6,
            children: [
              dot(
                key: ValueKey('present-$key-default'),
                tooltip: tr('Default'),
                on: current == null,
                onTap: () => onSet(key, null),
                child: Icon(
                  Icons.format_color_reset_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
              ),
              for (final (i, c) in _palette.indexed)
                dot(
                  key: ValueKey('present-$key-$i'),
                  color: c,
                  on: current == c.toARGB32(),
                  onTap: () => onSet(key, colorToSetting(c)),
                ),
              dot(
                key: ValueKey('present-$key-any'),
                tooltip: tr('Custom color'),
                on:
                    current != null &&
                    !_palette.any((c) => c.toARGB32() == current),
                color:
                    current != null &&
                        !_palette.any((c) => c.toARGB32() == current)
                    ? Color(current)
                    : null,
                onTap: () => _anyColor(context, key),
                child: Icon(
                  Icons.colorize_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _wallpapers(BuildContext context) {
    final cs = context.cs;
    final bg = AppScope.read(context).library.backgrounds;
    final current = custom[LookCustom.wallpaper];
    Widget tile(Key key, bool on, VoidCallback onTap, Widget child) => Material(
      key: key,
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: on ? BorderSide(color: cs.primary, width: 3) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: 96, height: 64, child: child),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(tr('Wallpaper'), style: const TextStyle(fontFamily: fontBold)),
        SizedBox(
          height: 64,
          child: ListenableBuilder(
            listenable: bg,
            builder: (context, _) => ListView(
              scrollDirection: Axis.horizontal,
              children: [
                tile(
                  const ValueKey('present-wallpaper-none'),
                  current == null,
                  () => onSet(LookCustom.wallpaper, null),
                  Icon(Icons.hide_image_rounded, color: cs.onSurfaceVariant),
                ),
                const SizedBox(width: 6),
                tile(
                  const ValueKey('present-wallpaper-add'),
                  false,
                  () => showResourcePicker(
                    context,
                    title: tr('Wallpaper'),
                    current: () => current,
                    onPick: (name) => onSet(LookCustom.wallpaper, name),
                  ),
                  Icon(
                    Icons.add_photo_alternate_rounded,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                for (final f in bg.resources()) ...[
                  const SizedBox(width: 6),
                  tile(
                    ValueKey('present-wallpaper-${p.basename(f.path)}'),
                    current == p.basename(f.path),
                    () => onSet(LookCustom.wallpaper, p.basename(f.path)),
                    Image.file(
                      f,
                      fit: BoxFit.cover,
                      cacheWidth: 200,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.broken_image_rounded, color: cs.error),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Row(
            children: [
              Expanded(
                child: IconTitle(
                  Icons.tune_rounded,
                  '${tr('Customize')}: $name',
                ),
              ),
              if (custom.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('present-reset'),
                  onPressed: onReset,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(tr('Reset')),
                ),
            ],
          ),
          _wallpapers(context),
          _colorRow(context, LookCustom.background, tr('Background color')),
          _colorRow(context, LookCustom.text, tr('Text color')),
          _colorRow(context, LookCustom.accent, tr('Accent color')),
        ],
      ),
    );
  }
}

/// The preset's background over the whole screen.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.preset, this.picture});
  final PresentPreset preset;
  final String? picture;

  @override
  Widget build(BuildContext context) {
    final path = picture;
    final hasPicture = path != null && File(path).existsSync();
    final fill = DecoratedBox(
      decoration: BoxDecoration(color: preset.base, gradient: preset.gradient),
      child: hasPicture || preset.decor == PresentDecor.none
          ? null
          : CustomPaint(
              key: ValueKey('present-decor-${preset.decor.name}'),
              painter: _DecorPainter(preset),
              size: Size.infinite,
            ),
    );
    if (!hasPicture) return fill;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final width = (MediaQuery.sizeOf(context).longestSide * dpr).round();
    return Stack(
      fit: StackFit.expand,
      children: [
        fill,
        Image.file(
          File(path),
          key: const ValueKey('present-background'),
          fit: BoxFit.cover,
          cacheWidth: width.clamp(1, 4096),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        // Keeps the text readable on any picture: darkens it under light
        // text, lightens it under dark text.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors:
                  ThemeData.estimateBrightnessForColor(preset.fg) ==
                      Brightness.light
                  ? const [Color(0x33000000), Color(0x99000000)]
                  : const [Color(0x40ffffff), Color(0xaaffffff)],
            ),
          ),
        ),
      ],
    );
  }
}

/// The QR panel and the info, side by side on wide screens and stacked on
/// narrow ones.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.entry,
    required this.preset,
    required this.showInfo,
  });

  final QrEntry entry;
  final PresentPreset preset;
  final bool showInfo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        if (!showInfo) {
          return Center(
            child: _QrPanel(entry, preset, size: (w < h ? w : h) * 0.9),
          );
        }
        final wide = w > 700 && w > h * 1.1;
        if (wide) {
          final size = (h * 0.85).clamp(0.0, w * 0.45);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _QrPanel(entry, preset, size: size),
              const SizedBox(width: 64),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: _Info(entry, preset, large: true),
                ),
              ),
            ],
          );
        }
        final size = (w * 0.9).clamp(0.0, h * 0.48);
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _QrPanel(entry, preset, size: size),
                const SizedBox(height: 36),
                _Info(entry, preset, large: false),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QrPanel extends StatelessWidget {
  const _QrPanel(this.entry, this.preset, {required this.size});
  final QrEntry entry;
  final PresentPreset preset;
  final double size;

  @override
  Widget build(BuildContext context) {
    final pad = size * 0.08;
    final inner = size - pad * 2;
    final image = entry.ext.toLowerCase() == '.svg'
        ? SvgPicture.file(File(entry.path), fit: BoxFit.contain)
        : Image.file(
            File(entry.path),
            key: const ValueKey('present-qr'),
            width: inner,
            height: inner,
            // Decoded at the shown size, not the file's full size.
            cacheWidth: (inner * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(1, 4096),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) =>
                Icon(Icons.broken_image_rounded, color: preset.fg),
          );
    final radius = BorderRadius.circular(preset.radius);
    Widget panel = Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: preset.card,
        border: preset.cardBorder,
        borderRadius: radius,
        boxShadow: preset.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(preset.radius * 0.4),
        child: image,
      ),
    );
    if (preset.glass) {
      panel = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: panel,
        ),
      );
    }
    final onAccent = _onColor(preset.accent);
    final badge = Container(
      key: const ValueKey('present-badge'),
      padding: EdgeInsets.symmetric(
        horizontal: (size * 0.05).clamp(14.0, 26.0),
        vertical: (size * 0.018).clamp(6.0, 11.0),
      ),
      decoration: BoxDecoration(
        color: preset.accent,
        borderRadius: BorderRadius.circular(preset.radius == 0 ? 0 : 100),
        border: preset.cardBorder,
        boxShadow: [
          if (preset.titleGlow)
            BoxShadow(
              color: preset.accent.withValues(alpha: 0.6),
              blurRadius: 24,
            ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(
            Icons.qr_code_scanner_rounded,
            color: onAccent,
            size: (size * 0.04).clamp(14.0, 22.0),
          ),
          Text(
            tr('Scan me').toUpperCase(),
            style: TextStyle(
              fontFamily: fontBold,
              fontSize: (size * 0.032).clamp(11.0, 17.0),
              letterSpacing: 2,
              color: onAccent,
            ),
          ),
        ],
      ),
    );
    return Transform.rotate(
      angle: preset.tilt,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          panel,
          Positioned(bottom: -(size * 0.045).clamp(14.0, 24.0), child: badge),
        ],
      ),
    );
  }
}

/// Black or white, whichever reads on [c].
Color _onColor(Color c) =>
    ThemeData.estimateBrightnessForColor(c) == Brightness.dark
    ? Colors.white
    : Colors.black;

/// Draws a look's [PresentDecor] in its colors, so changed colors carry over.
class _DecorPainter extends CustomPainter {
  _DecorPainter(this.preset);
  final PresentPreset preset;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, m = size.shortestSide;
    final accent = preset.accent, fg = preset.fg;
    // Tall screens stack the QR over the text; drawings move out of its way.
    final tall = h > w;
    switch (preset.decor) {
      case PresentDecor.none:
        return;
      case PresentDecor.shapes:
        final shape = Paint()..color = accent.withValues(alpha: 0.13);
        canvas.drawPath(
          cookieShape.getOuterPath(
            Rect.fromCircle(
              center: Offset(w * 0.95, h * 0.08),
              radius: m * 0.4,
            ),
          ),
          shape,
        );
        canvas.drawCircle(
          Offset(w * 0.02, h * 0.98),
          m * 0.32,
          Paint()..color = fg.withValues(alpha: 0.07),
        );
        canvas.save();
        canvas.translate(w * 0.1, h * 0.2);
        canvas.rotate(-0.6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: m * 0.42,
              height: m * 0.13,
            ),
            Radius.circular(m),
          ),
          Paint()..color = accent.withValues(alpha: 0.1),
        );
        canvas.restore();
        canvas.drawCircle(
          Offset(w * 0.88, h * 0.86),
          m * 0.05,
          Paint()..color = accent.withValues(alpha: 0.25),
        );
      case PresentDecor.aurora:
        for (final (c, x, y, r) in [
          (const Color(0xff00e5c0), 0.12, 0.18, 0.65),
          (const Color(0xffff4fd8), 0.9, 0.25, 0.55),
          (const Color(0xff3d5afe), 0.55, 1.0, 0.75),
          (accent, 0.35, 0.55, 0.35),
        ]) {
          final center = Offset(w * x, h * y);
          final radius = m * r;
          canvas.drawCircle(
            center,
            radius,
            Paint()
              ..shader = RadialGradient(
                colors: [c.withValues(alpha: 0.42), c.withValues(alpha: 0)],
              ).createShader(Rect.fromCircle(center: center, radius: radius)),
          );
        }
        _stars(canvas, size, 90, h, Colors.white.withValues(alpha: 0.6));
      case PresentDecor.sun:
        // Behind the QR on tall screens, so the text stays on plain sky.
        // On wide screens it rises low, under the text.
        final center = Offset(w * 0.5, h * (tall ? 0.3 : 0.88));
        final r = m * (tall ? 0.62 : 0.5);
        final circle = Path()
          ..addOval(Rect.fromCircle(center: center, radius: r));
        final stripes = Path();
        for (var i = 0; i < 7; i++) {
          final y = center.dy - r * 0.35 + i * r * 0.15;
          stripes.addRect(Rect.fromLTWH(0, y, w, r * (0.025 + i * 0.014)));
        }
        canvas.drawPath(
          Path.combine(PathOperation.difference, circle, stripes),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                accent.withValues(alpha: 0.95),
                const Color(0xffff5f6d).withValues(alpha: 0.6),
              ],
            ).createShader(Rect.fromCircle(center: center, radius: r)),
        );
        // A soft glow around the sun and a dark horizon.
        canvas.drawCircle(
          center,
          r * 1.5,
          Paint()
            ..shader = RadialGradient(
              colors: [
                accent.withValues(alpha: 0.25),
                accent.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: center, radius: r * 1.5)),
        );
        final horizon = h * 0.84;
        canvas.drawRect(
          Rect.fromLTWH(0, horizon, w, h - horizon),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x553b0a2a), Color(0xaa2a0620)],
            ).createShader(Rect.fromLTWH(0, horizon, w, h - horizon)),
        );
      case PresentDecor.paper:
        final line = Paint()
          ..color = fg.withValues(alpha: 0.07)
          ..strokeWidth = 1;
        for (var y = 48.0; y < h; y += 34) {
          canvas.drawLine(Offset(0, y), Offset(w, y), line);
        }
        canvas.drawLine(
          Offset(w * 0.06, 0),
          Offset(w * 0.06, h),
          Paint()
            ..color = accent.withValues(alpha: 0.55)
            ..strokeWidth = 2,
        );
        final mark = Paint()
          ..color = fg.withValues(alpha: 0.45)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke;
        for (final c in [
          const Offset(36, 36),
          Offset(w - 36, 36),
          Offset(36, h - 36),
          Offset(w - 36, h - 36),
        ]) {
          canvas.drawCircle(c, 9, mark);
          canvas.drawLine(c.translate(-16, 0), c.translate(16, 0), mark);
          canvas.drawLine(c.translate(0, -16), c.translate(0, 16), mark);
        }
      case PresentDecor.grid:
        final horizon = h * 0.7;
        _stars(canvas, size, 70, horizon, Colors.white.withValues(alpha: 0.5));
        canvas.drawRect(
          Rect.fromLTWH(0, horizon - m * 0.15, w, m * 0.3),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                accent.withValues(alpha: 0),
                accent.withValues(alpha: 0.18),
                accent.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromLTWH(0, horizon - m * 0.15, w, m * 0.3)),
        );
        final floor = Rect.fromLTWH(0, horizon, w, h - horizon);
        final grid = Paint()
          ..strokeWidth = 1.4
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: 0.6),
            ],
          ).createShader(floor);
        canvas.save();
        canvas.clipRect(floor);
        final vanish = Offset(w / 2, horizon);
        for (var i = -24; i <= 24; i++) {
          canvas.drawLine(vanish, Offset(w / 2 + i * w * 0.09, h * 1.4), grid);
        }
        for (var t = 0.0; t <= 1; t += 0.07) {
          final y = horizon + (h - horizon) * t * t;
          canvas.drawLine(Offset(0, y), Offset(w, y), grid);
        }
        canvas.restore();
      case PresentDecor.halftone:
        final dot = Paint()..color = accent;
        for (final (corner, reach) in [
          (Offset(w, 0), m * 0.75),
          (Offset(0, h), m * 0.6),
        ]) {
          for (var y = 0.0; y <= h; y += 24) {
            for (var x = 0.0; x <= w; x += 24) {
              final d = (Offset(x, y) - corner).distance;
              if (d > reach) continue;
              canvas.drawCircle(Offset(x, y), 9 * (1 - d / reach), dot);
            }
          }
        }
        // A bold sticker ring.
        canvas.drawCircle(
          tall ? Offset(w * 0.9, h * 0.62) : Offset(w * 0.08, h * 0.16),
          m * 0.09,
          Paint()
            ..color = fg
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6,
        );
    }
  }

  /// Small fixed dots above [maxY]; the same every frame.
  void _stars(Canvas canvas, Size size, int count, double maxY, Color color) {
    final rnd = math.Random(7);
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * maxY),
        rnd.nextDouble() * 1.4 + 0.3,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DecorPainter old) =>
      old.preset.decor != preset.decor ||
      old.preset.accent != preset.accent ||
      old.preset.fg != preset.fg;
}

/// The name, the kind of content and its main fields.
class _Info extends StatelessWidget {
  const _Info(this.entry, this.preset, {required this.large});
  final QrEntry entry;
  final PresentPreset preset;
  final bool large;

  List<DetailRow> _rows() {
    try {
      return [
        for (final r in qrDetailRows(parseQrContent(entry.content)))
          if (r.value.trim().isNotEmpty) r,
      ].take(large ? 4 : 3).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    final align = large ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = large ? TextAlign.start : TextAlign.center;
    final onAccent = _onColor(preset.accent);
    final shadows = [
      if (preset.textShadow)
        const Shadow(color: Color(0x993b0a2a), blurRadius: 18),
    ];
    return Column(
      key: const ValueKey('present-info-block'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: preset.accent,
            shape: BoxShape.circle,
          ),
          child: Icon(
            kindIconOf(entry.content),
            color: onAccent,
            size: large ? 30 : 24,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          preset.upperTitle ? entry.id.toUpperCase() : entry.id,
          textAlign: textAlign,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            shadows: [
              if (preset.titleGlow)
                Shadow(color: preset.accent, blurRadius: 28),
              ...shadows,
            ],
            fontFamily: preset.titleFont,
            fontSize: large ? 56 : 36,
            height: 1.05,
            letterSpacing: preset.titleSpacing,
            color: preset.fg,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: 64,
          height: 6,
          decoration: BoxDecoration(
            color: preset.accent,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        for (final r in rows) ...[
          SizedBox(height: large ? 24 : 18),
          Text(
            r.label.toUpperCase(),
            textAlign: textAlign,
            style: TextStyle(
              fontSize: large ? 14 : 12,
              letterSpacing: 1.6,
              fontFamily: fontBold,
              color: preset.muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            r.value,
            textAlign: textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: large ? 26 : 20,
              color: preset.fg,
              shadows: shadows,
            ),
          ),
        ],
      ],
    );
  }
}

/// A round, frosted control that reads on every background.
class _GlassButton extends StatelessWidget {
  const _GlassButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.label,
  });

  final IconData icon;
  final String tooltip;
  final String? label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: Colors.black.withValues(alpha: 0.35),
            child: InkWell(
              onTap: onPressed,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: label == null ? 14 : 20,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Icon(icon, color: Colors.white),
                    if (label != null)
                      Text(label!, style: const TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The row of looks at the bottom, each drawn as a small swatch of itself.
class _PresetStrip extends StatelessWidget {
  const _PresetStrip({
    required this.presets,
    required this.selected,
    required this.onSelect,
  });

  final List<PresentPreset> presets;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(40),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          color: Colors.black.withValues(alpha: 0.35),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                for (final (i, p) in presets.indexed)
                  _swatch(i, p, i == selected),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _swatch(int i, PresentPreset p, bool on) {
    return Tooltip(
      message: p.name,
      child: InkWell(
        key: ValueKey('present-preset-$i'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => onSelect(i),
        child: SizedBox(
          width: 72,
          child: Column(
            spacing: 4,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: p.base,
                  gradient: p.gradient,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: on ? Colors.white : Colors.white24,
                    width: on ? 3 : 1,
                  ),
                ),
                child: Center(
                  child: p.picture
                      ? const Icon(
                          Icons.image_rounded,
                          size: 20,
                          color: Colors.white,
                        )
                      : Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: p.card.withValues(alpha: 1),
                            border: Border.all(color: p.accent, width: 2),
                            borderRadius: BorderRadius.circular(
                              p.radius == 0 ? 0 : 4,
                            ),
                          ),
                        ),
                ),
              ),
              Text(
                p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: on ? Colors.white : Colors.white70,
                  fontFamily: on ? fontBold : fontRegular,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
