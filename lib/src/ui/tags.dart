// Tags in the UI: the sheet listing them (and the codes in each), the dialog
// naming one, and the chips that give a code its tags.
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../library.dart';
import '../tags.dart';
import 'common.dart';
import 'home.dart';

/// Asks for a tag name: a new tag, or [current]'s new name. Returns the
/// trimmed name, or null when cancelled.
Future<String?> askTagName(
  BuildContext context,
  Tags tags, {
  String? current,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TagNameDialog(tags: tags, current: current),
);

class _TagNameDialog extends StatefulWidget {
  const _TagNameDialog({required this.tags, this.current});
  final Tags tags;
  final String? current;

  @override
  State<_TagNameDialog> createState() => _TagNameDialogState();
}

class _TagNameDialogState extends State<_TagNameDialog> {
  late final _name = TextEditingController(text: widget.current);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name == widget.current) {
      Navigator.pop(context);
      return;
    }
    final problem = widget.tags.problem(name, current: widget.current);
    if (problem != null) {
      setState(
        () => _error = switch (problem) {
          TagProblem.empty => tr('Tag name cannot be empty'),
          TagProblem.taken => tr('A tag with this name already exists'),
        },
      );
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.current == null ? tr('New tag') : tr('Rename tag')),
    content: TextField(
      key: const ValueKey('tag-name-input'),
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(labelText: tr('Tag name'), errorText: _error),
    ),
    actionsAlignment: MainAxisAlignment.end,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancel')),
      ),
      TextButton(
        key: const ValueKey('tag-name-save'),
        onPressed: _save,
        child: Text(tr('Save')),
      ),
    ],
  );
}

/// Chips for every tag; tapping one adds it to or takes it from [selected].
/// The last chip makes a new tag, already selected.
class TagPicker extends StatelessWidget {
  const TagPicker({super.key, required this.selected, required this.onChanged});

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  Future<void> _create(BuildContext context, Tags tags) async {
    final name = await askTagName(context, tags);
    if (name == null) return;
    onChanged({...selected, tags.add(name)});
  }

  @override
  Widget build(BuildContext context) {
    final tags = AppScope.of(context).library.tags;
    return ListenableBuilder(
      listenable: tags,
      builder: (context, _) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in tags.names)
            FilterChip(
              key: ValueKey('tag-chip-$t'),
              label: Text(t),
              selected: selected.contains(t),
              onSelected: (on) =>
                  onChanged(on ? {...selected, t} : ({...selected}..remove(t))),
            ),
          ActionChip(
            key: const ValueKey('new-tag-chip'),
            avatar: const Icon(Icons.add_rounded),
            label: Text(tr('New tag')),
            onPressed: () => _create(context, tags),
          ),
        ],
      ),
    );
  }
}

/// The tags sheet: every tag, and the codes of the one tapped.
Future<void> openTagsSheet(BuildContext context, void Function(QrEntry) open) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.85,
      child: _TagsSheet(
        onOpen: (e) async {
          Navigator.pop(ctx);
          // Let the sheet finish closing before the details open.
          await Future<void>.delayed(const Duration(milliseconds: 300));
          open(e);
        },
      ),
    ),
  );
}

class _TagsSheet extends StatefulWidget {
  const _TagsSheet({required this.onOpen});
  final void Function(QrEntry) onOpen;

  @override
  State<_TagsSheet> createState() => _TagsSheetState();
}

class _TagsSheetState extends State<_TagsSheet> {
  /// The tag whose codes are shown, or null for the list of tags.
  String? _tag;

  Library get _lib => AppScope.read(context).library;

  Future<void> _create() async {
    final tags = _lib.tags;
    final name = await askTagName(context, tags);
    if (name != null) tags.add(name);
  }

  Future<void> _rename(String tag) async {
    final tags = _lib.tags;
    final name = await askTagName(context, tags, current: tag);
    if (name == null) return;
    tags.rename(tag, name);
    if (_tag == tag) setState(() => _tag = name);
  }

  Future<void> _delete(String tag) async {
    final tags = _lib.tags;
    final ok = await confirm(
      context,
      title: tr('Delete tag'),
      message: tr('Delete the tag "{tag}"? Its QR codes are not deleted.', {
        'tag': tag,
      }),
      confirmLabel: tr('Delete'),
    );
    if (!ok) return;
    tags.delete(tag);
    if (_tag == tag) setState(() => _tag = null);
  }

  Widget _menu(String tag) => PopupMenuButton<String>(
    key: ValueKey('tag-menu-$tag'),
    icon: const Icon(Icons.more_vert_rounded),
    onSelected: (v) => v == 'rename' ? _rename(tag) : _delete(tag),
    itemBuilder: (_) => [
      PopupMenuItem(
        key: const ValueKey('tag-rename'),
        value: 'rename',
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.edit_rounded),
          title: Text(tr('Rename')),
        ),
      ),
      PopupMenuItem(
        key: const ValueKey('tag-delete'),
        value: 'delete',
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.delete_rounded),
          title: Text(tr('Delete')),
        ),
      ),
    ],
  );

  Widget _empty(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 16, color: context.cs.onSurfaceVariant),
      ),
    ),
  );

  Widget _tagList(Library lib) {
    final cs = context.cs;
    final names = lib.tags.names;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('Tags'),
                  style: const TextStyle(
                    fontSize: 28,
                    fontFamily: fontBold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('new-tag'),
                onPressed: _create,
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('New tag')),
              ),
            ],
          ),
        ),
        Expanded(
          child: names.isEmpty
              ? _empty(tr('No tags yet. Create one to group your QR codes.'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  itemCount: names.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, i) {
                    final t = names[i];
                    final count = lib.tags.codesWith(t).length;
                    return ListTile(
                      key: ValueKey('tag-$t'),
                      tileColor: cs.surfaceContainerHigh,
                      shape: RoundedRectangleBorder(
                        borderRadius: groupRadius(i, names.length),
                      ),
                      contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                      leading: ShapedIcon(
                        Icons.label_rounded,
                        size: 44,
                        background: cs.secondaryContainer,
                        foreground: cs.onSecondaryContainer,
                      ),
                      title: Text(
                        t,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(tr('QR codes: {count}', {'count': count})),
                      trailing: _menu(t),
                      onTap: () => setState(() => _tag = t),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _codes(Library lib, String tag) {
    final ids = lib.tags.codesWith(tag);
    final codes = lib.entries.where((e) => ids.contains(e.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('tags-back'),
                tooltip: tr('Back'),
                onPressed: () => setState(() => _tag = null),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.label_rounded),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tag,
                  key: const ValueKey('tag-title'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontFamily: fontBold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              _menu(tag),
            ],
          ),
        ),
        Expanded(
          child: codes.isEmpty
              ? _empty(tr('No QR codes have this tag yet.'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  itemCount: codes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, i) => QrTile(
                    entry: codes[i],
                    radius: groupRadius(i, codes.length),
                    onTap: () => widget.onOpen(codes[i]),
                  ),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.of(context).library;
    return ListenableBuilder(
      listenable: Listenable.merge([lib, lib.tags]),
      builder: (context, _) {
        final tag = _tag;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: KeyedSubtree(
            key: ValueKey(tag),
            child: tag != null && lib.tags.names.contains(tag)
                ? _codes(lib, tag)
                : _tagList(lib),
          ),
        );
      },
    );
  }
}
