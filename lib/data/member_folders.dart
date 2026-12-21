import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../family/family_member.dart';
import '../sickness/medicine.dart';
import '../sickness/note.dart';
import '../sickness/photo_category.dart';
import '../sickness/reminders.dart';
import '../sickness/sickness.dart';
import '../tracker/tracker.dart';
import 'family_storage.dart';

/// Keeps each family member in a folder of their own, named after them, with
/// their profile in `details.json` and a file for each [Tracker].
///
/// Each sickness has a folder inside that, in `Sicknesses`, with its own
/// `details.json`, temperatures, a reminder, notes, `Voice` messages,
/// medicines with their photos in `Medicines`, and `Photos`.
class MemberFolders implements FamilyStorage {
  MemberFolders(this._findRoot);

  static const _detailsFile = 'details.json';

  /// Folders with these names are half-finished work and safe to clear.
  static const _newPrefix = '.new-';
  static const _deletedPrefix = '.deleted-';

  final Future<Directory> Function() _findRoot;

  /// Member id to folder. Looked up on every start, because iOS can move the
  /// app's files when it updates the app.
  final Map<String, Directory> _folders = {};

  /// Member and sickness id to the name of the folder in `Sicknesses`.
  final Map<(String, String), String> _sicknessFolders = {};

  @override
  Future<({List<FamilyMember> members, int unreadable})> load() async {
    final root = await _findRoot();
    await root.create(recursive: true);
    _folders.clear();
    final members = <FamilyMember>[];
    var unreadable = 0;
    await for (final folder in root.list(followLinks: false)) {
      if (folder is! Directory) continue;
      final name = p.basename(folder.path);
      if (name.startsWith(_newPrefix) || name.startsWith(_deletedPrefix)) {
        await folder.delete(recursive: true);
        continue;
      }
      final details = File(p.join(folder.path, _detailsFile));
      if (!await details.exists()) continue; // Not one of ours.
      try {
        final json = jsonDecode(await details.readAsString());
        final member = FamilyMember.fromJson(json as Map<String, Object?>);
        // A folder copied in the Files app would show the person twice.
        if (_folders.containsKey(member.id)) continue;
        _folders[member.id!] = folder;
        members.add(member);
      } catch (_) {
        unreadable++; // Left untouched on disk.
      }
    }
    return (members: members, unreadable: unreadable);
  }

  @override
  Future<FamilyMember> save(FamilyMember member) async {
    final saved = member.withIdentity(
      member.id ?? _newId(),
      member.addedAt ?? DateTime.now(),
    );
    final folder = _folders[saved.id];
    if (folder == null || !await folder.exists()) {
      await _create(saved);
    } else {
      await _writeDetails(folder, saved);
      await _matchName(folder, saved);
    }
    return saved;
  }

  @override
  Future<void> delete(FamilyMember member) async {
    final folder = _folders[member.id];
    if (folder != null && await folder.exists()) {
      // Renaming first means a half-finished delete can't leave a broken
      // member behind.
      final doomed = await folder.rename(
        p.join(folder.parent.path, '$_deletedPrefix${member.id}'),
      );
      await doomed.delete(recursive: true);
    }
    _folders.remove(member.id);
  }

