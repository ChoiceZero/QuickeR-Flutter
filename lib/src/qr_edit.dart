// Changing one field of a QR in the structure it was written in, and what
// opening a QR launches.
part of 'qr_content.dart';

/// Why an edited value can't be written. [message] is already translated.
class QrEditException implements Exception {
  const QrEditException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Fields a QR of each kind can't do without.
const _requiredFields = {
  'contact': {'name'},
  'wifi': {'ssid'},
  'email': {'to'},
  'sms': {'number'},
  'phone': {'number'},
  'geo': {'lat', 'lng'},
  'otp': {'secret'},
  'crypto': {'address'},
  'payment': {'name', 'iban'},
  'link': {'url'},
  'text': {'text'},
};

/// [content] with the field [key] (item [index] of a list field such as
/// phones) set to [value].
///
/// The structure stays the same (a MECARD stays a MECARD, a mailto: keeps
/// its cc...) and so does everything the app doesn't show. An empty value
/// removes an optional field. Throws [QrEditException] when [value] can't be
/// written.
String editQrContent(
  String content,
  String key,
  String value, {
  int index = 0,
}) {
  final q = parseQrContent(content);
  if (q.kind != 'text') value = value.trim();
  if (value.isEmpty && (_requiredFields[q.kind]?.contains(key) ?? false)) {
    throw QrEditException(tr('This field cannot be empty.'));
  }
  final text = content.trim();
  String prefix(int n) => text.substring(0, n);
  String body(int n) => text.substring(n);
  switch (q.format) {
    case 'vcard':
      return _editVcard(text, key, value, index);
    case 'mecard':
      return prefix(7) + _editMecard(body(7), key, value, index);
    case 'bizcard':
      return prefix(8) + _editBizcard(body(8), key, value, index);
    case 'wifi':
      return prefix(5) + _editWifi(body(5), key, value);
    case 'event':
      return _editEvent(text, key, value);
    case 'mailto':
      return _editMailto(text, key, value);
    case 'matmsg':
      final kv = _KeyValues(body(7));
      kv.put({'TO': 'to', 'SUB': 'subject', 'BODY': 'body'}.keyFor(key), value);
      return prefix(7) + kv.toString();
    case 'smtp':
      final f = {...q.fields, key: value};
      return '${prefix(5)}${f['to']}:${f['subject']}:${f['body']}';
    case 'sms':
      final f = {...q.fields, key: value};
      final head = partition(text, ':').$1;
      return '$head:${f['number']}:${f['message']}';
    case 'smsuri':
      return _editSmsUri(text, key, value);
    case 'tel':
      return '${prefix(4)}$value';
    case 'geo':
      return _editGeo(text, key, value);
    case 'otpauth':
      return _editOtpauth(text, key, value);
    case 'crypto':
      return _editCrypto(text, key, value);
    case 'epc':
      return _editPaymentLines(
        text,
        key,
        value,
        const {'bic': 4, 'name': 5, 'iban': 6},
        amountLine: 7,
        currencyLine: null,
        referenceLines: (9, 10),
      );
    case 'swiss':
      return _editPaymentLines(
        text,
        key,
        value,
        {'iban': _swissLines['iban']!, 'name': _swissLines['name']!},
        amountLine: _swissLines['amount']!,
        currencyLine: _swissLines['currency'],
        referenceLines: (28, 29),
      );
    case 'mebkm':
      final kv = _KeyValues(body(6));
      kv.put({'URL': 'url', 'TITLE': 'title'}.keyFor(key), value);
      return prefix(6) + kv.toString();
    case 'urlto':
      return '${prefix(6)}$value';
    default: // link, text
      return value;
  }
}

extension on Map<String, String> {
  /// The key whose value is [field].
  String keyFor(String field) =>
      entries.firstWhere((e) => e.value == field).key;
}

/// Splits "Ada Lovelace" into (first, last): the last word is the family name.
(String, String) _splitName(String name) {
  final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length < 2) return (name, '');
  return (words.sublist(0, words.length - 1).join(' '), words.last);
}

