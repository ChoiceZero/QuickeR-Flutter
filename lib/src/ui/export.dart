// Where exports go. On desktop the user picks a folder and the file is
// written into it, like the Python version did. On Android a folder path is
// often not writable by the app, so the system "save as" dialog (Storage
// Access Framework) writes the file instead.
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

bool get usesSaveDialog => Platform.isAndroid;

/// A folder picked by the user, or null when cancelled. Desktop only.
Future<String?> pickFolder(String title, String initialDirectory) async {
  final uri = await FilePicker.pickDirectory(
    dialogTitle: title,
    initialDirectory: initialDirectory,
  );
  if (uri == null) return null;
  return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
}

/// Saves [bytes] through the system dialog. Returns where the file went, or
/// null when cancelled.
Future<String?> saveWithDialog({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
  String? title,
  String? initialDirectory,
}) async {
  final uri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    mimeType: mimeType,
    dialogTitle: title,
    initialDirectory: initialDirectory,
  );
  if (uri == null) return null;
  return uri.scheme == 'file'
      ? uri.toFilePath()
      : Uri.decodeFull(uri.toString());
}

String mimeOf(String ext) => switch (ext.toLowerCase()) {
  '.png' => 'image/png',
  '.jpg' || '.jpeg' => 'image/jpeg',
  '.webp' => 'image/webp',
  '.svg' => 'image/svg+xml',
  '.stl' => 'model/stl',
  '.zip' => 'application/zip',
  _ => 'application/octet-stream',
};
