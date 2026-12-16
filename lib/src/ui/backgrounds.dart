// The background picture behind the QR details, and the picker that chooses
// it from the resources folder or adds a new one from the files.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../app_state.dart';
import '../backgrounds.dart';
import '../i18n.dart';
import '../storage.dart';
import 'common.dart';

/// Paints the picture at [path] under everything [builder] returns, over
/// the whole area. [builder] gets the reason when the picture can't load.
class DetailsBackground extends StatefulWidget {
  const DetailsBackground({
    super.key,
    required this.path,
    required this.builder,
  });

  final String? path;
  final Widget Function(BuildContext context, String? error) builder;

  @override
  State<DetailsBackground> createState() => _DetailsBackgroundState();
}

class _DetailsBackgroundState extends State<DetailsBackground> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _image;
  String? _error;
  String? _resolved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(DetailsBackground old) {
    super.didUpdateWidget(old);
    _resolve();
  }

  void _resolve() {
    final path = widget.path;
    // A failed picture is tried again, it may have been added back since.
    if (path == _resolved && _error == null) return;
    _stop();
    _resolved = path;
    _error = null;
    if (path == null) return;
    final file = File(path);
    if (!file.existsSync()) {
      _error = tr('Background image not found: {path}', {'path': path});
      return;
    }
    // Decoded at about the screen size, not the photo's full size.
    final screen = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final width = (screen.longestSide * dpr).round().clamp(1, 4096);
    final provider = ResizeImage.resizeIfNeeded(width, null, FileImage(file));
    _listener = ImageStreamListener(
      (info, _) {
        if (!mounted) {
          info.dispose();
          return;
        }
        setState(() {
          _image?.dispose();
          _image = info;
        });
      },
      onError: (error, _) {
        if (mounted) setState(() => _error = '$error');
      },
    );
    _stream = provider.resolve(createLocalImageConfiguration(context))
      ..addListener(_listener!);
  }

  void _stop() {
    if (_listener != null) _stream?.removeListener(_listener!);
    _stream = null;
    _listener = null;
    _image?.dispose();
    _image = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _error == null ? _image : null;
    final child = widget.builder(context, _error);
    if (image == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        RawImage(
          key: const ValueKey('details-background'),
          image: image.image,
          scale: image.scale,
          fit: BoxFit.cover,
        ),
        // Keeps the text on the picture readable.
        ColoredBox(color: context.cs.surface.withValues(alpha: 0.45)),
        child,
      ],
    );
  }
}

/// Lets the user pick the background of [qrId]: a picture already in the
/// resources folder, a new one from the files, or none.
Future<void> showBackgroundPicker(BuildContext context, String qrId) {
  final bg = AppScope.read(context).library.backgrounds;
  return showResourcePicker(
    context,
    current: () => bg.nameOf(qrId),
    onPick: (name) => bg.set(qrId, name),
  );
}

/// Lets the user pick a picture from the resources folder (or add one from
/// the files), or none. [current] is the resource file name in use.
Future<void> showResourcePicker(
  BuildContext context, {
  required String? Function() current,
  required ValueChanged<String?> onPick,
  String? title,
}) => showDialog<void>(
  context: context,
  builder: (_) => _BackgroundPicker(
    current: current,
    onPick: onPick,
    title: title,
    backgrounds: AppScope.read(context).library.backgrounds,
  ),
);

class _BackgroundPicker extends StatefulWidget {
  const _BackgroundPicker({
    required this.current,
    required this.onPick,
    required this.backgrounds,
    this.title,
  });
  final String? Function() current;
  final ValueChanged<String?> onPick;
  final String? title;
  final Backgrounds backgrounds;

  @override
  State<_BackgroundPicker> createState() => _BackgroundPickerState();
}

class _BackgroundPickerState extends State<_BackgroundPicker> {
  final _search = TextEditingController();

  /// Grid or rows; kept while the app runs.
  static bool _grid = true;

