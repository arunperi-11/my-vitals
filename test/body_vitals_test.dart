import 'package:flutter_test/flutter_test.dart';
import 'package:swasthya_one/family/family_member.dart';
import 'package:swasthya_one/tracker/body_measures.dart';
import 'package:swasthya_one/tracker/tracker.dart';

void main() {
  final on = DateTime(2026, 12, 22);
  FamilyMember person({
    Relationship relationship = Relationship.self,
    DateTime? born,
    Gender? gender,
  }) => FamilyMember(
    name: 'Pat',
    relationship: relationship,
    dateOfBirth: born,
    chosenGender: gender,
  );
  final adult = person(born: DateTime(1990, 5, 1));
  final child = person(relationship: Relationship.son, born: DateTime(2020));

  TrackerEntry<PressureUnit> pressure(int high, int low) => TrackerEntry(
    at: on,
    value: high.toDouble(),
    low: low.toDouble(),
    unit: PressureUnit.mmHg,
  );
  TrackerEntry<GlucoseUnit> sugar(
    double value,
    MealTiming timing, [
    GlucoseUnit unit = GlucoseUnit.mgdl,
  ]) => TrackerEntry(at: on, value: value, unit: unit, tag: timing.name);
  TrackerEntry<HeightUnit> cm(double value) =>
      TrackerEntry(at: on, value: value, unit: HeightUnit.cm);
  TrackerEntry<WeightUnit> kg(double value) =>
      TrackerEntry(at: on, value: value, unit: WeightUnit.kg);

  test('gender comes from the relationship where it says it', () {
    expect(person(relationship: Relationship.son).gender, Gender.male);
    expect(person(relationship: Relationship.mother).gender, Gender.female);
    // Chosen only where the relationship doesn't say it.
    expect(person().gender, isNull);
    expect(person(gender: Gender.female).gender, Gender.female);
    final saved = FamilyMember.fromJson({
      ...person(gender: Gender.male)
          .withIdentity('1', DateTime.utc(2026))
          .toJson(),
    });
    expect(saved.chosenGender, Gender.male);
    expect(
      FamilyMember.fromJson({
        ...person().withIdentity('1', DateTime.utc(2026)).toJson(),
      }).gender,
      isNull,
    );
  });

  test('a reading keeps its bottom number, pulse and timing', () {
    final reading = TrackerEntry(
      at: on,
      value: 120,
      low: 80,
      pulse: 72,
      unit: PressureUnit.mmHg,
    );
    final again = TrackerEntry.fromJson(reading.toJson(), PressureUnit.values);
    expect((again.value, again.low, again.pulse), (120.0, 80.0, 72));
    expect(pressureTracker.formatEntry!(again), '120/80 mmHg');
    expect(pressureTracker.notesOf(again), ['Pulse 72']);
    // A weight saved before has none of them.
    expect(kg(60).toJson().keys, ['at', 'value', 'unit']);

    final fasting = TrackerEntry.fromJson(
      sugar(5.4, MealTiming.fasting, GlucoseUnit.mmol).toJson(),
      GlucoseUnit.values,
    );
    expect(glucoseTracker.notesOf(fasting), ['Fasting']);
    expect(glucoseTracker.format(fasting.value, fasting.unit), '5.4 mmol/L');
    expect(glucoseTracker.format(97.6, GlucoseUnit.mgdl), '98 mg/dL');
  });

  test('blood pressure is marked from adult ranges, for adults only', () {
    expect(pressureFlag(pressure(118, 76), adult), isNull);
    expect(pressureFlag(pressure(139, 89), adult), isNull);
    expect(pressureFlag(pressure(140, 85), adult), 'High');
    expect(pressureFlag(pressure(130, 90), adult), 'High');
    expect(pressureFlag(pressure(185, 100), adult), 'Very high');
    expect(pressureFlag(pressure(88, 58), adult), 'Low');
    // A child's usual range is lower, and an unknown age isn't guessed.
    expect(pressureFlag(pressure(150, 95), child), isNull);
    expect(pressureFlag(pressure(150, 95), person()), isNull);
  });

  test('blood sugar is marked by when it was taken', () {
    expect(glucoseFlag(sugar(98, MealTiming.fasting), adult), isNull);
    expect(glucoseFlag(sugar(126, MealTiming.fasting), adult), 'High');
    expect(glucoseFlag(sugar(150, MealTiming.afterMeal), adult), isNull);
    expect(glucoseFlag(sugar(200, MealTiming.random), adult), 'High');
    expect(glucoseFlag(sugar(65, MealTiming.afterMeal), adult), 'Low');
    // 7.0 mmol/L is 126 mg/dL.
    expect(
      glucoseFlag(sugar(7.0, MealTiming.fasting, GlucoseUnit.mmol), adult),
      'High',
    );
  });

  test('BMI and its adult range', () {
    final bmi = bmiOf(kg(70), cm(175));
    expect(bmi, closeTo(22.86, 0.01));
    expect(bmiRange(bmi, adult, on), 'Healthy');
    expect(bmiRange(17, adult, on), 'Underweight');
    expect(bmiRange(27, adult, on), 'Overweight');
    expect(bmiRange(31, adult, on), 'Obese');
    expect(bmiRange(bmi, child, on), isNull);
    // In pounds and inches it's the same.
    final imperial = bmiOf(
      TrackerEntry(at: on, value: 154.32, unit: WeightUnit.lb),
      TrackerEntry(at: on, value: 68.9, unit: HeightUnit.inch),
    );
    expect(imperial, closeTo(bmi, 0.05));
  });

  test('ideal weight by height, age and gender', () {
    final man = person(born: DateTime(1990), gender: Gender.male);
    final woman = person(relationship: Relationship.mother);
    // 5 ft 10 in: 10 inches over 5 feet.
    final tall = cm(177.8);
    final forMan = idealWeightOf(tall, man, on)!;
    expect(forMan.ideal, closeTo(73.0, 0.01));
    expect(forMan.from, closeTo(58.5, 0.1));
    expect(forMan.to, closeTo(78.7, 0.1));
    expect(idealWeightOf(tall, woman, on)!.ideal, closeTo(68.5, 0.01));
    // Without a gender, only the healthy range.
    final unknown = idealWeightOf(tall, adult, on)!;
    expect(unknown.ideal, isNull);
    expect(unknown.from, forMan.from);
    // The formula doesn't hold under 5 feet.
    expect(idealWeightOf(cm(150), man, on)!.ideal, isNull);
    // Children are judged on growth charts instead.
    expect(idealWeightOf(cm(110), child, on), isNull);
    expect(idealWeightOf(cm(110), person(), on), isNull);
    expect(formatWeight(73, WeightUnit.lb), '160.9 lb');
  });
}
