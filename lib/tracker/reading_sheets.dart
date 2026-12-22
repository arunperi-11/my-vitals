import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import 'tracker.dart';
import 'when_field.dart';

/// Asks for a blood pressure: the top and bottom numbers, and the pulse if
/// the machine showed it.
Future<void> showPressureSheet(
  BuildContext context,
  PressureUnit _,
  Future<void> Function(TrackerEntry<PressureUnit> entry) onSave, {
  DateTime? bornOn,
}) => _show(context, _PressureSheet(onSave: onSave, bornOn: bornOn));

/// Asks for a blood sugar and when it was taken.
Future<void> showGlucoseSheet(
  BuildContext context,
  GlucoseUnit unit,
  Future<void> Function(TrackerEntry<GlucoseUnit> entry) onSave, {
  DateTime? bornOn,
}) => _show(context, _GlucoseSheet(unit: unit, onSave: onSave, bornOn: bornOn));

Future<void> _show(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.mist,
      builder: (_) => sheet,
    );

ChoiceChip _chip({
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) => ChoiceChip(
  label: Text(label),
  selected: selected,
  showCheckmark: false,
  selectedColor: AppColors.leaf,
  backgroundColor: AppColors.white,
  side: BorderSide(color: selected ? AppColors.green : AppColors.leaf),
  onSelected: (_) => onTap(),
);

Widget _numberField({
  required Key key,
  required TextEditingController controller,
  required String hint,
  String? suffix,
  bool decimals = false,
  bool autofocus = false,
  required VoidCallback onChanged,
}) => TextField(
  key: key,
  controller: controller,
  autofocus: autofocus,
  keyboardType: TextInputType.numberWithOptions(decimal: decimals),
  inputFormatters: [
    FilteringTextInputFormatter.allow(RegExp(decimals ? r'[\d.]' : r'\d')),
  ],
  maxLength: decimals ? 5 : 3,
  onChanged: (_) => onChanged(),
  // The number pad has no key to close it.
  onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
  decoration: InputDecoration(
    hintText: hint,
    suffixText: suffix,
    counterText: '',
  ),
);

/// A sheet asking for a reading taken by someone born on [bornOn].
abstract class _ReadingSheet extends StatefulWidget {
  const _ReadingSheet({this.bornOn});

  final DateTime? bornOn;
}

/// The parts every reading sheet shares: the title, when it was taken,
/// saving, and a failure.
abstract class _SheetState<T extends _ReadingSheet> extends State<T> {
  bool checked = false;

  /// When it was taken. Null for now.
  DateTime? at;
  bool _busy = false;
  bool _failed = false;

  String get title;

  /// What's wrong with what was typed, or null when it can be saved.
  String? get error;

  Future<void> saveEntry();

  List<Widget> fields();

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      checked = true;
      _failed = false;
    });
    if (error != null || whenProblem(at) != null) return;
    setState(() => _busy = true);
    try {
      await saveEntry();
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
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        ...fields(),
        if (checked && error != null) ErrorText(error!),
        WhenField(
          at: at,
          onTap: () async {
            final picked = await pickWhen(
              context,
              initial: at,
              bornOn: widget.bornOn,
            );
            if (picked != null && mounted) setState(() => at = picked);
          },
        ),
        if (whenProblem(at) case final problem? when checked)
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

class _PressureSheet extends _ReadingSheet {
  const _PressureSheet({required this.onSave, super.bornOn});

  final Future<void> Function(TrackerEntry<PressureUnit> entry) onSave;

  @override
  State<_PressureSheet> createState() => _PressureSheetState();
}

class _PressureSheetState extends _SheetState<_PressureSheet> {
  final _high = TextEditingController();
  final _low = TextEditingController();
  final _pulse = TextEditingController();

  @override
  void dispose() {
    _high.dispose();
    _low.dispose();
    _pulse.dispose();
    super.dispose();
  }

  int? _read(TextEditingController field) => int.tryParse(field.text.trim());

  @override
  String get title => 'Add blood pressure';

  @override
  String? get error {
    final (high, low, pulse) = (_read(_high), _read(_low), _read(_pulse));
    if (high == null || low == null) return 'Enter both numbers';
    if (high < 50 || high > 260) return 'Enter a top number from 50 to 260';
    if (low < 30 || low > 200) return 'Enter a bottom number from 30 to 200';
    if (low >= high) return 'The top number is the bigger one';
    if (_pulse.text.trim().isNotEmpty &&
        (pulse == null || pulse < 30 || pulse > 220)) {
      return 'Enter a pulse from 30 to 220, or leave it empty';
    }
    return null;
  }

  @override
  Future<void> saveEntry() => widget.onSave(
    TrackerEntry(
      at: at ?? DateTime.now(),
      value: _read(_high)!.toDouble(),
      low: _read(_low)!.toDouble(),
      pulse: _read(_pulse),
      unit: PressureUnit.mmHg,
    ),
  );

  @override
  List<Widget> fields() => [
    const FieldLabel('Blood pressure'),
    Row(
      children: [
        Expanded(
          child: _numberField(
            key: const ValueKey('pressure-high'),
            controller: _high,
            hint: 'Ex: 120',
            autofocus: true,
            onChanged: () => setState(() {}),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('/', style: TextStyle(fontSize: 24)),
        ),
        Expanded(
          child: _numberField(
            key: const ValueKey('pressure-low'),
            controller: _low,
            hint: 'Ex: 80',
            suffix: 'mmHg',
            onChanged: () => setState(() {}),
          ),
        ),
      ],
    ),
    const Padding(
      padding: EdgeInsets.only(top: 6),
      child: Text(
        'The top (systolic) and bottom (diastolic) numbers.',
        style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
      ),
    ),
    const FieldLabel('Pulse (optional)'),
    _numberField(
      key: const ValueKey('pressure-pulse'),
      controller: _pulse,
      hint: 'Ex: 72',
      suffix: 'beats a minute',
      onChanged: () => setState(() {}),
    ),
  ];
}

class _GlucoseSheet extends _ReadingSheet {
  const _GlucoseSheet({required this.unit, required this.onSave, super.bornOn});

  final GlucoseUnit unit;
  final Future<void> Function(TrackerEntry<GlucoseUnit> entry) onSave;

  @override
  State<_GlucoseSheet> createState() => _GlucoseSheetState();
}

class _GlucoseSheetState extends _SheetState<_GlucoseSheet> {
  final _value = TextEditingController();
  late GlucoseUnit _unit = widget.unit;
  MealTiming? _timing;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  double? get _typed => double.tryParse(_value.text.trim());

  @override
  String get title => 'Add blood sugar';

  @override
  String? get error {
    final value = _typed;
    if (value == null) return 'Enter a blood sugar';
    if (value < _unit.min || value > _unit.max) {
      final range = _unit == GlucoseUnit.mgdl ? '20 to 600' : '1.1 to 33.3';
      return 'Enter a blood sugar from $range ${_unit.label}';
    }
    if (_timing == null) return 'Choose when it was taken';
    return null;
  }

  @override
  Future<void> saveEntry() => widget.onSave(
    TrackerEntry(
      at: at ?? DateTime.now(),
      value: _typed!,
      unit: _unit,
      tag: _timing!.name,
    ),
  );

  @override
  List<Widget> fields() => [
    const FieldLabel('Blood sugar'),
    _numberField(
      key: const ValueKey('glucose-value'),
      controller: _value,
      hint: _unit == GlucoseUnit.mgdl ? 'Ex: 98' : 'Ex: 5.4',
      suffix: _unit.label,
      decimals: _unit == GlucoseUnit.mmol,
      autofocus: true,
      onChanged: () => setState(() {}),
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      children: [
        for (final unit in GlucoseUnit.values)
          _chip(
            label: unit.label,
            selected: _unit == unit,
            onTap: () => setState(() => _unit = unit),
          ),
      ],
    ),
    const FieldLabel('When it was taken'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final timing in MealTiming.values)
          _chip(
            label: timing.label,
            selected: _timing == timing,
            onTap: () => setState(() => _timing = timing),
          ),
      ],
    ),
    const Padding(
      padding: EdgeInsets.only(top: 6),
      child: Text(
        'Fasting is after 8 hours without food. After a meal is 2 hours '
        'after eating.',
        style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
      ),
    ),
  ];
}
