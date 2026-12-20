import '../family/family_member.dart';
import '../family/measurement_editor.dart';
import '../family/measurement_field.dart';

/// One measurement in a tracker, with the moment it was added.
class TrackerEntry<U extends Enum> {
  const TrackerEntry({
    required this.at,
    required this.value,
    required this.unit,
  });

  final DateTime at;

  /// Kept in the unit it was entered in, so it never drifts by rounding.
  final double value;
  final U unit;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'value': value,
    'unit': unit.name,
  };

  /// Throws when [json] isn't a saved entry in one of [units].
  factory TrackerEntry.fromJson(Map<String, Object?> json, List<U> units) =>
      TrackerEntry(
        at: DateTime.parse(json['at'] as String).toLocal(),
        value: (json['value'] as num).toDouble(),
        unit: units.byName(json['unit'] as String),
      );
}

/// Something measured again and again, such as weight.
class Tracker<U extends Enum> {
  const Tracker({
    required this.title,
    required this.noun,
    required this.file,
    required this.units,
    required this.labelOf,
    required this.convert,
    required this.format,
    required this.formatTick,
    required this.newEditor,
    this.tickSteps = _noSteps,
    this.showsAge = true,
  });

  final String title;

  /// As used within a sentence: "Add weight".
  final String noun;

  /// Holds the entries, inside the folder of the member or sickness.
  final String file;

  /// The first is used until something has been entered.
  final List<U> units;

  final String Function(U unit) labelOf;
  final double Function(double value, U from, U to) convert;
  final String Function(double value, U unit) format;

  /// A short form for the side of the graph.
  final String Function(double value, U unit) formatTick;

  final MeasurementEditor<U> Function(U unit) newEditor;

  /// Gaps that look right on the graph. Null for ordinary round numbers.
  final List<double>? Function(U unit) tickSteps;

  /// Whether the member's age at each entry says something useful.
  final bool showsAge;

  static List<double>? _noSteps(Enum _) => null;
}

final weightTracker = Tracker<WeightUnit>(
  title: 'Weight Tracker',
  noun: 'weight',
  file: 'weights.json',
  units: WeightUnit.values,
  labelOf: (unit) => unit.label,
  convert: (value, from, to) => from.convert(value, to),
  format: (value, unit) => '${formatMeasurement(value)} ${unit.name}',
  formatTick: (value, _) => formatMeasurement(value),
  newEditor: WeightEditor.new,
);

/// Feet and inches as 5′3″, to leave more room for the graph.
String _shortFeet(double value) {
  final (feet, inches) = splitFeet(value);
  return [
    if (feet > 0) '$feet′',
    if (inches > 0 || feet == 0) '${formatMeasurement(inches)}″',
  ].join();
}

final heightTracker = Tracker<HeightUnit>(
  title: 'Height Tracker',
  noun: 'height',
  file: 'heights.json',
  units: HeightUnit.values,
  labelOf: (unit) => unit.label,
  convert: (value, from, to) => from.convert(value, to),
  format: formatHeight,
  formatTick: (value, unit) =>
      unit == HeightUnit.cm ? formatMeasurement(value) : _shortFeet(value),
  newEditor: HeightEditor.new,
  // Parts and multiples of a foot.
  tickSteps: (unit) =>
      unit == HeightUnit.cm ? null : const [0.5, 1, 2, 3, 6, 12, 24, 36, 48],
);

/// Kept for a single sickness.
final temperatureTracker = Tracker<TemperatureUnit>(
  title: 'Temperature Tracker',
  noun: 'temperature',
  file: 'temperatures.json',
  units: TemperatureUnit.values,
  labelOf: (unit) => unit.label,
  convert: (value, from, to) => from.convert(value, to),
  format: (value, unit) => '${formatMeasurement(value)} ${unit.label}',
  formatTick: (value, _) => formatMeasurement(value),
  newEditor: TemperatureEditor.new,
  showsAge: false,
);
