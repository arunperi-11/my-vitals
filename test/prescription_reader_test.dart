import 'package:flutter_test/flutter_test.dart';
import 'package:my_vitals/sickness/medicine.dart';
import 'package:my_vitals/sickness/prescription_reader.dart';

void main() {
  const morning = DoseTime.morning;
  const afternoon = DoseTime.afternoon;
  const night = DoseTime.night;

  void expectDraft(
    MedicineDraft draft,
    String name,
    Set<DoseTime> times,
    Food? food,
    int? days,
  ) {
    expect(draft.name, name);
    expect(draft.times, times);
    expect(draft.food, food);
    expect(draft.days, days);
  }

  test('a printed prescription', () {
    final drafts = readPrescription([
      'Dr. Meera Rao MBBS',
      'City Clinic, Bengaluru',
      'Name: Ravi   Age: 8   Date: 20/12/2026',
      'Rx',
      '1. Tab. Paracetamol 500 mg  1-0-1  x 5 days  After food',
      '2. Syp Ascoril 5 ml TDS for 3 days after meals',
      '3. Cap Amoxicillin 250mg BD x 5 before food',
      '4. Tab Pan 40 OD empty stomach 1 week',
      '5. Tab Cetirizine 10 mg HS 5 days',
      'Advice: Drink plenty of fluids',
      'Review after 5 days',
    ]);
    expect(drafts, hasLength(5));
    expectDraft(
      drafts[0],
      'Paracetamol 500 mg',
      {morning, night},
      Food.after,
      5,
    );
    expectDraft(
      drafts[1],
      'Ascoril 5 ml',
      {morning, afternoon, night},
      Food.after,
      3,
    );
    expectDraft(
      drafts[2],
      'Amoxicillin 250mg',
      {morning, night},
      Food.before,
      5,
    );
    expectDraft(drafts[3], 'Pan 40', {morning}, Food.before, 7);
    expectDraft(drafts[4], 'Cetirizine 10 mg', {night}, null, 5);
    expect(drafts.take(4).every((draft) => draft.complete), isTrue);
    expect(drafts[4].complete, isFalse);
  });

  test('instructions on the lines below the name count for it', () {
    final drafts = readPrescription([
      'Tab',
      'Dolo 650',
      '½-0-½ after food',
      'x 3 days',
      'Syrup Benadryl',
      '0-0-1',
    ]);
    expect(drafts, hasLength(2));
    expectDraft(drafts[0], 'Dolo 650', {morning, night}, Food.after, 3);
    expectDraft(drafts[1], 'Benadryl', {night}, null, null);
  });

  test('times said in words win over how often', () {
    expect(readPrescription(['Tab Montair LC OD at night']).single.times, {
      night,
    });
    expect(
      readPrescription(['Tab Vitamin D once after breakfast']).single.times,
      {morning},
    );
    expect(readPrescription(['Cap Omez 1-1-1-1']).single.times, {
      morning,
      afternoon,
      night,
    });
  });

  test('how long, in days, weeks and months', () {
    int? daysOf(String line) => readPrescription([line]).single.days;
    expect(daysOf('Tab Azee 1-0-1 5d'), 5);
    expect(daysOf('Tab Azee 1-0-1 for 2 weeks'), 14);
    expect(daysOf('Tab Azee 1-0-1 for a week'), 7);
    expect(daysOf('Tab Azee 1-0-0 1 month'), 30);
    expect(daysOf('Tab Azee 1-0-1 × 10'), 10);
    expect(daysOf('Syp Azee 1-0-1 x 5 ml'), isNull);
    expect(daysOf('Tab Azee 1-0-1 for 900 days'), isNull);
  });

  test('without kinds or numbers, lines with a dose are medicines', () {
    final drafts = readPrescription([
      'Ravi, 8 years',
      'Crocin 1-0-1 5 days after food',
      'Allegra BD 3 days',
      'Plenty of fluids',
    ]);
    expect(drafts.map((draft) => draft.name), ['Crocin', 'Allegra']);
  });

  test('nothing is made up from text that is not a prescription', () {
    expect(readPrescription([]), isEmpty);
    expect(readPrescription(['Invoice 2231', 'Total 450.00']), isEmpty);
    expect(readPrescription(['1. 1-0-1']), isEmpty);
  });
}
