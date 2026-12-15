// Shared building blocks that reproduce the look of the Flet controls the
// original app was made of.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n.dart';

const fontRegular = 'MaterialRounded';
const fontBold = 'MaterialRoundedBold';
const fontLight = 'MaterialRoundedLight';

/// Breakpoint between the phone layout (details in a sheet) and the desktop
/// layout (details next to the list).
const wideLayoutWidth = 1050.0;

extension Scheme on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
}

/// Pill corners: rounder on one side, used by joined button groups.
BorderRadius leftPill([double big = 50, double small = 25]) =>
    BorderRadius.only(
      topLeft: Radius.circular(big),
      bottomLeft: Radius.circular(big),
      topRight: Radius.circular(small),
      bottomRight: Radius.circular(small),
    );

BorderRadius rightPill([double big = 50, double small = 25]) =>
    BorderRadius.only(
      topLeft: Radius.circular(small),
      bottomLeft: Radius.circular(small),
      topRight: Radius.circular(big),
      bottomRight: Radius.circular(big),
    );

BorderRadius vRadius(double top, double bottom) => BorderRadius.only(
  topLeft: Radius.circular(top),
  topRight: Radius.circular(top),
  bottomLeft: Radius.circular(bottom),
  bottomRight: Radius.circular(bottom),
);

/// Corners of item [i] of [n] in an expressive grouped list: the group is
/// one big rounded shape, cut into rows with small inner corners.
BorderRadius groupRadius(int i, int n, [double outer = 24, double inner = 6]) =>
    vRadius(i == 0 ? outer : inner, i == n - 1 ? outer : inner);

/// The soft "cookie" shape of the expressive shape set, for icon badges.
const cookieShape = StarBorder(
  points: 9,
  innerRadiusRatio: 0.82,
  pointRounding: 0.55,
  valleyRounding: 0.45,
);

/// A tonal icon inside a [shape] (the cookie by default).
class ShapedIcon extends StatelessWidget {
  const ShapedIcon(
    this.icon, {
    super.key,
    this.size = 40,
    this.shape = cookieShape,
    this.background,
    this.foreground,
    this.child,
  });
  final IconData icon;
  final double size;
  final ShapeBorder shape;
  final Color? background;
  final Color? foreground;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final fg = foreground ?? cs.onPrimaryContainer;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: background ?? cs.primaryContainer,
        shape: shape,
      ),
      child: IconTheme(
        data: IconThemeData(color: fg, size: size * 0.5),
        child: SizedBox.square(
          dimension: size * 0.5,
          child: child ?? Icon(icon, color: fg, size: size * 0.5),
        ),
      ),
    );
  }
}

/// The filled primary button used across the app (Save QR, Export...).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.radius,
    this.height = 50,
    this.background,
    this.foreground,
    this.fontSize = 16,
    this.padding,
    this.overlay,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final BorderRadius? radius;
  final double? height;
  final Color? background;
  final Color? foreground;
  final double? fontSize;
  final EdgeInsetsGeometry? padding;
  final Color? overlay;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final style = ElevatedButton.styleFrom(
      elevation: 0,
      backgroundColor: background ?? cs.primary,
      foregroundColor: foreground ?? cs.onPrimary,
      iconColor: foreground ?? cs.onPrimary,
      overlayColor: overlay ?? cs.onPrimary,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 24),
      shape: radius == null
          ? const StadiumBorder()
          : RoundedRectangleBorder(borderRadius: radius!),
    );
    final text = Text(
      label,
      style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
    );
    final button = icon == null
        ? ElevatedButton(onPressed: onPressed, style: style, child: text)
        : ElevatedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            label: text,
          );
    return height == null ? button : SizedBox(height: height, child: button);
  }
}

