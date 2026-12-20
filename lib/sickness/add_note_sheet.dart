import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';

/// Asks for a typed note.
Future<void> showAddNoteSheet(
  BuildContext context, {
  required Future<void> Function(String text) onSave,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.mist,
  builder: (_) => _AddNoteSheet(onSave: onSave),
);

class _AddNoteSheet extends StatefulWidget {
  const _AddNoteSheet({required this.onSave});

  final Future<void> Function(String text) onSave;

  @override
  State<_AddNoteSheet> createState() => _AddNoteSheetState();
}

class _AddNoteSheetState extends State<_AddNoteSheet> {
  final _typed = TextEditingController();
  bool _checked = false;
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final text = _typed.text.trim();
    setState(() {
      _checked = true;
      _failed = false;
      _busy = text.isNotEmpty;
    });
    if (text.isEmpty) return;
    try {
      await widget.onSave(text);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: const Text(
            'Add note',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Saved with the current date and time.',
          style: TextStyle(fontSize: 14, color: AppColors.inkSoft),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('note'),
          controller: _typed,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Medicines taken, how they feel, doctor’s advice',
            hintMaxLines: 3,
            counterText: '',
          ),
        ),
        if (_checked && _typed.text.trim().isEmpty)
          const ErrorText('Type a note'),
        if (_failed) const ErrorText("Couldn't save. Please try again."),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