// ---------------------------------------------------------------------------
// Line based: vCard and iCalendar
// ---------------------------------------------------------------------------

class _Lines {
  _Lines(String text, this.end)
    : lines = text.replaceAll(_fold, '').split(_lineBreak);

  final List<String> lines;

  /// The line new properties go before (END:VCARD, END:VEVENT).
  final String end;

  static String nameOf(String line) => partition(
    line,
    ':',
  ).$1.split(';').first.split('.').last.trim().toUpperCase();

  /// The line of the [n]th [prop] that holds a value, or -1.
  int find(String prop, [int n = 0]) {
    var seen = 0;
    for (var i = 0; i < lines.length; i++) {
      final (_, sep, value) = partition(lines[i], ':');
      if (sep.isEmpty || nameOf(lines[i]) != prop || value.trim().isEmpty) {
        continue;
      }
      if (seen++ == n) return i;
    }
    return -1;
  }

  /// Sets the [n]th [prop] to [value] (already escaped), keeping its
  /// parameters. An empty value removes it.
  void put(String prop, String value, {int n = 0, String? head}) {
    final i = find(prop, n);
    if (value.isEmpty) {
      if (i >= 0) lines.removeAt(i);
      return;
    }
    if (i >= 0) {
      lines[i] = '${head ?? _plainHead(partition(lines[i], ':').$1)}:$value';
      return;
    }
    final at = lines.lastIndexWhere((l) => l.trim().toUpperCase() == end);
    lines.insert(at < 0 ? lines.length : at, '${head ?? prop}:$value');
  }

  String valueOf(int i) => i < 0 ? '' : partition(lines[i], ':').$3;
  String headOf(int i) => i < 0 ? '' : partition(lines[i], ':').$1;

  @override
  String toString() => lines.join('\r\n');
}

/// A property head without the encoding parameters of the old value (vCard
/// 2.1 QUOTED-PRINTABLE), since the new value is plain text.
String _plainHead(String head) => head
    .split(';')
    .where((p) {
      final u = p.trim().toUpperCase();
      return !(u.startsWith('ENCODING=') ||
          u.startsWith('CHARSET=') ||
          u == 'QUOTED-PRINTABLE');
    })
    .join(';');

String _editVcard(String text, String key, String value, int index) {
  final v = _Lines(text, 'END:VCARD');
  switch (key) {
    case 'name':
      final (first, last) = _splitName(value);
      v
        ..put('FN', vcardEscape(value))
        ..put('N', '${vcardEscape(last)};${vcardEscape(first)};;;');
    case 'org':
      v.put('ORG', vcardEscape(value));
    case 'title':
      v.put('TITLE', vcardEscape(value));
    case 'note':
      v.put('NOTE', vcardEscape(value));
    case 'address':
      v.put('ADR', value.isEmpty ? '' : ';;${vcardEscape(value)};;;;');
    case 'phones':
      v.put('TEL', vcardEscape(value), n: index);
    case 'emails':
      v.put('EMAIL', vcardEscape(value), n: index);
    case 'urls':
      v.put('URL', value, n: index);
  }
  return v.toString();
}

/// '2026-01-31 09:30' (or '2026-01-31') for an iCalendar date-time, the way
/// the editor shows it.
String icsEditValue(String raw) {
  final m = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2}))?',
  ).firstMatch(raw.trim());
  if (m == null) return raw;
  final date = '${m[1]}-${m[2]}-${m[3]}';
  return m[4] == null ? date : '$date ${m[4]}:${m[5]}';
}

