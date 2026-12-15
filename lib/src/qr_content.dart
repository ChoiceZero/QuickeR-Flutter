// Building and reading QR payloads: vCards, Wi-Fi, e-mail, SMS, events...
//
// QRs imported from other apps follow the same formats with different
// spellings: any letter case for the prefix, fields in any order, escaped
// separators. parseQrContent reads all of them into one shape per kind.
import 'dart:convert';

import 'i18n.dart';

part 'qr_edit.dart';

// ---------------------------------------------------------------------------
// Small Python-like string helpers
// ---------------------------------------------------------------------------

/// (before, separator, after) like Python's str.partition.
(String, String, String) partition(String s, String sep) {
  final i = s.indexOf(sep);
  if (i < 0) return (s, '', '');
  return (s.substring(0, i), sep, s.substring(i + sep.length));
}

/// Like Python's str.rpartition.
(String, String, String) rpartition(String s, String sep) {
  final i = s.lastIndexOf(sep);
  if (i < 0) return ('', '', s);
  return (s.substring(0, i), sep, s.substring(i + sep.length));
}

String _lstripChars(String s, String chars) {
  var i = 0;
  while (i < s.length && chars.contains(s[i])) {
    i++;
  }
  return s.substring(i);
}

String _rstripChars(String s, String chars) {
  var i = s.length;
  while (i > 0 && chars.contains(s[i - 1])) {
    i--;
  }
  return s.substring(0, i);
}

final _lineBreak = RegExp(r'\r\n|\n|\r');
final _fold = RegExp(r'\r?\n[ \t]');

/// Percent-decodes like Python's urllib.parse.unquote(_plus): malformed
/// escapes are kept as they are, and invalid UTF-8 never throws.
String unquote(String s, {bool plus = false}) {
  if (plus) s = s.replaceAll('+', ' ');
  if (!s.contains('%')) return s;
  final out = <int>[];
  final bytes = utf8.encode(s);
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b == 0x25 && i + 2 < bytes.length) {
      final hex = String.fromCharCodes(bytes.sublist(i + 1, i + 3));
      final v = int.tryParse(hex, radix: 16);
      if (v != null && RegExp(r'^[0-9a-fA-F]{2}$').hasMatch(hex)) {
        out.add(v);
        i += 2;
        continue;
      }
    }
    out.add(b);
  }
  return utf8.decode(out, allowMalformed: true);
}

/// Percent-encodes like Python's urllib.parse.quote (safe characters: '/').
String quote(String s) {
  final sb = StringBuffer();
  for (final b in utf8.encode(s)) {
    final c = String.fromCharCode(b);
    if (RegExp(r'[A-Za-z0-9_.\-~/]').hasMatch(c)) {
      sb.write(c);
    } else {
      sb.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return sb.toString();
}

/// Python's urllib.parse.parse_qsl: blank values are dropped.
List<(String, String)> parseQsl(String query) {
  final pairs = <(String, String)>[];
  for (final part in query.split('&')) {
    if (part.isEmpty) continue;
    final (k, sep, v) = partition(part, '=');
    if (sep.isEmpty || v.isEmpty) continue;
    pairs.add((unquote(k, plus: true), unquote(v, plus: true)));
  }
  return pairs;
}

// ---------------------------------------------------------------------------
// iCalendar dates
// ---------------------------------------------------------------------------

/// Turns an iCalendar date-time (20260131T093000, 20260131T093000Z) or date
/// (20260131) into readable text. Anything else is returned as is.
String formatIcsDatetime(String value) {
  final m = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2}))?',
  ).firstMatch(value.trim());
  if (m == null) return value;
  final date = '${m.group(1)}-${m.group(2)}-${m.group(3)}';
  if (m.group(4) == null) return date;
  return tr('Day: {date} Time: {time}', {
    'date': date,
    'time': '${m.group(4)}:${m.group(5)}',
  });
}

// ---------------------------------------------------------------------------
// vCard (contact)
// ---------------------------------------------------------------------------

bool isVcard(String text) =>
    text.trimLeft().toUpperCase().startsWith('BEGIN:VCARD');

/// Escapes a vCard TEXT value (RFC 2426 / 6350): \ ; , and newlines.
String vcardEscape(String? value) => (value ?? '')
    .trim()
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\n');

String vcardUnescape(String? value) => (value ?? '').replaceAllMapped(
  RegExp(r'\\([\s\S])'),
  (m) => (m.group(1) == 'n' || m.group(1) == 'N') ? '\n' : m.group(1)!,
);

