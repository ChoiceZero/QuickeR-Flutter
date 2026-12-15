// The floating toolbar, scanning a code and editing a saved one in place.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/qr_content.dart';
import 'package:quicker/src/qr_image.dart';
import 'package:quicker/src/ui/scan.dart';

import 'support/harness.dart';

Future<void> openDetails(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(ValueKey('tile-$id')));
  await tester.pumpAndSettle();
}

Future<void> expand(WidgetTester tester, Finder section) async {
  await tester.ensureVisible(section);
  await tester.pumpAndSettle();
  await tester.tap(section);
  await tester.pumpAndSettle();
}

Future<void> editRow(
  WidgetTester tester,
  String field,
  String value, {
  int index = 0,
}) async {
  final edit = find.byKey(ValueKey('edit-$field-$index'));
  await tester.ensureVisible(edit);
  await tester.pumpAndSettle();
  await tester.tap(edit);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('edit-input')), value);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('save-edit')));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => debugScanOverride = null);

  testWidgets(
    'the toolbar holds search, tags, scan and import, create beside it',
    (tester) async {
      final app = await makeApp();
      await app.start(tester, size: const Size(400, 800));

      final toolbar = find.byKey(const ValueKey('toolbar'));
      for (final key in ['search-fab', 'tags-fab', 'scan-fab', 'import-fab']) {
        expect(
          find.descendant(of: toolbar, matching: find.byKey(ValueKey(key))),
          findsOneWidget,
          reason: key,
        );
      }
      final create = find.byKey(const ValueKey('create-fab'));
      expect(find.descendant(of: toolbar, matching: create), findsNothing);
      expect(create, findsOneWidget);
      // Beside the pill, on the same line.
      expect(
        tester.getCenter(create).dy,
        closeTo(tester.getCenter(toolbar).dy, 1),
      );
      expect(
        tester.getTopLeft(create).dx,
        greaterThan(tester.getTopRight(toolbar).dx),
      );
    },
  );

  testWidgets('editing a field regenerates the code', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Cafe', 'WIFI:S:Cafe;T:WPA;P:latte;;');
    await app.start(tester);
    await openDetails(tester, 'Cafe');

    await editRow(tester, 'password', 'espresso;42');

    const expected = r'WIFI:S:Cafe;T:WPA;P:espresso\;42;;';
    expect(app.decode('qr_codes', 'Cafe.png'), expected);
    expect(app.state.library.entries.single.content, expected);
    expect(find.text('espresso;42'), findsWidgets);
    expect(find.text('QR code updated.'), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-input')), findsNothing);
  });

  testWidgets('an invalid value is refused where it was typed', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Spot', 'geo:43.26,-2.93');
    await app.start(tester);
    await openDetails(tester, 'Spot');

    await editRow(tester, 'lat', 'north');

    expect(find.text('Please enter a number.'), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-input')), findsOneWidget);
    expect(app.decode('qr_codes', 'Spot.png'), 'geo:43.26,-2.93');

    await tester.tap(find.byKey(const ValueKey('cancel-edit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('edit-input')), findsNothing);
  });

  testWidgets('a contact keeps its other fields when one changes', (
    tester,
  ) async {
    final app = await makeApp();
    app.saveQr(
      'qr_codes',
      'Ada',
      'MECARD:N:Lovelace,Ada;TEL:111;TEL:222;BDAY:18151210;;',
    );
    await app.start(tester);
    await openDetails(tester, 'Ada');

    await editRow(tester, 'phones', '333', index: 1);

    // zxing2 can't read this particular pattern back (zbar can), so check
    // the image is exactly the code of the new content.
    const expected = 'MECARD:N:Lovelace,Ada;TEL:111;TEL:333;BDAY:18151210;;';
    final bytes = File('${app.dir.path}/qr_codes/Ada.png').readAsBytesSync();
    expect(readEmbeddedContent(bytes), expected);
    final fresh = renderQr(
      QrRenderRequest(
        data: expected,
        level: errorCorrectionLevels['M (15%)']!,
        fill: 0xFF000000,
        back: 0xFFFFFFFF,
      ),
    ).png;
    expect(bytes, fresh);
    expect(parseQrContent(expected).list('phones'), ['111', '333']);
  });

  testWidgets('the raw data and the colors can be edited too', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Note', 'hello');
    await app.start(tester);
    await openDetails(tester, 'Note');

    await expand(tester, find.text('QR technical details'));
    await editRow(tester, 'raw', 'https://quicker.example/raw');
    expect(app.decode('qr_codes', 'Note.png'), 'https://quicker.example/raw');

    await expand(tester, find.text('Color scheme').last);
    await editRow(tester, 'fill', '#1e88e5');
    final entry = app.state.library.entries.single;
    expect(entry.fill, '#1e88e5');
    expect(app.decode('qr_codes', 'Note.png'), 'https://quicker.example/raw');
  });

  testWidgets('a scanned code is shown, edited and saved', (tester) async {
    final app = await makeApp();
    debugScanOverride = (_) async => 'MEBKM:TITLE:QuickeR;URL:quicker.dev;;';
    await app.start(tester);

    await tester.tap(find.byKey(const ValueKey('scan-fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scan-result-title')), findsOneWidget);
    expect(find.text('quicker.dev'), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-open')), findsOneWidget);
    final name = tester.widget<TextField>(
      find.byKey(const ValueKey('scan-name')),
    );
    expect(name.controller!.text, 'QuickeR');

    await editRow(tester, 'title', 'QuickeR home');
    await tester.tap(find.byKey(const ValueKey('scan-save')));
    await tester.pumpAndSettle();

    expect(app.files('qr_codes'), ['QuickeR.png']);
    expect(
      app.decode('qr_codes', 'QuickeR.png'),
      'MEBKM:TITLE:QuickeR home;URL:quicker.dev;;',
    );
    expect(libraryTitles(tester), ['QuickeR']);
    expect(find.text('QR code saved to the library.'), findsOneWidget);
    // The new code opens in the details pane.
    expect(find.byKey(const ValueKey('details-title')), findsOneWidget);
  });

  testWidgets('nothing happens when the scan is cancelled', (tester) async {
    final app = await makeApp();
    debugScanOverride = (_) async => null;
    await app.start(tester);

    await tester.tap(find.byKey(const ValueKey('scan-fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scan-result-title')), findsNothing);
  });

  testWidgets('the creator makes two-factor and bank payment codes', (
    tester,
  ) async {
    final app = await makeApp();
    await app.start(tester);
    Finder field(String hint) =>
        find.ancestor(of: find.text(hint), matching: find.byType(TextField));

    Future<void> create(String type, Map<String, String> fields) async {
      await tester.tap(find.byKey(const ValueKey('create-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('qr-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(type).last);
      await tester.pumpAndSettle();
      for (final MapEntry(:key, :value) in fields.entries) {
        await enter(tester, field(key), value);
      }
      await tester.ensureVisible(find.byKey(const ValueKey('save-qr')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-qr')));
      await tester.pumpAndSettle();
    }

    await create('Two-factor (2FA)', {
      'Issuer (optional)': 'ACME',
      'Account': 'ana@acme.com',
      'Secret key': 'jbsw y3dp',
    });
    await create('Bank payment (SEPA)', {
      'Recipient': 'Red Cross',
      'IBAN': 'DE89 3704 0044 0532 0130 00',
      'Amount (optional)': '12,50',
    });

    final kinds = {
      for (final e in app.state.library.entries) e.kind: e.content,
    };
    expect(
      kinds['otp'],
      'otpauth://totp/ACME:ana%40acme.com?secret=JBSWY3DP&issuer=ACME',
    );
    final pay = parseQrContent(kinds['payment']);
    expect(pay.str('iban'), 'DE89370400440532013000');
    expect(pay.str('amount'), '12.50 EUR');
  });
}
