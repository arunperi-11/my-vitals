import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/measurement_editor.dart';
import '../family/measurement_field.dart';
import 'reading_sheets.dart';

/// One measurement in a tracker, with the moment it was added.
class TrackerEntry<U extends Enum> {
  const TrackerEntry({
    required this.at,
    required this.value,
    required this.unit,
    this.low,
    this.pulse,
    this.tag,
    this.dateOnly = false,
  });

  final DateTime at;

  /// Kept in the unit it was entered in, so it never drifts by rounding.
  /// For blood pressure, the top number.
  final double value;
  final U unit;

  /// The bottom number of a blood pressure.
  final double? low;

  /// Beats a minute, taken with a blood pressure. Optional.
  final int? pulse;

  /// When a blood sugar was taken: the name of a [MealTiming].
  final String? tag;

  /// Added for an earlier day, with no time of day. [at] is then midday.
  final bool dateOnly;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'value': value,
    'unit': unit.name,
    'low': ?low,
    'pulse': ?pulse,
    'tag': ?tag,
    if (dateOnly) 'dateOnly': true,
  };

  /// Throws when [json] isn't a saved entry in one of [units].
  factory TrackerEntry.fromJson(Map<String, Object?> json, List<U> units) =>
      TrackerEntry(
        at: DateTime.parse(json['at'] as String).toLocal(),
        value: (json['value'] as num).toDouble(),
        unit: units.byName(json['unit'] as String),
        low: (json['low'] as num?)?.toDouble(),
        pulse: json['pulse'] as int?,
        tag: json['tag'] as String?,
        dateOnly: json['dateOnly'] as bool? ?? false,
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
    this.formatEntry,
    this.notesOf = _noNotes,
    this.flagOf = _noFlag,
    this.addEntry,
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

  /// Shows a whole entry, for one with more than a value: "120/80 mmHg".
  final String Function(TrackerEntry<U> entry)? formatEntry;

  /// More about an entry: "Pulse 72", "Fasting".
  final List<String> Function(TrackerEntry<U> entry) notesOf;

  /// "High" or "Low" when an entry of [member] is outside the usual range,
  /// as a guide.
  final String? Function(TrackerEntry<U> entry, FamilyMember member) flagOf;

  /// Asks for an entry, in place of a single measurement.
  final AddEntry<U>? addEntry;

  static List<double>? _noSteps(Enum _) => null;
  static List<String> _noNotes(TrackerEntry<Enum> _) => const [];
  static String? _noFlag(TrackerEntry<Enum> _, FamilyMember _) => null;
}

/// Opens a sheet asking for an entry, starting in [unit], and hands it to
/// [onSave].
typedef AddEntry<U extends Enum> = Future<void> Function(
  BuildContext context,
  U unit,
  Future<void> Function(TrackerEntry<U> entry) onSave, {
  DateTime? bornOn,
});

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

/// Blood pressure is only ever in millimetres of mercury.
enum PressureUnit {
  mmHg('mmHg');

  const PressureUnit(this.label);

  final String label;
}

enum GlucoseUnit {
  mgdl('mg/dL', 20, 600),
  mmol('mmol/L', 1.1, 33.3);

  const GlucoseUnit(this.label, this.min, this.max);

  final String label;
  final double min;
  final double max;

  double convert(double value, GlucoseUnit to) => this == to
      ? value
      : to == mmol
      ? value / 18
      : value * 18;
}

/// When a blood sugar was taken, which decides its usual range.
enum MealTiming {
  fasting('Fasting'),
  afterMeal('After a meal'),
  random('Random');

  const MealTiming(this.label);

  final String label;
}

String _formatGlucose(double value, GlucoseUnit unit) =>
    unit == GlucoseUnit.mgdl
    ? '${value.round()} mg/dL'
    : '${formatMeasurement(value)} mmol/L';

/// Common adult ranges, as a guide. A child's usual blood pressure is lower
/// and depends on height, so theirs aren't marked.
String? pressureFlag(TrackerEntry<PressureUnit> entry, FamilyMember member) {
  final years = member.yearsOn(entry.at);
  final low = entry.low;
  if (years == null || years < 18 || low == null) return null;
  final high = entry.value;
  if (high >= 180 || low >= 120) return 'Very high';
  if (high >= 140 || low >= 90) return 'High';
  if (high < 90 || low < 60) return 'Low';
  return null;
}

/// Low under 70 mg/dL; high from 126 fasting, or 200 at other times.
String? glucoseFlag(TrackerEntry<GlucoseUnit> entry, FamilyMember _) {
  final value = entry.unit.convert(entry.value, GlucoseUnit.mgdl);
  if (value < 70) return 'Low';
  final fasting = entry.tag == MealTiming.fasting.name;
  if (value >= (fasting ? 126 : 200)) return 'High';
  return null;
}

final pressureTracker = Tracker<PressureUnit>(
  title: 'Blood Pressure',
  noun: 'blood pressure',
  file: 'blood_pressure.json',
  units: PressureUnit.values,
  labelOf: (unit) => unit.label,
  convert: (value, _, _) => value,
  format: (value, _) => '${value.round()} mmHg',
  formatTick: (value, _) => '${value.round()}',
  newEditor: (_) => throw UnsupportedError('Asked for by addEntry'),
  formatEntry: (entry) =>
      '${entry.value.round()}/${entry.low?.round() ?? '?'} mmHg',
  notesOf: (entry) => [if (entry.pulse case final pulse?) 'Pulse $pulse'],
  flagOf: pressureFlag,
  addEntry: showPressureSheet,
);

final glucoseTracker = Tracker<GlucoseUnit>(
  title: 'Blood Sugar',
  noun: 'blood sugar',
  file: 'blood_sugar.json',
  units: GlucoseUnit.values,
  labelOf: (unit) => unit.label,
  convert: (value, from, to) => from.convert(value, to),
  format: _formatGlucose,
  formatTick: (value, unit) =>
      unit == GlucoseUnit.mgdl ? '${value.round()}' : formatMeasurement(value),
  newEditor: (_) => throw UnsupportedError('Asked for by addEntry'),
  notesOf: (entry) => [
    for (final timing in MealTiming.values)
      if (timing.name == entry.tag) timing.label,
  ],
  flagOf: glucoseFlag,
  addEntry: showGlucoseSheet,
);