String _editEvent(String text, String key, String value) {
  final v = _Lines(text, 'END:VEVENT');
  const props = {
    'summary': 'SUMMARY',
    'location': 'LOCATION',
    'description': 'DESCRIPTION',
    'start': 'DTSTART',
    'end': 'DTEND',
  };
  final prop = props[key]!;
  if (prop != 'DTSTART' && prop != 'DTEND') {
    v.put(prop, vcardEscape(value));
    return v.toString();
  }
  if (value.isEmpty) {
    v.put(prop, '');
    return v.toString();
  }
  final m = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T]+(\d{1,2}):(\d{2}))?$',
  ).firstMatch(value);
  final month = int.tryParse(m?[2] ?? '') ?? 0;
  final day = int.tryParse(m?[3] ?? '') ?? 0;
  final hour = int.tryParse(m?[4] ?? '0') ?? 0;
  final minute = int.tryParse(m?[5] ?? '0') ?? 0;
  if (m == null ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59) {
    throw QrEditException(
      tr('Please enter a date like 2026-01-31 or 2026-01-31 09:30.'),
    );
  }
  String two(String? s) => s!.padLeft(2, '0');
  final date = '${m[1]}${two(m[2])}${two(m[3])}';
  final i = v.find(prop);
  final utc = v.valueOf(i).trim().toUpperCase().endsWith('Z');
  final params = (i < 0 ? prop : _plainHead(v.headOf(i)))
      .split(';')
      .where((p) => p.trim().toUpperCase() != 'VALUE=DATE')
      .toList();
  if (m[4] == null) {
    params.add('VALUE=DATE');
    v.put(prop, date, head: params.join(';'));
  } else {
    v.put(
      prop,
      '${date}T${two(m[4])}${two(m[5])}00${utc ? 'Z' : ''}',
      head: params.join(';'),
    );
  }
  return v.toString();
}

// ---------------------------------------------------------------------------
// KEY:value; based: MECARD, BIZCARD, WIFI, MATMSG, MEBKM
// ---------------------------------------------------------------------------

/// Backslash-escapes the characters these formats use as separators.
String _kvEscape(String v) =>
    v.replaceAllMapped(RegExp(r'[\\;,:"]'), (m) => '\\${m[0]}');

class _KeyValues {
  _KeyValues(String body) : parts = vcardSplit(body);

  final List<String> parts;

  static String keyOf(String part) =>
      partition(part, ':').$1.trim().toUpperCase();

  /// The part of the [n]th key in [keys] that holds a value, or -1.
  int find(Set<String> keys, [int n = 0]) {
    var seen = 0;
    for (var i = 0; i < parts.length; i++) {
      final (_, sep, value) = partition(parts[i], ':');
      if (sep.isEmpty || !keys.contains(keyOf(parts[i])) || value.isEmpty) {
        continue;
      }
      if (seen++ == n) return i;
    }
    return -1;
  }

  /// Sets the [n]th [key] (or any of [alternatives]) to [value]. An empty
  /// value removes it. [raw] values are written without escaping.
  void put(
    String key,
    String value, {
    int n = 0,
    Set<String> alternatives = const {},
    bool raw = false,
  }) {
    final i = find({key, ...alternatives}, n);
    if (value.isEmpty) {
      if (i >= 0) parts.removeAt(i);
      return;
    }
    final escaped = raw ? value : _kvEscape(value);
    if (i >= 0) {
      parts[i] = '${partition(parts[i], ':').$1}:$escaped';
      return;
    }
    var at = parts.length;
    while (at > 0 && parts[at - 1].trim().isEmpty) {
      at--;
    }
    parts.insert(at, '$key:$escaped');
  }

  String get(String key) {
    final i = find({key});
    return i < 0 ? '' : partition(parts[i], ':').$3;
  }

  @override
  String toString() => parts.join(';');
}

