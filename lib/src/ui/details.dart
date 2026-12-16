// The details of one QR: its image, actions (delete, export, share, pin),
// what it holds and technical facts.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../background.dart';
import '../i18n.dart';
import '../library.dart';
import '../qr_content.dart';
import '../qr_image.dart';
import '../storage.dart';
import 'backgrounds.dart';
import 'common.dart';
import 'detail_rows.dart';
import 'export.dart';
import 'inline_edit.dart';
import 'open_qr.dart';
import 'present.dart';
import 'tags.dart';

/// The QR image file, read again whenever the code is regenerated (the file
/// keeps its path, so a plain FileImage would stay cached).
class _QrFileImage extends FileImage {
  const _QrFileImage(super.file, this.version);
  final String version;

  @override
  bool operator ==(Object other) =>
      other is _QrFileImage &&
      other.file.path == file.path &&
      other.version == version;

  @override
  int get hashCode => Object.hash(file.path, version);
}

/// Opens the details in a full-screen sheet (phone layout).
Future<void> openDetailsSheet(BuildContext context, QrEntry entry) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // The details draw their own handle, so a background picture can cover
    // the whole sheet.
    showDragHandle: false,
    enableDrag: true,
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height,
      child: DetailsView(entry: entry, inSheet: true),
    ),
  );
}

class DetailsView extends StatelessWidget {
  const DetailsView({
    super.key,
    required this.entry,
    this.inSheet = false,
    this.onDeleted,
  });

  final QrEntry entry;
  final bool inSheet;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.of(context).library;
    return ListenableBuilder(
      listenable: Listenable.merge([lib, lib.backgrounds, lib.tags]),
      builder: (context, _) {
        if (!lib.entries.contains(entry)) {
          return const SizedBox.shrink();
        }
        return DetailsBackground(
          path: lib.backgrounds.pathOf(entry.id),
          builder: (context, error) => _DetailsBody(
            entry: entry,
            inSheet: inSheet,
            onDeleted: onDeleted,
            backgroundError: error,
          ),
        );
      },
    );
  }
}

class _DetailsBody extends StatelessWidget {
  const _DetailsBody({
    required this.entry,
    required this.inSheet,
    this.onDeleted,
    this.backgroundError,
  });

  final QrEntry entry;
  final bool inSheet;
  final VoidCallback? onDeleted;

  /// Why the background picture couldn't be shown, if it couldn't.
  final String? backgroundError;

  Library _lib(BuildContext context) => AppScope.read(context).library;

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Are you sure you want to delete this QR code?')),
        content: Text(
          tr(
            'This action cannot be undone.\nHowever, you can always generate a new QR code with the same URL.',
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel')),
          ),
          ElevatedButton.icon(
            key: const ValueKey('confirm-delete'),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete),
            label: Text(tr('Delete')),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.cs.error,
              foregroundColor: Colors.white,
              iconColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    _lib(context).delete(entry);
    if (inSheet && Navigator.canPop(context)) Navigator.pop(context);
    onDeleted?.call();
  }

  Future<void> _share(BuildContext context) async {
    if (!File(entry.path).existsSync()) {
      await showError(context, tr('QR file not found'));
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(entry.path)],
          text: tr('Shared via QuickeR: {name}', {'name': entry.displayName}),
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (ex) {
      if (context.mounted) {
        await showError(
          context,
          tr('Share not supported on this platform: {ex}', {'ex': ex}),
        );
      }
    }
  }