/// Splits a structured vCard value on [sep], ignoring escaped separators.
List<String> vcardSplit(String value, [String sep = ';']) {
  final parts = <String>[];
  final current = StringBuffer();
  var i = 0;
  while (i < value.length) {
    final ch = value[i];
    if (ch == r'\' && i + 1 < value.length) {
      current.write(value.substring(i, i + 2));
      i += 2;
      continue;
    }
    if (ch == sep) {
      parts.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
    i++;
  }
  parts.add(current.toString());
  return parts;
}

/// Builds a vCard 3.0 string. Empty optional fields are omitted.
String buildVcard({
  String first = '',
  String last = '',
  String org = '',
  String jobTitle = '',
  String phone = '',
  String email = '',
  String website = '',
  String street = '',
  String city = '',
  String postal = '',
  String country = '',
}) {
  first = first.trim();
  last = last.trim();
  final fullName = [first, last].where((p) => p.isNotEmpty).join(' ');
  final lines = [
    'BEGIN:VCARD',
    'VERSION:3.0',
    'N:${vcardEscape(last)};${vcardEscape(first)};;;',
    'FN:${vcardEscape(fullName)}',
  ];
  if (org.trim().isNotEmpty) lines.add('ORG:${vcardEscape(org)}');
  if (jobTitle.trim().isNotEmpty) lines.add('TITLE:${vcardEscape(jobTitle)}');
  if (phone.trim().isNotEmpty) lines.add('TEL;TYPE=CELL:${phone.trim()}');
  if (email.trim().isNotEmpty) {
    lines.add('EMAIL;TYPE=INTERNET:${email.trim()}');
  }
  if (website.trim().isNotEmpty) lines.add('URL:${website.trim()}');
  if ([street, city, postal, country].any((v) => v.trim().isNotEmpty)) {
    lines.add(
      'ADR;TYPE=HOME:;;${vcardEscape(street)};${vcardEscape(city)};;'
      '${vcardEscape(postal)};${vcardEscape(country)}',
    );
  }
  lines.add('END:VCARD');
  return lines.join('\r\n');
}

Map<String, Object> _emptyContact() => {
  'name': '',
  'org': '',
  'title': '',
  'phones': <String>[],
  'emails': <String>[],
  'urls': <String>[],
  'address': '',
  'note': '',
};

List<String> _padded(List<String> parts, int n) =>
    [...parts, ...List.filled(n, '')].sublist(0, n);

/// Parses a vCard (2.1, 3.0 or 4.0) into the fields QuickeR displays.
/// Tolerates folded lines, property groups (item1.TEL) and parameters.
Map<String, Object> parseVcard(String text) {
  final unfolded = text.replaceAll(_fold, '');
  final props = <(String, String)>[];
  for (final line in unfolded.split(_lineBreak)) {
    if (!line.contains(':')) continue;
    final (head, _, value) = partition(line, ':');
    final name = head.split(';').first.split('.').last.trim().toUpperCase();
    props.add((name, value.trim()));
  }

  final c = _emptyContact();
  var structuredName = '';
  for (final (name, value) in props) {
    if (name == 'FN' && (c['name'] as String).isEmpty) {
      c['name'] = vcardUnescape(value).trim();
    } else if (name == 'N' && structuredName.isEmpty) {
      final p = _padded(
        vcardSplit(value),
        5,
      ).map((x) => vcardUnescape(x).trim()).toList();
      // family;given;additional;prefix;suffix
      structuredName = [
        p[3],
        p[1],
        p[2],
        p[0],
        p[4],
      ].where((x) => x.isNotEmpty).join(' ');
    } else if (name == 'ORG' && (c['org'] as String).isEmpty) {
      c['org'] = vcardSplit(value)
          .map((x) => vcardUnescape(x).trim())
          .where((x) => x.isNotEmpty)
          .join(', ');
    } else if (name == 'TITLE' && (c['title'] as String).isEmpty) {
      c['title'] = vcardUnescape(value).trim();
    } else if (name == 'TEL' && value.isNotEmpty) {
      (c['phones'] as List<String>).add(vcardUnescape(value).trim());
    } else if (name == 'EMAIL' && value.isNotEmpty) {
      (c['emails'] as List<String>).add(vcardUnescape(value).trim());
    } else if (name == 'URL' && value.isNotEmpty) {
      (c['urls'] as List<String>).add(value);
    } else if (name == 'ADR' && (c['address'] as String).isEmpty) {
      final p = _padded(
        vcardSplit(value),
        7,
      ).map((x) => vcardUnescape(x).trim()).toList();
      // pobox;ext;street;locality;region;postal;country
      final cityLine = [p[5], p[3]].where((x) => x.isNotEmpty).join(' ');
      c['address'] = [
        p[0],
        p[1],
        p[2],
        cityLine,
        p[4],
        p[6],
      ].where((x) => x.isNotEmpty).join(', ');
    } else if (name == 'NOTE' && (c['note'] as String).isEmpty) {
      c['note'] = vcardUnescape(value).trim();
    }
  }
  if ((c['name'] as String).isEmpty) c['name'] = structuredName;
  return c;
}

// ---------------------------------------------------------------------------
// QR content parsing
// ---------------------------------------------------------------------------

const cryptoSchemes = {
  'bitcoin': 'Bitcoin',
  'bitcoincash': 'Bitcoin Cash',
  'litecoin': 'Litecoin',
  'ethereum': 'Ethereum',
  'dogecoin': 'Dogecoin',
  'dash': 'Dash',
  'monero': 'Monero',
  'zcash': 'Zcash',
  'solana': 'Solana',
  'lightning': 'Lightning',
  'ripple': 'XRP',
  'cardano': 'Cardano',
  'tron': 'Tron',
};

/// Returns [text] without the first matching prefix (any case), or null.
String? _afterPrefix(String text, List<String> prefixes) {
  for (final prefix in prefixes) {
    if (text.length >= prefix.length &&
        text.substring(0, prefix.length).toUpperCase() ==
            prefix.toUpperCase()) {
      return text.substring(prefix.length);
    }
  }
  return null;
}

String _unescape(String value) =>
    value.replaceAllMapped(RegExp(r'\\([\s\S])'), (m) => m.group(1)!);

/// Reads 'KEY:value;KEY:value;;' (WIFI, MECARD, MATMSG, BIZCARD) into
/// (KEY, value) pairs, honouring backslash-escaped separators.
List<(String, String)> _keyValues(String body) {
  final pairs = <(String, String)>[];
  for (final part in vcardSplit(body)) {
    if (!part.contains(':')) continue;
    final (key, _, raw) = partition(part, ':');
    var value = _unescape(raw);
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }
    pairs.add((key.trim().toUpperCase(), value));
  }
  return pairs;
}

