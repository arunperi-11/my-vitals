import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/family_storage.dart';
import '../sickness/medicine.dart';
import '../sickness/note.dart';
import '../sickness/photo_category.dart';
import '../sickness/reminders.dart';
import '../sickness/sickness.dart';
import '../tracker/tracker.dart';
import 'family_member.dart';

/// The family members shown in the app, kept in step with storage.
class FamilyStore extends ChangeNotifier {
  FamilyStore(this._storage);

  final FamilyStorage _storage;
  List<FamilyMember> _members = const [];
  int _unreadable = 0;

  /// Me first, then spouse, then children, then everyone else. Within each
  /// group, in the order they were added.
  List<FamilyMember> get members => _members;

  /// How many saved members couldn't be read.
  int get unreadable => _unreadable;

  Future<void> load() async {
    final loaded = await _storage.load();
    _unreadable = loaded.unreadable;
    _show(loaded.members);
    // Sets alerts for days beyond those set before, and follows the clock
    // if the phone has moved time zone. The app needn't wait for it.
    unawaited(_resyncMedicines());
  }

  Future<void> save(FamilyMember member) async {
    final saved = await _storage.save(member);
    _show([..._members.where((other) => other.id != saved.id), saved]);
  }

  Future<void> delete(FamilyMember member) async {
    // Their reminders would otherwise still go off.
    try {
      await reminders.cancelTagged(medicineTagOf(member));
      final (:sicknesses, unreadable: _) = await _storage.loadSicknesses(
        member,
      );
      for (final sickness in sicknesses) {
        await reminders.cancel(reminderIdFor(sickness.id));
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
    await _storage.delete(member);
    _show(_members.where((other) => other.id != member.id));
    await _resyncMedicines();
  }

  Future<List<TrackerEntry<U>>> loadEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker, {
    Sickness? sickness,
  }) => _storage.loadEntries(member, tracker, sickness: sickness);

  Future<void> saveEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker,
    List<TrackerEntry<U>> entries, {
    Sickness? sickness,
  }) => _storage.saveEntries(member, tracker, entries, sickness: sickness);

  Future<({List<Sickness> sicknesses, int unreadable})> loadSicknesses(
    FamilyMember member,
  ) => _storage.loadSicknesses(member);

  Future<void> addSickness(FamilyMember member, Sickness sickness) =>
      _storage.addSickness(member, sickness);

  Future<void> updateSickness(FamilyMember member, Sickness sickness) =>
      _storage.updateSickness(member, sickness);

  Future<void> deleteSickness(FamilyMember member, Sickness sickness) async {
    await _storage.deleteSickness(member, sickness);
    try {
      await reminders.cancel(reminderIdFor(sickness.id));
    } catch (error, stack) {
      // The sickness is gone either way.
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
    await _resyncMedicines();
  }

  Future<TemperatureReminder?> loadReminder(
    FamilyMember member,
    Sickness sickness,
  ) => _storage.loadReminder(member, sickness);

  /// Saves [reminder] and sets the alert for it, or turns it off when null.
  Future<void> setReminder(
    FamilyMember member,
    Sickness sickness,
    TemperatureReminder? reminder,
  ) async {
    final id = reminderIdFor(sickness.id);
    if (reminder == null) {
      await reminders.cancel(id);
    } else {
      await reminders.schedule(
        id: id,
        at: reminder.next,
        title: 'Temperature check',
        body: "It's time to take ${member.name}'s temperature.",
      );
    }
    await _storage.saveReminder(member, sickness, reminder);
  }

  Future<List<Medicine>> loadMedicines(
    FamilyMember member,
    Sickness sickness,
  ) => _storage.loadMedicines(member, sickness);

  /// Saves [medicine] and sets the member's medicine reminders to match.
  Future<Medicine> saveMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine, {
    String? newPhoto,
  }) async {
    final saved = await _storage.saveMedicine(
      member,
      sickness,
      medicine,
      newPhoto: newPhoto,
    );
    await syncMedicineReminders();
    return saved;
  }

