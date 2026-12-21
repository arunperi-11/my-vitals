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
  }

  Future<void> save(FamilyMember member) async {
    final saved = await _storage.save(member);
    _show([..._members.where((other) => other.id != saved.id), saved]);
  }

  Future<void> delete(FamilyMember member) async {
    // Their reminders would otherwise still go off.
    try {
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

  Future<Medicine> saveMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine, {
    String? newPhoto,
  }) => _storage.saveMedicine(member, sickness, medicine, newPhoto: newPhoto);

  Future<void> deleteMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) => _storage.deleteMedicine(member, sickness, medicine);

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
