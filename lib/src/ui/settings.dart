// The settings page, which slides in over the library.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../app_info.dart';
import '../app_state.dart';
import '../crash_log.dart';
import '../i18n.dart';
import '../storage.dart';
import 'common.dart';
import 'export.dart';

/// Light / dark / system buttons (also used by the tutorial).
class AppearanceButtons extends StatelessWidget {
  const AppearanceButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final cs = context.cs;
    const modes = [
      ('System', Icons.monitor),
      ('Light', Icons.wb_sunny_rounded),
      ('Dark', Icons.dark_mode_rounded),
    ];
    return Wrap(
      spacing: 3,
      runSpacing: 3,
      children: [
        for (var i = 0; i < modes.length; i++)
          SegmentButton(
            label: switch (modes[i].$1) {
              'Light' => tr('Light'),
              'Dark' => tr('Dark'),
              _ => tr('System'),
            },
            icon: modes[i].$2,
            selected: state.appearance == modes[i].$1,
            index: i,
            count: modes.length,
            onPressed: () => state.setAppearance(modes[i].$1),
            unselectedColor: cs.surfaceContainer,
          ),
      ],
    );
  }
}

/// One button of a joined button group: a stadium when selected, else
/// rounded with pill ends at the edges of the group.
class SegmentButton extends StatelessWidget {
  const SegmentButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.index,
    required this.count,
    required this.onPressed,
    this.unselectedColor,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final int index;
  final int count;
  final VoidCallback onPressed;
  final Color? unselectedColor;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    // Connected button group: the selected button morphs into a pill.
    final OutlinedBorder shape = selected
        ? const StadiumBorder()
        : RoundedRectangleBorder(
            borderRadius: index == 0
                ? leftPill(50, 8)
                : index == count - 1
                ? rightPill(50, 8)
                : BorderRadius.circular(8),
          );
    final fg = selected ? cs.onPrimary : cs.onSurfaceVariant;
    return SizedBox(
      height: 44,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(selected ? Icons.check_rounded : icon, size: 18),
        label: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          animationDuration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          backgroundColor: selected
              ? cs.primary
              : (unselectedColor ?? cs.surfaceContainerHighest),
          foregroundColor: fg,
          iconColor: fg,
          overlayColor: fg,
          shape: shape,
        ),
      ),
    );
  }
}

/// The accent color grid (also used by the tutorial).
class ThemeColorPicker extends StatelessWidget {
  const ThemeColorPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return BlockPicker(
      pickerColor: state.seed,
      availableColors: themeColors,
      onColorChanged: state.setSeed,
    );
  }
}

/// A settings row header inside an ExpansionTile: badge, title, caption.
class SettingTitle extends StatelessWidget {
  const SettingTitle(
    this.icon,
    this.title,
    this.caption, {
    super.key,
    this.badge,
  });
  final IconData icon;
  final String title;
  final String caption;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      IconBadge(icon, child: badge),
      Expanded(child: TitleCaption(title, caption)),
    ],
  );
}

/// A tappable settings row (not expandable).
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    this.radius,
    this.onTap,
    this.trailing,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String caption;
  final BorderRadius? radius;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final r = radius ?? BorderRadius.circular(8);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Material(
          color: cs.surfaceContainer,
          borderRadius: r,
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                spacing: 10,
                children: [
                  IconBadge(icon, child: badge),
                  Expanded(child: TitleCaption(title, caption)),
                  trailing ??
                      (onTap == null
                          ? const SizedBox.shrink()
                          : Icon(
                              Icons.open_in_new_rounded,
                              color: cs.onSurface,
                              size: 20,
                            )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(icon, color: cs.onTertiaryContainer, size: 16),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: cs.onTertiaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.top = 0});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: SizedBox(
            width: double.infinity,
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.cs.primary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A card inside an expanded settings section.
class _Card extends StatelessWidget {
  const _Card({
    required this.children,
    this.color,
    this.margin = const EdgeInsets.symmetric(horizontal: 10),
  });

  final List<Widget> children;
  final Color? color;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: color ?? context.cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: children,
    ),
  );
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.icon, this.text, {this.color, this.badge});
  final IconData icon;
  final String text;
  final Color? color;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.onSurface;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      children: [
        Icon(icon, color: c),
        Text(
          text,
          style: TextStyle(
            fontSize: 22,
            color: c,
            fontFamily: fontBold,
            fontWeight: FontWeight.w700,
          ),
        ),
        ?badge,
      ],
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton(this.label, this.icon, this.onPressed, {this.iconWidget});
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Widget? iconWidget;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: iconWidget ?? Icon(icon),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        iconColor: cs.onPrimary,
        overlayColor: cs.onPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: const StadiumBorder(),
      ),
    );
  }
}

