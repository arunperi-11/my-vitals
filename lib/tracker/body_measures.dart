import '../family/family_member.dart';
import '../family/measurement_field.dart';
import 'tracker.dart';

/// Body mass index from the latest weight and height: kilograms over
/// metres squared.
double bmiOf(TrackerEntry<WeightUnit> weight, TrackerEntry<HeightUnit> height) {
  final kg = weight.unit.convert(weight.value, WeightUnit.kg);
  final metres = height.unit.convert(height.value, HeightUnit.cm) / 100;
  return kg / (metres * metres);
}

/// The adult range a BMI is in. Null for children, whose BMI is read on a
/// growth chart for their age and gender instead.
String? bmiRange(double bmi, FamilyMember member, DateTime on) {
  final years = member.yearsOn(on);
  if (years != null && years < 18) return null;
  return switch (bmi) {
    < 18.5 => 'Underweight',
    < 25 => 'Healthy',
    < 30 => 'Overweight',
    _ => 'Obese',
  };
}

/// What an adult of [height] would ideally weigh, in kilograms.
typedef IdealWeight = ({
  /// A healthy BMI, 18.5 to 24.9, for the height.
  double from,
  double to,

  /// By the Devine formula for the member's gender, when it's known and
  /// they're at least 5 feet tall, where the formula holds.
  double? ideal,
});

/// Null for children under 18, whose weight is judged against others of the
/// same age and gender instead, and when the age isn't known to be adult
/// but the height is under 4 feet, which only a child would be.
IdealWeight? idealWeightOf(
  TrackerEntry<HeightUnit> height,
  FamilyMember member,
  DateTime on,
) {
  final years = member.yearsOn(on);
  final cm = height.unit.convert(height.value, HeightUnit.cm);
  if (years != null && years < 18) return null;
  if (years == null && cm < 122) return null;
  final metres = cm / 100;
  final inchesOver5Feet = cm / 2.54 - 60;
  return (
    from: 18.5 * metres * metres,
    to: 24.9 * metres * metres,
    ideal: switch (member.gender) {
      _ when inchesOver5Feet < 0 => null,
      Gender.male => 50 + 2.3 * inchesOver5Feet,
      Gender.female => 45.5 + 2.3 * inchesOver5Feet,
      null => null,
    },
  );
}

/// [kg] in [unit], to one decimal place: "62.5 kg".
String formatWeight(double kg, WeightUnit unit) =>
    '${formatMeasurement(WeightUnit.kg.convert(kg, unit))} ${unit.name}';
