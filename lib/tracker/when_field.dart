import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../family/past_date_picker.dart';
import '../theme/app_colors.dart';

/// When a reading was taken: now, or an earlier date and time picked with
/// [pickWhen].
class WhenField extends StatelessWidget {
  const WhenField({super.key, required this.at, required this.onTap});

  /// Null for now.
  final DateTime? at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final at = this.at;
    final text = at == null
        ? 'Now'
        : '${MaterialLocalizations.of(context).formatShortDate(at)}, '
              '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('When'),
        TapField(
          key: const ValueKey('reading-when'),
          text: text,
          isEmpty: false,
          icon: Icons.calendar_today_rounded,
          onTap: onTap,
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Tap to add one taken earlier.',
            style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
          ),
        ),
      ],
    );
  }
}

/// Asks for a date, then a time, not before [bornOn]. Null when either is
/// cancelled. A time later today is checked by [whenProblem].
Future<DateTime?> pickWhen(
  BuildContext context, {
  DateTime? initial,
  DateTime? bornOn,
}) async {
  FocusScope.of(context).unfocus();
  final start = initial ?? DateTime.now();
  final day = await showPastDatePicker(
    context,
    title: 'Date taken',
    initial: start,
    bornOn: bornOn,
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
    helpText: 'Time taken',
  );
  if (time == null) return null;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

/// Said when [at] is later than now.
String? whenProblem(DateTime? at) => at != null && at.isAfter(DateTime.now())
    ? "The time can't be in the future."
    : null;
