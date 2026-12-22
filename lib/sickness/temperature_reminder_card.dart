import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import '../theme/value_wheel.dart';
import 'reminders.dart';
import 'sickness.dart';

/// Hours between temperatures that can be chosen.
/// How many hours apart temperatures can be taken.
final reminderHours = List.generate(12, (index) => index + 1);

/// Such as "1 hour" or "4 hours".
String hoursLabel(int hours) => hours == 1 ? '1 hour' : '$hours hours';

/// Shows and sets when the next temperature of a sickness is due. The
/// reminder moves on each time a temperature is added.
class TemperatureReminderCard extends StatefulWidget {
  const TemperatureReminderCard({
    super.key,
    required this.store,
    required this.member,
    required this.sickness,
    required this.latest,
  });

  final FamilyStore store;
  final FamilyMember member;
  final Sickness sickness;

  /// When the latest temperature was taken. Null when none are known yet:
  /// [TemperatureReading.unknown] until they are read.
  final TemperatureReading latest;

  @override
  State<TemperatureReminderCard> createState() =>
      _TemperatureReminderCardState();
}

/// The latest temperature, once the temperatures have been read.
class TemperatureReading {
  const TemperatureReading(this.at) : known = true;
  const TemperatureReading.unknown() : at = null, known = false;

  final DateTime? at;
  final bool known;

  @override
  bool operator ==(Object other) =>
      other is TemperatureReading && other.at == at && other.known == known;

  @override
  int get hashCode => Object.hash(at, known);
}

class _TemperatureReminderCardState extends State<TemperatureReminderCard> {
  TemperatureReminder? _reminder;
  bool _loaded = false;
  String? _failure;

  /// Redraws the card when the reminder falls due, to say so.
  Timer? _dueTimer;

  void _watch() {
    _dueTimer?.cancel();
    final reminder = _reminder;
    if (reminder == null) return;
    final wait = reminder.next.difference(DateTime.now());
    if (wait.isNegative) return;
    _dueTimer = Timer(wait + const Duration(seconds: 1), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dueTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final reminder = await widget.store.loadReminder(
        widget.member,
        widget.sickness,
      );
      if (mounted) {
        setState(() {
          _reminder = reminder;
          _loaded = true;
        });
        _watch();
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  void didUpdateWidget(TemperatureReminderCard old) {
    super.didUpdateWidget(old);
    // A temperature added, changed or deleted moves the next one.
    final reminder = _reminder;
    if (reminder != null &&
        old.latest.known &&
        widget.latest.known &&
        old.latest != widget.latest) {
      unawaited(_set(reminder.everyHours));
    }
  }

  /// Sets a reminder every [everyHours], or turns it off when null.
  Future<void> _set(int? everyHours) async {
    final reminder = everyHours == null
        ? null
        : TemperatureReminder.after(
            everyHours,
            latest: widget.latest.at,
            now: DateTime.now(),
          );
    try {
      await widget.store.setReminder(widget.member, widget.sickness, reminder);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(
          () => _failure = "Couldn't set the reminder. Please try again.",
        );
      }
      return;
    }
    if (mounted) {
      setState(() {
        _reminder = reminder;
        _failure = null;
      });
      _watch();
    }
  }

  Future<void> _change() async {
    final chosen = await showModalBottomSheet<_Choice>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.mist,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReminderSheet(current: _reminder?.everyHours),
    );
    if (chosen == null || !mounted) return;
    await _set(chosen.everyHours);
  }

  String _when(DateTime at) {
    final localizations = MaterialLocalizations.of(context);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final today = DateUtils.dateOnly(DateTime.now());
    final day = DateUtils.dateOnly(at);
    if (day == today) return time;
    if (day == today.add(const Duration(days: 1))) return 'tomorrow, $time';
    return '${localizations.formatShortDate(at)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final reminder = _reminder;
    final due = reminder != null && !reminder.next.isAfter(DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    reminder == null
                        ? Icons.notifications_none_rounded
                        : Icons.notifications_active_rounded,
                    color: AppColors.green,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reminder == null
                              ? 'No reminder'
                              : 'Every ${hoursLabel(reminder.everyHours)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          reminder == null
                              ? 'Get a gentle alert when the next '
                                    'temperature is due.'
                              : due
                              ? 'Due since ${_when(reminder.next)}'
                              : 'Next at ${_when(reminder.next)}',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.35,
                            color: due ? AppColors.alert : AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // Below the words, so large text still fits.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _change,
                  child: Text(reminder == null ? 'Remind me' : 'Change'),
                ),
              ),
              if (_failure case final failure?) ErrorText(failure),
            ],
          ),
        ),
      ),
    );
  }
}

/// What was chosen on the sheet. [everyHours] is null to turn it off.
class _Choice {
  const _Choice(this.everyHours);

  final int? everyHours;
}

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet({required this.current});

  final int? current;

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  late int _hours = widget.current ?? 4;
  bool _busy = false;
  bool _denied = false;

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _denied = false;
    });
    var allowed = false;
    try {
      allowed = await reminders.allow();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
    if (!mounted) return;
    if (!allowed) {
      setState(() {
        _busy = false;
        _denied = true;
      });
      return;
    }
    Navigator.of(context).pop(_Choice(_hours));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      24 + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: const Text(
            'Temperature reminder',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'A soft chime plays when the next temperature is due. Each new '
          'temperature moves the reminder on.',
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.inkSoft),
        ),
        const SizedBox(height: 16),
        Center(
          child: SizedBox(
            width: 220,
            child: ValueWheel(
              key: const ValueKey('reminder-hours'),
              title: 'Take the temperature every',
              labels: [for (final hours in reminderHours) hoursLabel(hours)],
              initialIndex: reminderHours.indexOf(_hours).clamp(0, 11),
              onChanged: (index) => _hours = reminderHours[index],
            ),
          ),
        ),
        if (_denied)
          const ErrorText(
            'Notifications are off for SwasthyaOne. Turn them on in Settings '
            'to get reminders.',
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
          child: const Text('Save'),
        ),
        if (widget.current != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(const _Choice(null)),
              style: TextButton.styleFrom(foregroundColor: AppColors.alert),
              child: const Text('Turn off reminder'),
            ),
          ),
      ],
    ),
  );
}