/// An IconButton with a filled background (Flet's IconButton with style).
class FilledIcon extends StatelessWidget {
  const FilledIcon({
    super.key,
    required this.icon,
    this.onPressed,
    this.background,
    this.foreground,
    this.iconSize = 20,
    this.padding = const EdgeInsets.all(10),
    this.shape,
    this.width,
    this.height,
    this.tooltip,
    this.child,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? background;
  final Color? foreground;
  final double iconSize;
  final EdgeInsetsGeometry padding;
  final OutlinedBorder? shape;
  final double? width;
  final double? height;
  final String? tooltip;

  /// Replaces the icon (used for the GitHub logo image).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final bg = background ?? cs.surfaceContainerHighest;
    final fg = foreground ?? cs.onSurfaceVariant;
    final btn = IconButton(
      onPressed: onPressed ?? () {},
      tooltip: tooltip,
      icon: child ?? Icon(icon),
      iconSize: iconSize,
      style: IconButton.styleFrom(
        backgroundColor: bg,
        disabledBackgroundColor: bg,
        foregroundColor: fg,
        disabledForegroundColor: fg,
        padding: padding,
        shape: shape ?? const CircleBorder(),
      ),
    );
    if (width == null && height == null) return btn;
    return SizedBox(width: width, height: height, child: btn);
  }
}

/// The round icon badge at the start of settings rows and detail rows.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.child});
  final IconData icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(2),
      child: ShapedIcon(icon, size: 44, child: child),
    );
  }
}

/// Title + grey caption, the text block of settings and detail rows.
class TitleCaption extends StatelessWidget {
  const TitleCaption(this.title, this.caption, {super.key, this.captionColor});
  final String title;
  final String caption;
  final Color? captionColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            color: context.cs.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          caption,
          style: TextStyle(
            fontSize: 14,
            color: captionColor ?? context.cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The rounded info banner (secondary container, info icon, text).
class InfoBanner extends StatelessWidget {
  const InfoBanner(
    this.text, {
    super.key,
    this.icon = Icons.info_outline_rounded,
    this.background,
    this.foreground,
    this.radius,
    this.margin = const EdgeInsets.only(top: 5, bottom: 5),
  });

  final String text;
  final IconData icon;
  final Color? background;
  final Color? foreground;
  final BorderRadius? radius;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final fg = foreground ?? context.cs.onSecondaryContainer;
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: background ?? context.cs.secondaryContainer,
        borderRadius: radius ?? BorderRadius.circular(24),
      ),
      child: Row(
        spacing: 14,
        children: [
          Icon(icon, color: fg),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 16, color: fg)),
          ),
        ],
      ),
    );
  }
}

/// An ExpansionTile styled like the Flet ones: filled, rounded, no borders.
class Section extends StatelessWidget {
  const Section({
    super.key,
    required this.title,
    required this.children,
    this.radius,
    this.initiallyExpanded = false,
    this.tilePadding = const EdgeInsets.fromLTRB(20, 10, 20, 10),
    this.childrenPadding = const EdgeInsets.fromLTRB(20, 0, 20, 20),
    this.background,
    this.width = 600,
    this.controller,
  });

  final Widget title;
  final List<Widget> children;
  final BorderRadius? radius;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry tilePadding;
  final EdgeInsetsGeometry childrenPadding;
  final Color? background;
  final double? width;
  final ExpansibleController? controller;

  @override
  Widget build(BuildContext context) {
    final bg = background ?? context.cs.surfaceContainer;
    final shape = RoundedRectangleBorder(
      borderRadius: radius ?? BorderRadius.circular(24),
    );
    final tile = Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        controller: controller,
        initiallyExpanded: initiallyExpanded,
        backgroundColor: bg,
        collapsedBackgroundColor: bg,
        shape: shape,
        collapsedShape: shape,
        clipBehavior: Clip.antiAlias,
        tilePadding: tilePadding,
        childrenPadding: childrenPadding,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: title,
        children: children,
      ),
    );
    if (width == null) return tile;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width!),
        child: tile,
      ),
    );
  }
}

/// A Section title row: icon + text.
class IconTitle extends StatelessWidget {
  const IconTitle(this.icon, this.text, {super.key, this.size = 16});
  final IconData icon;
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      Icon(icon),
      Flexible(
        child: Text(text, style: TextStyle(fontSize: size)),
      ),
    ],
  );
}

/// The thin line Flet drew with a 0.2 px high container.
class HairLine extends StatelessWidget {
  const HairLine({super.key, this.margin = EdgeInsets.zero, this.color});
  final EdgeInsetsGeometry margin;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    height: 0.5,
    color: color ?? context.cs.outlineVariant,
  );
}

