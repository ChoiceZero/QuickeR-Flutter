// A details row that turns into its own editor: the value is changed right
// where it is shown, and saving regenerates the code.
import 'package:flutter/material.dart';

import '../i18n.dart';
import 'common.dart';
import 'detail_rows.dart';

/// Saves a new value. Returns why it couldn't be saved, or null.
typedef RowSaver = Future<String?> Function(String value);

class EditableTile extends StatefulWidget {
  const EditableTile({
    super.key,
    required this.row,
    this.onSave,
    this.radius = const BorderRadius.all(Radius.circular(20)),
    this.background,
    this.leading,
    this.captionColor,
  });

  final DetailRow row;

  /// Null when the row can't be edited.
  final RowSaver? onSave;
  final BorderRadius radius;
  final Color? background;

  /// Shown instead of the row's icon badge.
  final Widget? leading;
  final Color? captionColor;

  @override
  State<EditableTile> createState() => _EditableTileState();
}

class _EditableTileState extends State<EditableTile> {
  bool _editing = false;
  bool _saving = false;
  String? _error;
  late final _text = TextEditingController();
  String? _choice;

  DetailRow get _row => widget.row;
  bool get _canEdit => widget.onSave != null && _row.editable;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _start() {
    setState(() {
      _editing = true;
      _error = null;
      _text.text = _row.editValue;
      _choice = _row.editValue;
    });
  }

  void _cancel() => setState(() {
    _editing = false;
    _error = null;
  });

  Future<void> _save() async {
    if (_saving) return;
    final value = _row.editor == RowEditor.choice
        ? (_choice ?? '')
        : _text.text;
    setState(() => _saving = true);
    final error = await widget.onSave!(value);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      if (error == null) _editing = false;
    });
  }

  Widget _viewer(BuildContext context) {
    final cs = context.cs;
    return Row(
      spacing: 10,
      children: [
        widget.leading ?? IconBadge(_row.icon),
        Expanded(
          child: TitleCaption(
            _row.value,
            _row.label,
            captionColor: widget.captionColor,
          ),
        ),
        CopyButton(_row.value),
        if (_canEdit)
          IconButton(
            key: ValueKey('edit-${_row.field}-${_row.index}'),
            tooltip: tr('Edit'),
            onPressed: _start,
            icon: const Icon(Icons.edit_rounded, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: cs.secondaryContainer,
              foregroundColor: cs.onSecondaryContainer,
            ),
          ),
      ],
    );
  }

  Widget _editor(BuildContext context) {
    final cs = context.cs;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    );
    final multiline = _row.editor == RowEditor.multiline;
    final input = _row.editor == RowEditor.choice
        ? Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, label) in _row.choices)
                ChoiceChip(
                  key: ValueKey('choice-$value'),
                  label: Text(label),
                  selected: _choice == value,
                  onSelected: (_) => setState(() => _choice = value),
                ),
            ],
          )
        : TextField(
            key: const ValueKey('edit-input'),
            controller: _text,
            autofocus: true,
            minLines: multiline ? 2 : 1,
            maxLines: multiline ? 8 : 1,
            keyboardType: multiline ? TextInputType.multiline : null,
            textInputAction: multiline ? null : TextInputAction.done,
            onSubmitted: multiline ? null : (_) => _save(),
            decoration: InputDecoration(
              filled: true,
              fillColor: cs.surfaceContainerLowest,
              hintText: _row.hint,
              errorText: _error,
              errorMaxLines: 3,
              border: border,
              enabledBorder: border,
              focusedBorder: border,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 10,
          children: [
            widget.leading ?? IconBadge(_row.icon),
            Expanded(
              child: Text(
                _row.label,
                style: TextStyle(fontSize: 16, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
        input,
        if (_error != null && _row.editor == RowEditor.choice)
          Text(_error!, style: TextStyle(color: cs.error)),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 8,
          children: [
            TextButton(
              key: const ValueKey('cancel-edit'),
              onPressed: _saving ? null : _cancel,
              child: Text(tr('Cancel')),
            ),
            FilledButton.icon(
              key: const ValueKey('save-edit'),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(tr('Save')),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      constraints: const BoxConstraints(maxWidth: 600),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _editing
            ? cs.surfaceContainerHighest
            : (widget.background ?? cs.surfaceContainerHigh),
        borderRadius: _editing ? BorderRadius.circular(28) : widget.radius,
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _editing ? _editor(context) : _viewer(context),
      ),
    );
  }
}
