import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/value_wheel.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// Explains why a day, month and year can't be used, or returns null when they
/// can. [title] names the date, such as "Date of birth". Nothing can come
/// before [bornOn].
String? pastDateProblem(
  int day,
  int month,
  int year, {
  required DateTime today,
  required String title,
  DateTime? bornOn,
}) {
  final days = DateUtils.getDaysInMonth(year, month);
  if (day > days) {
    if (month == DateTime.february && day == 29) {
      return "$year isn't a leap year, so February has only 28 days.";
    }
    final name = _months[month - 1];
    return month == DateTime.february
        ? '$name $year has only $days days.'
        : '$name has only $days days.';
  }
  final date = DateTime(year, month, day);
  if (date.isAfter(today)) return "$title can't be in the future.";
  if (bornOn != null && date.isBefore(bornOn)) {
    return "$title can't be before the date of birth.";
  }
  return null;
}

/// Asks for a date up to today with three wheels: Date, Month and Year.
Future<DateTime?> showPastDatePicker(
  BuildContext context, {
  required String title,
  required DateTime initial,
  DateTime? bornOn,
}) => showDialog<DateTime>(
  context: context,
  builder: (_) => _PastDateDialog(
    title: title,
    initial: initial,
    today: DateUtils.dateOnly(DateTime.now()),
    bornOn: bornOn,
  ),
);

class _PastDateDialog extends StatefulWidget {
  const _PastDateDialog({
    required this.title,
    required this.initial,
    required this.today,
    required this.bornOn,
  });

  final String title;
  final DateTime? bornOn;
  final DateTime initial;
  final DateTime today;

  @override
  State<_PastDateDialog> createState() => _PastDateDialogState();
}

class _PastDateDialogState extends State<_PastDateDialog> {
  late final int _firstYear = widget.today.year - 120;
  late int _day = widget.initial.day;
  late int _month = widget.initial.month;
  late int _year = widget.initial.year;
  String? _problem;

  void _change(VoidCallback change) => setState(() {
    change();
    _problem = null;
  });

  void _confirm() {
    final problem = pastDateProblem(
      _day,
      _month,
      _year,
      today: widget.today,
      title: widget.title,
      bornOn: widget.bornOn,
    );
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.of(context).pop(DateTime(_year, _month, _day));
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return Dialog(
      backgroundColor: AppColors.white,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: ValueWheel(
                      key: const ValueKey('day-wheel'),
                      title: 'Date',
                      labels: [for (var d = 1; d <= 31; d++) '$d'],
                      initialIndex: _day - 1,
                      onChanged: (i) => _change(() => _day = i + 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 6,
                    child: ValueWheel(
                      key: const ValueKey('month-wheel'),
                      title: 'Month',
                      labels: _months,
                      initialIndex: _month - 1,
                      onChanged: (i) => _change(() => _month = i + 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 5,
                    child: ValueWheel(
                      key: const ValueKey('year-wheel'),
                      title: 'Year',
                      labels: [
                        for (var y = _firstYear; y <= widget.today.year; y++)
                          '$y',
                      ],
                      initialIndex: _year - _firstYear,
                      onChanged: (i) => _change(() => _year = _firstYear + i),
                    ),
                  ),
                ],
              ),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      problem,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.alert,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(onPressed: _confirm, child: const Text('OK')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
