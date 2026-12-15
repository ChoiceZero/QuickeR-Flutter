// Editing one field keeps the structure of the code and everything else it
// holds; opening a code launches the right thing.
import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/qr_content.dart';

/// Edits [key] and returns the result parsed again, after checking it
/// still has the same kind and structure.
ParsedQr edited(String content, String key, String value, {int index = 0}) {
  final before = parseQrContent(content);
  final out = editQrContent(content, key, value, index: index);
  final after = parseQrContent(out);
  expect(after.kind, before.kind, reason: out);
  expect(after.format, before.format, reason: out);
  return after;
}

void main() {
  group('new structures are recognised', () {
    test('MEBKM bookmark', () {
      final q = parseQrContent('MEBKM:TITLE:QuickeR;URL:https\\://x.dev;;');
      expect(
        [q.kind, q.str('title'), q.str('url')],
        ['link', 'QuickeR', 'https://x.dev'],
      );
      expect(displayNameOf('MEBKM:TITLE:QuickeR;URL:x.dev;;'), 'QuickeR');
    });

    test('URLTO and app schemes', () {
      expect(parseQrContent('URLTO:example.com').str('url'), 'example.com');
      for (final uri in [
        'magnet:?xt=urn:btih:abc',
        'spotify:track:123',
        'whatsapp://send?phone=1',
      ]) {
        expect(parseQrContent(uri).kind, 'link', reason: uri);
      }
      expect(parseQrContent('note: buy milk').kind, 'text');
    });

    test('lightning invoices are crypto', () {
      final q = parseQrContent('lightning:lnbc10u1pabc');
      expect(
        [q.kind, q.str('currency'), q.str('address')],
        ['crypto', 'Lightning', 'lnbc10u1pabc'],
      );
    });

    test('Swiss QR-bill', () {
      final lines = List.filled(32, '');
      lines[0] = 'SPC';
      lines[1] = '0200';
      lines[2] = '1';
      lines[3] = 'CH4431999123000889012';
      lines[4] = 'S';
      lines[5] = 'Robert Schneider AG';
      lines[18] = '1949.75';
      lines[19] = 'CHF';
      lines[27] = 'QRR';
      lines[28] = '210000000003139471430009017';
      lines[30] = 'EPD';
      final q = parseQrContent(lines.join('\r\n'));
      expect(q.kind, 'payment');
      expect(q.format, 'swiss');
      expect(q.str('name'), 'Robert Schneider AG');
      expect(q.str('iban'), 'CH4431999123000889012');
      expect(q.str('amount'), '1949.75 CHF');
      expect(q.str('reference'), '210000000003139471430009017');

      final e = edited(lines.join('\r\n'), 'amount', '20 EUR');
      expect(e.str('amount'), '20 EUR');
      expect(edited(lines.join('\r\n'), 'name', 'Ada').str('name'), 'Ada');
    });
  });

  group('contacts', () {
    const vcard =
        'BEGIN:VCARD\r\nVERSION:3.0\r\nN:Lovelace;Ada;;;\r\nFN:Ada Lovelace\r\n'
        'ORG:Engines\r\nTEL;TYPE=CELL:+44 1\r\nTEL;TYPE=WORK:+44 2\r\n'
        'EMAIL:ada@example.com\r\nBDAY:1815-12-10\r\nEND:VCARD';

    test('vCard name, phone and org', () {
      var q = edited(vcard, 'name', 'Augusta King');
      expect(q.str('name'), 'Augusta King');
      final out = editQrContent(vcard, 'name', 'Augusta King');
      expect(out, contains('N:King;Augusta;;;'));
      expect(out, contains('BDAY:1815-12-10'), reason: 'unknown fields stay');

      q = edited(vcard, 'phones', '+44 3', index: 1);
      expect(q.list('phones'), ['+44 1', '+44 3']);
      expect(
        editQrContent(vcard, 'phones', '+44 3', index: 1),
        contains('TEL;TYPE=WORK:+44 3'),
        reason: 'the parameters stay',
      );
      expect(
        edited(vcard, 'org', 'Analytical; Ltd').str('org'),
        'Analytical; Ltd',
      );
    });

    test('an emptied phone is removed, a required name is not', () {
      expect(edited(vcard, 'phones', '', index: 0).list('phones'), ['+44 2']);
      expect(
        () => editQrContent(vcard, 'name', ' '),
        throwsA(isA<QrEditException>()),
      );
    });

    test('vCard 2.1 quoted-printable values become plain', () {
      const v21 =
          'BEGIN:VCARD\nVERSION:2.1\nFN;ENCODING=QUOTED-PRINTABLE:Ana=20Ruiz\n'
          'NOTE;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:x\nEND:VCARD';
      final out = editQrContent(v21, 'note', 'Café');
      expect(out, contains('NOTE:Café'));
      expect(parseQrContent(out).str('note'), 'Café');
    });

    test('MECARD and BIZCARD keep their format', () {
      const me = r'MECARD:N:Doe,John;TEL:123;EMAIL:j@d.com;BDAY:19900101;;';
      expect(edited(me, 'name', 'Jane Roe').str('name'), 'Jane Roe');
      expect(edited(me, 'phones', '456').list('phones'), ['456']);
      expect(edited(me, 'note', 'a;b').str('note'), 'a;b');
      expect(editQrContent(me, 'phones', '456'), contains('BDAY:19900101'));

      const biz = 'BIZCARD:N:Sean;X:Owen;T:Engineer;C:Google;B:+12125551212;;';
      final b = edited(biz, 'name', 'Ana Ruiz');
      expect(b.str('name'), 'Ana Ruiz');
      expect(edited(biz, 'phones', '+1').list('phones'), ['+1']);
      expect(edited(biz, 'title', 'Boss').str('title'), 'Boss');
    });
  });

  group('wifi', () {
    const wifi = 'WIFI:S:Home;T:WPA;P:secret;;';

    test('fields', () {
      expect(edited(wifi, 'ssid', 'My;Net').str('ssid'), 'My;Net');
      expect(edited(wifi, 'password', 'p:w').str('password'), 'p:w');
      expect(edited(wifi, 'security', 'WEP').str('security'), 'WEP');
      expect(edited(wifi, 'hidden', 'true').fields['hidden'], true);
    });

    test('removing the password opens the network and back', () {
      final open = editQrContent(wifi, 'password', '');
      expect(open, 'WIFI:S:Home;T:nopass;;');
      final closed = parseQrContent(editQrContent(open, 'password', 'x'));
      expect([closed.str('security'), closed.str('password')], ['WPA', 'x']);
    });
  });

  test('event text and dates', () {
    const ev =
        'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Party\r\n'
        'DTSTART:20260131T093000Z\r\nDTEND;VALUE=DATE:20260201\r\n'
        'UID:abc\r\nEND:VEVENT\r\nEND:VCALENDAR';
    expect(edited(ev, 'summary', 'Big, party').str('summary'), 'Big, party');
    expect(
      edited(ev, 'start', '2026-02-03 18:05').str('start'),
      '20260203T180500Z',
    );
    final out = editQrContent(ev, 'end', '2026-02-04 10:00');
    expect(out, contains('DTEND:20260204T100000'));
    expect(out, contains('UID:abc'));
    expect(icsEditValue('20260131T093000Z'), '2026-01-31 09:30');
    expect(icsEditValue('20260201'), '2026-02-01');
    expect(
      editQrContent(ev, 'start', '2026-03-01'),
      contains('DTSTART;VALUE=DATE:20260301'),
    );
    expect(
      () => editQrContent(ev, 'start', 'tomorrow'),
      throwsA(isA<QrEditException>()),
    );
  });

  group('messages', () {
    test('mailto keeps cc', () {
      const m = 'mailto:a@b.com?cc=c@d.com&subject=Hi';
      final out = editQrContent(m, 'subject', 'Hello there');
      expect(out, 'mailto:a@b.com?cc=c@d.com&subject=Hello%20there');
      expect(edited(m, 'body', 'x+y').str('body'), 'x+y');
      expect(edited(m, 'to', 'z@b.com').str('to'), 'z@b.com');
    });

    test('MATMSG and SMTP', () {
      expect(
        edited(
          'MATMSG:TO:a@b.com;SUB:Hi;BODY:Yo;;',
          'body',
          'Hey;you',
        ).str('body'),
        'Hey;you',
      );
      expect(
        edited('SMTP:a@b.com:Hi:Yo', 'subject', 'Lunch').str('subject'),
        'Lunch',
      );
    });

    test('SMS in both forms', () {
      expect(
        edited('SMSTO:+34600:Hola', 'message', 'Adios').str('message'),
        'Adios',
      );
      expect(
        edited('SMSTO:34600:Hola', 'message', 'Adios').str('number'),
        '+34600',
      );
      final uri = edited('sms:+1555?body=Hi', 'message', 'Bye now');
      expect([uri.str('number'), uri.str('message')], ['+1555', 'Bye now']);
      expect(
        edited('sms:+1555?body=Hi', 'number', '+1666').str('number'),
        '+1666',
      );
    });

    test('phone', () {
      expect(edited('tel:+1555', 'number', '+1 666').str('number'), '+1 666');
    });
  });

  test('geo keeps the rest and checks numbers', () {
    const g = 'geo:43.03,-2.77;u=35?z=10';
    expect(edited(g, 'lat', '40.4').str('lat'), '40.4');
    expect(editQrContent(g, 'lng', '-3.7'), 'geo:43.03,-3.7;u=35?z=10');
    expect(edited(g, 'place', 'Madrid centre').str('place'), 'Madrid centre');
    expect(
      () => editQrContent(g, 'lat', 'north'),
      throwsA(isA<QrEditException>()),
    );
  });

  test('otpauth keeps its parameters', () {
    const otp =
        'otpauth://totp/ACME:ana@x.com?secret=JBSWY3DP&issuer=ACME&digits=8';
    final out = editQrContent(otp, 'issuer', 'Acme Co');
    expect(out, contains('digits=8'));
    final q = parseQrContent(out);
    expect([q.str('issuer'), q.str('account')], ['Acme Co', 'ana@x.com']);
    expect(edited(otp, 'account', 'bob').str('account'), 'bob');
    expect(edited(otp, 'secret', 'abcd efgh').str('secret'), 'ABCDEFGH');
  });

  test('crypto', () {
    const c = 'bitcoin:1abc?amount=0.1&label=Ana&r=https://x';
    expect(edited(c, 'amount', '0.5').str('amount'), '0.5');
    expect(editQrContent(c, 'label', 'Bob'), contains('r=https://x'));
    expect(edited(c, 'address', '1xyz').str('address'), '1xyz');
  });

  test('EPC payment lines', () {
    const epc =
        'BCD\n002\n1\nSCT\nBFSWDE33\nRed Cross\nDE12 3456\nEUR12.5\n\n\nThanks';
    expect(edited(epc, 'amount', '20,75').str('amount'), '20.75 EUR');
    expect(edited(epc, 'iban', 'de99 0000').str('iban'), 'DE990000');
    expect(edited(epc, 'reference', 'Gift').str('reference'), 'Gift');
    expect(
      () => editQrContent(epc, 'amount', 'lots'),
      throwsA(isA<QrEditException>()),
    );
  });

  test('links and text', () {
    expect(
      editQrContent('https://a.com', 'url', 'https://b.com'),
      'https://b.com',
    );
    expect(edited('MEBKM:TITLE:A;URL:a.com;;', 'title', 'B').str('title'), 'B');
    expect(editQrContent('hello', 'text', ' two\nlines'), ' two\nlines');
  });

  test('new creator kinds build codes that read back', () {
    final otp = parseQrContent(
      buildOtpauth(issuer: 'ACME Co', account: 'ana', secret: 'jbsw y3dp'),
    );
    expect(
      [otp.kind, otp.str('issuer'), otp.str('account'), otp.str('secret')],
      ['otp', 'ACME Co', 'ana', 'JBSWY3DP'],
    );
    final c = parseQrContent(
      buildCryptoUri(scheme: 'bitcoin', address: '1abc', amount: '0.2'),
    );
    expect(
      [c.kind, c.str('address'), c.str('amount')],
      ['crypto', '1abc', '0.2'],
    );
    final p = parseQrContent(
      buildEpc(
        name: 'Ana',
        iban: 'es91 2100',
        amount: '5,5',
        reference: 'Rent',
      ),
    );
    expect(
      [
        p.kind,
        p.str('name'),
        p.str('iban'),
        p.str('amount'),
        p.str('reference'),
      ],
      ['payment', 'Ana', 'ES912100', '5.5 EUR', 'Rent'],
    );
  });

  group('opening', () {
    String? open(String c, {bool mobile = true}) =>
        openTargetOf(c, mobile: mobile)?.toString();

    test('targets', () {
      expect(open('www.example.com'), 'https://www.example.com');
      expect(open('https://a.com/x?y=1'), 'https://a.com/x?y=1');
      expect(open('MEBKM:TITLE:A;URL:a.com;;'), 'https://a.com');
      expect(open('tel:+1 555'), 'tel:+1555');
      expect(open('SMSTO:+34600:Hola tú'), 'sms:+34600?body=Hola%20t%C3%BA');
      expect(
        open('MATMSG:TO:a@b.com;SUB:Hi there;;'),
        'mailto:a@b.com?subject=Hi%20there',
      );
      expect(open('geo:1.5,2'), 'geo:1.5,2?q=1.5,2');
      expect(open('geo:1.5,2', mobile: false), contains('google.com/maps'));
      expect(open('bitcoin:1abc?amount=1'), 'bitcoin:1abc?amount=1');
    });

    test('nothing to launch', () {
      expect(open('WIFI:S:x;T:nopass;;'), isNull);
      expect(open('just text'), isNull);
      expect(open('geo:north,south'), isNull);
    });
  });
}
