// The main screen: the library with its filters, the floating actions, the
// details pane on wide screens and the settings page sliding over it.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_info.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../library.dart';
import '../storage.dart';
import '../update_check.dart';
import 'common.dart';
import 'create.dart';
import 'detail_rows.dart';
import 'details.dart';
import 'scan.dart';
import 'settings.dart';

enum PinFilter { all, pinned, unpinned }

/// The QuickeR logo block used by the loading screen.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 10,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(Icons.qr_code_2_rounded, color: cs.primary, size: 100),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 30),
            child: Text(
              'QuickeR',
              style: TextStyle(
                fontSize: 40,
                fontFamily: fontBold,
                color: cs.inverseSurface,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          SizedBox(
            width: 50,
            height: 50,
            child: CircularProgressIndicator(color: cs.primary, strokeWidth: 5),
          ),
          Text(
            tr('Loading content...'),
            style: TextStyle(color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }
}

/// One library row: kind icon, tag name, what it holds, pin.
class QrTile extends StatelessWidget {
  const QrTile({super.key, required this.entry, required this.onTap});
  final QrEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListTile(
      key: ValueKey('tile-${entry.id}'),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: cs.secondaryContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          qrKindIcons[entry.kind] ?? Icons.text_fields_rounded,
          color: cs.primary,
          size: 30,
        ),
      ),
      title: Text(
        entry.id,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        style: const TextStyle(fontSize: 18, fontFamily: fontRegular),
      ),
      subtitle: Text(
        entry.displayName,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        style: TextStyle(
          fontStyle: FontStyle.italic,
          color: Colors.grey.shade400,
        ),
      ),
      trailing: entry.pinned ? const Icon(Icons.push_pin_rounded) : null,
    );
  }
}

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  PinFilter _filter = PinFilter.all;
  bool _settingsOpen = false;
  bool _settingsVisible = false;
  int _settingsGeneration = 0;
  QrEntry? _selected;
  bool _paneCleared = false;
  final _form = CreateForm();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdates());
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdates() async {
    final state = AppScope.read(context);
    if (state.updateChecked) return;
    state.updateChecked = true;
    if (!state.checkUpdates) return;
    final update = await availableUpdate();
    if (update == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          spacing: 10,
          children: [
            const Icon(Icons.system_update_rounded),
            Flexible(
              child: Text(
                tr('Update available'),
                style: const TextStyle(fontSize: 20),
              ),
            ),
          ],
        ),
        content: Text(
          tr(
            'A new version of QuickeR is available: v{latest} (you have v{current}). Do you want to download it?',
            {'latest': update.version, 'current': appVersion},
          ),
        ),
        actionsAlignment: MainAxisAlignment.end,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Later')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openUrl(update.url);
            },
            child: Text(tr('Download')),
          ),
        ],
      ),
    );
  }

  bool get _wide => MediaQuery.sizeOf(context).width > wideLayoutWidth;

  void _openDetails(QrEntry e) {
    if (_wide) {
      setState(() => _selected = e);
    } else {
      openDetailsSheet(context, e);
    }
  }

  void _toggleSettings() {
    setState(() {
      _settingsOpen = !_settingsOpen;
      if (_settingsOpen) {
        _settingsVisible = true;
      } else {
        // Reopening starts at the top with every section collapsed.
        _settingsGeneration++;
      }
    });
  }

  Future<void> _importExternal() async {
    final lib = AppScope.read(context).library;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [for (final e in acceptedFiletypes) e.substring(1)],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    if (!acceptedFiletypes.contains(_ext(path))) {
      await showError(context, tr('Unsupported file type.'));
      return;
    }
    try {
      final entry = await lib.importImage(path);
      if (!mounted) return;
      if (entry == null) {
        await showError(context, tr('No QR code was found in this image.'));
        return;
      }
      showSnack(context, tr('QR code imported successfully.'));
    } catch (ex) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Error')),
          content: Row(
            spacing: 10,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade200,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.close, size: 20, color: Colors.red.shade600),
              ),
              Flexible(
                child: Text(tr('Error: {exception}', {'exception': ex})),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('OK')),
            ),
          ],
        ),
      );
    }
  }

  String _ext(String path) {
    final i = path.lastIndexOf('.');
    return i < 0 ? '' : path.substring(i).toLowerCase();
  }

  List<QrEntry> _visible(Library lib) => switch (_filter) {
    PinFilter.all => lib.entries,
    PinFilter.pinned => lib.entries.where((e) => e.pinned).toList(),
    PinFilter.unpinned => lib.entries.where((e) => !e.pinned).toList(),
  };

  Widget _header() {
    final cs = context.cs;
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 0, 5, 15),
      child: SizedBox(
        height: 60,
        child: Row(
          spacing: 5,
          children: [
            Expanded(
              child: Text(
                'QuickeR',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 30,
                  fontFamily: fontBold,
                  color: cs.inverseSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            FilledIcon(
              icon: Icons.coffee_rounded,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onPressed: () => openUrl(coffeeUrl),
            ),
            FilledIcon(
              icon: Icons.code,
              onPressed: () => openUrl(repoUrl),
              child: githubIcon(cs.inverseSurface),
            ),
            FilledIcon(
              key: const ValueKey('open-settings'),
              icon: Icons.settings,
              onPressed: _toggleSettings,
            ),
          ],
        ),
      ),
    );
  }

  Widget _filters(Library lib) {
    final cs = context.cs;
    const filters = [
      (PinFilter.all, 'All', Icons.clear_all_rounded),
      (PinFilter.pinned, 'Pinned', Icons.push_pin_rounded),
      (PinFilter.unpinned, 'Unpinned', Icons.push_pin_outlined),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: 10),
      child: Row(
        spacing: 20,
        children: [
          FilledIcon(
            key: const ValueKey('order-toggle'),
            icon: lib.newestFirst
                ? Icons.arrow_downward_rounded
                : Icons.arrow_upward_rounded,
            background: cs.surfaceContainerHighest,
            onPressed: lib.toggleOrder,
          ),
          Container(width: 2, height: 30, color: cs.surfaceContainerHighest),
          Row(
            spacing: 3,
            children: [
              for (var i = 0; i < filters.length; i++)
                SegmentButton(
                  key: ValueKey('filter-${filters[i].$2}'),
                  label: switch (filters[i].$1) {
                    PinFilter.all => tr('All'),
                    PinFilter.pinned => tr('Pinned'),
                    PinFilter.unpinned => tr('Unpinned'),
                  },
                  icon: filters[i].$3,
                  selected: _filter == filters[i].$1,
                  index: i,
                  count: filters.length,
                  onPressed: () => setState(() => _filter = filters[i].$1),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list(List<QrEntry> entries) {
    final cs = context.cs;
    // Date headers between the rows of different days.
    final items = <Object>[];
    String? last;
    for (final e in entries) {
      final d = e.dateLabel;
      if (d != last) {
        items.add(d);
        last = d;
      }
      items.add(e);
    }
    return ListView.separated(
      key: PageStorageKey('library-${_filter.name}'),
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final item = items[i];
        if (item is String) {
          return Text(
            item,
            style: TextStyle(fontSize: 16, color: Colors.grey.shade400),
          );
        }
        final e = item as QrEntry;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrTile(entry: e, onTap: () => _openDetails(e)),
            Divider(height: 1, color: cs.surfaceContainer),
          ],
        );
      },
    );
  }

  Widget _pane() {
    final cs = context.cs;
    final selected = _selected;
    final lib = AppScope.of(context).library;
    final showing = selected != null && lib.entries.contains(selected);
    return Container(
      margin: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(25),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        switchInCurve: Curves.easeOutCubic,
        child: showing
            ? DetailsView(
                key: ValueKey(selected),
                entry: selected,
                onDeleted: () => setState(() {
                  _selected = null;
                  _paneCleared = true;
                }),
              )
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    _paneCleared
                        ? tr('Click on an item to view details!')
                        : tr(
                            "No QR codes yet! Tap the '+' button to create your first one.",
                          ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: fontBold,
                      fontSize: 16,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  /// The Material 3 expressive floating toolbar: a pill with the library
  /// tools, and the create button beside it.
  Widget _toolbar() {
    final cs = context.cs;
    Widget tool(String key, IconData icon, String tooltip, VoidCallback f) =>
        IconButton(
          key: ValueKey(key),
          tooltip: tooltip,
          onPressed: f,
          iconSize: 26,
          style: IconButton.styleFrom(
            minimumSize: const Size(56, 52),
            foregroundColor: cs.onPrimaryContainer,
          ),
          icon: Icon(icon),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Material(
          key: const ValueKey('toolbar'),
          color: cs.primaryContainer,
          shape: const StadiumBorder(),
          elevation: 3,
          shadowColor: cs.shadow.withValues(alpha: 0.4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                tool(
                  'search-fab',
                  Icons.search_rounded,
                  tr('Search QR codes'),
                  () => openSearch(context, _openDetails),
                ),
                tool(
                  'scan-fab',
                  Icons.qr_code_scanner_rounded,
                  tr('Scan QR code'),
                  () => scanAndShow(context, onSaved: _showSaved),
                ),
                tool(
                  'import-fab',
                  Icons.add_photo_alternate_rounded,
                  tr('Import image'),
                  _importExternal,
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 64,
          height: 64,
          child: FloatingActionButton(
            key: const ValueKey('create-fab'),
            heroTag: null,
            tooltip: tr('Create QR code'),
            elevation: 3,
            backgroundColor: cs.primary,
            foregroundColor: cs.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            onPressed: () => openCreator(context, _form),
            child: const Icon(Icons.add_rounded, size: 30),
          ),
        ),
      ],
    );
  }

  /// Shows a code that was just saved from a scan.
  Future<void> _showSaved(QrEntry e) async {
    if (!_wide) {
      // Let the result sheet finish closing first.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (mounted) _openDetails(e);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final lib = state.library;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) {
        if (!lib.loaded) return const LoadingScreen();
        final wide = _wide;
        if (lib.entries.isEmpty && _selected != null) {
          _selected = null;
          _paneCleared = true;
        }
        final overview = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            _header(),
            _filters(lib),
            Divider(height: 0.1, thickness: 0.1, color: Colors.grey.shade400),
            if (lib.entries.isEmpty)
              InfoBanner(
                key: const ValueKey('empty-tip'),
                tr(
                  "No QR codes yet! Tap the '+' button to create your first one.",
                ),
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Expanded(
                    flex: 2,
                    child: Stack(
                      children: [
                        Positioned.fill(child: _list(_visible(lib))),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 12,
                          child: Center(child: _toolbar()),
                        ),
                      ],
                    ),
                  ),
                  if (wide) Expanded(flex: 3, child: _pane()),
                ],
              ),
            ),
          ],
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: overview),
            Positioned.fill(
              child: Offstage(
                offstage: !_settingsVisible,
                child: IgnorePointer(
                  ignoring: !_settingsOpen,
                  child: AnimatedSlide(
                    offset: Offset(_settingsOpen ? 0 : 1.1, 0),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    onEnd: () {
                      if (!_settingsOpen) {
                        setState(() => _settingsVisible = false);
                      }
                    },
                    child: SettingsView(
                      key: ValueKey('settings-$_settingsGeneration'),
                      onBack: _toggleSettings,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The search sheet: filters the library by name or content as you type.
Future<void> openSearch(BuildContext context, void Function(QrEntry) open) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height,
      child: _SearchSheet(
        onOpen: (e) async {
          Navigator.pop(ctx);
          // Let the search sheet finish closing before the details open.
          await Future<void>.delayed(const Duration(milliseconds: 300));
          open(e);
        },
      ),
    ),
  );
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.onOpen});
  final void Function(QrEntry) onOpen;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final lib = AppScope.of(context).library;
    final q = _query.text.trim().toLowerCase();
    final matches = q.isEmpty
        ? const <QrEntry>[]
        : lib.entries.where((e) => e.matches(q)).toList();
    final status = q.isEmpty
        ? tr('Type to search your library by name or content.')
        : matches.isEmpty
        ? tr('No QR codes match your search.')
        : tr('Results: {count}', {'count': matches.length});
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(25),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('search-input'),
                  controller: _query,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: tr('Search QR codes'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    border: border,
                    enabledBorder: border,
                    focusedBorder: border,
                  ),
                ),
              ),
              FilledIcon(
                icon: Icons.close_rounded,
                background: cs.surfaceContainerHighest,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          Text(
            status,
            key: const ValueKey('search-status'),
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: matches.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => QrTile(
                entry: matches[i],
                onTap: () => widget.onOpen(matches[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
