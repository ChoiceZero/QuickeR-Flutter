// The rows the details view shows for each kind of QR content.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../qr_content.dart';

const qrKindIcons = <String, IconData>{
  'contact': Icons.contact_page_rounded,
  'wifi': Icons.wifi_rounded,
  'event': Icons.calendar_today_rounded,
  'email': Icons.email_rounded,
  'sms': Icons.message_rounded,
  'phone': Icons.phone_rounded,
  'geo': CupertinoIcons.compass_fill,
  'otp': Icons.key_rounded,
  'crypto': Icons.currency_bitcoin_rounded,
  'payment': Icons.account_balance_rounded,
  'link': Icons.link_rounded,
  'text': Icons.text_fields_rounded,
};

IconData kindIconOf(String content) {
  try {
    return qrKindIcons[parseQrContent(content).kind] ??
        Icons.text_fields_rounded;
  } catch (_) {
    return Icons.text_fields_rounded;
  }
}

/// How a row's value is edited in place.
enum RowEditor {
  /// One line of text.
  text,

  /// Several lines (messages, notes, free text).
  multiline,

  /// A pick from [DetailRow.choices].
  choice,

  /// Not editable.
  none,
}

class DetailRow {
  const DetailRow(
    this.icon,
    this.value,
    this.label, {
    this.field = '',
    this.index = 0,
    String? editValue,
    this.editor = RowEditor.text,
    this.choices = const [],
    this.hint,
  }) : editValue = editValue ?? value;

  final IconData icon;
  final String value;
  final String label;

  /// The parsed field it shows (see editQrContent), and the item of a list
  /// field.
  final String field;
  final int index;

  /// What the editor starts with, when it isn't [value] as shown.
  final String editValue;
  final RowEditor editor;

  /// (value, label) pairs for [RowEditor.choice].
  final List<(String, String)> choices;

  /// The format the editor expects, when it isn't obvious.
  final String? hint;

  bool get editable => editor != RowEditor.none && field.isNotEmpty;
}