/// First value of each key wins.
Map<String, String> _firstWins(List<(String, String)> pairs) {
  final m = <String, String>{};
  for (final (k, v) in pairs) {
    m.putIfAbsent(k, () => v);
  }
  return m;
}

/// Parses a URI query. Many generators form-encode it, so '+' reads as a
/// space (QuickeR's own codes percent-encode a literal '+').
Map<String, String> _uriQuery(String query) {
  final params = <String, String>{};
  for (final part in query.split('&')) {
    final (key, _, value) = partition(part, '=');
    if (key.isNotEmpty && !params.containsKey(key.toLowerCase())) {
      params[key.toLowerCase()] = unquote(value, plus: true);
    }
  }
  return params;
}

Map<String, Object> _contactFromPairs(
  List<(String, String)> pairs,
  Map<String, String> names,
) {
  final c = _emptyContact();
  var first = '', last = '';
  for (final (key, raw) in pairs) {
    final value = raw.trim();
    final field = names[key];
    if (value.isEmpty || field == null) continue;
    if (field == 'phones' || field == 'emails' || field == 'urls') {
      (c[field] as List<String>).add(value);
    } else if (field == 'first') {
      if (first.isEmpty) first = value;
    } else if (field == 'last') {
      if (last.isEmpty) last = value;
    } else if ((c[field] as String).isEmpty) {
      c[field] = value;
    }
  }
  c['name'] = [first, last].where((p) => p.isNotEmpty).join(' ');
  return c;
}

Map<String, Object> _parseMecard(String body) {
  final pairs = <(String, String)>[];
  for (final (key, value) in _keyValues(body)) {
    if (key == 'N' && value.contains(',')) {
      // MECARD names are "Last,First"
      final (last, _, first) = partition(value, ',');
      pairs.addAll([('FIRST', first), ('N', last)]);
    } else {
      pairs.add((key, value));
    }
  }
  return _contactFromPairs(pairs, const {
    'FIRST': 'first',
    'N': 'last',
    'ORG': 'org',
    'TEL': 'phones',
    'EMAIL': 'emails',
    'URL': 'urls',
    'ADR': 'address',
    'NOTE': 'note',
  });
}

