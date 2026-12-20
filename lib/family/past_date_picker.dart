import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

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
                    child: _Wheel(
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
                    child: _Wheel(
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
                    child: _Wheel(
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

class _Wheel extends StatefulWidget {
  const _Wheel({
    super.key,
    required this.title,
    required this.labels,
    required this.initialIndex,
    required this.onChanged,
  });

  final String title;
  final List<String> labels;
  final int initialIndex;
  final ValueChanged<int> onChanged;

  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  static const _rowHeight = 44.0;

  late final _controller = FixedExtentScrollController(
    initialItem: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollTo(int index) => _controller.animateToItem(
    index,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    final hasNext = _index < labels.length - 1;
    final hasPrevious = _index > 0;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.title,
      value: labels[_index],
      increasedValue: hasNext ? labels[_index + 1] : null,
      decreasedValue: hasPrevious ? labels[_index - 1] : null,
      onIncrease: hasNext ? () => _scrollTo(_index + 1) : null,
      onDecrease: hasPrevious ? () => _scrollTo(_index - 1) : null,
      child: Column(
        children: [
          Text(
            widget.title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: _rowHeight * 5,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: _rowHeight,
                  decoration: BoxDecoration(
                    color: AppColors.leaf,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                ListWheelScrollView.useDelegate(
                  controller: _controller,
                  itemExtent: _rowHeight,
                  diameterRatio: 1.6,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (index) {
                    setState(() => _index = index);
                    widget.onChanged(index);
                  },
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: labels.length,
                    builder: (_, index) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _scrollTo(index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labels[index],
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: index == _index
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: index == _index
                                  ? AppColors.ink
                                  : AppColors.inkSoft,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