/// The GitHub mark, tinted.
Widget githubIcon(Color color, {double size = 20}) => Image.asset(
  'assets/images/github-white-icon.webp',
  width: size,
  height: size,
  color: color,
);

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.onBack, this.scroll});
  final VoidCallback onBack;
  final ScrollController? scroll;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  // ------------------------------------------------------------------
  // Tools
  // ------------------------------------------------------------------

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    await showMessage(
      context,
      tr('Text copied'),
      tr('The text has been copied to the clipboard.'),
    );
  }

  Future<void> _exportLibrary() async {
    final state = AppScope.read(context);
    if (usesSaveDialog) {
      final dialog = ProgressDialog(tr('Exporting codes...'))..show(context);
      try {
        final tmp = await Directory.systemTemp.createTemp('quicker');
        final zip = await state.library.exportZip(tmp.path);
        final where = await saveWithDialog(
          fileName: p.basename(zip),
          bytes: await File(zip).readAsBytes(),
          mimeType: mimeOf('.zip'),
          title: tr('Select folder to export library'),
        );
        await tmp.delete(recursive: true);
        if (where == null) {
          if (mounted) Navigator.pop(context);
          return;
        }
        dialog.done(
          tr('Export Complete!'),
          tr('Success!'),
          detail: tr('Library exported to {zip_path}', {'zip_path': where}),
        );
      } catch (ex) {
        dialog.failed(ex);
      }
      return;
    }
    final folder = await pickFolder(
      tr('Select folder to export library'),
      defaultBrowseDir(),
    );
    if (folder == null || !mounted) return;
    final dialog = ProgressDialog(tr('Exporting codes...'))..show(context);
    try {
      final zip = await state.library.exportZip(folder);
      dialog.done(
        tr('Export Complete!'),
        tr('Success!'),
        detail: tr('Library exported to {zip_path}', {'zip_path': zip}),
      );
    } catch (ex) {
      dialog.failed(ex);
    }
  }

  Future<void> _importLibrary() async {
    final state = AppScope.read(context);
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    final dialog = ProgressDialog(tr('Importing codes...'))..show(context);
    try {
      final skipped = await state.library.importZip(path);
      if (skipped.isNotEmpty) {
        dialog.done(
          tr('Import Complete (with skipped files)!'),
          tr('Success! Some files were skipped:\n{files}', {
            'files': skipped.join('\n'),
          }),
          outcome: ProgressOutcome.warning,
        );
      } else {
        dialog.done(tr('Import Complete!'), tr('Success!'));
      }
    } catch (ex) {
      dialog.failed(ex);
    }
  }

  Future<void> _clearData() async {
    final state = AppScope.read(context);
    final ok = await confirm(
      context,
      title: tr('Are you sure you want to clear all data?'),
      message: tr(
        'This will delete all QR codes and reset the app to its default state. This action cannot be undone.',
      ),
      confirmLabel: tr('Clear Data'),
    );
    if (!ok || !mounted) return;
    final navigator = Navigator.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Clearing data...')),
        content: const SizedBox(
          width: 50,
          height: 50,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );
    state.library.clear();
    navigator.pop();
    showSnack(context, tr('All data cleared successfully.'));
  }

  // ------------------------------------------------------------------
  // Crash logs
  // ------------------------------------------------------------------

  String? _latestLog() {
    final path = latestLog(AppScope.read(context).paths.logDir);
    if (path == null) {
      showMessage(
        context,
        tr('No crash logs'),
        tr('QuickeR has not recorded any crash yet.'),
      );
    }
    return path;
  }

  void _viewLog() {
    final path = _latestLog();
    if (path == null) return;
    final text = File(path).readAsStringSync();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.basename(path)),
        content: SizedBox(
          width: 600,
          height: 400,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ),
        actionsAlignment: MainAxisAlignment.end,
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _copyText(text);
            },
            child: Text(tr('Copy')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _copyLog() async {
    final path = _latestLog();
    if (path != null) await _copyText(File(path).readAsStringSync());
  }

  Future<void> _openLog() async {
    final path = _latestLog();
    if (path == null) return;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        // Mobile apps can't hand their private files to another app by
        // path; the share sheet can.
        await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
      } else {
        await openUrl(Uri.file(path).toString());
      }
    } catch (ex) {
      if (mounted) {
        await showError(
          context,
          tr('Could not open the crash log: {ex}', {'ex': ex}),
        );
      }
    }
  }

  // ------------------------------------------------------------------
  // Layout
  // ------------------------------------------------------------------

  Widget _smallButton(
    String label,
    IconData icon,
    VoidCallback onPressed, {
    Color? background,
    EdgeInsetsGeometry padding = const EdgeInsets.all(20),
  }) => PrimaryButton(
    label: label,
    icon: icon,
    height: null,
    padding: padding,
    background: background,
    onPressed: onPressed,
  );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final cs = context.cs;
    final languages = I18n.languages;

    final body = ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.only(top: 80, left: 10, right: 10),
      children: [
        // Logo and name
        Column(
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: ShapedIcon(Icons.qr_code_2_rounded, size: 120),
            ),
            Text(
              'QuickeR',
              style: TextStyle(
                fontSize: 40,
                fontFamily: fontBold,
                color: cs.onSurface,
                fontWeight: FontWeight.bold,
                height: 1,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              tr('Your QRs, made quicker.'),
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          children: [
            const _Chip(Icons.balance_rounded, 'MIT'),
            _Chip(Icons.build_circle_rounded, 'v$appVersion'),
            const _Chip(Icons.person_rounded, 'ChoiceZero'),
            const _Chip(Icons.color_lens_rounded, 'Material 3'),
          ],
        ),
        _Heading(tr('Help the project'), top: 32),
        const SizedBox(height: 12),
        Section(
          radius: BorderRadius.circular(28),
          childrenPadding: EdgeInsets.zero,
          title: SettingTitle(
            CupertinoIcons.heart_fill,
            tr('Support QuickeR'),
            tr('Support the project and help it grow!'),
          ),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                _Card(
                  children: [
                    _CardTitle(
                      Icons.payment_rounded,
                      tr('Tip'),
                      badge: Container(
                        margin: const EdgeInsets.only(left: 5),
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: cs.tertiaryContainer,
                          border: Border.all(width: 3, color: cs.tertiary),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tr('ONE TIME'),
                          style: TextStyle(
                            fontSize: 10,
                            color: cs.onSurface,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      tr(
                        'If you want to support the project, you can do so by leaving a tip via Buy Me a Coffee or GitHub Sponsors.',
                      ),
                      style: TextStyle(fontSize: 15, color: cs.onSurface),
                    ),
                    Center(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _LinkButton(
                            'Buy Me a Coffee',
                            Icons.coffee_rounded,
                            () => openUrl(coffeeUrl),
                          ),
                          _LinkButton(
                            'GitHub Sponsors',
                            CupertinoIcons.heart_fill,
                            () => openUrl(sponsorsUrl),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                _Card(
                  children: [
                    _CardTitle(Icons.code_rounded, tr('Contribute')),
                    Text(
                      tr(
                        'Contribute code or report bugs in order to improve the project as a community effort.',
                      ),
                      style: TextStyle(fontSize: 15, color: cs.onSurface),
                    ),
                    Center(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _LinkButton(
                            'QuickeR repo',
                            Icons.code,
                            () => openUrl(repoUrl),
                            iconWidget: githubIcon(cs.surface),
                          ),
                          _LinkButton(
                            tr('Report a bug'),
                            Icons.bug_report_rounded,
                            () => openUrl(issuesUrl),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                _Card(
                  margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  children: [
                    _CardTitle(Icons.share_rounded, tr('Share the app')),
                    Text(
                      tr(
                        'Help spread the word about the app and recommend it to others. The more users, the more interest in the project!',
                      ),
                      style: TextStyle(fontSize: 15, color: cs.onSurface),
                    ),
                    _LinkButton(
                      tr('Copy link to clipboard'),
                      Icons.copy_all_rounded,
                      () => _copyText(webAppUrl),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 15),
        _Heading(tr('Customization')),
        const SizedBox(height: 12),
        Section(
          radius: vRadius(28, 6),
          childrenPadding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          title: SettingTitle(
            Icons.wb_sunny_rounded,
            tr('Appearance'),
            tr('Select the appearance mode of the app'),
          ),
          children: const [AppearanceButtons()],
        ),
        const SizedBox(height: 3),
        Section(
          radius: BorderRadius.circular(6),
          childrenPadding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          title: SettingTitle(
            Icons.color_lens_rounded,
            tr('Color scheme'),
            tr('Select the colors of the app'),
          ),
          children: const [ThemeColorPicker()],
        ),
        const SizedBox(height: 3),
        Section(
          radius: vRadius(6, 28),
          childrenPadding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          title: SettingTitle(
            Icons.language_rounded,
            tr('Language'),
            tr('Select the language of the app'),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: _LanguageDropdown(
                value: state.language,
                languages: languages,
                onSelected: state.setLanguage,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        _Heading(tr('Technical')),
        const SizedBox(height: 12),
        Section(
          radius: vRadius(28, 6),
          childrenPadding: EdgeInsets.zero,
          title: SettingTitle(
            Icons.save_as_rounded,
            tr('Import/Export'),
            tr('Save or upload data'),
          ),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                _Card(
                  color: cs.surfaceContainer,
                  children: [
                    _CardTitle(Icons.file_upload_rounded, tr('Export')),
                    Text(
                      tr('Export your QR code library to a .ZIP file.'),
                      style: TextStyle(fontSize: 15, color: cs.onSurface),
                    ),
                    _smallButton(
                      tr('Export Library'),
                      Icons.folder_zip_rounded,
                      _exportLibrary,
                    ),
                  ],
                ),
                _Card(
                  color: cs.surfaceContainer,
                  children: [
                    _CardTitle(Icons.save_alt_rounded, tr('Import')),
                    Text(
                      tr(
                        'Select a .ZIP file to import. The containing QR codes will be added to your library, not replace the existing ones. If you want to add your own codes, they have to be image files (PNG, JPG, JPEG, WEBP or SVG).',
                      ),
                      style: TextStyle(fontSize: 15, color: cs.onSurface),
                    ),
                    _smallButton(
                      tr('Import Library'),
                      Icons.create_new_folder_rounded,
                      _importLibrary,
                      background: cs.secondary,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _Card(
                  color: cs.errorContainer,
                  margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  children: [
                    _CardTitle(
                      Icons.delete_rounded,
                      tr('Clear data'),
                      color: cs.onErrorContainer,
                    ),
                    Text(
                      tr(
                        'This will clear every QR code stored. This action is irreversible!',
                      ),
                      style: TextStyle(
                        fontSize: 15,
                        color: cs.onErrorContainer,
                      ),
                    ),
                    PrimaryButton(
                      label: tr('Delete all data'),
                      icon: Icons.delete_forever_rounded,
                      height: null,
                      padding: const EdgeInsets.all(20),
                      background: cs.error,
                      foreground: cs.onError,
                      onPressed: _clearData,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 3),
        SettingRow(
          icon: Icons.system_update_rounded,
          title: tr('Updates'),
          caption: tr('Check for new stable releases on startup'),
          trailing: Switch(
            value: state.checkUpdates,
            onChanged: state.setCheckUpdates,
          ),
        ),
        const SizedBox(height: 3),
        Section(
          radius: BorderRadius.circular(6),
          childrenPadding: EdgeInsets.zero,
          title: SettingTitle(
            Icons.bug_report_rounded,
            tr('Crash logs'),
            tr('View, copy or open the latest crash log'),
          ),
          children: [
            _Card(
              color: cs.surfaceContainer,
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              children: [
                Text(
                  tr(
                    'When QuickeR hits an error, it saves the details to a log file on this device. Attach the latest log when you report a bug.',
                  ),
                  style: TextStyle(fontSize: 15, color: cs.onSurface),
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _smallButton(
                      tr('View'),
                      Icons.visibility_rounded,
                      _viewLog,
                      padding: const EdgeInsets.all(15),
                    ),
                    _smallButton(
                      tr('Copy'),
                      Icons.content_copy_rounded,
                      _copyLog,
                      background: cs.secondary,
                      padding: const EdgeInsets.all(15),
                    ),
                    _smallButton(
                      tr('Open'),
                      Icons.open_in_new_rounded,
                      _openLog,
                      background: cs.secondary,
                      padding: const EdgeInsets.all(15),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 3),
        SettingRow(
          icon: Icons.school_rounded,
          title: tr('Tutorial'),
          caption: tr('Go through the setup process again'),
          radius: vRadius(6, 28),
          onTap: state.startTutorial,
        ),
        const SizedBox(height: 15),
        _Heading(tr('About')),
        const SizedBox(height: 12),
        SettingRow(
          icon: Icons.star_rounded,
          title: tr('QuickeR Web'),
          caption: tr('Check out the web app!'),
          radius: BorderRadius.circular(28),
          onTap: () => openUrl(webAppUrl),
        ),
        const SizedBox(height: 16),
        SettingRow(
          icon: Icons.code,
          badge: githubIcon(cs.primary),
          title: tr('Github repository'),
          caption: tr('Source code, bugs and release notes'),
          radius: vRadius(28, 6),
          onTap: () => openUrl(repoUrl),
        ),
        const SizedBox(height: 3),
        SettingRow(
          icon: Icons.person_2_rounded,
          title: 'Unax Martinez Llorente',
          caption: tr('Developer (aka ChoiceZero)'),
          onTap: () => openUrl(authorUrl),
        ),
        const SizedBox(height: 3),
        SettingRow(
          icon: Icons.balance_rounded,
          title: tr('MIT License'),
          caption: tr('View the license terms'),
          onTap: () => openUrl(licenseUrl),
        ),
        const SizedBox(height: 3),
        Section(
          radius: vRadius(6, 28),
          childrenPadding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          title: SettingTitle(
            Icons.shield_rounded,
            tr('Privacy'),
            tr('See privacy details'),
          ),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                for (final (icon, name, text) in [
                  (
                    Icons.disabled_visible_rounded,
                    tr('Private'),
                    tr('No telemetry or analytics are used.'),
                  ),
                  (
                    Icons.edit_rounded,
                    tr('Open source'),
                    tr('Fully open source and auditable.'),
                  ),
                  (
                    Icons.verified_user_rounded,
                    tr('Personal'),
                    tr('No private data is collected or stored.'),
                  ),
                ])
                  Wrap(
                    spacing: 40,
                    runSpacing: 4,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Row(
                          spacing: 10,
                          children: [
                            Icon(icon, size: 15, color: cs.primary),
                            Flexible(
                              child: Text(
                                name,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        text,
                        style: TextStyle(fontSize: 15, color: cs.onSurface),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            tr('Made with ❤️ in the Basque Country, Spain.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            '© 2026 Unax Martinez Llorente.',
            style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 50),
      ],
    );

    return ColoredBox(
      color: cs.surface,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: body),
          Positioned(
            left: -10,
            right: -10,
            top: -10,
            child: Container(
              color: cs.surface,
              height: 70,
              padding: const EdgeInsets.only(top: 10, left: 10),
              child: Row(
                spacing: 10,
                children: [
                  FilledIcon(
                    key: const ValueKey('settings-back'),
                    icon: Icons.arrow_back_rounded,
                    iconSize: 22,
                    tooltip: tr('Back'),
                    background: cs.secondaryContainer,
                    foreground: cs.onSecondaryContainer,
                    onPressed: widget.onBack,
                  ),
                  Text(
                    tr('Settings'),
                    style: TextStyle(
                      fontSize: 28,
                      fontFamily: fontBold,
                      color: cs.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageDropdown extends StatelessWidget {
  const _LanguageDropdown({
    required this.value,
    required this.languages,
    required this.onSelected,
  });

  final String value;
  final Map<String, String> languages;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(50),
      borderSide: BorderSide.none,
    );
    return DropdownMenu<String>(
      key: ValueKey('language-$value'),
      initialSelection: value,
      requestFocusOnTap: false,
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: cs.surfaceContainerLow,
        border: border,
        enabledBorder: border,
        focusedBorder: border,
      ),
      onSelected: (v) {
        if (v != null) onSelected(v);
      },
      dropdownMenuEntries: [
        for (final e in languages.entries)
          DropdownMenuEntry(value: e.key, label: e.value),
      ],
    );
  }
}
