// QR contents written by other generators are recognised and shown field by
// field. Ported from the Python test suite.
import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/qr_content.dart';
import 'package:quicker/src/ui/detail_rows.dart';

ParsedQr parse(String text) => parseQrContent(text);

void main() {
  group('wifi in any field order', () {
    final cases = [
      ('WIFI:S:Home;T:WPA;P:secret;;', 'Home', 'WPA', 'secret'),
      ('WIFI:T:WPA;S:Home;P:secret;;', 'Home', 'WPA', 'secret'),
      ('wifi:P:secret;S:Home;T:WPA2;H:false;;', 'Home', 'WPA2', 'secret'),
      (r'WIFI:S:"My\;Net";T:WEP;P:p\:a\\ss;;', 'My;Net', 'WEP', r'p:a\ss'),
      ('WIFI:T:nopass;S:Open Cafe;;', 'Open Cafe', '', ''),
      ('WIFI:S:NoType;P:pw;;', 'NoType', '', 'pw'),
    ];
    for (final (text, ssid, security, password) in cases) {
      test(text, () {
        final w = parse(text);
        expect(w.kind, 'wifi');
        expect(
          [w.str('ssid'), w.str('security'), w.str('password')],
          [ssid, security, password],
        );
      });
    }
  });

  test('hidden wifi is flagged', () {
    expect(parse('WIFI:T:WPA;S:Lab;P:x;H:true;;').fields['hidden'], true);
  });

  group('email formats', () {
    final cases = [
      ('mailto:ana@example.com', 'ana@example.com', '', ''),
      (
        'MAILTO:ana@example.com?body=Hi%20there&subject=Lunch',
        'ana@example.com',
        'Lunch',
        'Hi there',
      ),
      (
        'mailto:?to=ana@example.com&subject=C%2B%2B+talk',
        'ana@example.com',
        'C++ talk',
        '',
      ),
      (
        r'MATMSG:TO:ana@example.com;SUB:Lunch;BODY:See you\; at noon;;',
        'ana@example.com',
        'Lunch',
        'See you; at noon',
      ),
      (
        'SMTP:ana@example.com:Lunch:See you',
        'ana@example.com',
        'Lunch',
        'See you',
      ),
    ];
    for (final (text, to, subject, body) in cases) {
      test(text, () {
        final e = parse(text);
        expect(e.kind, 'email');
        expect(e.fields, {'to': to, 'subject': subject, 'body': body});
      });
    }
  });

  group('sms formats', () {
    final cases = [
      ('SMSTO:34600111222:Hello', '+34600111222', 'Hello'),
      ('SMSTO:+34600111222:Hi: there', '+34600111222', 'Hi: there'),
      ('smsto:600111222:Hello', '600111222', 'Hello'),
      ('SMS:+1555123:Ping', '+1555123', 'Ping'),
      ('sms:+1555123?body=Call%20me', '+1555123', 'Call me'),
      ('sms:+1555123;?body=Call%20me', '+1555123', 'Call me'),
      ('MMSTO:+1555123:Pic', '+1555123', 'Pic'),
    ];
    for (final (text, number, message) in cases) {
      test(text, () {
        final s = parse(text);
        expect(s.kind, 'sms');
        expect(s.fields, {'number': number, 'message': message});
      });
    }
  });

  test('phone in any case', () {
    expect(parse('tel:+34600111222').fields, {'number': '+34600111222'});
    expect(parse('TEL:+1-555-0100').kind, 'phone');
    expect(parse('TEL:+1-555-0100').fields, {'number': '+1-555-0100'});
  });

  group('geo with altitude and labels', () {
    final cases = [
      ('geo:43.26,-2.93', '43.26', '-2.93', ''),
      ('GEO:43.26,-2.93,120', '43.26', '-2.93', ''),
      (
        'geo:43.26,-2.93?q=Guggenheim+Bilbao',
        '43.26',
        '-2.93',
        'Guggenheim Bilbao',
      ),
      ('geo:0,0?q=43.26,-2.93(Museum)', '0', '0', 'Museum'),
      ('geo:43.26,-2.93;u=35', '43.26', '-2.93', ''),
    ];
    for (final (text, lat, lng, place) in cases) {
      test(text, () {
        final g = parse(text);
        expect(g.kind, 'geo');
        expect(g.fields, {'lat': lat, 'lng': lng, 'place': place});
      });
    }
  });

  test('event with parameters and folded lines', () {
    const ics =
        'BEGIN:VEVENT\r\nUID:42\r\nSUMMARY:Team\r\n  sync\r\n'
        'DTSTART;TZID=Europe/Madrid:20261201T093000\r\nDTEND;VALUE=DATE:20261202\r\n'
        'LOCATION:Room 4\\, floor 2\r\nEND:VEVENT';
    final e = parse(ics);
    expect(e.kind, 'event');
    expect(e.str('summary'), 'Team sync');
    expect(e.str('location'), 'Room 4, floor 2');
    expect(formatIcsDatetime(e.str('start')), 'Day: 2026-12-01 Time: 09:30');
    expect(formatIcsDatetime(e.str('end')), '2026-12-02');
  });

  test("QuickeR's own event without times", () {
    final e = parse(
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Party\r\nLOCATION:Home\r\nEND:VEVENT\r\nEND:VCALENDAR',
    );
    expect(
      [e.kind, e.str('summary'), e.str('location'), e.str('start')],
      ['event', 'Party', 'Home', ''],
    );
  });

  test('MECARD contact', () {
    final c = parse(
      r'MECARD:N:Doe,John;TEL:+1555;TEL:+1666;EMAIL:j@x.com;URL:http\://x.com;ADR:1 Main St;;',
    );
    expect(c.kind, 'contact');
    expect(c.str('name'), 'John Doe');
    expect(c.list('phones'), ['+1555', '+1666']);
    expect(c.list('emails'), ['j@x.com']);
    expect(c.list('urls'), ['http://x.com']);
    expect(c.str('address'), '1 Main St');
  });

  test('BIZCARD contact', () {
    final c = parse(
      'BIZCARD:N:Ana;X:Ruiz;T:CTO;C:Acme;B:+3460;E:ana@acme.io;;',
    );
    expect(c.kind, 'contact');
    expect(
      [c.str('name'), c.str('title'), c.str('org')],
      ['Ana Ruiz', 'CTO', 'Acme'],
    );
    expect(c.list('phones'), ['+3460']);
    expect(c.list('emails'), ['ana@acme.io']);
  });

  test('two-factor setup code', () {
    final o = parse(
      'otpauth://totp/GitHub:alice%40example.com?secret=JBSWY3DP&issuer=GitHub&digits=6',
    );
    expect(o.kind, 'otp');
    expect(
      [o.str('issuer'), o.str('account'), o.str('secret'), o.str('type')],
      ['GitHub', 'alice@example.com', 'JBSWY3DP', 'TOTP'],
    );
  });

  test('crypto payment', () {
    final c = parse(
      'bitcoin:bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh?amount=0.01&label=Shop&message=Order%2042',
    );
    expect(c.kind, 'crypto');
    expect(c.fields, {
      'currency': 'Bitcoin',
      'address': 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
      'amount': '0.01',
      'label': 'Shop',
      'message': 'Order 42',
    });
  });

  test('SEPA payment', () {
    final p = parse(
      'BCD\n002\n1\nSCT\nBPOTBEB1\nRed Cross\nBE72000000001616\nEUR12.50\n\n\nDonation\n',
    );
    expect(p.kind, 'payment');
    expect(
      [p.str('name'), p.str('iban'), p.str('amount'), p.str('reference')],
      ['Red Cross', 'BE72000000001616', '12.50 EUR', 'Donation'],
    );
  });

  group('links and text', () {
    final cases = [
      ('https://example.com', 'link'),
      ('HTTP://EXAMPLE.COM/A', 'link'),
      ('market://details?id=io.github.choicezero', 'link'),
      ('www.example.com', 'link'),
      ('Visit http://x.com today', 'text'),
      ('Dash: see you at 5', 'text'),
      ('just some text', 'text'),
      ('', 'text'),
    ];
    for (final (text, kind) in cases) {
      test(text, () => expect(parse(text).kind, kind));
    }
  });

  group('empty payloads still give rows', () {
    for (final text in [
      'WIFI:',
      'MECARD:',
      'mailto:',
      'SMSTO:',
      'tel:',
      'geo:',
      'BEGIN:VEVENT',
      'otpauth://',
      'bitcoin:',
      'BCD\n\n\nSCT\n\n\n\n',
    ]) {
      test(text.replaceAll('\n', r'\n'), () {
        final rows = qrDetailRows(parse(text));
        expect(rows.every((r) => r.value.isNotEmpty), isTrue);
      });
    }
  });

  test('display names', () {
    expect(
      displayNameOf('otpauth://totp/GitHub:alice?secret=JBSWY3DP'),
      'GitHub · alice',
    );
    expect(displayNameOf('https://example.com'), 'https://example.com');
    expect(displayNameOf('MECARD:N:Doe,John;TEL:+1555;;'), 'John Doe');
  });

  test('vCard round trip keeps escaped fields', () {
    final card = buildVcard(
      first: 'Ana',
      last: 'Pérez; Ruiz',
      org: 'Cafe, Bar & Co',
      jobTitle: 'Owner',
      phone: '+34 600 000 000',
      email: 'ana@example.com',
      website: 'https://example.com',
      street: 'Main St 1',
      city: 'Bilbao',
      postal: '48001',
      country: 'Spain',
    );
    final c = parseVcard(card);
    expect(c['name'], 'Ana Pérez; Ruiz');
    expect(c['org'], 'Cafe, Bar & Co');
    expect(c['phones'], ['+34 600 000 000']);
    expect((c['address'] as String).contains('Bilbao'), isTrue);
  });
}
