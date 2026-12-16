// End-to-end flows through the real UI, driven like a user would.
// Ported from the Python version's tests/test_app_flows.py.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

Finder field(String hint) =>
    find.ancestor(of: find.text(hint), matching: find.byType(TextField));

Future<void> openCreator(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('create-fab')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('save-qr')), findsOneWidget);
}

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('save-qr')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('save-qr')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first launch shows the tutorial', (tester) async {
    final app = await makeApp();
    app.settings(firstRun: true);
    await app.start(tester);

    expect(find.text('Your QRs, made quicker.'), findsOneWidget);
    expect(libraryTitles(tester), isEmpty);

    // Get started -> customization -> tutorial? (skip) -> done.
    await tester.tap(find.byKey(const ValueKey('tutorial-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tutorial-next-customization')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tutorial-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tutorial-finish')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create-fab')), findsOneWidget);
    expect(app.state.settings.firstRun, isFalse);
  });

  testWidgets('the pull bar resizes the library and the details', (
    tester,
  ) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
    await app.start(tester);
    final handle = find.byKey(const ValueKey('split-handle'));
    double x() => tester.getCenter(handle).dx;
    double listWidth() =>
        tester.getSize(find.byKey(const ValueKey('tile-Shop'))).width;
    final start = x();
    final startList = listWidth();

    await tester.drag(handle, const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(x(), closeTo(start + 200, 1));
    expect(listWidth(), closeTo(startList + 200, 1));

    // Neither side gets narrower than its minimum.
    await tester.drag(handle, const Offset(-2000, 0));
    await tester.pumpAndSettle();
    final left = x();
    expect(listWidth(), greaterThanOrEqualTo(360));
    await tester.drag(handle, const Offset(4000, 0));
    await tester.pumpAndSettle();
    expect(1280 - x(), greaterThanOrEqualTo(420));
    expect(x(), greaterThan(left));

    await tester.tap(handle);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(x(), closeTo(start, 1));
  });

  testWidgets('phones have no pull bar', (tester) async {
    final app = await makeApp();
    await app.start(tester, size: const Size(430, 900));
    expect(find.byKey(const ValueKey('split-handle')), findsNothing);
  });

  testWidgets('empty library shows the tip', (tester) async {
    final app = await makeApp();
    await app.start(tester);

    expect(libraryTitles(tester), isEmpty);
    expect(find.byKey(const ValueKey('empty-tip')), findsOneWidget);
  });

  testWidgets('library lists saved QRs', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
    app.saveQr(
      'pinned_qr_codes',
      'Wifi at home',
      'WIFI:S:Home;T:WPA;P:secret;;',
    );
    await app.start(tester);

    expect(libraryTitles(tester), containsAll(['Shop', 'Wifi at home']));
    expect(
      find.text('Home'),
      findsOneWidget,
    ); // the Wi-Fi row shows its network
    expect(find.byKey(const ValueKey('empty-tip')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-Pinned')));
    await tester.pumpAndSettle();
    expect(libraryTitles(tester), ['Wifi at home']);
    await tester.tap(find.byKey(const ValueKey('filter-Unpinned')));
    await tester.pumpAndSettle();
    expect(libraryTitles(tester), ['Shop']);
  });

  testWidgets('create a text QR and find it in the library', (tester) async {
    final app = await makeApp();
    await app.start(tester);
    await openCreator(tester);

    await enter(
      tester,
      find.byKey(const ValueKey('content-input')),
      'https://quicker.example/hello',
    );
    await enter(tester, find.byKey(const ValueKey('tag-input')), 'Hello link');
    await save(tester);

    expect(app.files('qr_codes'), ['Hello link.png']);
    expect(
      app.decode('qr_codes', 'Hello link.png'),
      'https://quicker.example/hello',
    );
    expect(libraryTitles(tester), contains('Hello link'));
    expect(find.byKey(const ValueKey('save-qr')), findsNothing);
    expect(find.text('¡QR code generated!'), findsOneWidget);
  });

  testWidgets('create a Wi-Fi QR', (tester) async {
    final app = await makeApp();
    await app.start(tester);
    await openCreator(tester);

    await tester.tap(find.byKey(const ValueKey('qr-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WIFI').last);
    await tester.pumpAndSettle();
    await enter(tester, field('Enter network name'), 'Cafe');
    await enter(tester, field('Enter network password'), 'latte123');
    await enter(tester, find.byKey(const ValueKey('tag-input')), 'Cafe wifi');
    await save(tester);

    expect(
      app.decode('qr_codes', 'Cafe wifi.png'),
      'WIFI:S:Cafe;T:WPA2;P:latte123;;',
    );
  });

  testWidgets('saving without content asks for it', (tester) async {
    final app = await makeApp();
    await app.start(tester);
    await openCreator(tester);

    await enter(tester, find.byKey(const ValueKey('content-input')), '');
    await save(tester);

    expect(find.text('Missing required fields'), findsOneWidget);
    expect(app.files('qr_codes'), isEmpty);
  });

  testWidgets('names with path characters are rejected', (tester) async {
    final app = await makeApp();
    await app.start(tester);
    await openCreator(tester);

    await enter(tester, find.byKey(const ValueKey('content-input')), 'hello');
    await enter(tester, find.byKey(const ValueKey('tag-input')), '../escape');
    await save(tester);

    expect(find.textContaining('invalid characters'), findsOneWidget);
    expect(app.files('qr_codes'), isEmpty);
  });

  testWidgets('duplicate names get a suffix', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Menu', 'https://example.com/menu');
    await app.start(tester);
    await openCreator(tester);

    await enter(
      tester,
      find.byKey(const ValueKey('content-input')),
      'https://example.com/menu-v2',
    );
    await enter(tester, find.byKey(const ValueKey('tag-input')), 'Menu');
    await save(tester);

    expect(app.decode('qr_codes', 'Menu.png'), 'https://example.com/menu');
    expect(app.decode('qr_codes', 'Menu_1.png'), 'https://example.com/menu-v2');
  });

  testWidgets('opening a QR on a wide window shows it beside the library', (
    tester,
  ) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Docs', 'https://example.com/docs');
    await app.start(tester, size: const Size(1600, 1000));

    await tester.tap(find.byKey(const ValueKey('tile-Docs')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('https://example.com/docs'), findsWidgets);
  });

  testWidgets('opening a QR on a phone uses a sheet', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Docs', 'https://example.com/docs');
    await app.start(tester, size: const Size(400, 850));

    await tester.tap(find.byKey(const ValueKey('tile-Docs')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('https://example.com/docs'),
      ),
      findsWidgets,
    );
  });

  for (final width in [300.0, 400.0, 420.0]) {
    testWidgets('sheet actions stay on one row at $width px', (tester) async {
      final app = await makeApp();
      app.saveQr('qr_codes', 'Docs', 'https://example.com/docs');
      await app.start(tester, size: Size(width, 850));
      await tester.tap(find.byKey(const ValueKey('tile-Docs')));
      await tester.pumpAndSettle();

      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      expect(top('open-qr'), top('export-options'));
      if (width > 380) expect(top('pin-qr'), top('delete-qr'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pinning a QR moves it to pinned', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Ticket', 'https://example.com/ticket');
    await app.start(tester, size: const Size(1600, 1000));
    await tester.tap(find.byKey(const ValueKey('tile-Ticket')));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.push_pin_outlined), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('pin-qr')));
    await tester.pumpAndSettle();

    expect(app.files('pinned_qr_codes'), ['Ticket.png']);
    expect(app.files('qr_codes'), isEmpty);
    final pin = tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const ValueKey('pin-qr')),
        matching: find.byType(IconButton),
      ),
    );
    expect((pin.icon as Icon).icon, Icons.push_pin_rounded);
  });

  testWidgets('renaming and deleting a QR', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Old', 'hello');
    await app.start(tester, size: const Size(1600, 1000));
    await tester.tap(find.byKey(const ValueKey('tile-Old')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('edit-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('rename-input')), 'New');
    await tester.tap(find.byKey(const ValueKey('rename-save')));
    await tester.pumpAndSettle();
    expect(app.files('qr_codes'), ['New.png']);
    expect(libraryTitles(tester), ['New']);

    await tester.tap(find.byKey(const ValueKey('delete-qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pumpAndSettle();
    expect(app.files('qr_codes'), isEmpty);
    expect(find.text('Click on an item to view details!'), findsOneWidget);
  });

  testWidgets('search finds QRs by name or content', (tester) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
    app.saveQr('qr_codes', 'Wifi', 'WIFI:S:Home;T:WPA;P:secret;;');
    await app.start(tester, size: const Size(400, 850));

    await tester.tap(find.byKey(const ValueKey('search-fab')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('search-input')),
      'example.com',
    );
    await tester.pumpAndSettle();
    expect(find.text('Results: 1'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Shop'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the UI follows the saved language', (tester) async {
    final app = await makeApp();
    app.settings(language: 'es');
    await app.start(tester);
    await openCreator(tester);

    expect(find.text('Guardar QR'), findsOneWidget);
    expect(find.text('Save QR'), findsNothing);
  });

  testWidgets('settings change the language live', (tester) async {
    final app = await makeApp();
    await app.start(tester, size: const Size(1280, 3000));
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    app.state.setLanguage('es');
    await tester.pumpAndSettle();
    expect(find.text('Ajustes'), findsWidgets);
    expect(app.state.settings.read()['Language'], 'es');
  });

  for (final (content, shown, listName) in [
    (
      'WIFI:T:WPA;S:Guest Net;P:hunter22;;',
      ['Guest Net', 'Network name', 'WPA', 'hunter22'],
      'Guest Net',
    ),
    (
      'MATMSG:TO:ana@example.com;SUB:Hello;BODY:Hi;;',
      ['ana@example.com', 'Hello', 'Subject'],
      'ana@example.com',
    ),
    (
      'MECARD:N:Doe,John;TEL:+1555;;',
      ['John Doe', '+1555', 'Phone number'],
      'John Doe',
    ),
    (
      'sms:+1555123?body=Call%20me',
      ['+1555123', 'Call me', 'Preset message'],
      '+1555123',
    ),
    (
      'otpauth://totp/GitHub:alice?secret=JBSWY3DP',
      ['GitHub', 'alice', 'JBSWY3DP', 'Secret key'],
      'GitHub · alice',
    ),
  ]) {
    testWidgets('external QR details show each field: $listName', (
      tester,
    ) async {
      final app = await makeApp();
      app.saveQr('qr_codes', 'External', content);
      await app.start(tester, size: const Size(1600, 1400));

      final tile = find.byKey(const ValueKey('tile-External'));
      expect(
        find.descendant(of: tile, matching: find.text(listName)),
        findsOneWidget,
      );
      await tester.tap(tile);
      await tester.pumpAndSettle();

      for (final value in shown) {
        expect(find.text(value), findsWidgets, reason: value);
      }
      expect(find.textContaining('Failed to unpack'), findsNothing);
    });
  }
}
