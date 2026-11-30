// Background pictures in the QR details, driven through the real UI.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/harness.dart';

/// Lets real file reads and image decoding finish.
Future<void> settleImages(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.uri);
  @override
  final Uri uri;
  @override
  String get name => p.basename(uri.toFilePath());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers every "pick a file" with [path].
class _FakePicker extends FilePickerPlatform {
  _FakePicker(this.path);
  final String path;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [_PickedFile(Uri.file(path))];
}

Finder inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

Future<TestApp> openShopSheet(
  WidgetTester tester, {
  void Function(TestApp app)? before,
}) async {
  final app = await makeApp();
  app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
  before?.call(app);
  await app.start(tester, size: const Size(400, 850));
  await tester.tap(find.byKey(const ValueKey('tile-Shop')));
  await tester.pumpAndSettle();
  await settleImages(tester);
  return app;
}

void copyFixture(TestApp app, String fixture, String as) =>
    File('test/fixtures/$fixture').copySync(p.join(app.paths.resourcesDir, as));

void useBackground(TestApp app, String qr, String name) =>
    File(app.paths.backgroundsPath).writeAsStringSync('{"$qr": "$name"}');

void main() {
  testWidgets('pick a background from the resources folder', (tester) async {
    final app = await openShopSheet(
      tester,
      before: (app) {
        copyFixture(app, 'colored.jpg', 'beach.jpg');
        copyFixture(app, 'plain.webp', 'mountain.webp');
      },
    );
    expect(find.byKey(const ValueKey('details-background')), findsNothing);

    await tester.tap(inSheet(find.byKey(const ValueKey('set-background'))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('background-beach.jpg')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('background-mountain.webp')),
      findsOneWidget,
    );
    expect(find.byType(GridView), findsOneWidget);

    // Search, then switch to rows.
    await tester.enterText(
      find.byKey(const ValueKey('background-search')),
      'BEA',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('background-beach.jpg')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('background-mountain.webp')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('background-layout')));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsNothing);
    expect(find.text('beach.jpg'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('background-beach.jpg')));
    await tester.pumpAndSettle();
    await settleImages(tester);

    expect(app.state.library.backgrounds.nameOf('Shop'), 'beach.jpg');
    // The picture covers the whole sheet, under its fields and buttons.
    final bg = inSheet(find.byKey(const ValueKey('details-background')));
    expect(bg, findsOneWidget);
    final sheet = tester.getRect(find.byType(BottomSheet));
    expect(tester.getRect(bg), sheet);
    expect(find.byKey(const ValueKey('background-error')), findsNothing);

    // The same picture can back another QR; removing it keeps the file.
    await tester.tap(inSheet(find.byKey(const ValueKey('set-background'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('background-remove')));
    await tester.pumpAndSettle();
    expect(app.state.library.backgrounds.nameOf('Shop'), isNull);
    expect(find.byKey(const ValueKey('details-background')), findsNothing);
    expect(app.files('resources'), ['beach.jpg', 'mountain.webp']);
  });

  testWidgets('add a new background from the files', (tester) async {
    final app = await openShopSheet(tester);
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _FakePicker(
      p.absolute('test/fixtures/colored.jpg'),
    );
    addTearDown(() => FilePickerPlatform.instance = previous);

    await tester.tap(inSheet(find.byKey(const ValueKey('set-background'))));
    await tester.pumpAndSettle();
    expect(find.text('No images yet. Add one from your files.'), findsOne);
    await tester.tap(find.byKey(const ValueKey('background-add')));
    await settleImages(tester);

    expect(app.files('resources'), ['colored.jpg']);
    expect(app.state.library.backgrounds.nameOf('Shop'), 'colored.jpg');
    expect(
      inSheet(find.byKey(const ValueKey('details-background'))),
      findsOneWidget,
    );
  });

  testWidgets('a file that is not a picture is refused', (tester) async {
    final app = await openShopSheet(tester);
    final fake = File(p.join(app.dir.path, 'notes.png'))
      ..writeAsStringSync('not a picture');
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _FakePicker(fake.path);
    addTearDown(() => FilePickerPlatform.instance = previous);

    await tester.tap(inSheet(find.byKey(const ValueKey('set-background'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('background-add')));
    await settleImages(tester);

    expect(find.text('Error'), findsOneWidget);
    expect(
      find.textContaining("The background image couldn't be loaded"),
      findsOneWidget,
    );
    expect(app.files('resources'), isEmpty);
    expect(app.state.library.backgrounds.nameOf('Shop'), isNull);
  });

  testWidgets('a missing background shows an error', (tester) async {
    await openShopSheet(
      tester,
      before: (app) => useBackground(app, 'Shop', 'gone.jpg'),
    );

    expect(
      inSheet(find.byKey(const ValueKey('background-error'))),
      findsOneWidget,
    );
    expect(find.textContaining('Background image not found'), findsOneWidget);
    expect(find.byKey(const ValueKey('details-background')), findsNothing);
  });

  testWidgets('a broken background shows an error', (tester) async {
    await openShopSheet(
      tester,
      before: (app) {
        File(
          p.join(app.paths.resourcesDir, 'broken.png'),
        ).writeAsStringSync('not a picture');
        useBackground(app, 'Shop', 'broken.png');
      },
    );

    expect(
      inSheet(find.byKey(const ValueKey('background-error'))),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('details-background')), findsNothing);

    // The picker marks it as broken too.
    await tester.tap(inSheet(find.byKey(const ValueKey('set-background'))));
    await settleImages(tester);
    expect(find.byKey(const ValueKey('background-broken')), findsOneWidget);
  });
}
