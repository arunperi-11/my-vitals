import 'dart:io';

import '../family/family_member.dart';
import '../sickness/note.dart';
import '../sickness/photo_category.dart';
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

  /// Saves changes to [sickness]. Everything kept for it stays.
  Future<void> updateSickness(FamilyMember member, Sickness sickness);

  /// Deletes [sickness] with everything kept for it.
  Future<void> deleteSickness(FamilyMember member, Sickness sickness);

  /// Every note of [sickness], oldest first. Throws when they can't be read.
  Future<List<Note>> loadNotes(FamilyMember member, Sickness sickness);

  /// Adds [note]. A voice message comes with the path of its [recording],
  /// which is moved in.
  Future<void> addNote(
    FamilyMember member,
    Sickness sickness,
    Note note, {
    String? recording,
  });

  Future<void> deleteNote(FamilyMember member, Sickness sickness, Note note);

  /// Where the recording of a voice message is.
  File voiceFile(FamilyMember member, Sickness sickness, Note note);

  /// Every photo of [sickness], newest first, of every category.
  Future<List<File>> loadPhotos(FamilyMember member, Sickness sickness);

  /// Moves the photos at [paths] in with the others of [sickness], under
  /// [category].
  Future<void> addPhotos(
    FamilyMember member,
    Sickness sickness,
    List<String> paths,
    PhotoCategory category,
  );

  /// Puts [photos] under [category].
  Future<void> movePhotos(List<File> photos, PhotoCategory category);

  Future<void> deletePhotos(List<File> photos);
}
