import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:swasthya_one/sickness/medicine.dart';
import 'package:swasthya_one/sickness/prescription_reader.dart';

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

  // The medicines table of a real prescription, photographed at a slant,
  // as Apple's reader gave it. Nothing else of the page is kept.
  List<TextPiece> table() => [
    for (final piece in jsonDecode(
      File('test/fixtures/table_prescription.json').readAsStringSync(),
    ) as List<Object?>)
      TextPiece.fromJson(piece! as Map<Object?, Object?>),
  ];

  void expectTable(List<MedicineDraft> drafts) {
    expect(drafts, hasLength(4));
    expectDraft(drafts[0], 'Fenixa 30 mg', {morning, night}, Food.after, 5);
    expectDraft(
      drafts[1],
      'Soventus JR',
      {morning, afternoon, night},
      Food.after,
      5,
    );
    expectDraft(
      drafts[2],
      'Nasivion Paed',
      {morning, afternoon, night},
      Food.before,
      3,
    );
    // "SOS": only when needed, so no set days.
    expectDraft(
      drafts[3],
      'Babygesic',
      {morning, afternoon, night},
      Food.after,
      null,
    );
    expect(drafts[3].asNeeded, isTrue);
    expect(drafts.take(3).every((draft) => !draft.asNeeded), isTrue);
  }

  test('a table is read row by row, by its columns', () {
    expectTable(readPrescriptionPieces(table()));
  });

  test('a photo held at an angle reads the same', () {
    for (final degrees in [-8, -4, 4, 8]) {
      final angle = degrees * math.pi / 180;
      final (cos, sin) = (math.cos(angle), math.sin(angle));
      final turned = [
        for (final piece in table())
          TextPiece(piece.text, [
            for (var i = 0; i < 8; i += 2) ...[
              piece.corners[i] * cos - piece.corners[i + 1] * sin,
              piece.corners[i] * sin + piece.corners[i + 1] * cos,
            ],
          ]),
      ];
      expectTable(readPrescriptionPieces(turned));
    }
  });

  test('pieces side by side make one row', () {
    final rows = rowsOf([
      TextPiece('5 days', [600, 102, 700, 104, 700, 134, 600, 132]),
      TextPiece('Tab Dolo 650', [0, 100, 300, 100, 300, 130, 0, 130]),
      TextPiece('1-0-1', [400, 101, 500, 101, 500, 131, 400, 131]),
      TextPiece('Next', [0, 160, 100, 160, 100, 190, 0, 190]),
    ]);
    expect(rows.map((row) => row.text), [
      'Tab Dolo 650  1-0-1  5 days',
      'Next',
    ]);
  });

  test('every few hours, and only when needed', () {
    Set<DoseTime> timesOf(String line) => readPrescription([line]).single.times;
    expect(timesOf('Syp Azee 6 hourly 3 days'), {morning, afternoon, night});
    expect(timesOf('Syp Azee every 8 hours 3 days'), {
      morning,
      afternoon,
      night,
    });
    expect(timesOf('Tab Azee q12h 3 days'), {morning, night});
    expect(timesOf('Tab Azee 24 hourly 3 days'), {morning});
    expect(
      readPrescription(['Syp Azee 5 ml 6 hourly 3 days']).single.name,
      'Azee 5 ml',
    );
    final sos = readPrescription(['Tab Dolo 650 SOS if fever']).single;
    expect(sos.asNeeded, isTrue);
    expect(sos.days, isNull);
    expect(sos.complete, isFalse);
  });

  test('rows numbered without a dot', () {
    final drafts = readPrescription([
      '1 Tab Azithral 200 1-0-0 3 days after food',
      '2 Syp Grilinctus 5 ml TDS 5 days',
    ]);
    expect(drafts.map((draft) => draft.name), [
      'Azithral 200',
      'Grilinctus 5 ml',
    ]);
  });

  List<TextPiece> fixture(String name) => [
    for (final piece in jsonDecode(
      File('test/fixtures/$name.json').readAsStringSync(),
    ) as List)
      TextPiece.fromJson(piece as Map<String, Object?>),
  ];

  String shown(MedicineDraft d) =>
      '${d.name} | ${[for (final t in DoseTime.values)
        if (d.times.contains(t)) t.name].join(',')}'
      ' | ${d.food?.name} | ${d.days}${d.asNeeded ? ' | SOS' : ''}'
      ' | ${d.dose}';

  test('two more real prescriptions read in full', () {
    expect(readPrescriptionPieces(fixture('fever_prescription')).map(shown), [
      // "Use if fever" with 2 days: taken on set times for those days.
      'Babygesic | morning,afternoon,night | after | 2 | 1.5 ml',
      'Meftal P | morning,afternoon,night | after | null | SOS | 4 ml',
      'MUCOLOX-CET | morning,night | after | 5 | 2.5 ml',
      'Nasivion Paed | morning,afternoon,night | before | 3 | 2 drops',
      // A respule, "Thrice" read as "nrice" under a pen mark; no food said.
      'DUOPRL LD | morning,afternoon,night | null | 5 | 1 respule',
    ]);
    expect(
      readPrescriptionPieces(fixture('swelling_prescription')).map(shown),
      [
        'Advent | morning,night | after | 4 | 1.5 ml',
        'Ibugesic Plus | morning,afternoon,night | after | 2 | 3 ml',
        // "1 sachets" is how much, not part of the name; before lunch.
        'Esmozip JR | afternoon | before | 5 | 1 sachet',
        'UD pro BC | morning,night | after | 5 | 1 respule',
        'Nasivion Paed | morning,afternoon,night | before | 3 | 2 drops',
      ],
    );
  });

  test('how much to take each time', () {
    String? dose(String line) => readPrescription([line]).single.dose;
    expect(dose('Syp Azee 5 ml 6 hourly 3 days'), '5 ml');
    expect(dose('Tab Dolo 650 ½ tab 1-0-1 x 5 days'), '½ tablet');
    expect(dose('Tab Montek LC 1 tabs at night 10 days'), '1 tablet');
    expect(dose('Drop Nasivion 2 drops bd 3 days'), '2 drops');
    // A bottle size in brackets is not how much to take.
    expect(dose('Drop Babygesic (15 ml) 1-1-1 after food 3 days'), isNull);
    expect(dose('Tab Dolo 650 mg 1-0-1 after food 3 days'), isNull);
  });

  test('nothing is made up from text that is not a prescription', () {
    expect(readPrescription([]), isEmpty);
    expect(readPrescription(['Invoice 2231', 'Total 450.00']), isEmpty);
    expect(readPrescription(['1. 1-0-1']), isEmpty);
  });
}