String _editMecard(String body, String key, String value, int index) {
  final kv = _KeyValues(body);
  switch (key) {
    case 'name':
      final (first, last) = _splitName(value);
      kv.put(
        'N',
        last.isEmpty
            ? _kvEscape(first)
            : '${_kvEscape(last)},${_kvEscape(first)}',
        raw: true,
      );
    case 'phones':
      kv.put('TEL', value, n: index);
    case 'emails':
      kv.put('EMAIL', value, n: index);
    case 'urls':
      kv.put('URL', value, n: index);
    default:
      kv.put(
        const {
          'org': 'ORG',
          'title': 'TITLE',
          'address': 'ADR',
          'note': 'NOTE',
        }[key]!,
        value,
      );
  }
  return kv.toString();
}

String _editBizcard(String body, String key, String value, int index) {
  final kv = _KeyValues(body);
  switch (key) {
    case 'name':
      final (first, last) = _splitName(value);
      kv
        ..put('N', first)
        ..put('X', last);
    case 'phones':
      kv.put('B', value, n: index, alternatives: {'M'});
    case 'emails':
      kv.put('E', value, n: index);
    default:
      kv.put(const {'org': 'C', 'title': 'T', 'address': 'A'}[key]!, value);
  }
  return kv.toString();
}

String _editWifi(String body, String key, String value) {
  final kv = _KeyValues(body);
  final open = kv.get('T').toUpperCase() == 'NOPASS' || kv.get('T').isEmpty;
  switch (key) {
    case 'ssid':
      kv.put('S', value);
    case 'password':
      if (value.isEmpty) {
        kv
          ..put('T', 'nopass')
          ..put('P', '');
      } else {
        if (open) kv.put('T', 'WPA');
        kv.put('P', value);
      }
    case 'security':
      if (value.isEmpty || value.toUpperCase() == 'NOPASS') {
        kv
          ..put('T', 'nopass')
          ..put('P', '');
      } else {
        kv.put('T', value);
      }
    case 'hidden':
      kv.put('H', value == 'true' ? 'true' : '');
  }
  return kv.toString();
}

// ---------------------------------------------------------------------------
// URIs: mailto:, sms:, geo:, otpauth://, bitcoin: and the like
// ---------------------------------------------------------------------------

/// The 'key=value' pairs of a URI query, edited without touching the others.
class _Query {
  _Query(String query)
    : pairs = query.split('&').where((p) => p.isNotEmpty).toList();

  final List<String> pairs;

  int _find(String name) => pairs.indexWhere(
    (p) => partition(p, '=').$1.toLowerCase() == name.toLowerCase(),
  );

  bool has(String name) => _find(name) >= 0;

  void put(String name, String value) {
    final i = _find(name);
    if (value.isEmpty) {
      if (i >= 0) pairs.removeAt(i);
      return;
    }
    final pair =
        '${i >= 0 ? partition(pairs[i], '=').$1 : name}=${quote(value)}';
    if (i >= 0) {
      pairs[i] = pair;
    } else {
      pairs.add(pair);
    }
  }

  @override
  String toString() => pairs.isEmpty ? '' : '?${pairs.join('&')}';
}

String _editMailto(String text, String key, String value) {
  final (to, _, query) = partition(text.substring(7), '?');
  final q = _Query(query);
  var address = to;
  switch (key) {
    case 'to':
      if (unquote(to).trim().isEmpty && q.has('to')) {
        q.put('to', value);
      } else {
        address = value;
      }
    default:
      q.put(key, value);
  }
  return '${text.substring(0, 7)}$address$q';
}

String _editSmsUri(String text, String key, String value) {
  final (head, _, rest) = partition(text, ':');
  final (number, _, query) = partition(rest, '?');
  final q = _Query(query);
  if (key == 'number') return '$head:$value$q';
  q.put('body', value);
  return '$head:$number$q';
}

void _checkNumber(String value) {
  if (value.isNotEmpty && double.tryParse(value) == null) {
    throw QrEditException(tr('Please enter a number.'));
  }
}

