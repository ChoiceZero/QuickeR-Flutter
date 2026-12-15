// Scanning a QR: with the camera where there is one to use (Android, iOS,
// macOS), from an image everywhere. What was read is shown before anything
// happens to it: it can be opened, edited, copied or saved to the library.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path/path.dart' as p;

import '../app_state.dart';
import '../background.dart';
import '../i18n.dart';
import '../library.dart';
import '../qr_content.dart';
import '../qr_image.dart';
import '../storage.dart';
import 'common.dart';
import 'detail_rows.dart';
import 'inline_edit.dart';
import 'open_qr.dart';

/// Stands in for the camera and the file picker in tests.
@visibleForTesting
Future<String?> Function(BuildContext context)? debugScanOverride;

/// Platforms where mobile_scanner can use a camera.
bool get cameraScanSupported =>
    Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

/// Reads a QR with the camera, or from an image where there is no camera
/// support. Null when nothing was read.
Future<String?> scanQr(BuildContext context) async {
  final override = debugScanOverride;
  if (override != null) return override(context);
  if (cameraScanSupported) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const ScannerPage(),
      ),
    );
  }
  return scanImageFile(context);
}

/// Reads the QR in an image the user picks. Says so when there is none.
Future<String?> scanImageFile(BuildContext context) async {
  final lib = AppScope.read(context).library;
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: [for (final e in acceptedFiletypes) e.substring(1)],
  );
  final path = files.isEmpty ? null : files.first.path;
  if (path == null || !context.mounted) return null;
  var content = '';
  try {
    var bytes = await File(path).readAsBytes();
    if (p.extension(path).toLowerCase() == '.svg') {
      bytes = await lib.svgRasterizer?.call(bytes) ?? Uint8List(0);
    }
    content = await background(() => decodeQrBytes(bytes));
  } catch (_) {}
  if (content.isEmpty && context.mounted) {
    await showError(context, tr('No QR code was found in this image.'));
  }
  return content.isEmpty ? null : content;
}

/// Scans a code and shows what it holds. [onSaved] gets the library entry
/// when the code is saved.
Future<void> scanAndShow(
  BuildContext context, {
  required void Function(QrEntry entry) onSaved,
}) async {
  final content = await scanQr(context);
  if (content == null || content.isEmpty || !context.mounted) return;
  final entry = await showModalBottomSheet<QrEntry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ScanResultSheet(content: content),
  );
  if (entry != null && context.mounted) onSaved(entry);
}

