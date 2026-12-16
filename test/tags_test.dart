// The tags store: names, which QR has which, and keeping both in step with
// the library.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/background.dart';
import 'package:quicker/src/library.dart';
import 'package:quicker/src/tags.dart';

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

  Future<Library> reload() async {
    final again = Library(app.paths);
    await again.load();
    return again;
  }

  test('tags and their codes are saved', () async {
    final tags = lib.tags;
    tags.add(' Work ');
    tags.add('home');
    tags.setFor('Shop', {'Work', 'home', 'Unknown'});
    tags.setFor('Menu', {'home'});

    final again = (await reload()).tags;
    expect(again.names, ['home', 'Work']);
    expect(again.of('Shop'), {'Work', 'home'});
    expect(again.codesWith('home'), {'Shop', 'Menu'});
    expect(again.codesWith('Work'), {'Shop'});
  });

  test('names must be new and not empty, in any case', () {
    final tags = lib.tags..add('Work');
    expect(tags.problem('  '), TagProblem.empty);
    expect(tags.problem('WORK'), TagProblem.taken);
    expect(tags.problem('Home'), isNull);
    // Renaming a tag to itself with another case is fine.
    expect(tags.problem('WORK', current: 'Work'), isNull);
  });

  test('renaming a tag keeps its codes', () async {
    final tags = lib.tags..add('Work');
    tags.setFor('Shop', {'Work'});
    tags.rename('Work', 'Office');

    final again = (await reload()).tags;
    expect(again.names, ['Office']);
    expect(again.of('Shop'), {'Office'});
  });

  test('deleting a tag leaves its codes', () async {
    final tags = lib.tags
      ..add('Work')
      ..add('Home');
    tags.setFor('Shop', {'Work', 'Home'});
    tags.delete('Work');

    final again = await reload();
    expect(again.tags.names, ['Home']);
    expect(again.tags.of('Shop'), {'Home'});
    expect(again.entries.map((e) => e.id), containsAll(['Shop', 'Menu']));
  });

  test('tags follow renamed codes and drop deleted ones', () async {
    lib.tags.add('Work');
    lib.tags.setFor('Shop', {'Work'});
    lib.tags.setFor('Menu', {'Work'});
    lib.rename(lib.entries.firstWhere((e) => e.id == 'Shop'), 'Store');
    lib.delete(lib.entries.firstWhere((e) => e.id == 'Menu'));

    final again = (await reload()).tags;
    expect(again.codesWith('Work'), {'Store'});
    expect(again.names, ['Work']);
  });

  test('codes that left the library are forgotten on load', () async {
    File(app.paths.tagsPath).writeAsStringSync(
      jsonEncode({
        'names': ['Work'],
        'codes': {
          'Shop': ['Work', 'Gone tag'],
          'Gone': ['Work'],
        },
      }),
    );
    final again = (await reload()).tags;
    expect(again.of('Shop'), {'Work'});
    expect(again.codesWith('Work'), {'Shop'});
  });
}
