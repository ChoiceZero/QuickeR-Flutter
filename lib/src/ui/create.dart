// The QR creator: a full-screen sheet with a live preview and a form for
// each kind of QR.
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../app_state.dart';
import '../background.dart';
import '../i18n.dart';
import '../library.dart';
import '../qr_content.dart';
import '../qr_image.dart';
import 'common.dart';
import 'tags.dart';

const qrTypes = [
  ('Text/URL', Icons.text_fields_rounded),
  ('WIFI', Icons.wifi_rounded),
  ('Email', Icons.mail_outline_rounded),
  ('Phone', Icons.phone_android_rounded),
  ('Location', Icons.pin_drop_rounded),
  ('SMS', Icons.message_rounded),
  ('Event', Icons.star_border_rounded),
  ('Contact', Icons.contact_page_rounded),
  ('2FA', Icons.key_rounded),
  ('Crypto', Icons.currency_bitcoin_rounded),
  ('Payment', Icons.account_balance_rounded),
];

const wifiProtocols = ['WPA2', 'WPA', 'WEP', 'No password'];

String qrTypeLabel(String type) => switch (type) {
  'WIFI' => tr('WIFI'),
  'Email' => tr('Email'),
  'Phone' => tr('Phone'),
  'Location' => tr('Location'),
  'SMS' => tr('SMS'),
  'Event' => tr('Event'),
  'Contact' => tr('Contact'),
  '2FA' => tr('Two-factor (2FA)'),
  'Crypto' => tr('Crypto'),
  'Payment' => tr('Bank payment (SEPA)'),
  _ => tr('Text/URL'),
};

/// Everything the creator holds. It outlives the sheet, so closing and
/// reopening it keeps what was typed (until a QR is saved).
class CreateForm extends ChangeNotifier {
  String type = 'Text/URL';
  final tag = TextEditingController();

  /// The tags the new code gets.
  Set<String> tags = {};
  final url = TextEditingController();
  final wifiName = TextEditingController();
  final wifiPassword = TextEditingController();
  String wifiProtocol = 'WPA2';
  final emailAddress = TextEditingController();
  final emailSubject = TextEditingController();
  final emailBody = TextEditingController();
  bool emailAdvanced = false;
  final phonePrefix = TextEditingController();
  final phoneNumber = TextEditingController();
  final smsPrefix = TextEditingController();
  final smsNumber = TextEditingController();
  final smsMessage = TextEditingController();
  final lat = TextEditingController();
  final lng = TextEditingController();
  final eventTitle = TextEditingController();
  final eventLocation = TextEditingController();
  DateTimeRange? dates;
  TimeOfDay? startTime;
  TimeOfDay? endTime;
  final cFirst = TextEditingController();
  final cLast = TextEditingController();
  final cOrg = TextEditingController();
  final cJob = TextEditingController();
  final cPrefix = TextEditingController();
  final cPhone = TextEditingController();
  final cEmail = TextEditingController();
  final cWebsite = TextEditingController();
  final cStreet = TextEditingController();
  final cCity = TextEditingController();
  final cPostal = TextEditingController();
  final cCountry = TextEditingController();
  final otpIssuer = TextEditingController();
  final otpAccount = TextEditingController();
  final otpSecret = TextEditingController();
  String cryptoScheme = 'bitcoin';
  final cryptoAddress = TextEditingController();
  final cryptoAmount = TextEditingController();
  final cryptoLabel = TextEditingController();
  final payName = TextEditingController();
  final payIban = TextEditingController();
  final payBic = TextEditingController();
  final payAmount = TextEditingController();
  final payReference = TextEditingController();
  String errorCorrection = 'M (15%)';
  Color fill = Colors.black;
  Color back = Colors.white;
  String? logoPath;

  /// Picking "Text/URL" in the type menu switched the field to its
  /// "...here" hint in the Python version.
  bool urlHintHere = false;

  /// What the QR holds. Before the first edit the preview shows "https://".
  String content = 'https://';
  QrRenderResult? preview;
  int _renderId = 0;
  Timer? _debounce;

  List<TextEditingController> get _typeFields => [
    wifiName,
    wifiPassword,
    emailAddress,
    emailSubject,
    emailBody,
    phonePrefix,
    phoneNumber,
    smsPrefix,
    smsNumber,
    smsMessage,
    lat,
    lng,
    eventTitle,
    eventLocation,
    url,
    otpIssuer,
    otpAccount,
    otpSecret,
    cryptoAddress,
    cryptoAmount,
    cryptoLabel,
    payName,
    payIban,
    payBic,
    payAmount,
    payReference,
    ..._contactFields,
  ];

