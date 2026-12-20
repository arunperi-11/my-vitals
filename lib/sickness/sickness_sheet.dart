import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/form_parts.dart';
import '../family/past_date_picker.dart';
import '../family/typed_list.dart';
import '../theme/app_colors.dart';
import 'sickness.dart';

/// Asks for the symptoms and the day they started, or for changes to them when
/// [editing].
Future<void> showSicknessSheet(
  BuildContext context, {
  required FamilyMember member,
  Sickness? editing,
  required Future<void> Function(Sickness sickness) onSave,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.mist,
  builder: (_) =>
      _SicknessSheet(member: member, editing: editing, onSave: onSave),
);

class _SicknessSheet extends StatefulWidget {
  const _SicknessSheet({
    required this.member,
    required this.editing,
    required this.onSave,
  });

  final FamilyMember member;
  final Sickness? editing;
  final Future<void> Function(Sickness sickness) onSave;

  @override
  State<_SicknessSheet> createState() => _SicknessSheetState();
}

class _SicknessSheetState extends State<_SicknessSheet> {
  late final _typed = TextEditingController(
    text: widget.editing?.symptoms.join(', '),
  );
  late DateTime? _startedOn = widget.editing?.startedOn;
  bool _checked = false;
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  List<String> get _symptoms => withTyped(const [], _typed.text);

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showPastDatePicker(
      context,
      title: 'Date started',
      initial: _startedOn ?? DateTime.now(),
      bornOn: widget.member.dateOfBirth,
    );
    if (picked != null && mounted) setState(() => _startedOn = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    final symptoms = _symptoms;
    final startedOn = _startedOn;
    setState(() {
      _checked = true;
      _failed = false;
    });
    if (symptoms.isEmpty || startedOn == null) return;
    setState(() => _busy = true);
    try {
      await widget.onSave(
        widget.editing?.edited(symptoms: symptoms, startedOn: startedOn) ??
            Sickness.create(symptoms: symptoms, startedOn: startedOn),
      );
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
  Widget build(BuildContext context) {
    final startedOn = _startedOn;
    return SingleChildScrollView(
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
            child: Text(
              widget.editing == null ? 'Add sickness' : 'Edit sickness',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          const FieldLabel('Symptoms'),
          TextField(
            key: const ValueKey('symptoms'),
            controller: _typed,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
            maxLength: 300,
            keyboardType: TextInputType.text,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Fever, cough, headache',
              helperText: 'Separate with commas',
              helperMaxLines: 3,
              helperStyle: TextStyle(fontSize: 13, color: AppColors.inkSoft),
              counterText: '',
            ),
          ),
          if (_checked && _symptoms.isEmpty)
            const ErrorText('Enter at least one symptom'),
          const FieldLabel('Date started'),
          TapField(
            key: const ValueKey('date-started'),
            text: startedOn == null
                ? 'Select date'
                : MaterialLocalizations.of(context).formatShortDate(startedOn),
            isEmpty: startedOn == null,
            icon: Icons.calendar_today_rounded,
            onTap: _pickDate,
          ),
          if (_checked && startedOn == null)
            const ErrorText('Choose the date it started'),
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
}
