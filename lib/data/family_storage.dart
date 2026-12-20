import 'dart:io';

import '../family/family_member.dart';
import '../sickness/sickness.dart';
import '../tracker/tracker.dart';

/// Where family members are kept.
abstract interface class FamilyStorage {
  /// Every saved member, and how many couldn't be read.
  Future<({List<FamilyMember> members, int unreadable})> load();

  /// Adds [member], or updates them if they were saved before.
  Future<FamilyMember> save(FamilyMember member);

  Future<void> delete(FamilyMember member);

  /// Everything [tracker] holds for [member], or for one [sickness] of
  /// theirs. Throws when it can't be read.
  Future<List<TrackerEntry<U>>> loadEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker, {
    Sickness? sickness,
  });

  /// Replaces everything [tracker] holds for [member] or [sickness].
  Future<void> saveEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker,
    List<TrackerEntry<U>> entries, {
    Sickness? sickness,
  });

  /// Every sickness saved for [member], and how many couldn't be read.
  Future<({List<Sickness> sicknesses, int unreadable})> loadSicknesses(
    FamilyMember member,
  );

  Future<void> addSickness(FamilyMember member, Sickness sickness);

  /// Deletes [sickness] with everything kept for it.
  Future<void> deleteSickness(FamilyMember member, Sickness sickness);

  /// Every photo of [sickness], newest first.
  Future<List<File>> loadPhotos(FamilyMember member, Sickness sickness);

  /// Moves the photos at [paths] in with the others of [sickness].
  Future<void> addPhotos(
    FamilyMember member,
    Sickness sickness,
    List<String> paths,
  );

  Future<void> deletePhotos(List<File> photos);
}
