import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/family_storage.dart';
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

  Future<void> deleteSickness(FamilyMember member, Sickness sickness) =>
      _storage.deleteSickness(member, sickness);

  Future<List<File>> loadPhotos(FamilyMember member, Sickness sickness) =>
      _storage.loadPhotos(member, sickness);

  Future<void> addPhotos(
    FamilyMember member,
    Sickness sickness,
    List<String> paths,
  ) => _storage.addPhotos(member, sickness, paths);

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