  Future<void> deleteMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) async {
    await _storage.deleteMedicine(member, sickness, medicine);
    await _resyncMedicines();
  }

  /// Tags the medicine alerts of [member], so they can be set again together.
  static String medicineTagOf(FamilyMember member) => 'medicines:${member.id}';

  /// iOS keeps the 64 soonest alerts of an app. Leave room for temperatures;
  /// later ones are set when the app is next opened.
  static const medicineAlertLimit = 56;

  Future<void> _medicineSync = Future.value();

  /// Sets an alert for each day, time and food that someone has medicines
  /// to take, up to the last day of each. One at a time, so two can't mix.
  Future<void> syncMedicineReminders({DateTime? now}) =>
      _medicineSync = _medicineSync
          .catchError((Object _) {})
          .then((_) => _syncMedicines(now ?? DateTime.now()));

  Future<void> _syncMedicines(DateTime now) async {
    final alerts =
        <({String tag, int id, DateTime at, String title, String body})>[];
    final today = DateTime(now.year, now.month, now.day);
    final read = <FamilyMember>[];
    for (final member in _members) {
      final List<Medicine> medicines = [];
      final List<Sickness> sicknesses;
      try {
        (:sicknesses, unreadable: _) = await _storage.loadSicknesses(member);
      } catch (error, stack) {
        // Their alerts set before are left as they are.
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
        continue;
      }
      read.add(member);
      for (final sickness in sicknesses) {
        try {
          medicines.addAll(await _storage.loadMedicines(member, sickness));
        } catch (error, stack) {
          FlutterError.reportError(
            FlutterErrorDetails(exception: error, stack: stack),
          );
        }
      }
      final reminding = [
        for (final medicine in medicines)
          if (medicine.remind && !medicine.finishedBy(now)) medicine,
      ];
      if (reminding.isEmpty) continue;
      // A medicine saved before days were asked is set a week at a time.
      final last = reminding
          .map(
            (medicine) =>
                medicine.lastDay ?? today.add(const Duration(days: 6)),
          )
          .reduce((a, b) => a.isAfter(b) ? a : b);
      for (
        var day = today;
        !day.isAfter(last);
        day = DateTime(day.year, day.month, day.day + 1)
      ) {
        for (final time in DoseTime.values) {
          for (final food in Food.values) {
            final due = [
              for (final medicine in reminding)
                if (medicine.food == food &&
                    medicine.times.contains(time) &&
                    medicine.takenOn(day))
                  medicine,
            ];
            final clock = remindAt(time, food);
            final at = DateTime(
              day.year,
              day.month,
              day.day,
              clock.hour,
              clock.minute,
            );
            if (due.isEmpty || !at.isAfter(now)) continue;
            // Such as "Mucolox (2.5 ml, last day)".
            final names = [
              for (final medicine in due)
                switch ([
                  ?medicine.dose,
                  if (medicine.lastDay == day) 'last day',
                ]) {
                  final notes when notes.isNotEmpty =>
                    '${medicine.name} (${notes.join(', ')})',
                  _ => medicine.name,
                },
            ];
            alerts.add((
              tag: medicineTagOf(member),
              id: reminderIdFor(
                'medicines-${member.id}-${at.toIso8601String()}-${food.name}',
              ),
              at: at,
              title: '${time.label} medicine${names.length > 1 ? 's' : ''}',
              body:
                  'Time for ${member.name} to take ${_listOf(names)}, '
                  '${food.label.toLowerCase()}.',
            ));
          }
        }
      }
    }
    alerts.sort((a, b) => a.at.compareTo(b.at));
    for (final member in read) {
      await reminders.cancelTagged(medicineTagOf(member));
    }
    for (final alert in alerts.take(medicineAlertLimit)) {
      await reminders.schedule(
        id: alert.id,
        at: alert.at,
        title: alert.title,
        body: alert.body,
        tag: alert.tag,
      );
    }
  }

  /// Runs [syncMedicineReminders], reporting rather than throwing.
  Future<void> _resyncMedicines() async {
    try {
      await syncMedicineReminders();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
  }

  static String _listOf(List<String> names) => names.length == 1
      ? names.single
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

  File medicinePhoto(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) => _storage.medicinePhoto(member, sickness, medicine);

  Future<List<Note>> loadNotes(FamilyMember member, Sickness sickness) =>
      _storage.loadNotes(member, sickness);

  Future<void> addNote(
    FamilyMember member,
    Sickness sickness,
    Note note, {
    String? recording,
  }) => _storage.addNote(member, sickness, note, recording: recording);

  Future<void> deleteNote(FamilyMember member, Sickness sickness, Note note) =>
      _storage.deleteNote(member, sickness, note);

  File voiceFile(FamilyMember member, Sickness sickness, Note note) =>
      _storage.voiceFile(member, sickness, note);

  Future<List<File>> loadPhotos(FamilyMember member, Sickness sickness) =>
      _storage.loadPhotos(member, sickness);

  Future<void> addPhotos(
    FamilyMember member,
    Sickness sickness,
    List<String> paths,
    PhotoCategory category,
  ) => _storage.addPhotos(member, sickness, paths, category);

  Future<void> movePhotos(List<File> photos, PhotoCategory category) =>
      _storage.movePhotos(photos, category);

  Future<void> deletePhotos(List<File> photos) => _storage.deletePhotos(photos);

  void _show(Iterable<FamilyMember> members) {
    _members = members.toList()
      ..sort((a, b) {
        final order = a.relationship.listOrder - b.relationship.listOrder;
        return order != 0 ? order : a.addedAt!.compareTo(b.addedAt!);
      });
    notifyListeners();
  }
}