Map<String, Object> _parseBizcard(String body) =>
    _contactFromPairs(_keyValues(body), const {
      'N': 'first',
      'X': 'last',
      'T': 'title',
      'C': 'org',
      'B': 'phones',
      'M': 'phones',
      'E': 'emails',
      'A': 'address',
    });

Map<String, Object> _parseEvent(String text) {
  final unfolded = text.replaceAll(_fold, '');
  const wanted = {
    'SUMMARY': 'summary',
    'LOCATION': 'location',
    'DTSTART': 'start',
    'DTEND': 'end',
    'DESCRIPTION': 'description',
  };
  final event = <String, Object>{for (final v in wanted.values) v: ''};
  for (final line in unfolded.split(_lineBreak)) {
    final (head, sep, value) = partition(line, ':');
    final name = head.split(';').first.trim().toUpperCase();
    final key = wanted[name];
    if (sep.isNotEmpty && key != null && (event[key] as String).isEmpty) {
      event[key] = vcardUnescape(value).trim();
    }
  }
  return event;
}

/// SMSTO:number:message, or the URI form sms:number?body=message.
Map<String, Object> _parseSms(String rest, {required bool plusPrefix}) {
  String number, message;
  if (rest.contains('?')) {
    final (n, _, query) = partition(rest, '?');
    number = n;
    message = _uriQuery(query)['body'] ?? '';
  } else {
    final (n, _, m) = partition(rest, ':');
    number = n;
    message = m;
  }
  number = _rstripChars(unquote(number).trim(), ';');
  // QuickeR's own SMSTO codes store the country code without its "+".
  if (plusPrefix && number.isNotEmpty && RegExp(r'^\d').hasMatch(number)) {
    number = '+$number';
  }
  return {'number': number, 'message': message};
}

Map<String, Object> _parseGeo(String rest) {
  final (coords, _, query) = partition(rest, '?');
  final (lat, _, lng) = partition(coords.split(';').first, ',');
  var place = _uriQuery(query)['q'] ?? '';
  final label = RegExp(r'\((.*)\)\s*$').firstMatch(place); // q=lat,lng(Label)
  if (label != null) place = label.group(1)!;
  return {
    'lat': lat.trim(),
    'lng': lng.split(',').first.trim(),
    'place': place.trim(),
  };
}

Map<String, Object> _parseOtpauth(String text) {
  // urlsplit: scheme://netloc/path?query#fragment
  var rest = partition(text, '://').$3;
  rest = partition(rest, '#').$1;
  final (beforeQuery, _, query) = partition(rest, '?');
  final slash = beforeQuery.indexOf('/');
  final netloc = slash < 0 ? beforeQuery : beforeQuery.substring(0, slash);
  final path = slash < 0 ? '' : beforeQuery.substring(slash);
  final params = {for (final (k, v) in parseQsl(query)) k.toLowerCase(): v};
  final label = unquote(_lstripChars(path, '/'));
  final (issuer, _, account) = rpartition(label, ':');
  final issuerParam = params['issuer'] ?? '';
  return {
    'type': netloc.toUpperCase(),
    'issuer': issuerParam.isNotEmpty ? issuerParam : issuer.trim(),
    'account': account.trim(),
    'secret': params['secret'] ?? '',
  };
}

/// EPC / SEPA credit transfer ('BCD' payment QR used by European banks).
Map<String, Object> _parseEpc(List<String> raw) {
  final lines = [...raw.map((l) => l.trim()), ...List.filled(12, '')];
  var amount = lines[7];
  final currency = amount.length >= 3 ? amount.substring(0, 3) : amount;
  if (RegExp(r'^\p{L}+$', unicode: true).hasMatch(currency)) {
    amount = '${amount.substring(currency.length)} ${currency.toUpperCase()}';
  }
  return {
    'name': lines[5],
    'iban': lines[6],
    'bic': lines[4],
    'amount': amount.trim(),
    'reference': lines[9].isNotEmpty ? lines[9] : lines[10],
  };
}

/// What a QR holds: its kind, its fields and the structure it was written
/// in ([format]), which editing keeps.
class ParsedQr {
  const ParsedQr(this.kind, this.fields, [this.format = '']);
  final String kind;
  final Map<String, Object> fields;

  /// vcard, mecard, bizcard, wifi, event, mailto, matmsg, smtp, sms, smsuri,
  /// tel, geo, otpauth, crypto, epc, swiss, mebkm, urlto, link or text.
  final String format;