  /// Draws the code again with what was edited. Returns why it failed.
  Future<String?> _regenerate(
    BuildContext context, {
    String? content,
    String? fill,
    String? back,
  }) async {
    final lib = _lib(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await lib.regenerate(entry, content: content, fill: fill, back: back);
    } catch (e) {
      return tr('The QR code could not be regenerated: {e}', {'e': e});
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(tr('QR code updated.')), showCloseIcon: true),
      );
    return null;
  }

  Future<String?> _saveField(
    BuildContext context,
    DetailRow row,
    String value,
  ) async {
    final String content;
    try {
      content = editQrContent(
        entry.content,
        row.field,
        value,
        index: row.index,
      );
    } on QrEditException catch (e) {
      return e.message;
    }
    if (content == entry.content) return null;
    return _regenerate(context, content: content);
  }

  Future<String?> _saveRaw(BuildContext context, String value) async {
    if (value.trim().isEmpty) return tr('This field cannot be empty.');
    if (value == entry.content) return null;
    return _regenerate(context, content: value);
  }

  Future<String?> _saveColor(
    BuildContext context,
    String value, {
    required bool fill,
  }) async {
    final argb = parseColor(value);
    if (argb == null) return tr('Please enter a color like #1e88e5.');
    final hex = hexOf(argb);
    if (hex == (fill ? entry.fill : entry.back)) return null;
    return fill
        ? _regenerate(context, fill: hex)
        : _regenerate(context, back: hex);
  }

  Future<void> _editName(BuildContext context) async {
    final field = TextEditingController(text: entry.id);
    final lib = _lib(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final cs = ctx.cs;
        Future<void> save() async {
          final name = field.text;
          final problem = lib.renameProblem(entry, name);
          if (problem != null) {
            await showError(ctx, switch (problem) {
              RenameProblem.empty => tr('Tag name cannot be empty'),
              RenameProblem.unchanged => tr(
                'Please enter a different tag name',
              ),
              RenameProblem.invalidCharacters =>
                "${tr('The name contains invalid characters.')}"
                    " (\\ / : * \\ < > | ' \")",
              RenameProblem.taken => tr(
                'A QR with this tag name already exists',
              ),
            });
            return;
          }
          try {
            lib.rename(entry, name);
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            if (ctx.mounted) {
              await showError(ctx, tr('Failed to rename QR: {e}', {'e': e}));
            }
          }
        }

        return AlertDialog(
          title: Text(tr('Edit tag name')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(15, 5, 15, 5),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: TextField(
                  key: const ValueKey('rename-input'),
                  controller: field,
                  autofocus: true,
                  onSubmitted: (_) => save(),
                  decoration: InputDecoration(
                    labelText: tr('New tag name'),
                    hintText: tr('New tag name'),
                    border: InputBorder.none,
                  ),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 3,
                children: [
                  PrimaryButton(
                    key: const ValueKey('rename-save'),
                    label: tr('Save'),
                    icon: Icons.check_rounded,
                    radius: leftPill(),
                    onPressed: save,
                  ),
                  FilledIcon(
                    icon: Icons.close_rounded,
                    width: 45,
                    height: 50,
                    iconSize: 24,
                    padding: EdgeInsets.zero,
                    background: cs.surfaceContainerHighest,
                    shape: RoundedRectangleBorder(borderRadius: rightPill()),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _exportOptions(BuildContext context) async {
    final filename = TextEditingController(text: entry.id);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final cs = ctx.cs;
        return AlertDialog(
          title: Text(tr('Export Options')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Container(
                width: 330,
                padding: const EdgeInsets.fromLTRB(15, 5, 15, 5),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: TextField(
                  controller: filename,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: tr('Filename'),
                    hintText: tr('Enter filename here'),
                    border: InputBorder.none,
                  ),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 3,
                runSpacing: 3,
                children: [
                  PrimaryButton(
                    label: tr('Gallery'),
                    icon: Icons.image_rounded,
                    radius: leftPill(),
                    onPressed: () => Navigator.pop(ctx, 'gallery'),
                  ),
                  PrimaryButton(
                    label: tr('Folder'),
                    icon: Icons.folder_copy_rounded,
                    radius: BorderRadius.circular(13),
                    onPressed: () => Navigator.pop(ctx, 'folder'),
                  ),
                  PrimaryButton(
                    label: tr('.STL'),
                    icon: Icons.file_copy_rounded,
                    radius: rightPill(),
                    onPressed: () => Navigator.pop(ctx, 'stl'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (choice == null || !context.mounted) return;
    final name = filename.text;
    if (name.isEmpty) {
      await showMessage(
        context,
        tr('Filename required'),
        tr('Please enter a filename first'),
      );
      return;
    }
    switch (choice) {
      case 'gallery':
        await _exportToGallery(context, name);
      case 'folder':
        if (usesSaveDialog) {
          await _saveCopy(context, name, defaultBrowseDir());
          return;
        }
        final dir = await pickFolder(
          tr('Select folder to export QR'),
          defaultBrowseDir(),
        );
        if (dir != null && context.mounted) await _copyTo(context, dir, name);
      case 'stl':
        if (context.mounted) await _exportStl(context, name);
    }
  }

  Future<void> _exportToGallery(BuildContext context, String name) async {
    if (!File(entry.path).existsSync()) {
      await showError(context, tr('QR file not found in internal folder'));
      return;
    }
    if (!Platform.isAndroid) {
      await _copyTo(context, picturesFolder(), name);
      return;
    }
    final go = await confirm(
      context,
      title: tr('Save to gallery'),
      message: tr(
        "Android will now ask you where to save the image.\nChoose the 'Pictures', 'DCIM' or 'Camera' folder so it shows up in your gallery app.",
      ),
      confirmLabel: tr('Continue'),
    );
    if (!go || !context.mounted) return;
    await _saveCopy(context, name, picturesFolder());
  }

  /// Android: saves a copy through the system dialog.
  Future<void> _saveCopy(
    BuildContext context,
    String name,
    String initial,
  ) async {
    if (!File(entry.path).existsSync()) {
      await showError(context, tr('QR file not found in app data'));
      return;
    }
    try {
      final where = await saveWithDialog(
        fileName: '$name${entry.ext}',
        bytes: await File(entry.path).readAsBytes(),
        mimeType: mimeOf(entry.ext),
        title: tr('Select folder to export QR'),
        initialDirectory: initial,
      );
      if (where == null || !context.mounted) return;
      ProgressDialog(tr('Exporting QR...'))
        ..show(context)
        ..done(
          tr('Export Complete!'),
          tr('Success!'),
          detail: tr('QR exported to {folder_path}', {'folder_path': where}),
        );
    } catch (ex) {
      if (context.mounted) {
        ProgressDialog(tr('Exporting QR...'))
          ..show(context)
          ..failed(ex);
      }
    }
  }

  Future<void> _copyTo(BuildContext context, String folder, String name) async {
    if (!File(entry.path).existsSync()) {
      await showError(context, tr('QR file not found in app data'));
      return;
    }
    final dialog = ProgressDialog(tr('Exporting QR...'))..show(context);
    try {
      await File(entry.path).copy(p.join(folder, '$name${entry.ext}'));
      dialog.done(
        tr('Export Complete!'),
        tr('Success!'),
        detail: tr('QR exported to {folder_path}', {'folder_path': folder}),
      );
    } catch (ex) {
      dialog.failed(ex);
    }
  }

  Future<void> _exportStl(BuildContext context, String name) async {
    final invert = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Invert 3D model?')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Text(
                tr(
                  "By default, the dark squares of the QR are raised, thus the dark area protrudes.\nInvert this so the light modules are raised and the dark areas are indented instead?",
                ),
              ),
              SvgPicture.asset(
                'assets/images/qr-3d-protruding.svg',
                height: 190,
              ),
              SvgPicture.asset('assets/images/qr-3d-indented.svg', height: 190),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('No, keep as is')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Yes, invert')),
          ),
        ],
      ),
    );
    if (invert == null || !context.mounted) return;
    final file = name.endsWith('.stl') ? name : '$name.stl';
    final src = entry.path;
    if (usesSaveDialog) {
      final dialog = ProgressDialog(tr('Exporting STL...'))..show(context);
      try {
        final tmp = p.join(Directory.systemTemp.path, file);
        await background(() => StlBuilder(invert: invert).generate(src, tmp));
        final where = await saveWithDialog(
          fileName: file,
          bytes: await File(tmp).readAsBytes(),
          mimeType: mimeOf('.stl'),
          title: tr('Select folder to export STL'),
        );
        await File(tmp).delete();
        if (where == null) {
          if (context.mounted) Navigator.pop(context);
          return;
        }
        dialog.done(
          tr('STL Complete!'),
          tr('Success!'),
          detail: tr('STL exported to {destination_path}', {
            'destination_path': where,
          }),
        );
      } catch (ex) {
        dialog.failed(ex);
      }
      return;
    }
    final folder = await pickFolder(
      tr('Select folder to export STL'),
      defaultBrowseDir(),
    );
    if (folder == null || !context.mounted) return;
    final dialog = ProgressDialog(tr('Exporting STL...'))..show(context);
    final dest = p.join(folder, file);
    try {
      await background(() => StlBuilder(invert: invert).generate(src, dest));
      dialog.done(
        tr('STL Complete!'),
        tr('Success!'),
        detail: tr('STL exported to {destination_path}', {
          'destination_path': dest,
        }),
      );
    } catch (ex) {
      dialog.failed(ex);
    }
  }

  // -------------------------------------------------------------------------
  // Layout
  // -------------------------------------------------------------------------

  Widget _actions(BuildContext context, double width) {
    final cs = context.cs;
    final pinIcon = entry.pinned
        ? Icons.push_pin_rounded
        : Icons.push_pin_outlined;
    final export = PrimaryButton(
      key: const ValueKey('export-options'),
      label: tr('Export options'),
      icon: Icons.download,
      radius: leftPill(),
      onPressed: () => _exportOptions(context),
    );
    final open = canOpenQr(entry.content)
        ? FilledIcon(
            key: const ValueKey('open-qr'),
            icon: Icons.open_in_new_rounded,
            width: 45,
            height: 50,
            iconSize: 24,
            padding: EdgeInsets.zero,
            background: cs.primary,
            foreground: cs.onPrimary,
            tooltip: tr('Open'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
            onPressed: () => openQr(context, entry.content),
          )
        : null;
    final share = FilledIcon(
      icon: Icons.offline_share,
      width: 45,
      height: 50,
      iconSize: 24,
      padding: EdgeInsets.zero,
      background: cs.primary,
      foreground: cs.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: rightPill()),
      onPressed: () => _share(context),
    );
    if (width > 380) {
      // Never wrap: a split row strands one button; scale down instead.
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            FilledIcon(
              key: const ValueKey('delete-qr'),
              icon: Icons.delete_rounded,
              tooltip: tr('Delete'),
              background: cs.errorContainer,
              foreground: cs.onErrorContainer,
              onPressed: () => _delete(context),
            ),
            Padding(padding: const EdgeInsets.only(left: 15), child: export),
            ?open,
            Padding(padding: const EdgeInsets.only(right: 15), child: share),
            FilledIcon(
              key: const ValueKey('pin-qr'),
              icon: pinIcon,
              background: entry.pinned ? cs.tertiary : cs.tertiaryContainer,
              foreground: entry.pinned ? cs.onTertiary : cs.onTertiaryContainer,
              shape: entry.pinned
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    )
                  : null,
              onPressed: () => _lib(context).togglePin(entry),
            ),
          ],
        ),
      );
    }
    return Column(
      spacing: 20,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [export, ?open, share],
          ),
        ),
        Wrap(
          spacing: 5,
          children: [
            FilledIcon(
              key: const ValueKey('delete-qr'),
              icon: Icons.delete_rounded,
              padding: const EdgeInsets.fromLTRB(13, 10, 10, 10),
              shape: RoundedRectangleBorder(borderRadius: leftPill(50, 15)),
              onPressed: () => _delete(context),
            ),
            FilledIcon(
              key: const ValueKey('pin-qr'),
              icon: pinIcon,
              padding: const EdgeInsets.fromLTRB(10, 10, 13, 10),
              shape: RoundedRectangleBorder(borderRadius: rightPill(50, 15)),
              onPressed: () => _lib(context).togglePin(entry),
            ),
          ],
        ),
      ],
    );
  }

  Widget _contentRows(BuildContext context) {
    final note = Padding(
      padding: const EdgeInsets.fromLTRB(20, 15, 20, 0),
      child: Text(
        tr(
          'Tap the pencil of a field to change it. The QR code is generated again when you save.',
        ),
        style: TextStyle(fontSize: 15, color: context.cs.onSurfaceVariant),
      ),
    );
    try {
      var rows = qrDetailRows(parseQrContent(entry.content));
      if (rows.isEmpty) {
        rows = [
          DetailRow(
            Icons.text_fields_rounded,
            entry.content,
            tr('Content'),
            editor: RowEditor.none,
          ),
        ];
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          spacing: 10,
          children: [
            Column(
              spacing: 2,
              children: [
                for (var i = 0; i < rows.length; i++)
                  EditableTile(
                    key: ValueKey('row-${rows[i].field}-${rows[i].index}'),
                    row: rows[i],
                    radius: groupRadius(i, rows.length, 28, 6),
                    onSave: (v) => _saveField(context, rows[i], v),
                  ),
              ],
            ),
            note,
          ],
        ),
      );
    } catch (ex) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          spacing: 10,
          children: [
            EditableTile(
              row: DetailRow(
                Icons.text_fields_rounded,
                entry.content,
                tr('Failed to unpack, raw content shown'),
                field: 'raw',
                editor: RowEditor.multiline,
              ),
              radius: BorderRadius.circular(30),
              captionColor: context.cs.error,
              onSave: (v) => _saveRaw(context, v),
            ),
            InfoBanner(
              tr('Error: {exception}', {'exception': ex}),
              icon: Icons.error_outline_outlined,
              background: context.cs.error,
              foreground: Colors.white,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 15, 20, 0),
              child: Text(
                tr(
                  'If the QR was imported from a different source, it may have a different structure and thus diplay an error. If this is the case, you may ignore the error message. If not, please open a bug report issue on the GitHub repository.',
                ),
                style: TextStyle(
                  fontSize: 15,
                  color: context.cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }
  }

  Widget _infoBox(
    BuildContext context,
    IconData icon,
    String title,
    String value,
  ) {
    final cs = context.cs;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 5,
            children: [
              Icon(icon, color: cs.onSurface, size: 30),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 20,
                    color: cs.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              CopyButton(value),
            ],
          ),
          SelectableText(
            value,
            style: TextStyle(fontSize: 15, color: cs.onSurface),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final width = MediaQuery.sizeOf(context).width;
    final box = (width - 40).clamp(0.0, 290.0);
    final imageSize = (box - 40).clamp(0.0, 290.0);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final isSvg = entry.ext.toLowerCase() == '.svg';
    final details = SingleChildScrollView(
      padding: EdgeInsets.only(top: inSheet ? 0 : 20),
      child: Column(
        spacing: 10,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                FilledIcon(
                  key: const ValueKey('set-background'),
                  icon: Icons.wallpaper_rounded,
                  iconSize: 20,
                  tooltip: tr('Background image'),
                  onPressed: () => showBackgroundPicker(context, entry.id),
                ),
                Expanded(
                  child: Text(
                    entry.id,
                    key: const ValueKey('details-title'),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      fontFamily: fontBold,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                FilledIcon(
                  key: const ValueKey('present-qr'),
                  icon: Icons.slideshow_rounded,
                  iconSize: 20,
                  tooltip: tr('Present'),
                  onPressed: () => openPresentation(context, entry),
                ),
                const SizedBox(width: 4),
                FilledIcon(
                  key: const ValueKey('edit-name'),
                  icon: Icons.edit_rounded,
                  iconSize: 20,
                  tooltip: tr('Edit'),
                  onPressed: () => _editName(context),
                ),
              ],
            ),
          ),
          if (backgroundError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: InfoBanner(
                  tr("The background image couldn't be loaded: {e}", {
                    'e': backgroundError,
                  }),
                  key: const ValueKey('background-error'),
                  icon: Icons.error_outline_outlined,
                  background: context.cs.error,
                  foreground: Colors.white,
                ),
              ),
            ),
          Container(
            width: box,
            height: box,
            margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(44),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: isSvg
                  ? SvgPicture.file(File(entry.path), fit: BoxFit.contain)
                  : Image(
                      key: const ValueKey('details-image'),
                      image: ResizeImage.resizeIfNeeded(
                        (imageSize * dpr).round().clamp(1, 4096),
                        null,
                        _QrFileImage(
                          File(entry.path),
                          '${entry.size}:${entry.content.hashCode}:'
                          '${entry.fill}${entry.back}',
                        ),
                      ),
                      width: imageSize,
                      height: imageSize,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      frameBuilder: fadeInFrame,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_rounded),
                    ),
            ),
          ),
          _actions(context, width),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 2,
              runSpacing: 2,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: leftPill(50, 8),
                  ),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Icon(
                        Icons.calendar_month_rounded,
                        color: cs.onSecondaryContainer,
                        size: 20,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          tr('Creation date'),
                          style: TextStyle(
                            fontSize: 15,
                            color: cs.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        entry.dateTimeLabel,
                        style: TextStyle(
                          fontSize: 15,
                          color: cs.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: cs.tertiaryContainer,
                    borderRadius: rightPill(50, 8),
                  ),
                  child: Text(
                    entry.sizeLabel,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: cs.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Center(
              child: Container(
                key: const ValueKey('details-tags'),
                constraints: const BoxConstraints(maxWidth: 600),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    IconTitle(Icons.label_rounded, tr('Tags')),
                    TagPicker(
                      selected: _lib(context).tags.of(entry.id),
                      onChanged: (t) => _lib(context).tags.setFor(entry.id, t),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _contentRows(context),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Section(
              title: IconTitle(Icons.info_rounded, tr('QR technical details')),
              childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    const HairLine(
                      margin: EdgeInsets.symmetric(horizontal: 10),
                    ),
                    EditableTile(
                      key: const ValueKey('row-raw'),
                      row: DetailRow(
                        Icons.code_rounded,
                        entry.content,
                        tr('Raw data'),
                        field: 'raw',
                        editor: RowEditor.multiline,
                      ),
                      background: cs.surfaceContainerLow,
                      onSave: (v) => _saveRaw(context, v),
                    ),
                    _infoBox(
                      context,
                      Icons.folder_rounded,
                      tr('Internal path'),
                      entry.path,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Section(
              title: IconTitle(Icons.color_lens_rounded, tr('Color scheme')),
              children: [
                const HairLine(margin: EdgeInsets.only(bottom: 5)),
                for (final (fill, label, value) in [
                  (true, tr('Primary:'), entry.fill),
                  (false, tr('Background:'), entry.back),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: EditableTile(
                      key: ValueKey('row-${fill ? 'fill' : 'back'}'),
                      row: DetailRow(
                        Icons.circle,
                        value.isNotEmpty ? value : tr('Unknown'),
                        label,
                        field: fill ? 'fill' : 'back',
                        editValue: value,
                        hint: '#1e88e5',
                      ),
                      background: cs.surfaceContainerLow,
                      leading: Container(
                        width: 40,
                        height: 40,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Color(parseColor(value) ?? 0x00000000),
                          shape: BoxShape.circle,
                          border: Border.all(color: cs.outlineVariant),
                        ),
                      ),
                      onSave: (v) => _saveColor(context, v, fill: fill),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 50),
        ],
      ),
    );
    if (!inSheet) return details;
    return Column(
      children: [
        // Same size and color as the sheet's own drag handle.
        SizedBox(
          height: 48,
          child: Center(
            child: Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: cs.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
        Expanded(child: details),
      ],
    );
  }
}
