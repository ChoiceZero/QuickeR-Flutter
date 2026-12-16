// The presentation screen, driven through the real UI.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quicker/src/qr_image.dart';
import 'package:quicker/src/ui/present.dart';

import 'support/harness.dart';

void main() {
  testWidgets('present a QR, change looks, hide info and close', (
    tester,
  ) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Home', 'WIFI:S:Home;T:WPA2;P:secret;;');
    await app.start(tester);
    await tester.tap(find.byKey(const ValueKey('tile-Home')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('present-qr')));
    await tester.pumpAndSettle();
    expect(find.byType(PresentationPage), findsOneWidget);
    // The Wi-Fi password is shown, for guests to read.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('present-info-block')),
        matching: find.text('secret'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('present-preset-3')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('present-preset-4')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('present-info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('present-info-block')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('present-info')));
    await tester.pumpAndSettle();

    // A tap on the stage hides the controls, another brings them back.
    await tester.tapAt(const Offset(5, 400));
    await tester.pumpAndSettle();
    final ignore = find.ancestor(
      of: find.byKey(const ValueKey('present-close')),
      matching: find.byType(IgnorePointer),
    );
    expect(tester.widget<IgnorePointer>(ignore.first).ignoring, isTrue);
    await tester.tapAt(const Offset(5, 400));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PresentationPage), findsNothing);
    expect(find.byKey(const ValueKey('details-title')), findsOneWidget);
  });

  testWidgets('a look keeps its colors and wallpaper after a restart', (
    tester,
  ) async {
    final app = await makeApp();
    app.saveQr('qr_codes', 'Home', 'WIFI:S:Home;T:WPA2;P:secret;;');
    // A picture in resources/ to use as wallpaper.
    Directory(app.paths.resourcesDir).createSync(recursive: true);
    File('${app.paths.resourcesDir}/wall.png').writeAsBytesSync(
      renderQr(
        QrRenderRequest(
          data: 'x',
          level: errorCorrectionLevels['M (15%)']!,
          fill: 0xFF000000,
          back: 0xFFFFFFFF,
        ),
      ).png,
    );
    Future<void> open() async {
      await tester.tap(find.byKey(const ValueKey('tile-Home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('present-qr')));
      await tester.pumpAndSettle();
    }

    await app.start(tester);
    await open();
    await tester.tap(find.byKey(const ValueKey('present-preset-1'))); // Aurora
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('present-customize')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('present-background-8')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('present-wallpaper-wall.png')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('present-background')), findsOneWidget);

    final saved =
        jsonDecode(File(app.paths.settingsPath).readAsStringSync())
            as Map<String, dynamic>;
    expect(saved['Presentation'], {
      'look': 'aurora',
      'info': true,
      'custom': {
        'aurora': {'background': '#ffffd54c', 'wallpaper': 'wall.png'},
      },
    });

    // A fresh start reads them back.
    await tester.pumpWidget(const SizedBox());
    await app.start(tester);
    await open();
    expect(find.byKey(const ValueKey('present-background')), findsOneWidget);
    final backdrop = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byKey(const ValueKey('present-stage')),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(
      (backdrop.decoration as BoxDecoration).color,
      const Color(0xffffd54c),
    );

    // Reset brings the look's own colors back and drops the wallpaper.
    await tester.tap(find.byKey(const ValueKey('present-customize')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('present-reset')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('present-background')), findsNothing);
  });
}