/// The camera view, with a frame to aim at, the torch and a way to read an
/// image instead. Pops with what it read.
class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish(String value) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.pop(context, value);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.isNotEmpty) return _finish(v);
    }
  }

  Future<void> _fromImage() async {
    final v = await scanImageFile(context);
    if (v != null) _finish(v);
  }

  Widget _error(BuildContext context, MobileScannerException e) {
    final denied = e.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 20,
            children: [
              const Icon(
                Icons.no_photography_rounded,
                color: Colors.white,
                size: 60,
              ),
              Text(
                denied
                    ? tr(
                        'QuickeR needs the camera to scan codes. Allow it in the system settings, or scan an image instead.',
                      )
                    : tr('The camera could not be started: {e}', {
                        'e': e.errorDetails?.message ?? e.errorCode.name,
                      }),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16),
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: _error,
            ),
          ),
          Center(
            child: IgnorePointer(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 4),
                  borderRadius: BorderRadius.circular(36),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                spacing: 12,
                children: [
                  IconButton.filled(
                    key: const ValueKey('close-scanner'),
                    tooltip: tr('Close'),
                    onPressed: () => Navigator.pop(context),
                    style: IconButton.styleFrom(
                      backgroundColor: cs.surfaceContainerHigh,
                      foregroundColor: cs.onSurface,
                    ),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  Expanded(
                    child: Text(
                      tr('Scan QR code'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontFamily: fontBold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: SafeArea(
              child: Center(
                child: Material(
                  color: cs.primaryContainer,
                  shape: const StadiumBorder(),
                  elevation: 3,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        ValueListenableBuilder(
                          valueListenable: _controller,
                          builder: (context, state, _) {
                            final on = state.torchState == TorchState.on;
                            return IconButton(
                              tooltip: tr('Flashlight'),
                              isSelected: on,
                              color: cs.onPrimaryContainer,
                              iconSize: 26,
                              onPressed:
                                  state.torchState == TorchState.unavailable
                                  ? null
                                  : _controller.toggleTorch,
                              icon: Icon(
                                on
                                    ? Icons.flashlight_off_rounded
                                    : Icons.flashlight_on_rounded,
                              ),
                            );
                          },
                        ),
                        TextButton.icon(
                          key: const ValueKey('scan-image'),
                          onPressed: _fromImage,
                          style: TextButton.styleFrom(
                            foregroundColor: cs.onPrimaryContainer,
                            minimumSize: const Size(0, 52),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          icon: const Icon(Icons.image_search_rounded),
                          label: Text(tr('Scan an image')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a scanned code holds, with its fields editable, and actions to
/// open, copy or save it. Pops with the library entry once saved.
class ScanResultSheet extends StatefulWidget {
  const ScanResultSheet({super.key, required this.content});
  final String content;

  @override
  State<ScanResultSheet> createState() => _ScanResultSheetState();
}

class _ScanResultSheetState extends State<ScanResultSheet> {
  late String _content = widget.content;
  late final _name = TextEditingController(text: suggestedTagFor(_content));
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<String?> _edit(DetailRow row, String value) async {
    try {
      final c = editQrContent(_content, row.field, value, index: row.index);
      setState(() => _content = c);
      return null;
    } on QrEditException catch (e) {
      return e.message;
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (hasInvalidNameChars(name)) {
      await showError(
        context,
        '${tr('The name contains invalid characters.')}'
        " (\\ / : * \\ < > | ' \")",
      );
      return;
    }
    setState(() => _saving = true);
    final lib = AppScope.read(context).library;
    try {
      final entry = await lib.createFromContent(tag: name, content: _content);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, entry);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(tr('QR code saved to the library.')),
            showCloseIcon: true,
          ),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showError(context, tr('Error: {exception}', {'exception': e}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    AppScope.of(context); // rebuild on language changes
    final parsed = parseQrContent(_content);
    var rows = qrDetailRows(parsed);
    if (rows.isEmpty) {
      rows = [
        DetailRow(
          Icons.text_fields_rounded,
          _content,
          tr('Content'),
          editor: RowEditor.none,
        ),
      ];
    }
    final border = UnderlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 12,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      qrKindIcons[parsed.kind] ?? Icons.text_fields_rounded,
                      color: cs.onPrimaryContainer,
                      size: 28,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tr('Scanned QR code'),
                      key: const ValueKey('scan-result-title'),
                      style: TextStyle(
                        fontSize: 22,
                        fontFamily: fontBold,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  if (canOpenQr(_content))
                    FilledButton.tonalIcon(
                      key: const ValueKey('scan-open'),
                      onPressed: () => openQr(context, _content),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: Text(tr('Open')),
                    ),
                ],
              ),
              Column(
                spacing: 3,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    EditableTile(
                      key: ValueKey(
                        'scan-row-${rows[i].field}-${rows[i].index}',
                      ),
                      row: rows[i],
                      radius: vRadius(
                        i == 0 ? 28 : 8,
                        i == rows.length - 1 ? 28 : 8,
                      ),
                      onSave: (v) => _edit(rows[i], v),
                    ),
                ],
              ),
              TextField(
                key: const ValueKey('scan-name'),
                controller: _name,
                decoration: InputDecoration(
                  labelText: tr('Name your QR code'),
                  prefixIcon: const Icon(Icons.label_rounded),
                  filled: true,
                  border: border,
                  enabledBorder: border,
                  focusedBorder: border,
                ),
              ),
              SizedBox(
                height: 56,
                child: FilledButton.icon(
                  key: const ValueKey('scan-save'),
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_alt_rounded),
                  label: Text(tr('Save to library')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