  List<TextEditingController> get _contactFields => [
    cFirst,
    cLast,
    cOrg,
    cJob,
    cPrefix,
    cPhone,
    cEmail,
    cWebsite,
    cStreet,
    cCity,
    cPostal,
    cCountry,
  ];

  void setType(String t) {
    type = t;
    for (final c in _typeFields) {
      c.clear();
    }
    if (t == 'Email') emailAdvanced = false;
    if (t == 'Text/URL') urlHintHere = true;
    changed();
  }

  /// Rebuilds the content and the preview, 100 ms after the last change.
  void setTags(Set<String> t) {
    tags = t;
    notifyListeners();
  }

  void changed() {
    notifyListeners();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 100), () => render());
  }

  String _two(int v) => v.toString().padLeft(2, '0');
  String _ymd(DateTime d) => '${d.year}${_two(d.month)}${_two(d.day)}';
  String _hms(TimeOfDay t) => '${_two(t.hour)}${_two(t.minute)}00';

  String buildContent() {
    switch (type) {
      case 'WIFI':
        return wifiProtocol != 'No password'
            ? 'WIFI:S:${wifiName.text};T:$wifiProtocol;P:${wifiPassword.text};;'
            : 'WIFI:S:${wifiName.text};T:nopass;;';
      case 'Email':
        if (!emailAdvanced) return 'mailto:${emailAddress.text}';
        final params = [
          if (emailSubject.text.isNotEmpty)
            'subject=${quote(emailSubject.text)}',
          if (emailBody.text.isNotEmpty) 'body=${quote(emailBody.text)}',
        ].join('&');
        return 'mailto:${emailAddress.text}${params.isEmpty ? '' : '?$params'}';
      case 'Phone':
        return 'tel:+${phonePrefix.text}${phoneNumber.text}';
      case 'SMS':
        return 'SMSTO:${smsPrefix.text}${smsNumber.text}:${smsMessage.text}';
      case 'Location':
        return 'geo:${lat.text},${lng.text}';
      case 'Contact':
        var phone = '';
        if (cPhone.text.trim().isNotEmpty) {
          final prefix = cPrefix.text.trim();
          phone = prefix.isNotEmpty
              ? '+$prefix${cPhone.text.trim()}'
              : cPhone.text.trim();
        }
        return buildVcard(
          first: cFirst.text,
          last: cLast.text,
          org: cOrg.text,
          jobTitle: cJob.text,
          phone: phone,
          email: cEmail.text,
          website: cWebsite.text,
          street: cStreet.text,
          city: cCity.text,
          postal: cPostal.text,
          country: cCountry.text,
        );
      case 'Event':
        final head =
            'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\n'
            'SUMMARY:${eventTitle.text}\r\nLOCATION:${eventLocation.text}\r\n';
        if (dates != null && startTime != null && endTime != null) {
          return '${head}DTSTART:${_ymd(dates!.start)}T${_hms(startTime!)}\r\n'
              'DTEND:${_ymd(dates!.end)}T${_hms(endTime!)}\r\n'
              'END:VEVENT\r\nEND:VCALENDAR';
        }
        return '${head}END:VEVENT\r\nEND:VCALENDAR';
      case '2FA':
        return buildOtpauth(
          issuer: otpIssuer.text,
          account: otpAccount.text,
          secret: otpSecret.text,
        );
      case 'Crypto':
        return buildCryptoUri(
          scheme: cryptoScheme,
          address: cryptoAddress.text,
          amount: cryptoAmount.text,
          label: cryptoLabel.text,
        );
      case 'Payment':
        return buildEpc(
          name: payName.text,
          iban: payIban.text,
          bic: payBic.text,
          amount: payAmount.text,
          reference: payReference.text,
        );
      default:
        return url.text;
    }
  }

  /// Renders the preview in a background isolate. The newest call wins.
  Future<QrRenderResult?> render({bool rebuildContent = true}) async {
    _debounce?.cancel();
    if (rebuildContent) content = buildContent();
    final id = ++_renderId;
    Uint8List? logo;
    if (logoPath != null) {
      try {
        logo = await File(logoPath!).readAsBytes();
      } catch (_) {}
    }
    final req = QrRenderRequest(
      data: content,
      level: errorCorrectionLevels[errorCorrection]!,
      fill: fill.toARGB32(),
      back: back.toARGB32(),
      logo: logo,
    );
    QrRenderResult result;
    try {
      result = await background(() => renderQr(req));
    } catch (_) {
      return null; // too long for a QR, for instance
    }
    if (id != _renderId) return null;
    preview = result;
    notifyListeners();
    return result;
  }

  /// Whether every required field of the selected type is filled in.
  bool get isComplete {
    switch (type) {
      case 'WIFI':
        if (wifiName.text.isEmpty) return false;
        if (wifiProtocol != 'No password' && wifiPassword.text.isEmpty) {
          return false;
        }
        return true;
      case 'Email':
        return emailAddress.text.isNotEmpty;
      case 'Phone':
        return phoneNumber.text.isNotEmpty && phonePrefix.text.isNotEmpty;
      case 'SMS':
        return smsNumber.text.isNotEmpty &&
            smsPrefix.text.isNotEmpty &&
            smsMessage.text.isNotEmpty;
      case 'Location':
        return lat.text.isNotEmpty && lng.text.isNotEmpty;
      case 'Contact':
        return cFirst.text.trim().isNotEmpty || cLast.text.trim().isNotEmpty;
      case 'Event':
        return eventTitle.text.isNotEmpty &&
            eventLocation.text.isNotEmpty &&
            dates != null &&
            startTime != null &&
            endTime != null;
      case '2FA':
        return otpAccount.text.trim().isNotEmpty &&
            otpSecret.text.trim().isNotEmpty;
      case 'Crypto':
        return cryptoAddress.text.trim().isNotEmpty &&
            (cryptoAmount.text.trim().isEmpty ||
                double.tryParse(cryptoAmount.text.trim()) != null);
      case 'Payment':
        return payName.text.trim().isNotEmpty &&
            payIban.text.trim().isNotEmpty &&
            RegExp(r'^(\d+([.,]\d{1,2})?)?$').hasMatch(payAmount.text.trim());
      default:
        return url.text.isNotEmpty;
    }
  }

  /// Clears the form after a QR was saved.
  void reset() {
    tag.clear();
    tags = {};
    for (final c in _typeFields) {
      c.clear();
    }
    content = 'https://';
    render(rebuildContent: false);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [tag, ..._typeFields]) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Opens the creator sheet.