  Backgrounds get _bg => widget.backgrounds;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _use(String? name) {
    widget.onPick(name);
    Navigator.pop(context);
  }

  Future<void> _addFromFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [for (final e in backgroundFiletypes) e.substring(1)],
      initialDirectory: picturesFolder(),
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    if (!isBackgroundFile(path)) {
      await showError(context, tr('Unsupported file type.'));
      return;
    }
    try {
      // Refuse files the app couldn't show, before copying them.
      final codec = await ui.instantiateImageCodec(
        await File(path).readAsBytes(),
        targetWidth: 32,
      );
      codec.dispose();
    } catch (ex) {
      if (mounted) {
        await showError(
          context,
          tr("The background image couldn't be loaded: {e}", {'e': ex}),
        );
      }
      return;
    }
    if (!mounted) return;
    try {
      _use(_bg.addResource(path));
    } catch (ex) {
      if (mounted) {
        await showError(context, tr('Error: {exception}', {'exception': ex}));
      }
    }
  }

  Widget _thumb(File f, double size) => Image.file(
    f,
    width: size,
    height: size,
    fit: BoxFit.cover,
    cacheWidth: 256,
    errorBuilder: (context, _, _) => Tooltip(
      message: tr("This image can't be loaded"),
      child: Container(
        width: size,
        height: size,
        color: context.cs.errorContainer,
        child: Icon(
          Icons.broken_image_rounded,
          key: const ValueKey('background-broken'),
          color: context.cs.error,
        ),
      ),
    ),
  );

  Widget _results(List<File> files) {
    final cs = context.cs;
    if (files.isEmpty) {
      return Center(
        child: Text(
          _search.text.trim().isEmpty
              ? tr('No images yet. Add one from your files.')
              : tr('No images match your search.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.cs.onSurfaceVariant),
        ),
      );
    }
    final current = widget.current();
    Widget item(File f, Widget child) {
      final name = p.basename(f.path);
      final selected = name == current;
      return Material(
        key: ValueKey('background-$name'),
        color: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: selected
              ? BorderSide(color: cs.primary, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: () => _use(name), child: child),
      );
    }

    if (_grid) {
      return GridView.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 120,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: files.length,
        itemBuilder: (_, i) => item(
          files[i],
          Tooltip(
            message: p.basename(files[i].path),
            child: _thumb(files[i], 120),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: files.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (_, i) => item(
        files[i],
        Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            spacing: 12,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: _thumb(files[i], 56),
              ),
              Expanded(
                child: Text(
                  p.basename(files[i].path),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final hasBackground = widget.current() != null;
    return AlertDialog(
      title: Text(widget.title ?? tr('Background image')),
      content: SizedBox(
        width: 440,
        height: 380,
        child: ListenableBuilder(
          listenable: _bg,
          builder: (context, _) => Column(
            spacing: 10,
            children: [
              Row(
                spacing: 5,
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: TextField(
                        key: const ValueKey('background-search'),
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          icon: const Icon(Icons.search_rounded),
                          hintText: tr('Search images'),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                  FilledIcon(
                    key: const ValueKey('background-layout'),
                    icon: _grid
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded,
                    tooltip: _grid ? tr('Show as rows') : tr('Show as grid'),
                    onPressed: () => setState(() => _grid = !_grid),
                  ),
                ],
              ),
              Expanded(child: _results(_bg.resources(_search.text))),
            ],
          ),
        ),
      ),
      actions: [
        if (hasBackground)
          TextButton.icon(
            key: const ValueKey('background-remove'),
            onPressed: () => _use(null),
            icon: const Icon(Icons.hide_image_rounded),
            label: Text(tr('Remove background')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Close')),
        ),
        PrimaryButton(
          key: const ValueKey('background-add'),
          label: tr('Add image'),
          icon: Icons.add_photo_alternate_rounded,
          height: 45,
          onPressed: _addFromFiles,
        ),
      ],
    );
  }
}
