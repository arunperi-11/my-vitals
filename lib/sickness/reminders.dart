import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/timezone.dart' as tz;

/// Alerts at a set time, even when the app is closed.
abstract class Reminders {
  /// Asks to show alerts. False when the person said no.
  Future<bool> allow();

  /// Replaces any reminder with the same [id]. A [tag] lets reminders be
  /// turned off together.
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    String? tag,
  });

  Future<void> cancel(int id);

  /// Turns off every reminder set with [tag].
  Future<void> cancelTagged(String tag);
}

/// Swapped in tests.
Reminders reminders = NotificationReminders();

/// A reminder number that stays the same for [key] on every start.
int reminderIdFor(String key) {
  // FNV-1a, kept positive and within 31 bits as iOS ids are ints.
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// Uses the phone's own notifications, with a soft chime.
class NotificationReminders implements Reminders {
  /// A soft chime for 10 seconds, or until the alert is opened or swiped
  /// away, which iOS does itself. A new name for each change of sound, as
  /// iOS keeps playing a file it has seen under the same name.
  static const _sound = 'reminder_10s.caf';

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _start() => _ready ??= () async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        // Asked for only when a reminder is first set.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    // iOS plays alert sounds from Library/Sounds.
    final library = await getLibraryDirectory();
    final sound = File(p.join(library.path, 'Sounds', _sound));
    // The chime of v1.4 and v1.5 stays, for alerts already set with it.
    if (!await sound.exists()) {
      final bytes = await rootBundle.load('assets/sounds/$_sound');
      await sound.parent.create(recursive: true);
      await sound.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    }
  }();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> allow() async {
    await _start();
    return await _ios?.requestPermissions(alert: true, sound: true) ?? true;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    String? tag,
  }) async {
    await _start();
    await _plugin.zonedSchedule(
      id: id,
      payload: tag,
      // An exact moment, so the phone's time zone doesn't matter.
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      title: title,
      body: body,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(
          sound: _sound,
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _start();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelTagged(String tag) async {
    await _start();
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.payload == tag) await _plugin.cancel(id: pending.id);
    }
  }
}

/// When to remind about the next temperature of a sickness.
class TemperatureReminder {
  const TemperatureReminder({required this.everyHours, required this.next});

  /// Hours between temperatures.
  final int everyHours;

  /// When the next one is due.
  final DateTime next;

  /// Due [everyHours] after the [latest] temperature, or after [now] if that
  /// has already passed or there is none yet.
  factory TemperatureReminder.after(
    int everyHours, {
    DateTime? latest,
    required DateTime now,
  }) {
    final gap = Duration(hours: everyHours);
    final next = (latest ?? now).add(gap);
    return TemperatureReminder(
      everyHours: everyHours,
      next: next.isAfter(now.add(const Duration(minutes: 1)))
          ? next
          : now.add(gap),
    );
  }

  Map<String, Object?> toJson() => {
    'everyHours': everyHours,
    'next': next.toUtc().toIso8601String(),
  };

  factory TemperatureReminder.fromJson(Map<String, Object?> json) =>
      TemperatureReminder(
        everyHours: json['everyHours'] as int,
        next: DateTime.parse(json['next'] as String).toLocal(),
      );
}
