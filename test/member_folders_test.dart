import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swasthya_one/data/member_folders.dart';
import 'package:swasthya_one/data/old_database.dart';
import 'package:swasthya_one/family/family_member.dart';
import 'package:swasthya_one/family/family_store.dart';
import 'package:swasthya_one/sickness/known_symptoms.dart';
import 'package:swasthya_one/sickness/medicine.dart';
import 'package:swasthya_one/sickness/note.dart';
import 'package:swasthya_one/sickness/photo_category.dart';
import 'package:swasthya_one/sickness/reminders.dart';
import 'package:swasthya_one/sickness/sickness.dart';
import 'package:swasthya_one/tracker/tracker.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory root;
  MemberFolders open() => MemberFolders(() async => root);
  List<String> folders() =>
      [for (final entry in root.listSync()) p.basename(entry.path)]..sort();

  setUp(() async {
    root = await Directory.systemTemp.createTemp('swasthya_one_test');
  });
  tearDown(() => root.delete(recursive: true));

  FamilyMember person(
    String name, [
    Relationship relationship = Relationship.other,
  ]) => FamilyMember(name: name, relationship: relationship);

  test('every detail is in the member folder after a restart', () async {
    final saved = await open().save(
      FamilyMember(
        name: "Zoë O'Neil",
        relationship: Relationship.daughter,
        dateOfBirth: DateTime(2020, 2, 29),
        bloodGroup: BloodGroup.abNegative,
        height: (41.5, HeightUnit.inch),
        weight: (18.2, WeightUnit.kg),
        conditions: const ['Asthma', 'Peanut allergy'],
        allergies: const ['Dust', 'Latex'],
      ),
    );
    expect(folders(), ["Zoë O'Neil"]);

    final loaded = await open().load();
    expect(loaded.unreadable, 0);
    expect(loaded.members.single.toJson(), saved.toJson());
    expect(loaded.members.single.height, (41.5, HeightUnit.inch));
    expect(loaded.members.single.conditions, ['Asthma', 'Peanut allergy']);
    expect(loaded.members.single.allergies, ['Dust', 'Latex']);
  });

  test('people with the same name get separate folders', () async {
    final storage = open();
    await storage.save(person('Sam'));
    await storage.save(person('Sam'));
    expect(folders(), ['Sam', 'Sam (2)']);
    expect((await open().load()).members, hasLength(2));
  });

  test('editing keeps other files and renames the folder', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    File(p.join(root.path, 'Sam', 'scan.pdf')).writeAsStringSync('x');

    await storage.save(
      FamilyMember(
        id: sam.id,
        addedAt: sam.addedAt,
        name: 'Samuel',
        relationship: Relationship.son,
      ),
    );
    expect(folders(), ['Samuel']);
    expect(File(p.join(root.path, 'Samuel', 'scan.pdf')).existsSync(), isTrue);
    expect((await open().load()).members.single.relationship, Relationship.son);
  });

  test('weights stay in the folder through edits and restarts', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    expect(await storage.loadEntries(sam, weightTracker), isEmpty);
    final at = DateTime(2026, 12, 20, 22, 31, 5);
    await storage.saveEntries(sam, weightTracker, [
      TrackerEntry(at: at, value: 154.3, unit: WeightUnit.lb),
    ]);
    await storage.save(
      FamilyMember(
        id: sam.id,
        addedAt: sam.addedAt,
        name: 'Samuel',
        relationship: Relationship.son,
      ),
    );
    expect(
      File(p.join(root.path, 'Samuel', 'weights.json')).existsSync(),
      true,
    );

    final reopened = open();
    final loaded = (await reopened.load()).members.single;
    final entry = (await reopened.loadEntries(loaded, weightTracker)).single;
    expect((entry.at, entry.value, entry.unit), (at, 154.3, WeightUnit.lb));

    await reopened.saveEntries(loaded, heightTracker, [
      TrackerEntry(at: at, value: 68, unit: HeightUnit.inch),
    ]);
    final height = (await reopened.loadEntries(loaded, heightTracker)).single;
    expect((height.value, height.unit), (68, HeightUnit.inch));
    expect(await reopened.loadEntries(loaded, weightTracker), hasLength(1));

    final file = File(p.join(root.path, 'Samuel', 'weights.json'))
      ..writeAsStringSync('[{');
    await expectLater(
      reopened.loadEntries(loaded, weightTracker),
      throwsFormatException,
    );
    expect(file.readAsStringSync(), '[{');
  });

  /// Storage opened again, as on the next start.
  Future<MemberFolders> reopen() async {
    final storage = open();
    for (final member in (await storage.load()).members) {
      await storage.loadSicknesses(member);
    }
    return storage;
  }

  Sickness sick(List<String> symptoms) =>
      Sickness.create(symptoms: symptoms, startedOn: DateTime(2026, 2, 28));

  test('each sickness has a folder with everything about it', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    expect((await storage.loadSicknesses(sam)).sicknesses, isEmpty);
    final fever = sick(['Fever', 'Sore throat']);
    await storage.addSickness(sam, fever);
    final cough = sick(['Cough']);
    await storage.addSickness(sam, cough);

    final at = DateTime(2026, 2, 28, 9);
    await storage.saveEntries(sam, temperatureTracker, [
      TrackerEntry(at: at, value: 38.5, unit: TemperatureUnit.celsius),
    ], sickness: fever);
    final shots = [
      for (final name in ['one.JPG', 'two.png'])
        File(p.join(root.path, name))..writeAsStringSync(name),
    ];
    await storage.addPhotos(sam, fever, [
      for (final s in shots) s.path,
    ], PhotoCategory.bills);
    expect(shots.any((shot) => shot.existsSync()), isFalse);

    // All of it survives a new member name and a restart.
    await storage.save(
      FamilyMember(
        id: sam.id,
        addedAt: sam.addedAt,
        name: 'Samuel',
        relationship: Relationship.son,
      ),
    );
    final home = p.join(root.path, 'Samuel', 'Sicknesses');
    final folder = p.join(home, '2026-02-28 Fever, Sore throat');
    expect(File(p.join(folder, 'details.json')).existsSync(), isTrue);
    expect(File(p.join(folder, 'temperatures.json')).existsSync(), isTrue);

    final reopened = open();
    final member = (await reopened.load()).members.single;
    final loaded = await reopened.loadSicknesses(member);
    expect(loaded.unreadable, 0);
    expect(
      loaded.sicknesses.map((s) => s.toJson()),
      unorderedEquals([fever.toJson(), cough.toJson()]),
    );
    final entries = await reopened.loadEntries(
      member,
      temperatureTracker,
      sickness: fever,
    );
    expect(entries.single.value, 38.5);
    expect(
      await reopened.loadEntries(member, temperatureTracker, sickness: cough),
      isEmpty,
    );
    final photos = await reopened.loadPhotos(member, fever);
    expect(photos.map((f) => f.readAsStringSync()), ['two.png', 'one.JPG']);
    expect(
      photos.every(
        (f) => p.isWithin(p.join(folder, 'Photos', 'Bills'), f.path),
      ),
      isTrue,
    );
    expect(await reopened.loadPhotos(member, cough), isEmpty);

    await reopened.deletePhotos([photos.first]);
    expect(await reopened.loadPhotos(member, fever), hasLength(1));
    await reopened.deleteSickness(member, fever);
    expect(Directory(folder).existsSync(), isFalse);
    expect((await reopened.loadSicknesses(member)).sicknesses, hasLength(1));
  });

  test('photos are kept by category, and can be moved', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final cough = sick(['Cough']);
    await storage.addSickness(sam, cough);
    final photos = p.join(
      root.path,
      'Sam',
      'Sicknesses',
      '2026-02-28 Cough',
      'Photos',
    );
    // One added before there were categories.
    final old = File(p.join(photos, '2026-01-01T09-00-00-000.jpg'))
      ..createSync(recursive: true)
      ..writeAsStringSync('old');
    final shot = File(p.join(root.path, 'a.jpg'))..writeAsStringSync('new');
    await storage.addPhotos(sam, cough, [shot.path], PhotoCategory.evidence);

    var loaded = await storage.loadPhotos(sam, cough);
    expect(loaded.map((f) => f.readAsStringSync()), ['new', 'old']);
    expect(loaded.map(PhotoCategory.of), [PhotoCategory.evidence, null]);

    // A photo of the same name already there isn't written over.
    File(p.join(photos, 'Bills', p.basename(old.path)))
      ..createSync(recursive: true)
      ..writeAsStringSync('bill');
    await storage.movePhotos(loaded, PhotoCategory.bills);
    loaded = await storage.loadPhotos(sam, cough);
    expect(loaded.map(PhotoCategory.of).toSet(), {PhotoCategory.bills});
    expect(loaded.map((f) => f.readAsStringSync()).toList()..sort(), [
      'bill',
      'new',
      'old',
    ]);
    expect(Directory(p.join(photos, 'Evidence')).listSync(), isEmpty);
    expect(old.existsSync(), isFalse);
  });

  test('a reminder is kept, and removed when turned off', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final fever = sick(['Fever']);
    await storage.addSickness(sam, fever);
    expect(await storage.loadReminder(sam, fever), isNull);
    final reminder = TemperatureReminder(
      everyHours: 4,
      next: DateTime(2026, 3, 1, 18, 30),
    );
    await storage.saveReminder(sam, fever, reminder);
    final loaded = await (await reopen()).loadReminder(sam, fever);
    expect(loaded!.toJson(), reminder.toJson());
    await storage.saveReminder(sam, fever, null);
    expect(await storage.loadReminder(sam, fever), isNull);
  });

  test('the next temperature is due after the latest one', () {
    final now = DateTime(2026, 3, 1, 12);
    DateTime next(DateTime? latest) =>
        TemperatureReminder.after(4, latest: latest, now: now).next;
    expect(next(null), DateTime(2026, 3, 1, 16));
    expect(next(DateTime(2026, 3, 1, 11)), DateTime(2026, 3, 1, 15));
    // Already overdue: from now, rather than at once.
    expect(next(DateTime(2026, 3, 1, 6)), DateTime(2026, 3, 1, 16));
  });

  test('reminder numbers stay the same and differ', () {
    expect(reminderIdFor('mj3k9a1'), reminderIdFor('mj3k9a1'));
    expect(reminderIdFor('mj3k9a1'), isNot(reminderIdFor('mj3k9a2')));
    expect(reminderIdFor('x' * 200), inInclusiveRange(0, 0x7fffffff));
  });

  test('a medicine keeps whether it reminds', () {
    final syrup = Medicine.create(
      name: 'Syrup',
      times: [DoseTime.morning],
      food: Food.after,
    );
    expect(syrup.remind, isTrue);
    final quiet = syrup.copyWith(remind: false);
    expect(Medicine.fromJson(quiet.toJson()).remind, isFalse);
    expect(Medicine.fromJson(syrup.toJson()).remind, isTrue);
    final course = syrup.copyWith(days: 3);
    expect(Medicine.fromJson(course.toJson()).days, 3);
    expect(syrup.days, isNull);
    // How much each time; none for medicines saved before it was asked.
    expect(syrup.dose, isNull);
    final dosed = syrup.copyWith(dose: () => '2.5 ml');
    expect(Medicine.fromJson(dosed.toJson()).dose, '2.5 ml');
    expect(dosed.howToTake, '2.5 ml · ${syrup.food.label}');
    expect(dosed.copyWith(dose: () => null).dose, isNull);
    expect(syrup.howToTake, syrup.food.label);
    // Saved by v1.4, before reminders.
    expect(Medicine.fromJson(syrup.toJson()..remove('remind')).remind, isFalse);
  });

  test('a medicine is taken for its days', () {
    final syrup = Medicine(
      id: 's',
      name: 'Syrup',
      times: [DoseTime.night],
      food: Food.after,
      addedAt: DateTime(2026, 3, 28, 22),
      days: 3,
    );
    expect(syrup.startedOn, DateTime(2026, 3, 28));
    expect(syrup.lastDay, DateTime(2026, 3, 30));
    expect(syrup.takenOn(DateTime(2026, 3, 27, 23)), isFalse);
    expect(syrup.takenOn(DateTime(2026, 3, 30, 23)), isTrue);
    expect(syrup.takenOn(DateTime(2026, 3, 31)), isFalse);
    expect(syrup.finishedBy(DateTime(2026, 3, 30, 23, 59)), isFalse);
    expect(syrup.finishedBy(DateTime(2026, 3, 31)), isTrue);
    expect(syrup.dayOf(DateTime(2026, 3, 30, 12)), 3);
    expect(syrup.copyWith(days: 1).lastDay, DateTime(2026, 3, 28));
  });

  test('medicines are kept with their photos', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final cough = sick(['Cough']);
    await storage.addSickness(sam, cough);
    expect(await storage.loadMedicines(sam, cough), isEmpty);

    final shot = File(p.join(root.path, 'strip.JPG'))..writeAsStringSync('1');
    final syrup = await storage.saveMedicine(
      sam,
      cough,
      Medicine.create(
        name: 'Syrup',
        times: [DoseTime.morning, DoseTime.night],
        food: Food.after,
      ),
      newPhoto: shot.path,
    );
    expect(shot.existsSync(), isFalse);
    final first = storage.medicinePhoto(sam, cough, syrup);
    expect(first.readAsStringSync(), '1');
    expect(p.extension(first.path), '.jpg');
    final tablet = await storage.saveMedicine(
      sam,
      cough,
      Medicine.create(
        name: 'Tablet',
        times: [DoseTime.night],
        food: Food.before,
      ),
    );

    // A new photo replaces the old one.
    final again = File(p.join(root.path, 'b.png'))..writeAsStringSync('2');
    final changed = await storage.saveMedicine(
      sam,
      cough,
      syrup.copyWith(food: Food.before),
      newPhoto: again.path,
    );
    expect(first.existsSync(), isFalse);
    final loaded = await (await reopen()).loadMedicines(sam, cough);
    expect(loaded.map((m) => m.toJson()), [changed.toJson(), tablet.toJson()]);
    expect(storage.medicinePhoto(sam, cough, changed).readAsStringSync(), '2');

    // So does having none.
    await storage.saveMedicine(sam, cough, changed.copyWith(photo: () => null));
    expect(storage.medicinePhoto(sam, cough, changed).existsSync(), isFalse);
    await storage.deleteMedicine(sam, cough, tablet);
    expect((await storage.loadMedicines(sam, cough)).single.name, 'Syrup');
  });

  test('editing a sickness keeps everything kept for it', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final cough = sick(['Cough']);
    await storage.addSickness(sam, cough);
    final photo = File(p.join(root.path, 'a.jpg'))..writeAsStringSync('photo');
    await storage.addPhotos(sam, cough, [photo.path], PhotoCategory.evidence);
    final typed = Note.typed('Rest, and "fluids"\nTwice');
    await storage.addNote(sam, cough, typed);

    final edited = cough.edited(
      symptoms: ['Cough', 'Fever'],
      startedOn: DateTime(2026, 2, 27),
    );
    await storage.updateSickness(sam, edited);
    await storage.updateSickness(sam, edited);
    final home = Directory(p.join(root.path, 'Sam', 'Sicknesses'));
    expect(home.listSync().map((f) => p.basename(f.path)), [
      '2026-02-27 Cough, Fever',
    ]);

    final reopened = open();
    final member = (await reopened.load()).members.single;
    final loaded = (await reopened.loadSicknesses(member)).sicknesses.single;
    expect(loaded.toJson(), edited.toJson());
    expect(loaded.id, cough.id);
    expect(await reopened.loadPhotos(member, loaded), hasLength(1));
    final note = (await reopened.loadNotes(member, loaded)).single;
    expect(note.toJson(), typed.toJson());
  });

  test('voice messages are moved in, and deleted with their file', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final cough = sick(['Cough']);
    await storage.addSickness(sam, cough);
    expect(await storage.loadNotes(sam, cough), isEmpty);
    final recording = File(p.join(root.path, 'tmp.m4a'))
      ..writeAsStringSync('sound');
    final spoken = Note.spoken(const Duration(milliseconds: 4200));
    await storage.addNote(sam, cough, spoken, recording: recording.path);
    expect(recording.existsSync(), isFalse);

    final note = (await storage.loadNotes(sam, cough)).single;
    expect(note.length, const Duration(milliseconds: 4200));
    final voice = storage.voiceFile(sam, cough, note);
    expect(voice.readAsStringSync(), 'sound');
    await storage.deleteNote(sam, cough, note);
    expect(voice.existsSync(), isFalse);
    expect(await storage.loadNotes(sam, cough), isEmpty);
  });

  test('notes that cannot be read are never written over', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final cough = sick(['Cough']);
    await storage.addSickness(sam, cough);
    await storage.addNote(sam, cough, Note.typed('One'));
    final file = root
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((f) => p.basename(f.path) == 'notes.json');
    file.writeAsStringSync('[{');
    final recording = File(p.join(root.path, 'tmp.m4a'))..createSync();
    await expectLater(
      storage.addNote(
        sam,
        cough,
        Note.spoken(Duration.zero),
        recording: recording.path,
      ),
      throwsFormatException,
    );
    expect(file.readAsStringSync(), '[{');
    expect(recording.existsSync(), isTrue);
  });

  test('sicknesses saved before they had folders are moved', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    final old = [
      sick(['Cough']),
      sick(['Rash / itch']),
    ];
    // The same id can't be given twice, as both are made within a moment.
    final json = [
      {...old[0].toJson(), 'id': 'a'},
      {...old[1].toJson(), 'id': 'b'},
    ];
    final file = File(p.join(root.path, 'Sam', 'sicknesses.json'))
      ..writeAsStringSync(jsonEncode(json));
    // As if an earlier move stopped after the first one.
    await storage.addSickness(sam, Sickness.fromJson(json[0]));

    for (var i = 0; i < 2; i++) {
      final loaded = await storage.loadSicknesses(sam);
      expect(loaded.sicknesses.map((s) => s.toJson()), unorderedEquals(json));
      expect(file.existsSync(), isFalse);
    }
  });

  test('a damaged sickness is counted and left alone', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    await storage.addSickness(sam, sick(['Cough']));
    final damaged = File(
      p.join(root.path, 'Sam', 'Sicknesses', 'Other', 'details.json'),
    )..createSync(recursive: true);
    final loaded = await storage.loadSicknesses(sam);
    expect(loaded.sicknesses, hasLength(1));
    expect(loaded.unreadable, 1);
    expect(damaged.existsSync(), isTrue);

    // An old list that can't be read must stay too.
    final list = File(p.join(root.path, 'Sam', 'sicknesses.json'))
      ..writeAsStringSync('[{');
    await expectLater(storage.loadSicknesses(sam), throwsFormatException);
    expect(list.readAsStringSync(), '[{');
  });

  test('symptoms that point to a fever', () {
    for (final symptom in [
      'Fever', 'high fever', 'FEVERISH', 'Chills', 'High temperature', //
      'Dengue', 'flu', 'Covid-19', 'Typhoid',
    ]) {
      expect(sick(['Cough', symptom]).hasFever, isTrue, reason: symptom);
    }
    for (final symptom in [
      'Cough', 'Hay fever', 'No fever', 'Fluid in ear', 'Temple pain', //
    ]) {
      expect(sick([symptom]).hasFever, isFalse, reason: symptom);
    }
    // Of the listed symptoms, only fever brings the temperature tracker.
    for (final symptom in knownSymptoms) {
      final fever = symptom.name == 'Fever or chills';
      expect(sick([symptom.name]).hasFever, fever, reason: symptom.name);
    }
  });

  test('temperatures convert both ways', () {
    const c = TemperatureUnit.celsius;
    const f = TemperatureUnit.fahrenheit;
    expect(c.convert(37, f), closeTo(98.6, 1e-9));
    expect(f.convert(104, c), closeTo(40, 1e-9));
  });

  test('exact age', () {
    final kid = FamilyMember(
      name: 'A',
      relationship: Relationship.son,
      dateOfBirth: DateTime(2025, 11, 11),
    );
    expect(kid.exactAgeOn(DateTime(2026, 12, 20)), '1y 1m');
    expect(kid.exactAgeOn(DateTime(2026, 11, 10)), '11m');
    expect(kid.exactAgeOn(DateTime(2025, 11, 1)), isNull);
    expect(person('B').exactAgeOn(DateTime(2026)), isNull);
  });

  test('deleting removes only that folder', () async {
    final storage = open();
    final sam = await storage.save(person('Sam'));
    await storage.save(person('Lee'));
    await storage.delete(sam);
    expect(folders(), ['Lee']);
  });

  test('a damaged folder is counted and left alone', () async {
    await open().save(person('Lee'));
    Directory(p.join(root.path, 'Sam')).createSync();
    final damaged = File(p.join(root.path, 'Sam', 'details.json'))
      ..writeAsStringSync('{"name": ');
    Directory(p.join(root.path, 'Unrelated')).createSync();
    Directory(p.join(root.path, '.new-123')).createSync();

    final loaded = await open().load();
    expect(loaded.members.single.name, 'Lee');
    expect(loaded.unreadable, 1);
    expect(damaged.existsSync(), isTrue);
    expect(folders(), ['Lee', 'Sam', 'Unrelated']);
  });

  test('folder names are always safe', () {
    expect(folderNameFor('A/B: C'), 'A B C');
    expect(folderNameFor('../../etc'), 'etc');
    expect(folderNameFor('...'), 'Member');
    expect(folderNameFor('.new-1'), 'new-1');
    expect(folderNameFor('அ' * 60).length, lessThanOrEqualTo(60));
  });

  test('the list is me, spouse, children, then everyone else', () async {
    final store = FamilyStore(open());
    for (final relationship in [
      Relationship.mother,
      Relationship.daughter,
      Relationship.father,
      Relationship.spouse,
      Relationship.son,
      Relationship.self,
    ]) {
      await store.save(person(relationship.label, relationship));
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    const expected = ['Me', 'Spouse', 'Daughter', 'Son', 'Mother', 'Father'];
    expect(store.members.map((m) => m.name), expected);

    final reopened = FamilyStore(open());
    await reopened.load();
    expect(reopened.members.map((m) => m.name), expected);
  });

  for (final version in [1, 2]) {
    test('members move over from database version $version', () async {
      sqfliteFfiInit();
      final factory = databaseFactoryFfi;
      final path = p.join(root.path, 'my_vitals.db');
      final db = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: (db, _) => db.execute(
            'CREATE TABLE family_members (id INTEGER PRIMARY KEY '
            'AUTOINCREMENT, name TEXT NOT NULL, relationship TEXT NOT NULL, '
            'date_of_birth TEXT${version == 2 ? ', blood_group TEXT' : ''})',
          ),
        ),
      );
      for (final name in ['Sam', 'Lee']) {
        await db.insert('family_members', {
          'name': name,
          'relationship': 'mother',
          'date_of_birth': '1962-03-09',
          if (version == 2) 'blood_group': 'oNegative',
        });
      }
      await db.close();

      // As if an earlier move stopped after the first person.
      await open().save(
        FamilyMember(
          id: 'db-1',
          addedAt: DateTime.utc(2026),
          name: 'Sam',
          relationship: Relationship.mother,
          dateOfBirth: DateTime(1962, 3, 9),
        ),
      );
      await moveOutOfOldDatabase(open(), factory: factory, path: path);
      await moveOutOfOldDatabase(open(), factory: factory, path: path);

      expect(folders(), ['Lee', 'Sam']);
      final store = FamilyStore(open());
      await store.load();
      expect(store.members.map((m) => m.name), ['Sam', 'Lee']);
      expect(store.members.last.dateOfBirth, DateTime(1962, 3, 9));
      expect(
        store.members.last.bloodGroup,
        version == 2 ? BloodGroup.oNegative : null,
      );
    });
  }

  test('age and initials', () {
    String? age(DateTime born) => FamilyMember(
      name: 'A',
      relationship: Relationship.other,
      dateOfBirth: born,
    ).ageOn(DateTime(2026, 12, 20));
    expect(age(DateTime(1990, 12, 20)), '36 years');
    expect(age(DateTime(1990, 12, 21)), '35 years');
    expect(age(DateTime(2026, 11, 20)), '1 month');
    expect(age(DateTime(2025, 1, 1)), '23 months');
    expect(age(DateTime(2026, 12, 10)), 'Under 1 month');
    expect(person('sam').initials, 'S');
    expect(person('Mary  Ann Lee').initials, 'ML');
  });
}
