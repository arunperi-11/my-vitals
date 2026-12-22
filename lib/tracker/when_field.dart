import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../family/past_date_picker.dart';
import '../theme/app_colors.dart';

/// Which day a reading was taken: today, now, or an earlier day picked with
/// [pickDay].
class WhenField extends StatelessWidget {
  const WhenField({super.key, required this.day, required this.onTap});

  /// Null for now.
  final DateTime? day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('When'),
        TapField(
          key: const ValueKey('reading-when'),
          text: day == null
              ? 'Now'
              : MaterialLocalizations.of(context).formatMediumDate(day),
          isEmpty: false,
          icon: Icons.calendar_today_rounded,
          onTap: onTap,
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Tap to add one from an earlier day.',
            style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
          ),
        ),
      ],
    );
  }
}

/// Asks for a day up to today, not before [bornOn]. Today means now, so it
/// gives null, as does cancelling; otherwise the day picked.
Future<({DateTime? day})?> pickDay(
  BuildContext context, {
  DateTime? initial,
  DateTime? bornOn,
}) async {
  FocusScope.of(context).unfocus();
  final picked = await showPastDatePicker(
    context,
    title: 'Date taken',
    initial: initial ?? DateTime.now(),
    bornOn: bornOn,
  );
  if (picked == null) return null;
  return (day: DateUtils.isSameDay(picked, DateTime.now()) ? null : picked);
}

/// When a reading on [day] is saved: now when there's no day, otherwise
/// midday of the day, with only the date known.
({DateTime at, bool dateOnly}) readingTime(DateTime? day) => day == null
    ? (at: DateTime.now(), dateOnly: false)
    : (at: DateTime(day.year, day.month, day.day, 12), dateOnly: true);
