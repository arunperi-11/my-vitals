import 'package:flutter/widgets.dart';

import 'family_member.dart';
import 'measurement_field.dart';

/// What is being typed into a [MeasurementField]: the boxes, the unit, and the
/// checks on them.
abstract class MeasurementEditor<U extends Enum> {
  MeasurementEditor(this._unit);

  U _unit;
  U get unit => _unit;

  /// What was there before the last switch of units, and what it became.
  /// Switching back without typing restores it exactly, free of rounding.
  ({String shown, double value})? _before;

  List<MeasurementInput> get inputs;

  /// Everything typed. Blank when the boxes are empty.
  String get text;

  /// The number in [unit], or null when it's blank or not a number.
  double? get value;

  /// Why what's typed can't be saved. Null when it can, or when it's blank.
  String? get error;

  /// Fills the boxes with [value], or clears them.
  void show(double? value);

  double convert(double value, U to);

  bool get isBlank => text.trim().isEmpty;

  void changeUnit(U to) {
    if (to == _unit) return;
    final value = this.value;
    final before = _before;
    final converted = value == null
        ? null
        : before != null && before.shown == text
        ? before.value
        : convert(value, to);
    _unit = to;
    show(converted);
    _before = value == null ? null : (shown: text, value: value);
  }

  void dispose() {
    for (final input in inputs) {
      input.controller.dispose();
    }
  }
}

String? _rangeError(String noun, double? value, double min, double max) =>
    value == null || value < min || value > max
    ? 'Enter a $noun from ${formatMeasurement(min)} '
          'to ${formatMeasurement(max)}'
    : null;

/// For anything typed as a single number.
abstract class _OneBoxEditor<U extends Enum> extends MeasurementEditor<U> {
  _OneBoxEditor(super.unit, {required this.noun});

  final String noun;

  /// A typical value in [unit], shown as the placeholder.
  String get sample;
  final _box = TextEditingController();

  /// The smallest and largest that make sense in [unit].
  (double, double) get range;

  // Built each time, so the sample follows a switch of units.
  @override
  List<MeasurementInput> get inputs => [
    (controller: _box, hint: 'Ex: $sample', suffix: null),
  ];

  @override
  String get text => _box.text;

  @override
  double? get value => parseMeasurement(_box.text);

  @override
  String? get error =>
      isBlank ? null : _rangeError(noun, value, range.$1, range.$2);

  @override
  void show(double? value) =>
      _box.text = value == null ? '' : formatMeasurement(value);
}

class WeightEditor extends _OneBoxEditor<WeightUnit> {
  WeightEditor(super.unit) : super(noun: 'weight');

  @override
  String get sample => switch (unit) {
    WeightUnit.kg => '62.5',
    WeightUnit.lb => '138',
  };

  @override
  (double, double) get range => (unit.min, unit.max);

  @override
  double convert(double value, WeightUnit to) => unit.convert(value, to);
}

class TemperatureEditor extends _OneBoxEditor<TemperatureUnit> {
  TemperatureEditor(super.unit) : super(noun: 'temperature');

  @override
  String get sample => switch (unit) {
    TemperatureUnit.celsius => '37.5',
    TemperatureUnit.fahrenheit => '99.5',
  };

  @override
  (double, double) get range => (unit.min, unit.max);

  @override
  double convert(double value, TemperatureUnit to) => unit.convert(value, to);
}

/// Centimetres use one box. Feet use two: feet and inches.
class HeightEditor extends MeasurementEditor<HeightUnit> {
  HeightEditor(super.unit);

  final _cm = TextEditingController();
  final _feet = TextEditingController();
  final _inches = TextEditingController();

  @override
  List<MeasurementInput> get inputs => switch (unit) {
    HeightUnit.cm => [(controller: _cm, hint: 'Ex: 165', suffix: null)],
    HeightUnit.inch => [
      (controller: _feet, hint: 'Ex: 5', suffix: 'ft'),
      (controller: _inches, hint: 'Ex: 6', suffix: 'in'),
    ],
  };

  @override
  String get text => switch (unit) {
    HeightUnit.cm => _cm.text,
    HeightUnit.inch => '${_feet.text} ${_inches.text}',
  };

  @override
  double? get value {
    if (unit == HeightUnit.cm) return parseMeasurement(_cm.text);
    if (isBlank) return null;
    // Either box can be left blank, for exactly 6 ft or a baby of 10 in.
    double? part(TextEditingController box) =>
        box.text.trim().isEmpty ? 0 : parseMeasurement(box.text);
    final feet = part(_feet);
    final inches = part(_inches);
    return feet == null || inches == null ? null : feet * 12 + inches;
  }

  @override
  String? get error {
    if (isBlank) return null;
    if (unit == HeightUnit.cm) {
      return _rangeError('height', value, unit.min, unit.max);
    }
    if ((parseMeasurement(_inches.text) ?? 0) >= 12) {
      return 'Inches must be less than 12';
    }
    final feet = parseMeasurement(_feet.text) ?? 0;
    if (feet != feet.roundToDouble()) {
      return 'Enter whole feet, and the rest in inches';
    }
    final total = value;
    return total == null || total < unit.min || total > unit.max
        ? 'Enter a height from 8 in to 9 ft'
        : null;
  }

  @override
  void show(double? value) {
    final (feet, inches) = splitFeet(value ?? 0);
    _cm.text = value == null ? '' : formatMeasurement(value);
    _feet.text = value == null ? '' : '$feet';
    _inches.text = value == null ? '' : formatMeasurement(inches);
  }

  @override
  double convert(double value, HeightUnit to) => unit.convert(value, to);

  @override
  void dispose() {
    _cm.dispose();
    _feet.dispose();
    _inches.dispose();
  }
}
