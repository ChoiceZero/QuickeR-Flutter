// The background pictures of the QR details: the resources folder and which
// QR uses which picture.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quicker/src/background.dart';
import 'package:quicker/src/library.dart';
import 'package:quicker/src/storage.dart';

import 'support/harness.dart';

void main() {
  late TestApp app;
  late Library lib;

  setUp(() async {
    runInBackground = false;
    app = await makeApp();
    app.saveQr('qr_codes', 'Shop', 'https://example.com/shop');
    app.saveQr('qr_codes', 'Menu', 'https://example.com/menu');
    lib = Library(app.paths);
    await lib.load();
  });

  String fixture(String name) => p.absolute('test/fixtures/$name');

  test('pictures are copied into resources and can be used again', () {
    final bg = lib.backgrounds;
    final name = bg.addResource(fixture('colored.jpg'));
    expect(name, 'colored.jpg');
    expect(File(p.join(app.paths.resourcesDir, name)).existsSync(), isTrue);

    // Adding the same picture again keeps both, under a free name.
    expect(bg.addResource(fixture('colored.jpg')), 'colored_1.jpg');
    // A picture already in resources/ is not copied again.
    expect(bg.addResource(p.join(app.paths.resourcesDir, name)), name);
    expect(app.files('resources'), ['colored.jpg', 'colored_1.jpg']);

    bg.set('Shop', name);
    bg.set('Menu', name);
    expect(bg.pathOf('Shop'), p.join(app.paths.resourcesDir, name));
    expect(bg.pathOf('Menu'), bg.pathOf('Shop'));
  });

  test('unsupported files are refused', () {
    expect(
      () => lib.backgrounds.addResource(fixture('../qr_image_test.dart')),
      throwsFormatException,
    );
    expect(app.files('resources'), isEmpty);
  });

  test('search matches file names in any case', () {
    final bg = lib.backgrounds;
    bg.addResource(fixture('colored.jpg'));
    bg.addResource(fixture('plain.webp'));
    List<String> names(String q) => [
      for (final f in bg.resources(q)) p.basename(f.path),
    ];
    expect(names(''), unorderedEquals(['colored.jpg', 'plain.webp']));
    expect(names('PLAIN'), ['plain.webp']);
    expect(names('nothing'), isEmpty);
  });

  test('the choice is saved and follows renames and deletes', () async {
    final name = lib.backgrounds.addResource(fixture('colored.jpg'));
    lib.backgrounds.set('Shop', name);

    // Survives a restart.
    final again = Library(app.paths);
    await again.load();
    expect(again.backgrounds.nameOf('Shop'), name);

    final shop = again.entries.firstWhere((e) => e.id == 'Shop');
    again.rename(shop, 'Store');
    expect(again.backgrounds.nameOf('Shop'), isNull);
    expect(again.backgrounds.nameOf('Store'), name);

    again.delete(shop);
    expect(again.backgrounds.nameOf('Store'), isNull);
    // The picture stays for other QRs.
    expect(app.files('resources'), [name]);
  });

  test('QRs that left the library are forgotten on load', () async {
    final name = lib.backgrounds.addResource(fixture('colored.jpg'));
    lib.backgrounds.set('Menu', name);
    File(p.join(app.paths.qrDir, 'Menu.png')).deleteSync();

    final again = Library(AppPaths(app.dir.path));
    await again.load();
    expect(again.backgrounds.nameOf('Menu'), isNull);
  });
}