Future<void> openCreator(BuildContext context, CreateForm form) {
  if (form.preview == null) form.render(rebuildContent: false);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: false,
    showDragHandle: false,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height,
      child: CreateSheet(form: form),
    ),
  );
}

class CreateSheet extends StatelessWidget {
  const CreateSheet({super.key, required this.form});
  final CreateForm form;

  Future<void> _save(BuildContext context) async {
    if (!form.isComplete) {
      await showMessage(
        context,
        tr('Missing required fields'),
        tr('Please fill in all required fields for the selected QR type.'),
      );
      return;
    }
    if (hasInvalidNameChars(form.tag.text)) {
      await showError(
        context,
        '${tr('The name contains invalid characters.')}'
        " (\\ / : * \\ < > | ' \")",
      );
      return;
    }
    final warning = qrContrastWarning(
      form.fill.toARGB32(),
      form.back.toARGB32(),
    );
    if (warning != null) {
      final low = warning == 1;
      final go = await confirm(
        context,
        title: low ? tr('Low contrast') : tr('Moderate contrast'),
        message: low
            ? tr(
                'The selected colors have low contrast. This may result in a QR code that is difficult to scan. Do you want to continue?',
              )
            : tr(
                'The selected colors have moderate contrast. This may result in a QR code that is difficult to scan. Do you want to continue?',
              ),
        confirmLabel: tr('Continue'),
      );
      if (!go) return;
    }
    if (!context.mounted) return;
    final library = AppScope.read(context).library;
    final result = await form.render();
    if (result == null || !context.mounted) return;
    final entry = library.create(
      tag: form.tag.text,
      png: result.png,
      content: form.content,
      fill: hexOf(form.fill.toARGB32()),
      back: hexOf(form.back.toARGB32()),
    );
    library.tags.setFor(entry.id, form.tags);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    form.reset();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(tr('¡QR code generated!')), showCloseIcon: true),
      );
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // rebuild on language changes
    final cs = context.cs;
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) => SingleChildScrollView(
        child: Column(
          spacing: 2,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 12),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(44),
              ),
              child: SizedBox(
                width: 200,
                height: 200,
                child: form.preview == null
                    ? null
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.memory(
                          form.preview!.png,
                          key: const ValueKey('preview'),
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.none,
                          fit: BoxFit.contain,
                          frameBuilder: fadeInFrame,
                        ),
                      ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                PrimaryButton(
                  key: const ValueKey('save-qr'),
                  label: tr('Save QR'),
                  icon: Icons.check_rounded,
                  radius: leftPill(),
                  onPressed: () => _save(context),
                ),
                FilledIcon(
                  icon: Icons.close_rounded,
                  width: 48,
                  height: 50,
                  iconSize: 24,
                  padding: EdgeInsets.zero,
                  tooltip: tr('Close'),
                  background: cs.secondaryContainer,
                  foreground: cs.onSecondaryContainer,
                  shape: RoundedRectangleBorder(borderRadius: rightPill()),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.all(5),
              constraints: const BoxConstraints(maxWidth: 610),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: groupRadius(0, 4, 28, 6),
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: TextField(
                  key: const ValueKey('tag-input'),
                  controller: form.tag,
                  decoration: InputDecoration(
                    hintText: tr('Name your QR code'),
                    labelText: tr('Name your QR code'),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
            Container(
              key: const ValueKey('create-tags'),
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.fromLTRB(15, 12, 15, 15),
              constraints: const BoxConstraints(maxWidth: 610),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: groupRadius(1, 4, 28, 6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  IconTitle(Icons.label_rounded, tr('Tags')),
                  TagPicker(selected: form.tags, onChanged: form.setTags),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Section(
                width: null,
                initiallyExpanded: true,
                radius: groupRadius(2, 4, 28, 6),
                background: cs.surfaceContainerHigh,
                title: IconTitle(
                  Icons.edit_attributes_rounded,
                  tr('Main content'),
                ),
                children: [_MainContent(form: form)],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Section(
                width: null,
                radius: groupRadius(3, 4, 28, 6),
                background: cs.surfaceContainerHigh,
                title: IconTitle(Icons.color_lens_rounded, tr('Customization')),
                children: [_Customization(form: form)],
              ),
            ),
            const SizedBox(height: 50),
          ],
        ),
      ),
    );
  }
}

