import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'family_member.dart';
import 'form_parts.dart';

/// Reads what was typed, with either a point or a comma for decimals.
double? parseMeasurement(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// Up to one decimal place: 172, 67.7.
String formatMeasurement(double value) {
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// Splits a height in inches into feet and inches, to one decimal place.
(int feet, double inches) splitFeet(double totalInches) {
  // Rounded first, so 71.96 becomes 6 ft 0 in and not 5 ft 12 in.
  final tenths = (totalInches * 10).round();
  return (tenths ~/ 120, (tenths % 120) / 10);
}

/// A height as people say it: 172 cm, 5 ft 8 in.
String formatHeight(double value, HeightUnit unit) {
  if (unit == HeightUnit.cm) return '${formatMeasurement(value)} cm';
  final (feet, inches) = splitFeet(value);
  return [
    if (feet > 0) '$feet ft',
    if (inches > 0 || feet == 0) '${formatMeasurement(inches)} in',
  ].join(' ');
}

/// One box of a [MeasurementField].
typedef MeasurementInput = ({
  TextEditingController controller,
  String hint,

  /// Shown after the number, such as "ft".
  String? suffix,
});

/// One or two number boxes with a choice of two units beside them.
class MeasurementField<U extends Object> extends StatelessWidget {
  const MeasurementField({
    super.key,
    required this.inputs,
    required this.units,
    required this.labelOf,
    required this.unit,
    required this.onUnitChanged,
    required this.onChanged,
    this.error,
    this.autofocus = false,
  });

  final List<MeasurementInput> inputs;
  final List<U> units;
  final String Function(U unit) labelOf;
  final U unit;
  final ValueChanged<U> onUnitChanged;
  final VoidCallback onChanged;
  final String? error;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final boxes = Row(
      children: [
        for (final (index, input) in inputs.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(child: _buildInput(context, input)),
        ],
      ],
    );
    final choice = SegmentedButton<U>(
      segments: [
        for (final option in units)
          ButtonSegment(value: option, label: Text(labelOf(option))),
      ],
      selected: {unit},
      onSelectionChanged: (selection) => onUnitChanged(selection.single),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        // Matches the height of the text field beside it.
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
        selectedBackgroundColor: AppColors.ink,
        selectedForegroundColor: AppColors.white,
        side: const BorderSide(color: AppColors.leaf, width: 1.5),
        shape: const RoundedRectangleBorder(borderRadius: fieldRadius),
      ),
    );
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Large text and narrow phones need the units on their own line.
          if (largeText || constraints.maxWidth < 330) ...[
            boxes,
            const SizedBox(height: 8),
            choice,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: boxes),
                const SizedBox(width: 12),
                SizedBox(width: 156, child: choice),
              ],
            ),
          if (error case final error?) ErrorText(error),
        ],
      ),
    );
  }

  Widget _buildInput(BuildContext context, MeasurementInput input) => TextField(
    controller: input.controller,
    autofocus: autofocus && input == inputs.first,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
      LengthLimitingTextInputFormatter(6),
    ],
    onChanged: (_) => onChanged(),
    decoration: InputDecoration(
      hintText: input.hint,
      suffixText: input.suffix,
      contentPadding: inputs.length == 1
          ? null
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      enabledBorder: error == null
          ? null
          : Theme.of(context).inputDecorationTheme.errorBorder,
    ),
  );
}
