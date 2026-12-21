import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/form_parts.dart';
import '../family/past_date_picker.dart';
import '../family/typed_list.dart';
import '../theme/app_colors.dart';
import 'known_symptoms.dart';
import 'sickness.dart';

/// Asks for the symptoms, chosen from [knownSymptoms] or typed under Other,
/// and the day they started. Or for changes to them when [editing].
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
  /// Names from [knownSymptoms] that are ticked.
  late final Set<String> _ticked = {
    for (final symptom in widget.editing?.symptoms ?? const <String>[])
      ?knownSymptom(symptom)?.name,
  };

  /// Symptoms saved before the list existed, or typed under Other, go back
  /// under Other.
  late final _typed = TextEditingController(
    text: [
      for (final symptom in widget.editing?.symptoms ?? const <String>[])
        if (knownSymptom(symptom) == null) symptom,
    ].join(', '),
  );
  late bool _other = _typed.text.isNotEmpty;
  late DateTime? _startedOn = widget.editing?.startedOn;
  bool _checked = false;
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  /// Ticked symptoms in list order, then what was typed. A listed symptom
  /// typed under Other counts as ticked.
  List<String> get _symptoms {
    final typed = _other ? withTyped(const [], _typed.text) : const <String>[];
    final ticked = {
      ..._ticked,
      for (final symptom in typed) ?knownSymptom(symptom)?.name,
    };
    return withTyped([
      for (final symptom in knownSymptoms)
        if (ticked.contains(symptom.name)) symptom.name,
    ], typed.join(','));
  }

  void _toggle(String name) => setState(() {
    if (!_ticked.remove(name)) _ticked.add(name);
  });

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

  Widget _option({
    required String title,
    required String description,
    required bool ticked,
    required VoidCallback onTap,
  }) => CheckboxListTile(
    value: ticked,
    onChanged: (_) => onTap(),
    title: Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      description,
      style: const TextStyle(
        fontSize: 13.5,
        height: 1.35,
        color: AppColors.inkSoft,
      ),
    ),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
  );

  @override
  Widget build(BuildContext context) {
    final startedOn = _startedOn;
    final symptoms = _symptoms;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      widget.editing == null ? 'Add sickness' : 'Edit sickness',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const FieldLabel('Date started'),
                  TapField(
                    key: const ValueKey('date-started'),
                    text: startedOn == null
                        ? 'Select date'
                        : MaterialLocalizations.of(context)
                              .formatShortDate(startedOn),
                    isEmpty: startedOn == null,
                    icon: Icons.calendar_today_rounded,
                    onTap: _pickDate,
                  ),
                  const FieldLabel('Symptoms'),
                  Material(
                    color: AppColors.white,
                    shape: fieldShape,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final symptom in knownSymptoms)
                          _option(
                            title: symptom.name,
                            description: symptom.description,
                            ticked: _ticked.contains(symptom.name),
                            onTap: () => _toggle(symptom.name),
                          ),
                        _option(
                          title: 'Other',
                          description: 'Something not on this list.',
                          ticked: _other,
                          onTap: () => setState(() => _other = !_other),
                        ),
                      ],
                    ),
                  ),
                  if (_other)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextField(
                        key: const ValueKey('symptoms'),
                        controller: _typed,
                        autofocus: _typed.text.isEmpty,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 300,
                        keyboardType: TextInputType.text,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Ex: Ear pain, back pain',
                          helperText: 'Other symptoms, separated by commas',
                          helperMaxLines: 3,
                          helperStyle: TextStyle(
                            fontSize: 13,
                            color: AppColors.inkSoft,
                          ),
                          counterText: '',
                        ),
                      ),
                    ),
                  if (Sickness.hasFeverIn(symptoms))
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.thermostat_rounded,
                            size: 20,
                            color: AppColors.green,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'A Temperature Tracker will be added for this '
                              'sickness.',
                              style: TextStyle(fontSize: 14, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              8,
              24,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_checked && startedOn == null)
                  const ErrorText('Choose the date it started'),
                if (_checked && symptoms.isEmpty)
                  const ErrorText('Choose at least one symptom'),
                if (_failed)
                  const ErrorText("Couldn't save. Please try again."),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 54),
                  ),
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