  String str(String key) => (fields[key] as String?) ?? '';
  List<String> list(String key) => (fields[key] as List<String>?) ?? const [];
}

/// URI schemes without "//" that open an app (music, chats, calls...).
const _appSchemes = {
  'magnet',
  'spotify',
  'facetime',
  'facetime-audio',
  'skype',
  'sip',
  'sips',
  'callto',
  'whatsapp',
  'tg',
  'market',
  'itms-apps',
  'intent',
  'maps',
};

/// Swiss QR-bill ("SPC"): the line of each field.
const _swissLines = {'iban': 3, 'name': 5, 'amount': 18, 'currency': 19};

Map<String, Object> _parseSwiss(List<String> raw) {
  final lines = [...raw.map((l) => l.trim()), ...List.filled(32, '')];
  final amount = [lines[18], lines[19]].where((x) => x.isNotEmpty).join(' ');
  return {
    'name': lines[5],
    'iban': lines[3],
    'bic': '',
    'amount': amount,
    'reference': lines[28].isNotEmpty ? lines[28] : lines[29],
  };
}

bool _isEpc(List<String> lines) =>
    lines.length >= 7 &&
    lines[0].trim() == 'BCD' &&
    const {'SCT', 'INST'}.contains(lines[3].trim().toUpperCase());

bool _isSwiss(List<String> lines) =>
    lines.length >= 20 &&
    lines[0].trim() == 'SPC' &&
    lines[1].trim().startsWith('02');

