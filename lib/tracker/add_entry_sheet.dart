import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../family/measurement_field.dart';
import '../theme/app_colors.dart';
import 'tracker.dart';
import 'when_field.dart';

/// Asks for a measurement and when it was taken, now by default, and hands
/// it to [onSave]. It can't be before [bornOn].
Future<void> showAddEntrySheet<U extends Enum>(
  BuildContext context, {
  required Tracker<U> tracker,
  required U unit,
  required Future<void> Function(TrackerEntry<U> entry) onSave,
  DateTime? bornOn,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.mist,
  builder: (_) => _AddEntrySheet<U>(
    tracker: tracker,
    unit: unit,
    onSave: onSave,
    bornOn: bornOn,
  ),
);

class _AddEntrySheet<U extends Enum> extends StatefulWidget {
  const _AddEntrySheet({
    required this.tracker,
    required this.unit,
    required this.onSave,
    this.bornOn,
  });

  final DateTime? bornOn;
  final Tracker<U> tracker;
  final U unit;
  final Future<void> Function(TrackerEntry<U> entry) onSave;

  @override
  State<_AddEntrySheet<U>> createState() => _AddEntrySheetState<U>();
}

class _AddEntrySheetState<U extends Enum> extends State<_AddEntrySheet<U>> {
  late final _editor = widget.tracker.newEditor(widget.unit);
  bool _checked = false;
  bool _busy = false;
  bool _failed = false;

  /// Null for now.
  DateTime? _at;

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  String? get _error =>
      _editor.isBlank ? 'Enter a ${widget.tracker.noun}' : _editor.error;

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _checked = true;
      _failed = false;
    });
    if (_error != null || whenProblem(_at) != null) return;
    setState(() => _busy = true);
    try {
      await widget.onSave(
        TrackerEntry(
          at: _at ?? DateTime.now(),
          value: _editor.value!,
          unit: _editor.unit,
        ),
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
          child: Text(
            'Add ${widget.tracker.noun}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 16),
        MeasurementField<U>(
          key: ValueKey(widget.tracker.noun),
          inputs: _editor.inputs,
          units: widget.tracker.units,
          labelOf: widget.tracker.labelOf,
          unit: _editor.unit,
          autofocus: true,
          onUnitChanged: (unit) => setState(() => _editor.changeUnit(unit)),
          onChanged: () => setState(() {}),
          error: _checked ? _error : null,
        ),
        WhenField(
          at: _at,
          onTap: () async {
            final at = await pickWhen(
              context,
              initial: _at,
              bornOn: widget.bornOn,
            );
            if (at != null && mounted) setState(() => _at = at);
          },
        ),
        if (whenProblem(_at) case final problem? when _checked)
          ErrorText(problem),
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