/// The (icon, value, label) rows for a parsed QR. Empty optional fields are
/// left out.
List<DetailRow> qrDetailRows(ParsedQr q) {
  DetailRow r(
    IconData i,
    String v,
    String l,
    String field, {
    int index = 0,
    String? edit,
    RowEditor editor = RowEditor.text,
    List<(String, String)> choices = const [],
    String? hint,
  }) => DetailRow(
    i,
    v,
    l,
    field: field,
    index: index,
    editValue: edit,
    editor: editor,
    choices: choices,
    hint: hint,
  );
  const long = RowEditor.multiline;
  const dateHint = '2026-01-31 09:30';
  final rows = switch (q.kind) {
    'contact' => [
      r(Icons.person_rounded, q.str('name'), tr('Full name'), 'name'),
      r(Icons.business_rounded, q.str('org'), tr('Organization'), 'org'),
      r(Icons.badge_rounded, q.str('title'), tr('Job title'), 'title'),
      for (final (i, v) in q.list('phones').indexed)
        r(Icons.call_rounded, v, tr('Phone number'), 'phones', index: i),
      for (final (i, v) in q.list('emails').indexed)
        r(Icons.email_rounded, v, tr('Email address'), 'emails', index: i),
      for (final (i, v) in q.list('urls').indexed)
        r(Icons.language_rounded, v, tr('Website'), 'urls', index: i),
      r(Icons.home_rounded, q.str('address'), tr('Address'), 'address'),
      r(
        Icons.short_text_rounded,
        q.str('note'),
        tr('Note'),
        'note',
        editor: long,
      ),
    ],
    'wifi' => [
      r(Icons.wifi_rounded, q.str('ssid'), tr('Network name'), 'ssid'),
      r(
        Icons.shield_rounded,
        q.str('security'),
        tr('Protocol'),
        'security',
        editor: RowEditor.choice,
        choices: [
          for (final p in {'WPA', 'WPA2', 'WPA3', 'WEP', q.str('security')})
            (p, p),
          ('nopass', tr('No password')),
        ],
      ),
      r(
        Icons.lock_outline_rounded,
        q.str('password').isNotEmpty ? q.str('password') : tr('No password'),
        tr('Password'),
        'password',
        edit: q.str('password'),
      ),
      r(
        Icons.visibility_off_rounded,
        q.fields['hidden'] == true ? tr('Yes') : '',
        tr('Hidden network'),
        'hidden',
        edit: 'true',
        editor: RowEditor.choice,
        choices: [('true', tr('Yes')), ('false', tr('No'))],
      ),
    ],
    'event' => [
      r(
        Icons.text_fields_rounded,
        q.str('summary'),
        tr('Event name'),
        'summary',
      ),
      r(
        Icons.pin_drop_rounded,
        q.str('location'),
        tr('Location name'),
        'location',
      ),
      r(
        Icons.access_time_filled_rounded,
        formatIcsDatetime(q.str('start')),
        tr('Start time'),
        'start',
        edit: icsEditValue(q.str('start')),
        hint: dateHint,
      ),
      r(
        Icons.access_time_filled_rounded,
        formatIcsDatetime(q.str('end')),
        tr('End time'),
        'end',
        edit: icsEditValue(q.str('end')),
        hint: dateHint,
      ),
      r(
        Icons.subject_rounded,
        q.str('description'),
        tr('Description'),
        'description',
        editor: long,
      ),
    ],
    'email' => [
      r(Icons.person_2_rounded, q.str('to'), tr("Receiver's address"), 'to'),
      r(Icons.short_text_rounded, q.str('subject'), tr('Subject'), 'subject'),
      r(Icons.subject_rounded, q.str('body'), tr('Body'), 'body', editor: long),
    ],
    'sms' => [
      r(
        Icons.call_rounded,
        q.str('number'),
        tr("Receiver's phone number"),
        'number',
      ),
      r(
        Icons.text_fields_rounded,
        q.str('message'),
        tr('Preset message'),
        'message',
        editor: long,
      ),
    ],
    'phone' => [
      r(Icons.call_rounded, q.str('number'), tr('Phone number'), 'number'),
    ],
    'geo' => [
      r(CupertinoIcons.compass_fill, q.str('lat'), tr('Latitude'), 'lat'),
      r(CupertinoIcons.compass_fill, q.str('lng'), tr('Longitude'), 'lng'),
      r(Icons.pin_drop_rounded, q.str('place'), tr('Location name'), 'place'),
    ],
    'otp' => [
      r(Icons.business_rounded, q.str('issuer'), tr('Issuer'), 'issuer'),
      r(Icons.person_rounded, q.str('account'), tr('Account'), 'account'),
      r(Icons.key_rounded, q.str('secret'), tr('Secret key'), 'secret'),
    ],
    'crypto' => [
      r(
        Icons.account_balance_wallet_rounded,
        q.str('address'),
        tr('{currency} address', {'currency': q.str('currency')}),
        'address',
      ),
      r(Icons.payments_rounded, q.str('amount'), tr('Amount'), 'amount'),
      r(Icons.person_rounded, q.str('label'), tr('Recipient'), 'label'),
      r(Icons.short_text_rounded, q.str('message'), tr('Note'), 'message'),
    ],
    'payment' => [
      r(Icons.person_rounded, q.str('name'), tr('Recipient'), 'name'),
      r(Icons.account_balance_rounded, q.str('iban'), 'IBAN', 'iban'),
      r(Icons.account_balance_rounded, q.str('bic'), 'BIC', 'bic'),
      r(
        Icons.payments_rounded,
        q.str('amount'),
        tr('Amount'),
        'amount',
        hint: '12.50 EUR',
      ),
      r(
        Icons.short_text_rounded,
        q.str('reference'),
        tr('Reference'),
        'reference',
      ),
    ],
    'link' => [
      r(Icons.bookmark_rounded, q.str('title'), tr('Title'), 'title'),
      r(Icons.link_rounded, q.str('url'), tr('Content'), 'url'),
    ],
    _ => [
      r(
        Icons.text_fields_rounded,
        q.str('text'),
        tr('Content'),
        'text',
        editor: long,
      ),
    ],
  };
  return rows.where((row) => row.value.isNotEmpty).toList();
}
