// Opening what a QR holds: links in the browser, numbers in the phone app,
// contacts and events in the app that takes .vcf / .ics files...
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n.dart';
import '../library.dart';
import '../qr_content.dart';
import 'common.dart';

bool get _mobile => Platform.isAndroid || Platform.isIOS;

String _kindOf(String content) {
  try {
    return parseQrContent(content).kind;
  } catch (_) {
    return 'text';
  }
}

/// Whether [openQr] can do something with [content].
bool canOpenQr(String content) {
  final kind = _kindOf(content);
  return kind == 'contact' ||
      kind == 'event' ||
      openTargetOf(content, mobile: _mobile) != null;
}

/// Opens [content] in the app made for it. Contacts and events are written
/// to a .vcf / .ics file, opened directly on computers and shared on phones
/// (where the share sheet offers the contacts or calendar app).
Future<void> openQr(BuildContext context, String content) async {
  final kind = _kindOf(content);
  var ok = false;
  try {
    if (kind == 'contact' || kind == 'event') {
      final contact = kind == 'contact';
      var name = displayNameOf(content).trim();
      if (name.isEmpty || hasInvalidNameChars(name) || name.length > 60) {
        name = contact ? 'contact' : 'event';
      }
      final dir = Directory(p.join(Directory.systemTemp.path, 'QuickeR'))
        ..createSync(recursive: true);
      final file = File(p.join(dir.path, '$name${contact ? '.vcf' : '.ics'}'))
        ..writeAsStringSync(content);
      if (_mobile) {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile(
                file.path,
                mimeType: contact ? 'text/x-vcard' : 'text/calendar',
              ),
            ],
          ),
        );
        return;
      }
      ok = await launchUrl(Uri.file(file.path));
    } else {
      final uri = openTargetOf(content, mobile: _mobile);
      if (uri == null) return;
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    await showError(
      context,
      tr('No app on this device can open this QR code.'),
    );
  }
}