/// A copy button that shows a check mark for two seconds.
class CopyButton extends StatefulWidget {
  const CopyButton(this.text, {super.key, this.small = false});
  final String text;
  final bool small;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: widget.small ? 15 : 25,
      visualDensity: widget.small ? VisualDensity.compact : null,
      icon: Icon(_copied ? Icons.check_rounded : Icons.content_copy_rounded),
      onPressed: () async {
        setState(() => _copied = true);
        await Clipboard.setData(ClipboardData(text: widget.text));
        _timer?.cancel();
        _timer = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _copied = false);
        });
      },
    );
  }
}

Future<void> openUrl(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), showCloseIcon: true));
}

/// A simple dialog with a title, a message and an OK button.
Future<void> showMessage(BuildContext context, String title, String message) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actionsAlignment: MainAxisAlignment.end,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('OK')),
          ),
        ],
      ),
    );

Future<void> showError(BuildContext context, String message) =>
    showMessage(context, tr('Error'), message);

/// Asks a yes/no question; true when the user picks [confirm].
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsAlignment: MainAxisAlignment.end,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel ?? tr('Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

enum ProgressOutcome { running, success, warning, error }

class ProgressState {
  const ProgressState(
    this.title,
    this.outcome, [
    this.message = '',
    this.detail = '',
  ]);
  final String title;
  final ProgressOutcome outcome;
  final String message;
  final String detail;
}

/// The "please hang tight" dialog that turns into a success or error
/// message when the work is done.
class ProgressDialog {
  ProgressDialog(String title)
    : state = ValueNotifier(ProgressState(title, ProgressOutcome.running));

  final ValueNotifier<ProgressState> state;

  void show(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ValueListenableBuilder<ProgressState>(
        valueListenable: state,
        builder: (ctx, s, _) => PopScope(
          canPop: s.outcome != ProgressOutcome.running,
          child: _ProgressDialogView(s),
        ),
      ),
    );
  }

  void done(
    String title,
    String message, {
    String detail = '',
    ProgressOutcome outcome = ProgressOutcome.success,
  }) => state.value = ProgressState(title, outcome, message, detail);

  void failed(Object error) => state.value = ProgressState(
    tr('Error'),
    ProgressOutcome.error,
    tr('Error: {exception}', {'exception': error}),
  );
}

class _ProgressDialogView extends StatelessWidget {
  const _ProgressDialogView(this.s);
  final ProgressState s;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final running = s.outcome == ProgressOutcome.running;
    Widget badge(IconData icon, Color bg, Color fg) =>
        ShapedIcon(icon, size: 56, background: bg, foreground: fg);
    final children = switch (s.outcome) {
      ProgressOutcome.running => [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            tr(
              "Please hang tight, it may take a few seconds.\nDon't close the app.",
            ),
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
          ),
        ),
        const CircularProgressIndicator(),
      ],
      ProgressOutcome.success => [
        badge(Icons.check_rounded, cs.primaryContainer, cs.onPrimaryContainer),
        Text(s.message, style: TextStyle(fontSize: 16, color: cs.primary)),
        if (s.detail.isNotEmpty)
          Text(
            s.detail,
            style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
          ),
      ],
      ProgressOutcome.warning => [
        badge(
          Icons.warning_rounded,
          cs.tertiaryContainer,
          cs.onTertiaryContainer,
        ),
        Text(s.message, style: TextStyle(fontSize: 16, color: cs.primary)),
      ],
      ProgressOutcome.error => [
        badge(Icons.close_rounded, cs.errorContainer, cs.onErrorContainer),
        Text(s.message, style: TextStyle(fontSize: 16, color: cs.error)),
      ],
    };
    return AlertDialog(
      title: Text(s.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: children,
        ),
      ),
      actions: [
        if (!running)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Close')),
          ),
      ],
    );
  }
}

/// Image.frameBuilder that fades an image in once its first frame is ready.
/// Synchronously available images (already decoded) show at once.
Widget fadeInFrame(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) {
  if (wasSynchronouslyLoaded) return child;
  return AnimatedOpacity(
    opacity: frame == null ? 0 : 1,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
    child: child,
  );
}
