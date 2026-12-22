import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swasthya_one/family/past_date_picker.dart';

void main() {
  test('only real, past dates are accepted', () {
    final today = DateTime(2026, 12, 20);
    String? check(int day, int month, int year) => pastDateProblem(
      day,
      month,
      year,
      today: today,
      title: 'Date started',
      bornOn: DateTime(1900, 5, 10),
    );

    expect(check(29, 2, 2024), isNull);
    expect(check(29, 2, 2000), isNull);
    expect(check(28, 2, 2023), isNull);
    expect(check(29, 2, 2023), contains("isn't a leap year"));
    expect(check(29, 2, 1900 + 25), contains("isn't a leap year"));
    expect(check(30, 2, 2024), 'February 2024 has only 29 days.');
    expect(check(31, 2, 2023), 'February 2023 has only 28 days.');
    for (final month in [4, 6, 9, 11]) {
      expect(check(30, month, 2020), isNull);
      expect(check(31, month, 2020), endsWith('has only 30 days.'));
    }
    for (final month in [1, 3, 5, 7, 8, 10, 12]) {
      expect(check(31, month, 2020), isNull);
    }
    expect(check(20, 12, 2026), isNull);
    expect(check(21, 12, 2026), "Date started can't be in the future.");
    expect(check(10, 5, 1900), isNull);
    expect(check(9, 5, 1900), contains('before the date of birth'));
  });

  late DateTime? picked;

  Future<void> open(WidgetTester tester, DateTime initial) async {
    picked = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showPastDatePicker(
              context,
              title: 'Date of birth',
              initial: initial,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> scroll(WidgetTester tester, String wheel, int rows) async {
    await tester.drag(
      find.descendant(
        of: find.byKey(ValueKey('$wheel-wheel')),
        matching: find.byType(ListWheelScrollView),
      ),
      Offset(0, -44.0 * rows),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('29 February is refused until the year is a leap year', (
    tester,
  ) async {
    await open(tester, DateTime(2020, 2, 29));
    await scroll(tester, 'year', 1);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(
      find.text("2021 isn't a leap year, so February has only 28 days."),
      findsOneWidget,
    );
    expect(picked, isNull);

    await scroll(tester, 'year', -1);
    expect(find.textContaining('leap year'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2020, 2, 29));
  });

  testWidgets('31 April is refused, then 30 April is accepted', (tester) async {
    await open(tester, DateTime(1990, 3, 31));
    await scroll(tester, 'month', 1);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('April has only 30 days.'), findsOneWidget);

    await scroll(tester, 'day', -1);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(1990, 4, 30));
  });
}
