// The tags tab in the toolbar, its sheet, and giving codes their tags from
// the creator and the details.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

Future<TestApp> appWithTags() async {
  final app = await makeApp();
  app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
  app.saveQr('qr_codes', 'Menu', 'https://example.com/menu');
  File(app.paths.tagsPath).writeAsStringSync(
    jsonEncode({
      'names': ['Work', 'Home'],
      'codes': {
        'Shop': ['Work'],
      },
    }),
  );
  return app;
}

Future<void> openTags(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('tags-fab')));
  await tester.pumpAndSettle();
}

Future<void> tagMenu(WidgetTester tester, String tag, String action) async {
  await tester.tap(find.byKey(ValueKey('tag-menu-$tag')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('tag-$action')));
  await tester.pumpAndSettle();
}

Future<void> nameTag(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const ValueKey('tag-name-input')), name);
  await tester.tap(find.byKey(const ValueKey('tag-name-save')));
  await tester.pumpAndSettle();
}

Finder inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

void main() {
  testWidgets('the tags sheet lists tags and the codes of each', (
    tester,
  ) async {
    final app = await appWithTags();
    await app.start(tester);
    final toolbar = find.byKey(const ValueKey('toolbar'));
    expect(
      find.descendant(
        of: toolbar,
        matching: find.byKey(const ValueKey('tags-fab')),
      ),
      findsOneWidget,
    );

    await openTags(tester);
    final tiles = tester
        .widgetList<ListTile>(inSheet(find.byType(ListTile)))
        .map((t) => (t.key! as ValueKey<String>).value)
        .toList();
    expect(tiles, ['tag-Home', 'tag-Work']);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tag-Work')),
        matching: find.text('QR codes: 1'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('tag-Work')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-title')), findsOneWidget);
    expect(inSheet(find.byKey(const ValueKey('tile-Shop'))), findsOneWidget);
    expect(inSheet(find.byKey(const ValueKey('tile-Menu'))), findsNothing);

    await tester.tap(inSheet(find.byKey(const ValueKey('tile-Shop'))));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('details-title'))).data,
      'Shop',
    );

    await openTags(tester);
    await tester.tap(find.byKey(const ValueKey('tag-Home')));
    await tester.pumpAndSettle();
    expect(find.text('No QR codes have this tag yet.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tags-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-Work')), findsOneWidget);
  });

  testWidgets('tags are made, renamed and deleted from the sheet', (
    tester,
  ) async {
    final app = await appWithTags();
    await app.start(tester);
    final tags = app.state.library.tags;
    await openTags(tester);

    await tester.tap(find.byKey(const ValueKey('new-tag')));
    await tester.pumpAndSettle();
    await nameTag(tester, 'Trips');
    expect(find.byKey(const ValueKey('tag-Trips')), findsOneWidget);

    // A name already taken, in any case, is refused in the dialog.
    await tagMenu(tester, 'Work', 'rename');
    await nameTag(tester, 'home');
    expect(find.text('A tag with this name already exists'), findsOneWidget);
    await nameTag(tester, 'Office');
    expect(find.byKey(const ValueKey('tag-Office')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-Work')), findsNothing);
    expect(tags.of('Shop'), {'Office'});

    // Inside a tag the menu works too; deleting goes back to the list.
    await tester.tap(find.byKey(const ValueKey('tag-Office')));
    await tester.pumpAndSettle();
    await tagMenu(tester, 'Office', 'delete');
    expect(
      find.text('Delete the tag "Office"? Its QR codes are not deleted.'),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-title')), findsNothing);
    expect(find.byKey(const ValueKey('tag-Office')), findsNothing);
    expect(tags.names, ['Home', 'Trips']);
    expect(app.files('qr_codes'), ['Menu.png', 'Shop.png']);

    final saved = jsonDecode(File(app.paths.tagsPath).readAsStringSync());
    expect((saved['names'] as List).toSet(), {'Home', 'Trips'});
    expect(saved['codes'], isEmpty);
  });

  testWidgets('the creator gives the new code its tags', (tester) async {
    final app = await appWithTags();
    await app.start(tester);
    await tester.tap(find.byKey(const ValueKey('create-fab')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tag-chip-Home')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-tag-chip')));
    await tester.pumpAndSettle();
    await nameTag(tester, 'Trips');
    expect(
      tester
          .widget<FilterChip>(find.byKey(const ValueKey('tag-chip-Trips')))
          .selected,
      isTrue,
    );

    await enter(tester, find.byKey(const ValueKey('tag-input')), 'Beach');
    await enter(
      tester,
      find.byKey(const ValueKey('content-input')),
      'https://beach.example',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('save-qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-qr')));
    await tester.pumpAndSettle();

    final tags = app.state.library.tags;
    expect(tags.of('Beach'), {'Home', 'Trips'});
    expect(tags.of('Shop'), {'Work'});

    // The next code starts with no tags.
    await tester.tap(find.byKey(const ValueKey('create-fab')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilterChip>(find.byKey(const ValueKey('tag-chip-Home')))
          .selected,
      isFalse,
    );
  });

  testWidgets('the details add and remove tags right away', (tester) async {
    final app = await appWithTags();
    await app.start(tester, size: const Size(400, 800));
    await tester.tap(find.byKey(const ValueKey('tile-Shop')));
    await tester.pumpAndSettle();
    final tags = app.state.library.tags;

    FilterChip chip(String t) =>
        tester.widget<FilterChip>(find.byKey(ValueKey('tag-chip-$t')));
    expect(chip('Work').selected, isTrue);
    expect(chip('Home').selected, isFalse);

    await tester.ensureVisible(find.byKey(const ValueKey('tag-chip-Home')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-chip-Home')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-chip-Work')));
    await tester.pumpAndSettle();
    expect(tags.of('Shop'), {'Home'});
    expect(chip('Home').selected, isTrue);
    expect(chip('Work').selected, isFalse);

    await tester.tap(find.byKey(const ValueKey('new-tag-chip')));
    await tester.pumpAndSettle();
    await nameTag(tester, 'Groceries');
    expect(tags.of('Shop'), {'Home', 'Groceries'});
    expect(tags.names, ['Groceries', 'Home', 'Work']);
  });
}