String _editGeo(String text, String key, String value) {
  final (coords, _, query) = partition(text.substring(4), '?');
  final (main, semi, extra) = partition(coords, ';');
  final q = _Query(query);
  final parts = [...main.split(','), '', ''];
  final count = main.split(',').length.clamp(2, 3);
  switch (key) {
    case 'lat':
      _checkNumber(value);
      parts[0] = value;
    case 'lng':
      _checkNumber(value);
      parts[1] = value;
    case 'place':
      q.put('q', value);
  }
  return '${text.substring(0, 4)}${parts.sublist(0, count).join(',')}'
      '$semi$extra$q';
}

String _editOtpauth(String text, String key, String value) {
  final (beforeFragment, hash, fragment) = partition(text, '#');
  final (head, _, query) = partition(beforeFragment, '?');
  final slash = head.indexOf('/', 'otpauth://'.length);
  final base = slash < 0 ? head : head.substring(0, slash);
  final label = slash < 0 ? '' : unquote(head.substring(slash + 1));
  var (issuer, colon, account) = rpartition(label, ':');
  final q = _Query(query);
  switch (key) {
    case 'issuer':
      if (colon.isNotEmpty) issuer = value;
      if (q.has('issuer') || colon.isEmpty) q.put('issuer', value);
    case 'account':
      account = value;
    case 'secret':
      q.put('secret', value.replaceAll(' ', '').toUpperCase());
  }
  final newLabel = colon.isNotEmpty && issuer.trim().isNotEmpty
      ? '${quote(issuer.trim())}:${quote(account.trim())}'
      : quote(account.trim());
  return '$base/$newLabel$q$hash$fragment';
}

String _editCrypto(String text, String key, String value) {
  final (scheme, _, after) = partition(text, ':');
  final rest = _lstripChars(after, '/');
  final slashes = after.substring(0, after.length - rest.length);
  var (address, _, query) = partition(rest, '?');
  final q = _Query(query);
  switch (key) {
    case 'address':
      address = value;
    case 'amount':
      _checkNumber(value);
      q.put('amount', value);
    default:
      q.put(key, value);
  }
  return '$scheme:$slashes$address$q';
}

/// EPC (SEPA) and Swiss payment codes: one field per line.
String _editPaymentLines(
  String text,
  String key,
  String value,
  Map<String, int> fieldLines, {
  required int amountLine,
  required int? currencyLine,
  required (int, int) referenceLines,
}) {
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final lines = text.split(_lineBreak);
  void set(int i, String v) {
    while (lines.length <= i) {
      lines.add('');
    }
    lines[i] = v;
  }

  String at(int i) => i < lines.length ? lines[i].trim() : '';
  switch (key) {
    case 'amount':
      if (value.isEmpty) {
        set(amountLine, '');
        break;
      }
      final m = RegExp(
        r'^([A-Za-z]{3})?\s*(\d+(?:[.,]\d{1,2})?)\s*([A-Za-z]{3})?$',
      ).firstMatch(value);
      if (m == null) {
        throw QrEditException(tr('Please enter an amount like 12.50 EUR.'));
      }
      final old = currencyLine != null
          ? at(currencyLine)
          : RegExp(r'^[A-Za-z]{3}').stringMatch(at(amountLine)) ?? '';
      final currency = (m[1] ?? m[3] ?? (old.isNotEmpty ? old : 'EUR'))
          .toUpperCase();
      final amount = m[2]!.replaceAll(',', '.');
      if (currencyLine != null) {
        set(amountLine, amount);
        set(currencyLine, currency);
      } else {
        set(amountLine, '$currency$amount');
      }
    case 'reference':
      final (structured, free) = referenceLines;
      set(at(structured).isNotEmpty ? structured : free, value);
    case 'iban':
      set(fieldLines['iban']!, value.replaceAll(' ', '').toUpperCase());
    default:
      set(fieldLines[key]!, value);
  }
  return lines.join(newline);
}

// ---------------------------------------------------------------------------
// New codes of the kinds the creator only learned later
// ---------------------------------------------------------------------------

