// First-run setup and tutorial: screens that slide in from the right.
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'common.dart';
import 'settings.dart';

enum _Screen { intro1, customization, intro2, tut1, tut2, tut3, tut4, intro3 }

class TutorialView extends StatefulWidget {
  const TutorialView({super.key});

  @override
  State<TutorialView> createState() => _TutorialViewState();
}

class _TutorialViewState extends State<TutorialView> {
  /// Horizontal offset of every screen: 0 on screen, -1 left, 1 right.
  final Map<_Screen, double> _offset = {
    for (final s in _Screen.values) s: s == _Screen.intro1 ? 0 : 1,
  };
  bool _tutorial = false;

  _Screen get _current => _offset.entries.firstWhere((e) => e.value == 0).key;

  void _go(_Screen from, _Screen to, {bool back = false}) {
    setState(() {
      _offset[from] = back ? 1 : -1;
      _offset[to] = 0;
    });
  }

  void _next() {
    switch (_current) {
      case _Screen.intro1:
        _go(_Screen.intro1, _Screen.customization);
      case _Screen.customization:
        _go(_Screen.customization, _Screen.intro2);
      case _Screen.intro2:
        _go(_Screen.intro2, _tutorial ? _Screen.tut1 : _Screen.intro3);
      case _Screen.tut1:
        _go(_Screen.tut1, _Screen.tut2);
      case _Screen.tut2:
        _go(_Screen.tut2, _Screen.tut3);
      case _Screen.tut3:
        _go(_Screen.tut3, _Screen.tut4);
      case _Screen.tut4:
        _go(_Screen.tut4, _Screen.intro3);
      case _Screen.intro3:
        break;
    }
  }

  void _back() {
    switch (_current) {
      case _Screen.customization:
        _go(_Screen.customization, _Screen.intro1, back: true);
      case _Screen.intro2:
        _go(_Screen.intro2, _Screen.customization, back: true);
      case _Screen.intro3:
        _go(
          _Screen.intro3,
          _tutorial ? _Screen.tut4 : _Screen.intro2,
          back: true,
        );
      case _Screen.tut1:
        _go(_Screen.tut1, _Screen.intro2, back: true);
      case _Screen.tut2:
        _go(_Screen.tut2, _Screen.tut1, back: true);
      case _Screen.tut3:
        _go(_Screen.tut3, _Screen.tut2, back: true);
      case _Screen.tut4:
        _go(_Screen.tut4, _Screen.tut3, back: true);
      case _Screen.intro1:
        break;
    }
  }