/// Row header with an icon and a 20 px label.
class _Label extends StatelessWidget {
  const _Label(this.icon, this.text, {this.trailing});
  final IconData icon;
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      Icon(icon),
      Flexible(child: Text(text, style: const TextStyle(fontSize: 20))),
      ?trailing,
    ],
  );
}

/// A borderless text field in a rounded, filled box.
class _Field extends StatelessWidget {
  const _Field(
    this.controller,
    this.hint,
    this.form, {
    this.keyboard,
    this.multiline = false,
    this.width,
    this.maxLength,
    this.fieldKey,
  });

  final TextEditingController controller;
  final String hint;
  final CreateForm form;
  final TextInputType? keyboard;
  final bool multiline;
  final double? width;
  final int? maxLength;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: multiline ? TextInputType.multiline : keyboard,
      maxLines: multiline ? null : 1,
      maxLength: maxLength,
      inputFormatters: keyboard == TextInputType.number && maxLength != null
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      onChanged: (_) => form.changed(),
      decoration: InputDecoration(
        hintText: hint,
        border: InputBorder.none,
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
      ),
    );
    return SizedBox(width: width, child: field);
  }
}

class _Box extends StatelessWidget {
  const _Box(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.cs.surfaceContainer,
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

/// "+ [prefix]" next to the number.
class _PhoneRow extends StatelessWidget {
  const _PhoneRow(this.prefix, this.number, this.hint, this.form);
  final TextEditingController prefix;
  final TextEditingController number;
  final String hint;
  final CreateForm form;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      _Box(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 15),
              child: Text('+', style: TextStyle(fontSize: 15)),
            ),
            _Field(
              prefix,
              '123',
              form,
              width: 60,
              maxLength: 4,
              keyboard: TextInputType.number,
            ),
          ],
        ),
      ),
      Expanded(
        child: _Box(_Field(number, hint, form, keyboard: TextInputType.number)),
      ),
    ],
  );
}