/// otpauth://totp/Issuer:account?secret=...&issuer=Issuer
String buildOtpauth({
  required String issuer,
  required String account,
  required String secret,
}) {
  final i = issuer.trim(), a = account.trim();
  final label = i.isEmpty ? quote(a) : '${quote(i)}:${quote(a)}';
  final params = [
    'secret=${quote(secret.replaceAll(' ', '').toUpperCase())}',
    if (i.isNotEmpty) 'issuer=${quote(i)}',
  ];
  return 'otpauth://totp/$label?${params.join('&')}';
}

/// bitcoin:address?amount=...&label=...&message=...
String buildCryptoUri({
  required String scheme,
  required String address,
  String amount = '',
  String label = '',
  String message = '',
}) {
  final params = [
    if (amount.trim().isNotEmpty) 'amount=${quote(amount.trim())}',
    if (label.trim().isNotEmpty) 'label=${quote(label.trim())}',
    if (message.trim().isNotEmpty) 'message=${quote(message.trim())}',
  ];
  return '$scheme:${address.trim()}'
      '${params.isEmpty ? '' : '?${params.join('&')}'}';
}

/// An EPC (SEPA credit transfer) code, as European banking apps scan them.
/// [amount] is in euros, like "12.50".
String buildEpc({
  required String name,
  required String iban,
  String bic = '',
  String amount = '',
  String reference = '',
}) {
  final a = amount.trim().replaceAll(',', '.');
  return [
    'BCD',
    '002',
    '1',
    'SCT',
    bic.trim(),
    name.trim(),
    iban.replaceAll(' ', '').toUpperCase(),
    a.isEmpty ? '' : 'EUR$a',
    '',
    '',
    reference.trim(),
  ].join('\n');
}

// ---------------------------------------------------------------------------
// Opening
// ---------------------------------------------------------------------------

/// What opening a QR launches: a web page, a call, a new message or e-mail,
/// a map, an authenticator or wallet app. Null when there is nothing to
/// launch (Wi-Fi, text, contacts and events, which are opened as files).
/// [mobile] maps get a geo: link, desktop ones a web map.
Uri? openTargetOf(String content, {bool mobile = true}) {
  final ParsedQr q;
  try {
    q = parseQrContent(content);
  } catch (_) {
    return null;
  }
  final text = content.trim();
  switch (q.kind) {
    case 'link':
      final url = q.str('url');
      final withScheme =
          RegExp(r'^[a-z][a-z0-9+.\-]*:', caseSensitive: false).hasMatch(url)
          ? url
          : 'https://$url';
      return Uri.tryParse(withScheme);
    case 'phone':
      return Uri(scheme: 'tel', path: q.str('number').replaceAll(' ', ''));
    case 'sms':
      final message = q.str('message');
      return Uri.parse(
        'sms:${q.str('number').replaceAll(' ', '')}'
        '${message.isEmpty ? '' : '?body=${Uri.encodeComponent(message)}'}',
      );
    case 'email':
      final params = [
        if (q.str('subject').isNotEmpty)
          'subject=${Uri.encodeComponent(q.str('subject'))}',
        if (q.str('body').isNotEmpty)
          'body=${Uri.encodeComponent(q.str('body'))}',
      ];
      return Uri.parse(
        'mailto:${q.str('to')}'
        '${params.isEmpty ? '' : '?${params.join('&')}'}',
      );
    case 'geo':
      final lat = q.str('lat'), lng = q.str('lng');
      if (double.tryParse(lat) == null || double.tryParse(lng) == null) {
        return null;
      }
      if (mobile) {
        final place = q.str('place');
        return Uri.parse(
          'geo:$lat,$lng?q=$lat,$lng'
          '${place.isEmpty ? '' : '(${Uri.encodeComponent(place)})'}',
        );
      }
      return Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': '$lat,$lng',
      });
    case 'otp':
    case 'crypto':
      return Uri.tryParse(text);
    default:
      return null;
  }
}