  Widget _bigButton(
    String label,
    VoidCallback onPressed, {
    Key? key,
    double? width = 400,
  }) {
    final cs = context.cs;
    final button = ElevatedButton(
      key: key,
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: cs.primary,
        foregroundColor: cs.surface,
        overlayColor: cs.onPrimaryContainer,
        padding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 10,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
          const Icon(Icons.arrow_forward_rounded, size: 25),
        ],
      ),
    );
    return width == null ? button : SizedBox(width: width, child: button);
  }

  Widget _badge(IconData icon) {
    final cs = context.cs;
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 30, color: cs.primary),
    );
  }

  Widget _title(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 25,
      fontFamily: fontBold,
      color: context.cs.inverseSurface,
      fontWeight: FontWeight.bold,
    ),
  );

  Widget _logo({double gap = 20}) {
    final cs = context.cs;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          margin: EdgeInsets.only(bottom: gap),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(Icons.qr_code_2_rounded, color: cs.primary, size: 100),
        ),
        Text(
          'QuickeR',
          style: TextStyle(
            fontSize: 40,
            fontFamily: fontBold,
            color: cs.inverseSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(
      text,
      style: TextStyle(
        color: Colors.grey.shade500,
        fontSize: 19,
        fontFamily: fontBold,
      ),
    ),
  );

  Widget _body(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: TextStyle(color: Colors.grey.shade500, fontSize: 15),
    ),
  );

  /// A screen: back button, centered content, bottom button.
  Widget _page({
    required _Screen screen,
    required List<Widget> content,
    required Widget bottom,
    bool back = true,
    bool scroll = false,
  }) {
    final cs = context.cs;
    Widget body = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 10,
      children: content,
    );
    if (scroll) {
      body = Center(child: SingleChildScrollView(child: body));
    }
    return Column(
      children: [
        if (back)
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 10, top: 10),
              child: ElevatedButton.icon(
                key: ValueKey('back-${screen.name}'),
                onPressed: _back,
                icon: const Icon(Icons.arrow_back_rounded),
                label: Text(tr('Back')),
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  backgroundColor: cs.secondaryContainer,
                ),
              ),
            ),
          ),
        Expanded(
          child: Padding(padding: const EdgeInsets.all(10), child: body),
        ),
        Padding(padding: const EdgeInsets.all(10), child: bottom),
      ],
    );
  }

  Widget _textColumn(List<Widget> children) => SizedBox(
    width: 400,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  Widget _build(_Screen s) {
    final cs = context.cs;
    switch (s) {
      case _Screen.intro1:
        return _page(
          screen: s,
          back: false,
          content: [
            const Spacer(),
            _logo(),
            Text(
              tr('Your QRs, made quicker.'),
              style: TextStyle(color: Colors.grey.shade400),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  Icon(Icons.person_rounded, size: 20, color: cs.primary),
                  Text(
                    'By Unax Martínez',
                    style: TextStyle(fontSize: 15, color: cs.inverseSurface),
                  ),
                ],
              ),
            ),
          ],
          bottom: _bigButton(
            tr('Get Started'),
            _next,
            key: const ValueKey('tutorial-start'),
          ),
        );
      case _Screen.customization:
        return _page(
          screen: s,
          scroll: true,
          content: [
            _badge(Icons.color_lens_rounded),
            _title(tr('Customization')),
            SizedBox(
              width: 400,
              child: Column(
                spacing: 3,
                children: [
                  Section(
                    width: null,
                    radius: vRadius(30, 8),
                    childrenPadding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    title: SettingTitle(
                      Icons.wb_sunny_rounded,
                      tr('Appearance'),
                      tr('Select the appearance mode of the app'),
                    ),
                    children: const [AppearanceButtons()],
                  ),
                  Section(
                    width: null,
                    radius: vRadius(8, 30),
                    childrenPadding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    title: SettingTitle(
                      Icons.color_lens_rounded,
                      tr('Color scheme'),
                      tr('Select the colors of the app'),
                    ),
                    children: const [ThemeColorPicker()],
                  ),
                ],
              ),
            ),
          ],
          bottom: _bigButton(
            tr('Next'),
            _next,
            key: const ValueKey('tutorial-next-customization'),
          ),
        );
      case _Screen.intro2:
        return _page(
          screen: s,
          content: [
            _badge(Icons.school_rounded),
            _title(tr('Tutorial')),
            Text(
              tr('Want to learn how to use QuickeR?'),
              style: TextStyle(color: Colors.grey.shade400),
            ),
          ],
          bottom: SizedBox(
            width: 400,
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: _bigButton(
                    tr('Tutorial'),
                    () {
                      _tutorial = true;
                      _next();
                    },
                    key: const ValueKey('tutorial-yes'),
                    width: null,
                  ),
                ),
                SizedBox(
                  width: 50,
                  height: 50,
                  child: IconButton(
                    key: const ValueKey('tutorial-skip'),
                    onPressed: () {
                      _tutorial = false;
                      _next();
                    },
                    icon: const Icon(Icons.close_rounded, size: 25),
                    style: IconButton.styleFrom(
                      foregroundColor: cs.primary,
                      backgroundColor: cs.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: cs.primary),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case _Screen.tut1:
        return _page(
          screen: s,
          scroll: true,
          content: [
            _badge(Icons.qr_code_2_rounded),
            _title(tr('Creating a QR')),
            _textColumn([
              _heading(tr('Steps to create your first QR code')),
              _body(
                tr(
                  "1. Click on the '+' button.\n2. Expand the 'Main content' section.\n3. Select the QR code type you want to create.\n4. Enter the required data.",
                ),
              ),
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.tertiaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Row(
                      spacing: 5,
                      children: [
                        Icon(
                          Icons.info_outlined,
                          size: 20,
                          color: cs.inverseSurface,
                        ),
                        Text(
                          tr('Optional'),
                          style: TextStyle(
                            fontSize: 17,
                            color: cs.inverseSurface,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tr(
                          "- Change error correction level           \nOn the 'Customization' section:\n- Add a custom logo\n- Change the QR's colors",
                        ),
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _body(tr("5. Click on 'Save' button.")),
            ]),
          ],
          bottom: _bigButton(tr('Next'), _next),
        );
      case _Screen.tut2:
        return _page(
          screen: s,
          scroll: true,
          content: [
            _badge(Icons.book_rounded),
            _title(tr('Library')),
            _textColumn([
              _heading(tr('Filtering and order')),
              _body(
                tr(
                  'Order:\nBy default, QRs are ordered from newest to oldest. To toggle the order, click on the arrow button.\n\nFilter:\nTo filter by the pinned state, select the corresponding option.',
                ),
              ),
              _heading(tr('Viewing QRs, actions and details')),
              _body(
                tr(
                  'To view a QR, its actions and its details, click on its row/entry.\n\nActions:\n- Delete\n- Export\n- Open\n- Share\n- Pin\n\nThe info is in their respective sections. Tap the pencil next to a field to edit it: the QR code is generated again when you save.',
                ),
              ),
              _heading(tr('Exporting')),
              _body(
                tr(
                  'There are three options to export a QR:\n- Export to gallery\n- Export to folder\n- Export to 3D model (.stl) -> protruding or insetting\n\nThe images are always exported in .png format.\nA filename is required.',
                ),
              ),
            ]),
          ],
          bottom: _bigButton(tr('Next'), _next),
        );
      case _Screen.tut3:
        return _page(
          screen: s,
          scroll: true,
          content: [
            _badge(Icons.add_photo_alternate_rounded),
            _title(tr('External codes')),
            _textColumn([
              _heading(tr('Adding an external QR code')),
              _body(
                tr(
                  'Steps:\n1. Click on the image icon in the bar at the bottom.\n2. Select an image from your device.\nDone! The QR code will be automatically added to the library.\n\nScanning:\nClick on the scanner icon in the bar to read a code with the camera (or from an image on computers). You can then open it, edit it or save it to the library.',
                ),
              ),
            ]),
          ],
          bottom: _bigButton(tr('Next'), _next),
        );
      case _Screen.tut4:
        return _page(
          screen: s,
          scroll: true,
          content: [
            _badge(Icons.settings_rounded),
            _title(tr('Settings')),
            _textColumn([
              _heading(tr('Customizing')),
              _body(
                tr(
                  "Cusmizations:\n- The app's theme mode -> Light/Dark/System (Default)\n- The app's theme color",
                ),
              ),
              _heading(tr('Tools')),
              _body(
                tr(
                  'Tools available:\n- Export library to zip\n- Import library from zip\n- Clear library',
                ),
              ),
              _heading(tr('Other')),
              _body(tr('- This tutorial')),
            ]),
          ],
          bottom: _bigButton(tr('Finish'), _next),
        );
      case _Screen.intro3:
        return _page(
          screen: s,
          content: [
            _badge(Icons.check_circle_outline_rounded),
            _title(tr("That's it!")),
            Text(
              tr('The camera is only asked for when you scan a code.'),
              style: TextStyle(color: Colors.grey.shade400),
            ),
          ],
          bottom: _bigButton(
            tr('Proceed to app'),
            AppScope.read(context).finishTutorial,
            key: const ValueKey('tutorial-finish'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    return SafeArea(
      child: ClipRect(
        child: Stack(
          children: [
            for (final s in _Screen.values)
              AnimatedSlide(
                offset: Offset(_offset[s]!, 0),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                child: IgnorePointer(
                  ignoring: _offset[s] != 0,
                  child: ExcludeSemantics(
                    excluding: _offset[s] != 0,
                    child: _build(s),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