/// Works out what a QR holds:
///
/// contact  vCard, MECARD or BIZCARD fields
/// wifi     ssid, security, password, hidden
/// event    summary, location, start, end, description (raw iCalendar values)
/// email    to, subject, body (mailto:, MATMSG:, SMTP:)
/// sms      number, message (SMSTO:, SMS:, MMSTO:, sms:...?body=)
/// phone    number
/// geo      lat, lng, place
/// otp      type, issuer, account, secret (otpauth://)
/// crypto   currency, address, amount, label, message (bitcoin: and similar)
/// payment  name, iban, bic, amount, reference (EPC/SEPA "BCD", Swiss "SPC")
/// link     url, title (any URI, MEBKM bookmarks, URLTO:)
/// text     text
ParsedQr parseQrContent(String? text) {
  final raw = text ?? '';
  final stripped = raw.trim();
  final upper = stripped.toUpperCase();
  final lines = stripped.split(_lineBreak);
  String? rest;

  if (isVcard(stripped)) {
    return ParsedQr('contact', parseVcard(stripped), 'vcard');
  }
  if ((rest = _afterPrefix(stripped, ['MECARD:'])) != null) {
    return ParsedQr('contact', _parseMecard(rest!), 'mecard');
  }
  if ((rest = _afterPrefix(stripped, ['BIZCARD:'])) != null) {
    return ParsedQr('contact', _parseBizcard(rest!), 'bizcard');
  }
  if ((rest = _afterPrefix(stripped, ['WIFI:'])) != null) {
    final f = _firstWins(_keyValues(rest!));
    final security = (f['T'] ?? '').trim();
    final open = security.toUpperCase() == 'NOPASS';
    return ParsedQr('wifi', {
      'ssid': f['S'] ?? '',
      'security': open ? '' : security,
      'password': open ? '' : (f['P'] ?? ''),
      'hidden': (f['H'] ?? '').trim().toLowerCase() == 'true',
    }, 'wifi');
  }
  if (upper.startsWith('BEGIN:VCALENDAR') || upper.startsWith('BEGIN:VEVENT')) {
    return ParsedQr('event', _parseEvent(stripped), 'event');
  }
  if ((rest = _afterPrefix(stripped, ['mailto:'])) != null) {
    final (to, _, query) = partition(rest!, '?');
    final params = _uriQuery(query);
    final decodedTo = unquote(to).trim();
    return ParsedQr('email', {
      'to': decodedTo.isNotEmpty ? decodedTo : (params['to'] ?? ''),
      'subject': params['subject'] ?? '',
      'body': params['body'] ?? '',
    }, 'mailto');
  }
  if ((rest = _afterPrefix(stripped, ['MATMSG:'])) != null) {
    final f = _firstWins(_keyValues(rest!));
    return ParsedQr('email', {
      'to': f['TO'] ?? '',
      'subject': f['SUB'] ?? '',
      'body': f['BODY'] ?? '',
    }, 'matmsg');
  }
  if ((rest = _afterPrefix(stripped, ['SMTP:'])) != null) {
    final (to, _, r1) = partition(rest!, ':');
    final (subject, _, body) = partition(r1, ':');
    return ParsedQr('email', {
      'to': to,
      'subject': subject,
      'body': body,
    }, 'smtp');
  }
  if ((rest = _afterPrefix(stripped, ['SMSTO:', 'MMSTO:'])) != null) {
    return ParsedQr(
      'sms',
      _parseSms(rest!, plusPrefix: stripped.startsWith('SMSTO')),
      rest.contains('?') ? 'smsuri' : 'sms',
    );
  }
  if ((rest = _afterPrefix(stripped, ['SMS:', 'MMS:'])) != null) {
    return ParsedQr(
      'sms',
      _parseSms(rest!, plusPrefix: false),
      rest.contains('?') ? 'smsuri' : 'sms',
    );
  }
  if ((rest = _afterPrefix(stripped, ['tel:'])) != null) {
    return ParsedQr('phone', {
      'number': unquote(_lstripChars(rest!, '/')).trim(),
    }, 'tel');
  }
  if ((rest = _afterPrefix(stripped, ['geo:'])) != null) {
    return ParsedQr('geo', _parseGeo(rest!), 'geo');
  }
  if (upper.startsWith('OTPAUTH://')) {
    return ParsedQr('otp', _parseOtpauth(stripped), 'otpauth');
  }
  final (scheme, sep, after) = partition(stripped, ':');
  if (sep.isNotEmpty &&
      cryptoSchemes.containsKey(scheme.toLowerCase()) &&
      !RegExp(r'\s').hasMatch(stripped)) {
    final (address, _, query) = partition(_lstripChars(after, '/'), '?');
    final params = {for (final (k, v) in parseQsl(query)) k.toLowerCase(): v};
    return ParsedQr('crypto', {
      'currency': cryptoSchemes[scheme.toLowerCase()]!,
      'address': address,
      'amount': params['amount'] ?? '',
      'label': params['label'] ?? '',
      'message': params['message'] ?? '',
    }, 'crypto');
  }
  if (_isEpc(lines)) return ParsedQr('payment', _parseEpc(lines), 'epc');
  if (_isSwiss(lines)) return ParsedQr('payment', _parseSwiss(lines), 'swiss');
  if ((rest = _afterPrefix(stripped, ['MEBKM:'])) != null) {
    final f = _firstWins(_keyValues(rest!));
    return ParsedQr('link', {
      'url': f['URL'] ?? '',
      'title': f['TITLE'] ?? '',
    }, 'mebkm');
  }
  if ((rest = _afterPrefix(stripped, ['URLTO:'])) != null) {
    return ParsedQr('link', {'url': rest!.trim(), 'title': ''}, 'urlto');
  }
  if (RegExp(
        r'^[a-z][a-z0-9+.\-]*://\S+$',
        caseSensitive: false,
      ).hasMatch(stripped) ||
      RegExp(r'^www\.\S+$', caseSensitive: false).hasMatch(stripped) ||
      (sep.isNotEmpty &&
          _appSchemes.contains(scheme.toLowerCase()) &&
          !RegExp(r'\s').hasMatch(stripped))) {
    return ParsedQr('link', {'url': stripped, 'title': ''}, 'link');
  }
  return ParsedQr('text', {'text': raw}, 'text');
}

/// The name a library row shows for a QR: the most telling field of its
/// content, or the raw content.
String displayNameOf(String content) {
  ParsedQr p;
  try {
    p = parseQrContent(content);
  } catch (_) {
    return content;
  }
  String join(List<String> parts, String sep) =>
      parts.where((x) => x.isNotEmpty).join(sep);
  String or(String a, String b) => a.isNotEmpty ? a : b;
  final name = switch (p.kind) {
    'contact' => or(p.str('name'), tr('Contact')),
    'wifi' => p.str('ssid'),
    'event' => or(p.str('summary'), tr('Event')),
    'email' => p.str('to'),
    'sms' => p.str('number'),
    'phone' => p.str('number'),
    'geo' => or(p.str('place'), join([p.str('lat'), p.str('lng')], ',')),
    'otp' => join([p.str('issuer'), p.str('account')], ' · '),
    'crypto' => or(p.str('label'), p.str('address')),
    'payment' => or(p.str('name'), p.str('iban')),
    'link' => or(p.str('title'), p.str('url')),
    _ => '',
  };
  return name.isNotEmpty ? name : content;
}