class QDropdown extends StatelessWidget {
  const QDropdown({
    super.key,
    required this.value,
    required this.entries,
    required this.onSelected,
    this.width,
  });

  final String value;
  final List<(String, String, IconData?)> entries;
  final ValueChanged<String> onSelected;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(50),
      borderSide: BorderSide.none,
    );
    return DropdownMenu<String>(
      key: ValueKey('dropdown-$value-${entries.length}'),
      initialSelection: value,
      width: width,
      requestFocusOnTap: false,
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: cs.surfaceContainerLow,
        border: border,
        enabledBorder: border,
        focusedBorder: border,
      ),
      onSelected: (v) {
        if (v != null) onSelected(v);
      },
      dropdownMenuEntries: [
        for (final (key, label, icon) in entries)
          DropdownMenuEntry(
            value: key,
            label: label,
            leadingIcon: icon == null ? null : Icon(icon),
          ),
      ],
    );
  }
}

class _MainContent extends StatelessWidget {
  const _MainContent({required this.form});
  final CreateForm form;

  Future<void> _pickDates(BuildContext context) async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initialDateRange: form.dates,
      currentDate: now,
    );
    if (r != null) {
      form.dates = r;
      form.changed();
    }
  }

  Future<void> _pickTime(BuildContext context, bool start) async {
    final t = await showTimePicker(
      context: context,
      initialTime: (start ? form.startTime : form.endTime) ?? TimeOfDay.now(),
    );
    if (t != null) {
      if (start) {
        form.startTime = t;
      } else {
        form.endTime = t;
      }
      form.changed();
    }
  }

  Widget _pickerButton(
    BuildContext context,
    String label,
    IconData icon,
    String tooltip,
    VoidCallback onPressed,
  ) => Tooltip(
    message: tooltip,
    child: ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: context.cs.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final f = form;
    const div = Divider(thickness: 0.2);
    final typeArea = switch (f.type) {
      'WIFI' => [
        _Label(Icons.text_fields_rounded, tr('Network name')),
        _Box(_Field(f.wifiName, tr('Enter network name'), f)),
        Divider(color: context.cs.outlineVariant),
        _Label(Icons.shield, tr('WIFI security protocol')),
        InfoBanner(tr('If your network has no password, select it here!')),
        QDropdown(
          value: f.wifiProtocol,
          entries: [
            for (final p in wifiProtocols)
              (p, p == 'No password' ? tr('No password') : p, null),
          ],
          onSelected: (v) {
            f.wifiProtocol = v;
            f.changed();
          },
        ),
        if (f.wifiProtocol != 'No password') ...[
          Divider(color: context.cs.outlineVariant),
          _Label(Icons.password_rounded, tr('WIFI password')),
          _Box(_Field(f.wifiPassword, tr('Enter network password'), f)),
        ],
      ],
      'Email' => [
        _Label(Icons.mail_rounded, tr('Address')),
        _Box(_Field(f.emailAddress, tr('Enter address'), f)),
        Divider(color: context.cs.outlineVariant),
        _Label(
          Icons.text_fields_rounded,
          tr('Advanced options'),
          trailing: Switch(
            value: f.emailAdvanced,
            onChanged: (v) {
              f.emailAdvanced = v;
              f.changed();
            },
          ),
        ),
        if (f.emailAdvanced) ...[
          _Label(Icons.subject_rounded, tr('Subject')),
          _Box(_Field(f.emailSubject, tr('Enter subject'), f)),
          Divider(color: context.cs.outlineVariant),
          _Label(Icons.text_fields_rounded, tr('Body')),
          _Box(_Field(f.emailBody, tr('Enter body'), f, multiline: true)),
        ],
      ],
      'Phone' => [
        _Label(Icons.call_rounded, tr('Phone number')),
        _PhoneRow(f.phonePrefix, f.phoneNumber, tr('Enter phone number'), f),
      ],
      'SMS' => [
        _Label(Icons.sms_rounded, tr('Phone number')),
        _PhoneRow(f.smsPrefix, f.smsNumber, tr('Enter phone number'), f),
        Divider(color: context.cs.outlineVariant),
        _Label(Icons.message_rounded, tr('Message')),
        _Box(_Field(f.smsMessage, tr('Enter message'), f, multiline: true)),
      ],
      'Location' => [
        _Label(Icons.pin_drop_rounded, tr('Coordinates')),
        InfoBanner(
          tr(
            'Please enter the coordinates in decimal format (e.g., 43.03500, -2.77988).',
          ),
        ),
        _Box(
          _Field(
            f.lat,
            tr('Latitude'),
            f,
            keyboard: const TextInputType.numberWithOptions(
              signed: true,
              decimal: true,
            ),
          ),
        ),
        _Box(
          _Field(
            f.lng,
            tr('Longitude'),
            f,
            keyboard: const TextInputType.numberWithOptions(
              signed: true,
              decimal: true,
            ),
          ),
        ),
      ],
      'Event' => [
        _Label(Icons.star_border_rounded, tr('Event title')),
        _Box(_Field(f.eventTitle, tr('Event title'), f)),
        div,
        _Label(Icons.pin_drop_rounded, tr('Location')),
        _Box(_Field(f.eventLocation, tr('Location name'), f)),
        div,
        _Label(Icons.access_time_rounded, tr('Date and time')),
        InfoBanner(tr('Please tap the buttons below and set the data!')),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 10,
          runSpacing: 10,
          children: [
            _pickerButton(
              context,
              tr('Date period'),
              Icons.calendar_month_rounded,
              tr('Pick date range'),
              () => _pickDates(context),
            ),
            _pickerButton(
              context,
              tr('Start time'),
              Icons.access_time_rounded,
              tr('Pick start time'),
              () => _pickTime(context, true),
            ),
            _pickerButton(
              context,
              tr('End time'),
              Icons.access_time_rounded,
              tr('Pick end time'),
              () => _pickTime(context, false),
            ),
          ],
        ),
      ],
      'Contact' => [
        _Label(Icons.person_rounded, tr('Name')),
        InfoBanner(
          tr(
            'A first or last name is required. Every other field is optional.',
          ),
        ),
        _Box(_Field(f.cFirst, tr('First name'), f)),
        _Box(_Field(f.cLast, tr('Last name'), f)),
        div,
        _Label(Icons.business_rounded, tr('Work')),
        _Box(_Field(f.cOrg, tr('Organization (optional)'), f)),
        _Box(_Field(f.cJob, tr('Job title (optional)'), f)),
        div,
        _Label(Icons.call_rounded, tr('Phone number')),
        _PhoneRow(f.cPrefix, f.cPhone, tr('Phone number (optional)'), f),
        div,
        _Label(Icons.email_rounded, tr('Email and website')),
        _Box(
          _Field(
            f.cEmail,
            tr('Email address (optional)'),
            f,
            keyboard: TextInputType.emailAddress,
          ),
        ),
        _Box(
          _Field(
            f.cWebsite,
            tr('Website (optional)'),
            f,
            keyboard: TextInputType.url,
          ),
        ),
        div,
        _Label(Icons.home_rounded, tr('Address')),
        _Box(_Field(f.cStreet, tr('Street (optional)'), f)),
        _Box(_Field(f.cCity, tr('City (optional)'), f)),
        _Box(_Field(f.cPostal, tr('Postal code (optional)'), f)),
        _Box(_Field(f.cCountry, tr('Country (optional)'), f)),
      ],
      '2FA' => [
        _Label(Icons.key_rounded, tr('Two-factor (2FA)')),
        InfoBanner(
          tr(
            'Authenticator apps add the account when they scan this code. The secret key is the one the website shows when you set up two-factor authentication.',
          ),
        ),
        _Box(_Field(f.otpIssuer, tr('Issuer (optional)'), f)),
        _Box(_Field(f.otpAccount, tr('Account'), f)),
        _Box(_Field(f.otpSecret, tr('Secret key'), f)),
      ],
      'Crypto' => [
        _Label(Icons.currency_bitcoin_rounded, tr('Currency')),
        QDropdown(
          value: f.cryptoScheme,
          entries: [
            for (final e in cryptoSchemes.entries) (e.key, e.value, null),
          ],
          onSelected: (v) {
            f.cryptoScheme = v;
            f.changed();
          },
        ),
        div,
        _Label(Icons.account_balance_wallet_rounded, tr('Wallet address')),
        _Box(_Field(f.cryptoAddress, tr('Wallet address'), f)),
        _Box(
          _Field(
            f.cryptoAmount,
            tr('Amount (optional)'),
            f,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
        ),
        _Box(_Field(f.cryptoLabel, tr('Recipient (optional)'), f)),
      ],
      'Payment' => [
        _Label(Icons.account_balance_rounded, tr('Bank payment (SEPA)')),
        InfoBanner(
          tr(
            'European banking apps fill in a transfer when they scan this code. Amounts are in euros.',
          ),
        ),
        _Box(_Field(f.payName, tr('Recipient'), f)),
        _Box(_Field(f.payIban, 'IBAN', f)),
        _Box(_Field(f.payBic, tr('BIC (optional)'), f)),
        _Box(
          _Field(
            f.payAmount,
            tr('Amount (optional)'),
            f,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
        ),
        _Box(_Field(f.payReference, tr('Reference (optional)'), f)),
      ],
      _ => [
        _Label(Icons.short_text_rounded, tr('Content')),
        _Box(
          _Field(
            f.url,
            f.urlHintHere
                ? tr('Enter URL or text here')
                : tr('Enter URL or text'),
            f,
            fieldKey: const ValueKey('content-input'),
          ),
        ),
      ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const HairLine(margin: EdgeInsets.only(bottom: 5)),
        _Label(Icons.arrow_drop_down_circle_outlined, tr('QR Type')),
        Align(
          alignment: Alignment.centerLeft,
          child: QDropdown(
            key: const ValueKey('qr-type'),
            value: f.type,
            entries: [for (final (k, i) in qrTypes) (k, qrTypeLabel(k), i)],
            onSelected: f.setType,
          ),
        ),
        const HairLine(margin: EdgeInsets.only(bottom: 5)),
        ...typeArea,
        const HairLine(margin: EdgeInsets.only(bottom: 5)),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                const Icon(Icons.check_circle_outline_rounded),
                Flexible(
                  child: Text(
                    tr('Error correction level'),
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
              ],
            ),
            QDropdown(
              value: f.errorCorrection,
              entries: [
                for (final k in errorCorrectionLevels.keys) (k, k, null),
              ],
              onSelected: (v) {
                f.errorCorrection = v;
                f.changed();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _Customization extends StatelessWidget {
  const _Customization({required this.form});
  final CreateForm form;

  Future<void> _pickLogo() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path != null) {
      form.logoPath = path;
      form.changed();
    }
  }

  Widget _colorTile(
    BuildContext context,
    String title,
    Color color,
    ValueChanged<Color> onChanged,
  ) {
    final cs = context.cs;
    return Section(
      width: null,
      title: Text(title),
      radius: BorderRadius.circular(15),
      background: cs.surfaceContainerLow,
      tilePadding: const EdgeInsets.symmetric(horizontal: 15),
      childrenPadding: EdgeInsets.zero,
      children: [
        Center(
          child: MaterialPicker(pickerColor: color, onColorChanged: onChanged),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const HairLine(margin: EdgeInsets.only(bottom: 5)),
        _Label(Icons.add_photo_alternate_rounded, tr('Logo/Branding')),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [
            InfoBanner(
              tr(
                "As logos take up a big chunk of the QR's area, scanability may be greatly reduced. Thus, error correction is overrided to level H, though no guarantees it will work.",
              ),
              icon: Icons.warning_rounded,
              background: context.cs.error,
              foreground: Colors.white,
              radius: vRadius(30, 8),
              margin: const EdgeInsets.only(top: 5),
            ),
            InfoBanner(
              tr(
                'Square images should be used. Else, the logo will be squished to fit. This may change in the future.',
              ),
              radius: vRadius(8, 30),
              margin: const EdgeInsets.only(bottom: 10),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 3,
          children: [
            PrimaryButton(
              label: tr('Pick Logo'),
              icon: Icons.image_rounded,
              radius: leftPill(),
              onPressed: _pickLogo,
            ),
            FilledIcon(
              icon: Icons.delete_rounded,
              width: 45,
              height: 50,
              iconSize: 24,
              padding: EdgeInsets.zero,
              background: cs.surfaceContainerHighest,
              shape: RoundedRectangleBorder(borderRadius: rightPill()),
              onPressed: () {
                form.logoPath = null;
                form.changed();
              },
            ),
          ],
        ),
        Divider(thickness: 0.2, color: cs.onSurface),
        _Label(Icons.color_lens_rounded, tr('Color scheme')),
        _colorTile(context, tr('Primary color:'), form.fill, (c) {
          form.fill = c;
          form.changed();
        }),
        _colorTile(context, tr('Background color:'), form.back, (c) {
          form.back = c;
          form.changed();
        }),
      ],
    );
  }
}
