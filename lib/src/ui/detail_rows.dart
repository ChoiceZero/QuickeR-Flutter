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

class DetailRow {
  const DetailRow(this.icon, this.value, this.label);
  final IconData icon;
  final String value;
  final String label;
}

/// The (icon, value, label) rows for a parsed QR. Empty optional fields are
/// left out.
List<DetailRow> qrDetailRows(ParsedQr q) {
  DetailRow r(IconData i, String v, String l) => DetailRow(i, v, l);
  final rows = switch (q.kind) {
    'contact' => [
      r(Icons.person_rounded, q.str('name'), tr('Full name')),
      r(Icons.business_rounded, q.str('org'), tr('Organization')),
      r(Icons.badge_rounded, q.str('title'), tr('Job title')),
      for (final v in q.list('phones'))
        r(Icons.call_rounded, v, tr('Phone number')),
      for (final v in q.list('emails'))
        r(Icons.email_rounded, v, tr('Email address')),
      for (final v in q.list('urls'))
        r(Icons.language_rounded, v, tr('Website')),
      r(Icons.home_rounded, q.str('address'), tr('Address')),
      r(Icons.short_text_rounded, q.str('note'), tr('Note')),
    ],
    'wifi' => [
      r(Icons.wifi_rounded, q.str('ssid'), tr('Network name')),
      r(Icons.shield_rounded, q.str('security'), tr('Protocol')),
      r(
        Icons.lock_outline_rounded,
        q.str('password').isNotEmpty ? q.str('password') : tr('No password'),
        tr('Password'),
      ),
      r(
        Icons.visibility_off_rounded,
        q.fields['hidden'] == true ? tr('Yes') : '',
        tr('Hidden network'),
      ),
    ],
    'event' => [
      r(Icons.text_fields_rounded, q.str('summary'), tr('Event name')),
      r(Icons.pin_drop_rounded, q.str('location'), tr('Location name')),
      r(
        Icons.access_time_filled_rounded,
        formatIcsDatetime(q.str('start')),
        tr('Start time'),
      ),
      r(
        Icons.access_time_filled_rounded,
        formatIcsDatetime(q.str('end')),
        tr('End time'),
      ),
      r(Icons.subject_rounded, q.str('description'), tr('Description')),
    ],
    'email' => [
      r(Icons.person_2_rounded, q.str('to'), tr("Receiver's address")),
      r(Icons.short_text_rounded, q.str('subject'), tr('Subject')),
      r(Icons.subject_rounded, q.str('body'), tr('Body')),
    ],
    'sms' => [
      r(Icons.call_rounded, q.str('number'), tr("Receiver's phone number")),
      r(Icons.text_fields_rounded, q.str('message'), tr('Preset message')),
    ],
    'phone' => [r(Icons.call_rounded, q.str('number'), tr('Phone number'))],
    'geo' => [
      r(CupertinoIcons.compass_fill, q.str('lat'), tr('Latitude')),
      r(CupertinoIcons.compass_fill, q.str('lng'), tr('Longitude')),
      r(Icons.pin_drop_rounded, q.str('place'), tr('Location name')),
    ],
    'otp' => [
      r(Icons.business_rounded, q.str('issuer'), tr('Issuer')),
      r(Icons.person_rounded, q.str('account'), tr('Account')),
      r(Icons.key_rounded, q.str('secret'), tr('Secret key')),
    ],
    'crypto' => [
      r(
        Icons.account_balance_wallet_rounded,
        q.str('address'),
        tr('{currency} address', {'currency': q.str('currency')}),
      ),
      r(Icons.payments_rounded, q.str('amount'), tr('Amount')),
      r(Icons.person_rounded, q.str('label'), tr('Recipient')),
      r(Icons.short_text_rounded, q.str('message'), tr('Note')),
    ],
    'payment' => [
      r(Icons.person_rounded, q.str('name'), tr('Recipient')),
      r(Icons.account_balance_rounded, q.str('iban'), 'IBAN'),
      r(Icons.account_balance_rounded, q.str('bic'), 'BIC'),
      r(Icons.payments_rounded, q.str('amount'), tr('Amount')),
      r(Icons.short_text_rounded, q.str('reference'), tr('Reference')),
    ],
    'link' => [r(Icons.link_rounded, q.str('url'), tr('Content'))],
    _ => [r(Icons.text_fields_rounded, q.str('text'), tr('Content'))],
  };
  return rows.where((row) => row.value.isNotEmpty).toList();
}