  @override
  Future<List<TrackerEntry<U>>> loadEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker, {
    Sickness? sickness,
  }) => _readList(
    _placeOf(member, sickness),
    tracker.file,
    (json) => TrackerEntry.fromJson(json, tracker.units),
  );

  @override
  Future<void> saveEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker,
    List<TrackerEntry<U>> entries, {
    Sickness? sickness,
  }) => _write(_placeOf(member, sickness), tracker.file, [
    for (final entry in entries) entry.toJson(),
  ]);

  @override
  Future<({List<Sickness> sicknesses, int unreadable})> loadSicknesses(
    FamilyMember member,
  ) async {
    final found = await _findSicknesses(member);
    return await _moveOldSicknesses(member, found.sicknesses)
        ? _findSicknesses(member)
        : found;
  }

  Future<({List<Sickness> sicknesses, int unreadable})> _findSicknesses(
    FamilyMember member,
  ) async {
    final parent = _sicknessesOf(member);
    final sicknesses = <String, Sickness>{};
    var unreadable = 0;
    if (!await parent.exists()) {
      return (sicknesses: <Sickness>[], unreadable: 0);
    }
    await for (final folder in parent.list(followLinks: false)) {
      if (folder is! Directory) continue;
      final name = p.basename(folder.path);
      if (name.startsWith(_newPrefix) || name.startsWith(_deletedPrefix)) {
        await folder.delete(recursive: true);
        continue;
      }
      try {
        final file = File(p.join(folder.path, _detailsFile));
        final json = jsonDecode(await file.readAsString());
        final sickness = Sickness.fromJson(json as Map<String, Object?>);
        if (sicknesses.containsKey(sickness.id)) continue;
        sicknesses[sickness.id] = sickness;
        _sicknessFolders[(member.id!, sickness.id)] = name;
      } catch (_) {
        unreadable++; // Left untouched on disk.
      }
    }
    return (sicknesses: [...sicknesses.values], unreadable: unreadable);
  }

  /// They were first kept together in one file. Gives each its own folder,
  /// and says whether there were any. The file goes only once all are moved.
  Future<bool> _moveOldSicknesses(
    FamilyMember member,
    List<Sickness> moved,
  ) async {
    const name = 'sicknesses.json';
    final file = File(p.join(_folderOf(member).path, name));
    if (!await file.exists()) return false;
    final old = await _readList(_folderOf(member), name, Sickness.fromJson);
    for (final sickness in old) {
      if (moved.any((other) => other.id == sickness.id)) continue;
      await addSickness(member, sickness);
    }
    await file.delete();
    return true;
  }

  @override
  Future<void> addSickness(FamilyMember member, Sickness sickness) async {
    final parent = _sicknessesOf(member);
    final draft = Directory(p.join(parent.path, '$_newPrefix${sickness.id}'));
    await draft.create(recursive: true);
    await _write(draft, _detailsFile, sickness.toJson());
    final folder = await draft.rename(
      await _freePath(parent, _labelOf(sickness)),
    );
    _sicknessFolders[(member.id!, sickness.id)] = p.basename(folder.path);
  }

  static String _labelOf(Sickness sickness) =>
      '${sickness.toJson()['startedOn']} ${sickness.symptoms.join(', ')}';

  @override
  Future<void> updateSickness(FamilyMember member, Sickness sickness) async {
    final folder = _placeOf(member, sickness);
    await _write(folder, _detailsFile, sickness.toJson());
    final named = await _renamedTo(folder, _labelOf(sickness));
    _sicknessFolders[(member.id!, sickness.id)] = p.basename(named.path);
  }

  static const _notesFile = 'notes.json';

  @override
  Future<List<Note>> loadNotes(FamilyMember member, Sickness sickness) =>
      _readList(_placeOf(member, sickness), _notesFile, Note.fromJson);

  @override
  Future<void> addNote(
    FamilyMember member,
    Sickness sickness,
    Note note, {
    String? recording,
  }) async {
    final notes = await loadNotes(member, sickness);
    if (recording != null) {
      final target = voiceFile(member, sickness, note);
      await target.parent.create(recursive: true);
      await _copyIn(File(recording), target);
    }
    await _writeNotes(member, sickness, [...notes, note]);
    // Kept until now, so that saving can be tried again.
    if (recording != null) await _discard(File(recording));
  }

  @override
  Future<void> deleteNote(
    FamilyMember member,
    Sickness sickness,
    Note note,
  ) async {
    final notes = await loadNotes(member, sickness);
    await _writeNotes(member, sickness, [
      ...notes.where((other) => other.id != note.id),
    ]);
    if (note.voice == null) return;
    final voice = voiceFile(member, sickness, note);
    if (await voice.exists()) await voice.delete();
  }

  Future<void> _writeNotes(
    FamilyMember member,
    Sickness sickness,
    List<Note> notes,
  ) => _write(_placeOf(member, sickness), _notesFile, [
    for (final note in notes) note.toJson(),
  ]);

  @override
  File voiceFile(FamilyMember member, Sickness sickness, Note note) =>
      File(p.join(_placeOf(member, sickness).path, 'Voice', note.voice));

  static const _reminderFile = 'reminder.json';

  @override
  Future<TemperatureReminder?> loadReminder(
    FamilyMember member,
    Sickness sickness,
  ) async {
    final file = File(p.join(_placeOf(member, sickness).path, _reminderFile));
    if (!await file.exists()) return null;
    final json = jsonDecode(await file.readAsString());
    return TemperatureReminder.fromJson(json as Map<String, Object?>);
  }

  @override
  Future<void> saveReminder(
    FamilyMember member,
    Sickness sickness,
    TemperatureReminder? reminder,
  ) async {
    final folder = _placeOf(member, sickness);
    if (reminder != null) {
      await folder.create(recursive: true);
      return _write(folder, _reminderFile, reminder.toJson());
    }
    final file = File(p.join(folder.path, _reminderFile));
    if (await file.exists()) await file.delete();
  }

  static const _medicinesFile = 'medicines.json';

  @override
  Future<List<Medicine>> loadMedicines(
    FamilyMember member,
    Sickness sickness,
  ) => _readList(_placeOf(member, sickness), _medicinesFile, Medicine.fromJson);

  @override
  Future<Medicine> saveMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine, {
    String? newPhoto,
  }) async {
    final medicines = await loadMedicines(member, sickness);
    final before = medicines.where((other) => other.id == medicine.id);
    final oldPhoto = before.isEmpty ? null : before.first.photo;
    var saved = medicine;
    if (newPhoto != null) {
      final type = p.extension(newPhoto).toLowerCase();
      final name =
          '${medicine.id}-${DateTime.now().microsecondsSinceEpoch}'
          '${type.isEmpty ? '.jpg' : type}';
      saved = medicine.copyWith(photo: () => name);
      final target = medicinePhoto(member, sickness, saved);
      await target.parent.create(recursive: true);
      await _copyIn(File(newPhoto), target);
    }
    final place = _placeOf(member, sickness);
    await place.create(recursive: true);
    await _write(place, _medicinesFile, [
      for (final other in medicines)
        if (other.id == saved.id) saved.toJson() else other.toJson(),
      if (before.isEmpty) saved.toJson(),
    ]);
    if (newPhoto != null) await _discard(File(newPhoto));
    if (oldPhoto != null && oldPhoto != saved.photo) {
      await _discard(File(p.join(place.path, 'Medicines', oldPhoto)));
    }
    return saved;
  }

  @override
  Future<void> deleteMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) async {
    final medicines = await loadMedicines(member, sickness);
    await _write(_placeOf(member, sickness), _medicinesFile, [
      for (final other in medicines)
        if (other.id != medicine.id) other.toJson(),
    ]);
    if (medicine.photo != null) {
      await _discard(medicinePhoto(member, sickness, medicine));
    }
  }

  @override
  File medicinePhoto(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) => File(
    p.join(_placeOf(member, sickness).path, 'Medicines', medicine.photo),
  );

  @override
  Future<void> deleteSickness(FamilyMember member, Sickness sickness) async {
    final folder = _placeOf(member, sickness);
    if (await folder.exists()) {
      final doomed = await folder.rename(
        p.join(folder.parent.path, '$_deletedPrefix${sickness.id}'),
      );
      await doomed.delete(recursive: true);
    }
    _sicknessFolders.remove((member.id!, sickness.id));
  }

  @override
  Future<List<File>> loadPhotos(FamilyMember member, Sickness sickness) async {
    final folder = _photosOf(member, sickness);
    // Photos added before categories sit in the folder itself.
    final photos = <File>[];
    for (final place in [
      folder,
      for (final category in PhotoCategory.values)
        Directory(p.join(folder.path, category.folder)),
    ]) {
      if (!await place.exists()) continue;
      await for (final file in place.list(followLinks: false)) {
        if (file is File && !file.path.endsWith('.new')) photos.add(file);
      }
    }
    return photos
      ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
  }

  @override
  Future<void> addPhotos(
    FamilyMember member,
    Sickness sickness,
    List<String> paths,
    PhotoCategory category,
  ) async {
    final folder = Directory(
      p.join(_photosOf(member, sickness).path, category.folder),
    );
    await folder.create(recursive: true);
    var at = DateTime.now();
    for (final path in paths) {
      final type = p.extension(path).toLowerCase();
      // Named by the moment added, so sorting by name sorts by time.
      File target() => File(
        p.join(
          folder.path,
          '${at.toIso8601String().replaceAll(RegExp('[:.]'), '-')}'
          '${type.isEmpty ? '.jpg' : type}',
        ),
      );
      while (await target().exists()) {
        at = at.add(const Duration(milliseconds: 1));
      }
      final source = File(path);
      await _copyIn(source, target());
      at = at.add(const Duration(milliseconds: 1));
      await _discard(source);
    }
  }

  /// Copies under another name first, so a crash can't leave half a file.
  Future<void> _copyIn(File source, File target) async {
    final copy = await source.copy('${target.path}.new');
    await copy.rename(target.path);
  }

  /// Removes a temporary file. iOS clears any that are left over.
  Future<void> _discard(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Harmless.
    }
  }

  @override
  Future<void> movePhotos(List<File> photos, PhotoCategory category) async {
    for (final photo in photos) {
      if (PhotoCategory.of(photo) == category) continue;
      final home = PhotoCategory.of(photo) == null
          ? p.dirname(photo.path)
          : p.dirname(p.dirname(photo.path));
      final folder = Directory(p.join(home, category.folder));
      await folder.create(recursive: true);
      // The name keeps its place in time. A clash gets a number added.
      final name = p.basenameWithoutExtension(photo.path);
      final type = p.extension(photo.path);
      var target = File(p.join(folder.path, '$name$type'));
      for (var n = 2; await target.exists(); n++) {
        target = File(p.join(folder.path, '$name-$n$type'));
      }
      await photo.rename(target.path);
    }
  }

  @override
  Future<void> deletePhotos(List<File> photos) async {
    for (final photo in photos) {
      if (await photo.exists()) await photo.delete();
    }
  }

  /// Empty when there is no such file yet.
  Future<List<T>> _readList<T>(
    Directory folder,
    String name,
    T Function(Map<String, Object?> json) parse,
  ) async {
    final file = File(p.join(folder.path, name));
    if (!await file.exists()) return [];
    final json = jsonDecode(await file.readAsString()) as List<Object?>;
    return [for (final item in json) parse(item as Map<String, Object?>)];
  }

  Directory _sicknessesOf(FamilyMember member) =>
      Directory(p.join(_folderOf(member).path, 'Sicknesses'));

  Directory _photosOf(FamilyMember member, Sickness sickness) =>
      Directory(p.join(_placeOf(member, sickness).path, 'Photos'));

  /// The folder of [sickness], or of [member] when there is none.
  Directory _placeOf(FamilyMember member, Sickness? sickness) {
    if (sickness == null) return _folderOf(member);
    final name = _sicknessFolders[(member.id!, sickness.id)];
    if (name == null) throw StateError('No folder for this sickness');
    return Directory(p.join(_sicknessesOf(member).path, name));
  }

  Directory _folderOf(FamilyMember member) =>
      _folders[member.id] ?? (throw StateError('No folder for this member'));

  Future<void> _create(FamilyMember member) async {
    final root = await _findRoot();
    final draft = Directory(p.join(root.path, '$_newPrefix${member.id}'));
    await draft.create(recursive: true);
    await _writeDetails(draft, member);
    _folders[member.id!] = await draft.rename(
      await _freePath(root, member.name),
    );
  }

  Future<void> _writeDetails(Directory folder, FamilyMember member) =>
      _write(folder, _detailsFile, member.toJson());

  /// Writes to a second file and swaps it in, so a crash can't leave a
  /// half-written one.
  Future<void> _write(Directory folder, String name, Object json) async {
    final draft = File(p.join(folder.path, '$name.new'));
    const encoder = JsonEncoder.withIndent('  ');
    await draft.writeAsString(encoder.convert(json), flush: true);
    await draft.rename(p.join(folder.path, name));
  }

  /// Renames the folder after the member's name has changed.
  Future<void> _matchName(Directory folder, FamilyMember member) async =>
      _folders[member.id!] = await _renamedTo(folder, member.name);

  /// [folder] once it is named after [label]. The details are already saved,
  /// so if it can't be renamed it only keeps its old name.
  Future<Directory> _renamedTo(Directory folder, String label) async {
    final wanted = folderNameFor(label);
    final current = p.basename(folder.path);
    final numbered = RegExp('^${RegExp.escape(wanted)}( \\(\\d+\\))?\$');
    if (numbered.hasMatch(current)) return folder;
    try {
      return await folder.rename(await _freePath(folder.parent, label));
    } on FileSystemException {
      return folder;
    }
  }

  Future<String> _freePath(Directory root, String memberName) async {
    final name = folderNameFor(memberName);
    var path = p.join(root.path, name);
    for (var n = 2; await FileSystemEntity.type(path) != _notFound; n++) {
      path = p.join(root.path, '$name ($n)');
    }
    return path;
  }

  static const _notFound = FileSystemEntityType.notFound;

  static String _newId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 8; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}

/// [name] without anything a folder name can't hold.
String folderNameFor(String name) {
  final cleaned = name
      .replaceAll(RegExp(r'[\x00-\x1f\x7f/\\:*?"<>|]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  final short = StringBuffer();
  var bytes = 0;
  for (final rune in cleaned.runes) {
    final character = String.fromCharCode(rune);
    bytes += utf8.encode(character).length;
    if (bytes > 200) break;
    short.write(character);
  }
  return short.isEmpty ? 'Member' : short.toString().trim();
}
