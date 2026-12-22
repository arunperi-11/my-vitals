import 'dart:async';
import 'dart:io';

import 'package:swasthya_one/sickness/prescription_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swasthya_one/app_version.dart';
import 'package:swasthya_one/data/family_storage.dart';
import 'package:swasthya_one/family/conditions_field.dart';
import 'package:swasthya_one/family/detailed_member_view.dart';
import 'package:swasthya_one/family/family_member.dart';
import 'package:swasthya_one/family/family_screen.dart';
import 'package:swasthya_one/family/family_store.dart';
import 'package:swasthya_one/family/form_parts.dart';
import 'package:swasthya_one/family/measurement_field.dart';
import 'package:swasthya_one/family/member_avatar.dart';
import 'package:swasthya_one/family/member_form_screen.dart';
import 'package:swasthya_one/family/typed_list.dart';
import 'package:swasthya_one/sickness/known_symptoms.dart';
import 'package:swasthya_one/sickness/medicine.dart';
import 'package:swasthya_one/sickness/note.dart';
import 'package:swasthya_one/sickness/photo_category.dart';
import 'package:swasthya_one/sickness/photo_viewer.dart';
import 'package:swasthya_one/sickness/reminders.dart';
import 'package:swasthya_one/sickness/schedule_share.dart';
import 'package:swasthya_one/sickness/sickness.dart';
import 'package:swasthya_one/sickness/sickness_details_screen.dart';
import 'package:swasthya_one/sickness/voice.dart';
import 'package:swasthya_one/theme/app_background.dart';
import 'package:swasthya_one/theme/app_theme.dart';
import 'package:swasthya_one/tracker/when_field.dart';
import 'package:swasthya_one/tracker/tracker.dart';
import 'package:swasthya_one/tracker/tracker_chart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

class FakeStorage implements FamilyStorage {
  FakeStorage([List<FamilyMember> members = const []]) {
    for (final member in members) {
      _put(member);
    }
  }

  final List<FamilyMember> saved = [];
  int unreadable = 0;
  bool failing = false;
  int _count = 0;
  final Map<String, List<TrackerEntry>> weights = {};
  final Map<String, List<TrackerEntry>> heights = {};
  bool weightsUnreadable = false;
  final Map<String, List<Sickness>> sicknesses = {};
  bool sicknessesUnreadable = false;
  final Map<String, List<TrackerEntry>> temperatures = {};
  final Map<String, List<TrackerEntry>> pressures = {};
  final Map<String, List<TrackerEntry>> sugars = {};
  final Map<String, List<String>> photos = {};
  final Map<String, List<Note>> notes = {};
  final recordings = <String>[];
  final Map<String, TemperatureReminder> reminders = {};
  final Map<String, List<Medicine>> medicines = {};

  /// Medicine photo names moved in, and the paths they came from.
  final Map<String, String> medicinePhotos = {};

  FamilyMember _put(FamilyMember member) {
    final n = ++_count;
    final stored = member.withIdentity(
      member.id ?? '$n',
      member.addedAt ?? DateTime.utc(2026).add(Duration(days: n)),
    );
    final at = saved.indexWhere((other) => other.id == stored.id);
    at < 0 ? saved.add(stored) : saved[at] = stored;
    return stored;
  }

  @override
  Future<({List<FamilyMember> members, int unreadable})> load() async =>
      (members: [...saved], unreadable: unreadable);

  @override
  Future<FamilyMember> save(FamilyMember member) async {
    if (failing) throw StateError('disk full');
    return _put(member);
  }

  @override
  Future<void> delete(FamilyMember member) async {
    if (failing) throw StateError('disk error');
    saved.removeWhere((other) => other.id == member.id);
  }

  /// Where entries are kept, and under which id.
  (Map<String, List<TrackerEntry>>, String) _held(
    FamilyMember member,
    Tracker tracker,
    Sickness? sickness,
  ) => switch (tracker.file) {
    'weights.json' => (weights, member.id!),
    'heights.json' => (heights, member.id!),
    'blood_pressure.json' => (pressures, member.id!),
    'blood_sugar.json' => (sugars, member.id!),
    _ => (temperatures, sickness!.id),
  };

  @override
  Future<List<TrackerEntry<U>>> loadEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker, {
    Sickness? sickness,
  }) async {
    if (weightsUnreadable && tracker.noun == 'weight') {
      throw const FormatException('damaged');
    }
    final (entries, id) = _held(member, tracker, sickness);
    return [...?entries[id]?.cast<TrackerEntry<U>>()];
  }

  @override
  Future<void> saveEntries<U extends Enum>(
    FamilyMember member,
    Tracker<U> tracker,
    List<TrackerEntry<U>> entries, {
    Sickness? sickness,
  }) async {
    if (failing) throw StateError('disk full');
    final (held, id) = _held(member, tracker, sickness);
    held[id] = [...entries];
  }

  @override
  Future<({List<Sickness> sicknesses, int unreadable})> loadSicknesses(
    FamilyMember member,
  ) async {
    if (sicknessesUnreadable) throw const FormatException('damaged');
    return (sicknesses: [...?sicknesses[member.id]], unreadable: unreadable);
  }

  @override
  Future<void> addSickness(FamilyMember member, Sickness sickness) async {
    if (failing) throw StateError('disk full');
    sicknesses.putIfAbsent(member.id!, () => []).add(sickness);
  }

  @override
  Future<void> updateSickness(FamilyMember member, Sickness sickness) async {
    if (failing) throw StateError('disk full');
    final held = sicknesses[member.id]!;
    held[held.indexWhere((other) => other.id == sickness.id)] = sickness;
  }

  @override
  Future<List<Note>> loadNotes(FamilyMember member, Sickness sickness) async =>
      [...?notes[sickness.id]];

  @override
  Future<void> addNote(
    FamilyMember member,
    Sickness sickness,
    Note note, {
    String? recording,
  }) async {
    if (failing) throw StateError('disk full');
    notes.putIfAbsent(sickness.id, () => []).add(note);
    if (recording != null) recordings.add(recording);
  }

  @override
  Future<void> deleteNote(
    FamilyMember member,
    Sickness sickness,
    Note note,
  ) async {
    if (failing) throw StateError('disk error');
    notes[sickness.id]!.removeWhere((other) => other.id == note.id);
  }

  @override
  File voiceFile(FamilyMember member, Sickness sickness, Note note) =>
      File('/none/${note.voice}');

  @override
  Future<TemperatureReminder?> loadReminder(
    FamilyMember member,
    Sickness sickness,
  ) async => reminders[sickness.id];

  @override
  Future<void> saveReminder(
    FamilyMember member,
    Sickness sickness,
    TemperatureReminder? reminder,
  ) async {
    if (failing) throw StateError('disk full');
    reminder == null
        ? reminders.remove(sickness.id)
        : reminders[sickness.id] = reminder;
  }

  @override
  Future<List<Medicine>> loadMedicines(
    FamilyMember member,
    Sickness sickness,
  ) async => [...?medicines[sickness.id]];

  @override
  Future<Medicine> saveMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine, {
    String? newPhoto,
  }) async {
    if (failing) throw StateError('disk full');
    var saved = medicine;
    if (newPhoto != null) {
      final name = '${medicine.id}-${medicinePhotos.length}.jpg';
      medicinePhotos[name] = newPhoto;
      saved = medicine.copyWith(photo: () => name);
    }
    final held = medicines.putIfAbsent(sickness.id, () => []);
    final at = held.indexWhere((other) => other.id == saved.id);
    at < 0 ? held.add(saved) : held[at] = saved;
    return saved;
  }

  @override
  Future<void> deleteMedicine(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) async {
    if (failing) throw StateError('disk error');
    medicines[sickness.id]!.removeWhere((other) => other.id == medicine.id);
  }

  @override
  File medicinePhoto(
    FamilyMember member,
    Sickness sickness,
    Medicine medicine,
  ) => File('/none/Medicines/${medicine.photo}');

  @override
  Future<void> deleteSickness(FamilyMember member, Sickness sickness) async {
    if (failing) throw StateError('disk error');
    sicknesses[member.id]!.removeWhere((other) => other.id == sickness.id);
  }

  @override
  Future<List<File>> loadPhotos(FamilyMember member, Sickness sickness) async =>
      [for (final path in photos[sickness.id] ?? <String>[]) File(path)];

  @override
  Future<void> addPhotos(
    FamilyMember member,
    Sickness sickness,
    List<String> paths,
    PhotoCategory category,
  ) async {
    if (failing) throw StateError('disk full');
    photos.putIfAbsent(sickness.id, () => []).insertAll(0, [
      for (final path in paths) '/none/${category.folder}/${p.basename(path)}',
    ]);
  }

  @override
  Future<void> movePhotos(List<File> photos, PhotoCategory category) async {
    if (failing) throw StateError('disk error');
    for (final held in this.photos.values) {
      for (final (index, path) in held.indexed) {
        if (photos.any((photo) => photo.path == path)) {
          held[index] = '/none/${category.folder}/${p.basename(path)}';
        }
      }
    }
  }

  @override
  Future<void> deletePhotos(List<File> photos) async {
    for (final held in this.photos.values) {
      held.removeWhere((path) => photos.any((photo) => photo.path == path));
    }
  }
}

typedef Alert = ({DateTime at, String title, String body, String? tag});

class FakeReminders implements Reminders {
  bool allowed = true;
  final scheduled = <int, Alert>{};
  final cancelled = <int>[];
  final cancelledTags = <String>[];
  var asked = 0;

  @override
  Future<bool> allow() async {
    asked++;
    return allowed;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    String? tag,
  }) async => scheduled[id] = (at: at, title: title, body: body, tag: tag);

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    cancelled.add(id);
  }

  @override
  Future<void> cancelTagged(String tag) async {
    scheduled.removeWhere((_, alert) => alert.tag == tag);
    cancelledTags.add(tag);
  }

  /// Medicine alerts, soonest first.
  List<Alert> get medicines => [
    for (final alert in scheduled.values)
      if (alert.tag?.startsWith('medicines:') ?? false) alert,
  ]..sort((a, b) => a.at.compareTo(b.at));
}

class FakePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  List<String> next = [];
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    return next.isEmpty ? null : XFile(next.first);
  }

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async {
    sources.add(ImageSource.gallery);
    return [for (final path in next) XFile(path)];
  }
}

late FakeTextReader reading;

/// Text "read" from photos: [lines] for each, or a failure.
class FakeTextReader implements TextReader {
  Map<String, List<String>> lines = {};
  bool fails = false;
  final readFrom = <String>[];

  @override
  Future<List<TextPiece>> read(String path) async {
    readFrom.add(path);
    if (fails) throw PlatformException(code: 'read_failed');
    return [
      for (final (index, line) in (lines[path] ?? const <String>[]).indexed)
        TextPiece.line(line, index),
    ];
  }
}

/// The one share sheet of every test, as [SharePlus] keeps the first it sees.
final sharing = FakeShare();

class FakeShare extends SharePlatform with MockPlatformInterfaceMixin {
  List<String> shared = [];
  ShareResultStatus status = ShareResultStatus.success;

  void reset() {
    shared = [];
    status = ShareResultStatus.success;
  }

  @override
  Future<ShareResult> share(ShareParams params) async {
    shared = [for (final file in params.files!) file.path];
    return ShareResult('', status);
  }
}

class FakeRecorder implements VoiceRecorder {
  final states = StreamController<bool>.broadcast();
  final calls = <String>[];
  bool allowed = true;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Stream<bool> get recording => states.stream;

  Future<void> _call(String name, [bool? state]) async {
    calls.add(name);
    if (state != null) states.add(state);
  }

  @override
  Future<void> start(String path) => _call('start', true);

  @override
  Future<void> pause() => _call('pause', false);

  @override
  Future<void> resume() => _call('resume', true);

  @override
  Future<void> stop() => _call('stop', false);

  @override
  Future<void> cancel() => _call('cancel', false);

  @override
  Future<void> dispose() => _call('dispose');
}

class FakePlayer implements VoicePlayer {
  final calls = <String>[];
  final positions = StreamController<Duration>.broadcast();
  final ends = StreamController<void>.broadcast();

  @override
  Stream<Duration> get position => positions.stream;

  @override
  Stream<void> get finished => ends.stream;

  @override
  Future<void> play(String path) async => calls.add('play $path');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> seek(Duration position) async => calls.add('seek');

  @override
  Future<void> dispose() async => calls.add('dispose');
}

void main() {
  late FakeReminders alerts;
  setUp(() {
    reminders = alerts = FakeReminders();
    textReader = reading = FakeTextReader();
  });
  setUpAll(() => SharePlatform.instance = sharing);

  const banner = 'Add your first family member';

  // With no members, the top button comes first and the banner's second.
  final topButton = find.text('Add a member').first;
  final bannerButton = find.text('Add a member').last;

  final name = find.byKey(const ValueKey('name'));
  Finder inputOf(String key) => find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(TextField),
  );
  String textOf(WidgetTester tester, Finder field) =>
      tester.widget<TextField>(field).controller!.text;

  Future<void> pumpScreen(
    WidgetTester tester,
    FakeStorage storage, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool reduceMotion = true,
  }) async {
    // The wallpaper never stops moving, so most tests hold it still.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduceMotion);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = FamilyStore(storage);
    await store.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: FamilyScreen(store: store),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, Finder field, String text) async {
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  /// An option on the sickness form, not the screen behind it.
  Finder option(String name) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.text(name));
  bool ticked(WidgetTester tester, String name) => tester
      .widget<CheckboxListTile>(
        find.ancestor(
          of: option(name),
          matching: find.byType(CheckboxListTile),
        ),
      )
      .value!;

  final yes = find.byKey(const ValueKey('allergies-Yes'));
  final shownHeight = find.byKey(const ValueKey('shown-height'));

  /// From Member details.
  Future<void> openBodyVitals(WidgetTester tester) =>
      tap(tester, find.byKey(const ValueKey('body-vitals')));

  Future<void> openAddHeight(WidgetTester tester) async {
    await tap(tester, find.text('Sam'));
    await openBodyVitals(tester);
    await tap(tester, find.byTooltip('Add height'));
  }

  const sam = FamilyMember(
    name: 'Sam',
    relationship: Relationship.mother,
    bloodGroup: BloodGroup.abNegative,
    height: (160, HeightUnit.cm),
    weight: (132.5, WeightUnit.lb),
    conditions: ['Asthma'],
  );

  testWidgets('adds a member with every detail', (tester) async {
    final storage = FakeStorage();
    await pumpScreen(tester, storage);
    expect(find.text(banner), findsOneWidget);

    await tap(tester, topButton);
    expect(find.text('Delete member'), findsNothing);
    await type(tester, name, '  Sam Lee ');
    await tap(tester, find.text('Mother'));
    await tap(tester, find.byType(DropdownMenu<BloodGroup?>));
    await tap(tester, find.text('O+').last);
    await tap(tester, find.byKey(const ValueKey('conditions')));
    await tap(tester, find.text('Asthma'));
    await tap(tester, find.text('Stroke'));
    expect(find.text('2 selected'), findsOneWidget);
    await tap(tester, find.text('Other').last);
    await type(
      tester,
      find.byKey(const ValueKey('other-condition')),
      'Peanut allergy',
    );
    await tap(tester, find.text('Add'));
    expect(find.text('3 selected'), findsOneWidget);
    await tap(tester, find.text('Save'));

    final saved = storage.saved.single;
    expect(saved.name, 'Sam Lee');
    expect(saved.conditions, ['Asthma', 'Stroke', 'Peanut allergy']);
    expect(find.text(banner), findsNothing);
    expect(find.text('Sam Lee'), findsOneWidget);
    expect(find.text('Blood group: O+'), findsOneWidget);
  });

  testWidgets('edits a member, starting from their details', (tester) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await tap(tester, find.byTooltip('Edit Sam'));
    expect(textOf(tester, name), 'Sam');
    expect(find.textContaining('Weight'), findsNothing);
    expect(find.textContaining('Height'), findsNothing);
    expect(find.text('1 selected'), findsOneWidget);

    await type(tester, name, 'Samantha');
    await tap(tester, find.byTooltip('Remove Asthma'));
    await tap(tester, find.text('Save'));

    final saved = storage.saved.single;
    expect(saved.id, '1');
    expect(saved.name, 'Samantha');
    expect(saved.conditions, isEmpty);
    expect(saved.bloodGroup, BloodGroup.abNegative);
    // Not on the form any more, but an earlier one isn't thrown away.
    expect(saved.weight, (132.5, WeightUnit.lb));
    expect(saved.height, (160.0, HeightUnit.cm));
    expect(find.text('Samantha'), findsOneWidget);
  });

  testWidgets('deletes a member only after confirming', (tester) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await tap(tester, find.byTooltip('Edit Sam'));
    await tap(tester, find.text('Delete member'));
    expect(find.text('Delete Member?'), findsOneWidget);
    expect(
      find.text(
        "This permanently deletes the member's details and their history "
        "from this device. It can't be undone.",
      ),
      findsOneWidget,
    );
    await tap(tester, find.text('Cancel'));
    expect(storage.saved, hasLength(1));

    await tap(tester, find.text('Delete member'));
    await tap(tester, find.text('Delete'));
    expect(storage.saved, isEmpty);
    expect(find.text(banner), findsOneWidget);
  });

  testWidgets('points out what is missing or impossible', (tester) async {
    final storage = FakeStorage();
    await pumpScreen(tester, storage);
    expect(find.text('Add a member'), findsNWidgets(2));
    await tap(tester, bannerButton);
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Choose a relationship'), findsOneWidget);

    await type(tester, name, 'Sam');
    await tap(tester, find.text('Son'));
    await tap(tester, yes);
    await tap(tester, find.text('Save'));
    expect(find.text('Add at least one allergy, or choose No'), findsOneWidget);
    expect(storage.saved, isEmpty);
  });

  testWidgets('switching units and back changes nothing', (tester) async {
    await pumpScreen(tester, FakeStorage([sam]));
    await openAddHeight(tester);
    await type(tester, inputOf('height'), '900');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a height from 20 to 275'), findsOneWidget);
    await type(tester, inputOf('height'), '171');
    for (var i = 0; i < 3; i++) {
      await tap(tester, find.text('Feet'));
      await tap(tester, find.text('Cms'));
    }
    expect(textOf(tester, inputOf('height')), '171');

    // Typing after a switch converts the new number, not the old one.
    await tap(tester, find.text('Feet'));
    await type(tester, inputOf('height').first, '6');
    await type(tester, inputOf('height').last, '0');
    await tap(tester, find.text('Cms'));
    expect(textOf(tester, inputOf('height')), '182.9');
  });

  testWidgets('height in feet and inches is saved and shown again', (
    tester,
  ) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await openAddHeight(tester);
    await tap(tester, find.text('Feet'));
    final feet = inputOf('height').first;
    final inches = inputOf('height').last;

    for (final (ft, inch, error) in [
      ('5', '12', 'Inches must be less than 12'),
      ('5.8', '', 'Enter whole feet, and the rest in inches'),
      ('12', '', 'Enter a height from 8 in to 9 ft'),
      ('5', '1.2.3', 'Enter a height from 8 in to 9 ft'),
    ]) {
      await type(tester, feet, ft);
      await type(tester, inches, inch);
      await tap(tester, find.text('Save'));
      expect(find.text(error), findsOneWidget);
    }

    await type(tester, feet, '5');
    await type(tester, inches, '8');
    await tap(tester, find.text('Save'));
    final entry = storage.heights['1']!.single;
    expect((entry.value, entry.unit), (68.0, HeightUnit.inch));
    expect(tester.widget<Text>(shownHeight).data, '5 ft 8 in');

    // Adding starts in the unit used last, and converts when it's changed.
    await tap(tester, find.byTooltip('Add height'));
    await type(tester, feet, '5');
    await type(tester, inches, '8');
    await tap(tester, find.text('Cms'));
    expect(textOf(tester, inputOf('height')), '172.7');
  });

  test('feet and inches never show 12 inches', () {
    expect(splitFeet(68), (5, 8.0));
    expect(splitFeet(71.96), (6, 0.0));
    expect(splitFeet(10), (0, 10.0));
    // Every height to the centimetre survives a trip to feet and back.
    for (var cm = 20; cm <= 275; cm++) {
      final (feet, inches) = splitFeet(
        HeightUnit.cm.convert(cm.toDouble(), HeightUnit.inch),
      );
      expect(inches, lessThan(12));
      final back = HeightUnit.inch.convert(feet * 12 + inches, HeightUnit.cm);
      expect(back, closeTo(cm, 0.13));
    }
  });

  testWidgets('asks before throwing away changes', (tester) async {
    await pumpScreen(tester, FakeStorage([sam]));
    await tap(tester, find.byTooltip('Edit Sam'));
    await tap(tester, find.byTooltip('Back'));
    expect(find.byType(MemberFormScreen), findsNothing);

    await tap(tester, find.byTooltip('Edit Sam'));
    await type(tester, name, 'Someone else');
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Cancel'));
    expect(textOf(tester, name), 'Someone else');
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Discard'));
    expect(find.text('Sam'), findsOneWidget);
  });

  testWidgets('keeps the form open when saving fails', (tester) async {
    final storage = FakeStorage()..failing = true;
    await pumpScreen(tester, storage);
    await tap(tester, topButton);
    await type(tester, name, 'Sam');
    await tap(tester, find.text('Son'));
    await tap(tester, find.text('Save'));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't save. Please try again."), findsOneWidget);

    storage.failing = false;
    await tap(tester, find.text('Save'));
    expect(storage.saved, hasLength(1));
    expect(find.byType(MemberFormScreen), findsNothing);
  });

  test('typed conditions are tidied and limited to 50 characters', () {
    expect(withTypedCondition([], '  peanut   allergy '), ['peanut allergy']);
    expect(withTypedCondition([], 'asthma'), ['Asthma']);
    expect(withTypedCondition(['Asthma'], 'ASTHMA'), ['Asthma']);
    expect(withTypedCondition(['Asthma'], '  '), ['Asthma']);
    expect(withTypedCondition([], 'x' * 80).single, hasLength(50));
  });

  testWidgets('the other box stops at 50 characters', (tester) async {
    await pumpScreen(tester, FakeStorage());
    await tap(tester, topButton);
    await tap(tester, find.byKey(const ValueKey('conditions')));
    await tap(tester, find.text('Other').last);
    final other = find.byKey(const ValueKey('other-condition'));
    await type(tester, other, 'x' * 80);
    expect(textOf(tester, other), hasLength(50));
  });

  testWidgets('says when a saved member could not be read', (tester) async {
    await pumpScreen(tester, FakeStorage([sam])..unreadable = 1);
    expect(find.textContaining("couldn't be read"), findsOneWidget);
    expect(find.text('Sam'), findsOneWidget);
  });

  testWidgets('the background pulse moves unless motion is reduced', (
    tester,
  ) async {
    double position() =>
        (tester
                .widgetList<CustomPaint>(find.byType(CustomPaint))
                .map((paint) => paint.painter)
                .whereType<PulsePainter>()
                .single)
            .travel
            .value;

    await pumpScreen(tester, FakeStorage(), reduceMotion: false);
    await tester.pump(const Duration(seconds: 1));
    final before = position();
    await tester.pump(const Duration(seconds: 1));
    expect(position(), isNot(before));

    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, FakeStorage());
    final still = position();
    await tester.pump(const Duration(seconds: 1));
    expect(position(), still);
  });

  testWidgets('tapping a card shows the profile, editing updates it', (
    tester,
  ) async {
    await pumpScreen(tester, FakeStorage([sam]));
    await tap(tester, find.byType(MemberAvatar));
    expect(find.byType(DetailedMemberView), findsOneWidget);
    for (final text in [
      'User profile',
      'Sam',
      'Mother',
      'Blood group: AB−',
      'Asthma',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.textContaining('160'), findsNothing);

    await tap(tester, find.byTooltip('Edit Sam'));
    await type(tester, name, 'Samantha');
    await tap(tester, find.text('Save'));
    expect(find.byType(DetailedMemberView), findsOneWidget);
    expect(find.text('Samantha'), findsOneWidget);

    await tap(tester, find.byTooltip('Back'));
    expect(find.text('Your family'), findsOneWidget);
    expect(find.text('Samantha'), findsOneWidget);
  });

  testWidgets('the edit icon on a card opens the form, not the profile', (
    tester,
  ) async {
    await pumpScreen(tester, FakeStorage([sam]));
    await tap(tester, find.byTooltip('Edit Sam'));
    expect(find.byType(MemberFormScreen), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    expect(find.text('Your family'), findsOneWidget);
  });

  testWidgets('deleting from the profile goes back to the list', (
    tester,
  ) async {
    await pumpScreen(tester, FakeStorage([sam]));
    await tap(tester, find.text('Sam'));
    await tap(tester, find.byTooltip('Edit Sam'));
    await tap(tester, find.text('Delete member'));
    await tap(tester, find.text('Delete'));
    expect(find.byType(DetailedMemberView), findsNothing);
    expect(find.text(banner), findsOneWidget);
  });

  testWidgets('the profile fits a small phone with large text', (tester) async {
    await pumpScreen(
      tester,
      FakeStorage([
        FamilyMember(
          name: 'Someone with a very long family name',
          relationship: Relationship.grandparent,
          dateOfBirth: DateTime(1950, 12, 31),
          height: const (67.3, HeightUnit.inch),
          conditions: ['Chronic kidney disease', 'W' * 50],
        ),
      ]),
      size: const Size(320, 568),
      textScale: 2,
    );
    await tap(tester, find.textContaining('Someone'));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Chronic kidney disease'), findsOneWidget);
  });

  final no = find.byKey(const ValueKey('allergies-No'));
  final allergyBox = find.byKey(const ValueKey('allergy'));

  testWidgets('allergies: yes lets several be typed at once', (tester) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await tap(tester, find.byTooltip('Edit Sam'));
    expect(allergyBox, findsNothing);
    await tap(tester, yes);
    await tap(tester, find.text('Save'));
    expect(find.text('Add at least one allergy, or choose No'), findsOneWidget);

    await type(tester, allergyBox, 'Peanuts, dust ,, penicillin, PEANUTS');
    await tap(tester, find.text('Add'));
    expect(find.byType(Chip), findsNWidgets(4)); // With the one condition.
    await tap(tester, find.byTooltip('Remove dust'));
    await type(tester, allergyBox, 'Latex'); // Add not pressed.
    await tap(tester, find.text('Save'));
    expect(storage.saved.single.allergies, ['Peanuts', 'penicillin', 'Latex']);

    await tap(tester, find.text('Sam'));
    expect(find.text('Allergies: Peanuts, penicillin, Latex'), findsOneWidget);
  });

  testWidgets('allergies: no needs nothing more and is remembered', (
    tester,
  ) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await tap(tester, find.byTooltip('Edit Sam'));
    await tap(tester, no);
    expect(allergyBox, findsNothing);
    await tap(tester, find.text('Save'));
    expect(storage.saved.single.allergies, isEmpty);

    await tap(tester, find.byTooltip('Edit Sam'));
    expect(tester.widget<OptionChip>(no).selected, isTrue);
    // Tapping the answer again takes it back.
    await tap(tester, no);
    await tap(tester, find.text('Save'));
    expect(storage.saved.single.allergies, isNull);
  });

  test('typed allergies are split and tidied', () {
    expect(withTyped([], ' a  b;c\nd, '), ['a b', 'c', 'd']);
    expect(withTyped(['Dust'], 'dust,'), ['Dust']);
  });

  final shownWeight = find.byKey(const ValueKey('shown-weight'));

  testWidgets('weights are added with the time and shown', (tester) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    expect(find.text('Not added'), findsNWidgets(5));
    await openBodyVitals(tester);
    expect(find.textContaining('No weight added yet'), findsOneWidget);

    await tap(tester, find.byTooltip('Add weight'));
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a weight'), findsOneWidget);
    await type(tester, inputOf('weight'), '900');
    expect(find.text('Enter a weight from 0.3 to 500'), findsOneWidget);
    await type(tester, inputOf('weight'), '70,5');
    final before = DateTime.now();
    await tap(tester, find.text('Save'));
    final entry = storage.weights['1']!.single;
    expect((entry.value, entry.unit), (70.5, WeightUnit.kg));
    expect(entry.at.isBefore(before), isFalse);
    expect(entry.at.isAfter(DateTime.now()), isFalse);
    expect(tester.widget<Text>(shownWeight).data, '70.5 kg');
    // Closed until tapped.
    expect(find.byType(TrackerChart), findsNothing);
    await tap(tester, shownWeight);
    expect(find.byType(TrackerChart), findsOneWidget);

    await tap(tester, find.byTooltip('Add weight'));
    await type(tester, inputOf('weight'), '70.5');
    await tap(tester, find.text('Lbs'));
    expect(textOf(tester, inputOf('weight')), '155.4');
    await tap(tester, find.text('Kgs'));
    expect(textOf(tester, inputOf('weight')), '70.5');
    storage.failing = true;
    await tap(tester, find.text('Save'));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't save. Please try again."), findsOneWidget);
    storage.failing = false;
    await tap(tester, find.text('Save'));
    expect(storage.weights['1'], hasLength(2));
  });

  FakeStorage growing({DateTime? born}) =>
      FakeStorage([
          FamilyMember(
            name: 'Kid',
            relationship: Relationship.son,
            dateOfBirth: born,
          ),
        ])
        ..weights['1'] = [
          for (final (month, kg) in [(1, 8.0), (3, 8.6), (6, 9.4), (9, 10.1)])
            TrackerEntry<WeightUnit>(
              at: DateTime(2026, month, 15, 9, 30),
              value: kg,
              unit: WeightUnit.kg,
            ),
        ];

  testWidgets('the graph shows age and any entry that is tapped', (
    tester,
  ) async {
    await pumpScreen(tester, growing(born: DateTime(2025, 9, 15)));
    await tap(tester, find.text('Kid'));
    await openBodyVitals(tester);
    expect(tester.widget<Text>(shownWeight).data, '10.1 kg');
    expect(find.textContaining('Age'), findsOneWidget);
    await tap(tester, shownWeight);
    expect(find.textContaining('Age 4m'), findsOneWidget); // Start of graph.
    expect(find.textContaining('Age 1y 0m'), findsNWidgets(3));

    final chart = tester.getRect(find.byType(TrackerChart));
    await tester.tapAt(chart.topLeft + const Offset(50, 80));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(shownWeight).data, '8 kg');
    await tester.dragFrom(
      chart.topLeft + const Offset(60, 80),
      Offset(chart.width, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(shownWeight).data, '10.1 kg');

    // Closing hides the rest and goes back to the latest.
    await tester.tapAt(chart.topLeft + const Offset(50, 80));
    await tester.pumpAndSettle();
    await tap(tester, shownWeight);
    expect(find.byType(TrackerChart), findsNothing);
    expect(tester.widget<Text>(shownWeight).data, '10.1 kg');
  });

  testWidgets('heights are tracked the same way, apart from weight', (
    tester,
  ) async {
    final storage = growing(born: DateTime(2025, 9, 15))
      ..heights['1'] = [
        TrackerEntry<HeightUnit>(
          at: DateTime(2026, 2),
          value: 60,
          unit: HeightUnit.cm,
        ),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Kid'));
    await openBodyVitals(tester);
    expect(tester.widget<Text>(shownHeight).data, '60 cm');

    await tap(tester, find.byTooltip('Add height'));
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a height'), findsOneWidget);
    await tap(tester, find.text('Feet'));
    await type(tester, inputOf('height').first, '2');
    await type(tester, inputOf('height').last, '12');
    expect(find.text('Inches must be less than 12'), findsOneWidget);
    await type(tester, inputOf('height').last, '6');
    await tap(tester, find.text('Save'));
    final entry = storage.heights['1']!.last;
    expect((entry.value, entry.unit), (30.0, HeightUnit.inch));
    expect(storage.weights['1'], hasLength(4));
    expect(tester.widget<Text>(shownHeight).data, '2 ft 6 in');

    // The earlier one is converted, so both can be compared.
    await tap(tester, shownHeight);
    expect(find.text('1 ft 11.6 in'), findsOneWidget);
    expect(find.byType(TrackerChart), findsOneWidget);
    expect(tester.widget<Text>(shownWeight).data, '10.1 kg');
  });

  testWidgets('the height tracker fits a small phone with large text', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      FakeStorage([sam])
        ..heights['1'] = [
          for (final (year, inches) in [(2024, 65.5), (2026, 66.2)])
            TrackerEntry<HeightUnit>(
              at: DateTime(year),
              value: inches,
              unit: HeightUnit.inch,
            ),
        ],
      size: const Size(320, 568),
      textScale: 2,
    );
    await tap(tester, find.text('Sam'));
    await openBodyVitals(tester);
    await tap(tester, shownHeight);
    await tap(tester, find.byTooltip('Add height'));
    await tap(tester, find.text('Cms'));
    await tap(tester, find.text('Feet'));
    expect(tester.takeException(), isNull);
  });

  test('height axes use parts of a foot', () {
    final steps = heightTracker.tickSteps(HeightUnit.inch);
    expect(axisTicks([66], steps), [60, 63, 66, 69, 72]);
    expect(heightTracker.formatTick(63, HeightUnit.inch), '5′3″');
    expect(heightTracker.formatTick(60, HeightUnit.inch), '5′');
    for (final values in [
      [8.0], [20.0, 30.0], [40.0, 66.0], [8.0, 108.0], //
    ]) {
      final ticks = axisTicks(values, steps);
      expect(ticks.length, inInclusiveRange(3, 6), reason: '$values $ticks');
      expect(ticks.first, lessThanOrEqualTo(values.first));
      expect(ticks.last, greaterThanOrEqualTo(values.last));
    }
  });

  testWidgets('a weight can be deleted after confirming', (tester) async {
    final storage = growing();
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Kid'));
    await openBodyVitals(tester);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    await tap(tester, shownWeight);
    expect(find.textContaining('Add a date of birth'), findsOneWidget);
    expect(find.textContaining('Age'), findsNothing);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(3));
    await tap(tester, find.text('Show all 4'));
    expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(4));

    await tap(tester, find.byIcon(Icons.delete_outline_rounded).first);
    await tap(tester, find.text('Cancel'));
    expect(storage.weights['1'], hasLength(4));
    await tap(tester, find.byIcon(Icons.delete_outline_rounded).first);
    await tap(tester, find.text('Delete'));
    expect(storage.weights['1'], hasLength(3));
    expect(tester.widget<Text>(shownWeight).data, '9.4 kg');
  });

  testWidgets('a damaged weight history is never written over', (tester) async {
    await pumpScreen(tester, FakeStorage([sam])..weightsUnreadable = true);
    await tap(tester, find.text('Sam'));
    // The card leaves out what it can't read.
    expect(tester.takeException(), isFormatException);
    await openBodyVitals(tester);
    expect(tester.takeException(), isFormatException);
    expect(find.textContaining("couldn't be read"), findsOneWidget);
    await tap(tester, find.byTooltip('Add weight'));
    expect(inputOf('weight'), findsNothing);
  });

  testWidgets('the tracker fits a small phone with large text', (tester) async {
    await pumpScreen(
      tester,
      growing(born: DateTime(2025, 9, 15)),
      size: const Size(320, 568),
      textScale: 2,
    );
    await tap(tester, find.text('Kid'));
    await openBodyVitals(tester);
    await tap(tester, shownWeight);
    await tap(tester, find.text('Show all 4'));
    await tap(tester, find.byTooltip('Add weight'));
    expect(tester.takeException(), isNull);
  });

  test('the weight axis always holds the data, in round steps', () {
    expect(axisTicks([70]), [65, 70, 75]);
    for (final values in [
      [0.3], [3.2, 3.4], [8.0, 10.1], [69.7, 70.1], [60.0, 120.0], [1100.0], //
    ]) {
      final ticks = axisTicks(values);
      expect(ticks.length, inInclusiveRange(3, 6), reason: '$values $ticks');
      for (final value in values) {
        expect(value, inInclusiveRange(ticks.first, ticks.last));
      }
    }
  });

  Sickness sick(String id, List<String> symptoms, DateTime startedOn) =>
      Sickness(
        id: id,
        symptoms: symptoms,
        startedOn: startedOn,
        addedAt: startedOn,
      );

  testWidgets('a sickness is added, listed and opened', (tester) async {
    final storage = FakeStorage([sam]);
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    expect(find.textContaining('No sickness added yet'), findsOneWidget);

    await tap(tester, find.byTooltip('Add sickness'));
    expect(
      find.byType(CheckboxListTile),
      findsNWidgets(knownSymptoms.length + 1),
    );
    expect(find.text('Loose, watery stools.'), findsOneWidget);
    final symptoms = find.byKey(const ValueKey('symptoms'));
    expect(symptoms, findsNothing);
    await tap(tester, find.text('Save'));
    expect(find.text('Choose at least one symptom'), findsOneWidget);
    expect(find.text('Choose the date it started'), findsOneWidget);

    await tap(tester, option('Cough'));
    expect(find.text('Choose at least one symptom'), findsNothing);
    final feverNote = find.textContaining('Temperature Tracker will be added');
    expect(feverNote, findsNothing);
    await tap(tester, option('Fever or chills'));
    expect(feverNote, findsOneWidget);
    await tap(tester, option('Fever or chills'));
    expect(feverNote, findsNothing);
    await tap(tester, option('Fever or chills'));

    // Typed symptoms come after the ticked ones. One that's on the list
    // counts as ticked, and repeats are left out.
    await tap(tester, option('Other'));
    await type(tester, symptoms, ' , ,');
    await type(tester, symptoms, 'Ear  pain,, sore throat; cough, ear pain');
    await tap(tester, find.text('Select date'));
    await tap(tester, find.text('OK'));
    expect(find.text('Choose the date it started'), findsNothing);

    storage.failing = true;
    await tap(tester, find.text('Save'));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't save. Please try again."), findsOneWidget);
    storage.failing = false;
    await tap(tester, find.text('Save'));

    final saved = storage.sicknesses['1']!.single;
    expect(saved.symptoms, [
      'Fever or chills',
      'Cough',
      'Sore throat',
      'Ear pain',
    ]);
    expect(saved.startedOn, DateUtils.dateOnly(DateTime.now()));

    await tap(tester, find.textContaining('Fever or chills, Cough'));
    expect(find.byType(SicknessDetailsScreen), findsOneWidget);
    expect(find.text('Sickness details'), findsOneWidget);
    for (final symptom in saved.symptoms.take(3)) {
      expect(find.text(knownSymptom(symptom)!.description), findsOneWidget);
    }
    expect(find.text('Ear pain'), findsOneWidget);
    expect(find.text('Temperature Tracker'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    expect(find.byType(DetailedMemberView), findsOneWidget);
  });

  testWidgets('a sickness is saved only with a symptom', (tester) async {
    await pumpScreen(tester, FakeStorage([sam]));
    await tap(tester, find.text('Sam'));
    await tap(tester, find.byTooltip('Add sickness'));
    await tap(tester, find.text('Select date'));
    await tap(tester, find.text('OK'));
    // Other on its own, with nothing typed, isn't a symptom.
    await tap(tester, option('Other'));
    await tap(tester, find.text('Save'));
    expect(find.text('Choose at least one symptom'), findsOneWidget);
    await type(tester, find.byKey(const ValueKey('symptoms')), 'Fever');
    expect(
      find.textContaining('Temperature Tracker will be added'),
      findsOneWidget,
    );
    // What was typed is kept aside while Other is unticked.
    await tap(tester, option('Other'));
    expect(find.text('Choose at least one symptom'), findsOneWidget);
    await tap(tester, option('Other'));
    expect(find.text('Choose at least one symptom'), findsNothing);
  });

  testWidgets('sicknesses are listed newest first and can be deleted', (
    tester,
  ) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
        sick('b', ['Rash'], DateTime(2026, 6, 5)),
        sick('c', ['Fever'], DateTime(2026, 3, 5)),
        sick('d', ['Cold'], DateTime(2025, 3, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Rash'), lessThan(top('Fever')));
    expect(top('Fever'), lessThan(top('Cough')));
    expect(find.text('Cold'), findsNothing);
    await tap(tester, find.text('Show all 4'));
    expect(find.text('Cold'), findsOneWidget);

    await tap(tester, find.text('Rash'));
    expect(find.text('Jun 5, 2026'), findsOneWidget);
    await tap(tester, find.text('Delete sickness'));
    await tap(tester, find.text('Cancel'));
    expect(storage.sicknesses['1'], hasLength(4));
    await tap(tester, find.text('Delete sickness'));
    await tap(tester, find.text('Delete'));
    expect(storage.sicknesses['1']!.map((s) => s.id), ['a', 'c', 'd']);
    expect(find.byType(SicknessDetailsScreen), findsNothing);
    expect(find.text('Rash'), findsNothing);
  });

  testWidgets('a damaged sickness history is never written over', (
    tester,
  ) async {
    await pumpScreen(tester, FakeStorage([sam])..sicknessesUnreadable = true);
    // Medicine alerts can't be set again for Sam, so are left as they were.
    expect(tester.takeException(), isFormatException);
    expect(alerts.cancelledTags, isEmpty);
    await tap(tester, find.text('Sam'));
    expect(tester.takeException(), isFormatException);
    expect(find.textContaining("sickness history couldn't"), findsOneWidget);
    await tap(tester, find.byTooltip('Add sickness'));
    expect(find.text('Symptoms'), findsNothing);
  });

  testWidgets('symptoms can be edited', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['cough', 'Ear pain'], DateTime(2026, 1, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('cough, Ear pain'));
    expect(find.text(knownSymptom('Cough')!.description), findsOneWidget);
    expect(find.text('Temperature Tracker'), findsNothing);

    Future<void> change(List<String> toggled) async {
      await tap(tester, find.byTooltip('Edit symptoms'));
      for (final name in toggled) {
        await tap(tester, option(name));
      }
      await tap(tester, find.text('Save'));
    }

    // Saved before the list existed: what matches is ticked, the rest goes
    // under Other.
    await tap(tester, find.byTooltip('Edit symptoms'));
    expect(find.text('Edit sickness'), findsOneWidget);
    expect(ticked(tester, 'Cough'), isTrue);
    expect(ticked(tester, 'Headache'), isFalse);
    expect(ticked(tester, 'Other'), isTrue);
    final symptoms = find.byKey(const ValueKey('symptoms'));
    expect(textOf(tester, symptoms), 'Ear pain');
    await tap(tester, option('Cough'));
    await tap(tester, option('Other'));
    await tap(tester, find.text('Save'));
    expect(find.text('Choose at least one symptom'), findsOneWidget);
    await tap(tester, option('Fever or chills'));
    await tap(tester, option('Other'));
    await tap(tester, find.text('Save'));
    final saved = storage.sicknesses['1']!.single;
    expect((saved.id, saved.startedOn), ('a', DateTime(2026, 1, 5)));
    expect(saved.symptoms, ['Fever or chills', 'Ear pain']);
    expect(find.text('Temperature Tracker'), findsOneWidget);

    // Without temperatures the tracker goes with the fever. With some it
    // stays, so they can still be seen.
    await change(['Fever or chills']);
    expect(find.text('Temperature Tracker'), findsNothing);
    await change(['Fever or chills']);
    await tap(tester, find.byTooltip('Add temperature'));
    await type(tester, inputOf('temperature'), '39');
    await tap(tester, find.text('Save'));
    await change(['Fever or chills', 'Body aches']);
    expect(find.text('39 °C'), findsOneWidget);
    expect(find.text('Sore muscles or joint pain.'), findsOneWidget);

    await tap(tester, find.byTooltip('Back'));
    expect(find.text('Body aches, Ear pain'), findsOneWidget);
    expect(find.textContaining('Cough'), findsNothing);
  });

  testWidgets('notes are typed and deleted', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    await tap(tester, find.byTooltip('Add note'));
    await tap(tester, find.text('Save'));
    expect(find.text('Type a note'), findsOneWidget);
    await type(tester, find.byKey(const ValueKey('note')), ' Took syrup ');
    storage.failing = true;
    await tap(tester, find.text('Save'));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't save. Please try again."), findsOneWidget);
    storage.failing = false;
    await tap(tester, find.text('Save'));
    expect(storage.notes['a']!.single.text, 'Took syrup');
    expect(find.text('Took syrup'), findsOneWidget);

    await tap(tester, find.byIcon(Icons.delete_outline_rounded).first);
    expect(find.text('Delete note?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(storage.notes['a'], hasLength(1));
    await tap(tester, find.byIcon(Icons.delete_outline_rounded).first);
    await tap(tester, find.text('Delete'));
    expect(storage.notes['a'], isEmpty);
    expect(find.textContaining('No notes yet'), findsOneWidget);
  });

  testWidgets('voice messages are recorded, played and deleted', (
    tester,
  ) async {
    final realRecorder = newVoiceRecorder;
    final realPlayer = newVoicePlayer;
    addTearDown(() {
      newVoiceRecorder = realRecorder;
      newVoicePlayer = realPlayer;
    });
    var recorder = FakeRecorder();
    final player = FakePlayer();
    newVoiceRecorder = () => recorder;
    newVoicePlayer = () => player;
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    final mic = find.byTooltip('Record voice message');

    Future<void> press(Finder target) async {
      // The running clock never settles.
      await tester.tap(target);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    recorder.allowed = false;
    await press(mic);
    expect(find.textContaining('allow the microphone'), findsOneWidget);
    await press(find.text('Close'));
    expect(recorder.calls, ['dispose']);

    recorder = FakeRecorder();
    await press(mic);
    expect(find.text('Recording'), findsOneWidget);
    await press(find.byTooltip('Pause'));
    expect(find.text('Paused'), findsOneWidget);
    await press(find.byTooltip('Resume'));
    // A stray tap outside doesn't lose the message.
    await tester.tapAt(const Offset(200, 20));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Recording'), findsOneWidget);
    await press(find.text('Discard'));
    expect(recorder.calls, ['start', 'pause', 'resume', 'cancel', 'dispose']);
    expect(storage.notes, isEmpty);

    recorder = FakeRecorder();
    await press(mic);
    storage.failing = true;
    await press(find.text('Stop and save'));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't save. Please try again."), findsOneWidget);
    storage.failing = false;
    await press(find.text('Stop and save'));
    expect(recorder.calls, ['start', 'stop', 'dispose']);
    expect(storage.recordings, hasLength(1));
    expect(find.text('Voice message'), findsOneWidget);

    final id = storage.notes['a']!.single.id;
    await tap(tester, find.byTooltip('Play voice message'));
    expect(player.calls, ['play /none/$id.m4a']);
    expect(find.byType(Slider), findsOneWidget);
    await tap(tester, find.byTooltip('Pause voice message'));
    await tap(tester, find.byTooltip('Play voice message'));
    expect(player.calls.skip(1), ['pause', 'resume']);
    player.ends.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);

    await tap(tester, find.byTooltip('Play voice message'));
    await tap(tester, find.byIcon(Icons.delete_outline_rounded).first);
    expect(find.text('Delete voice message?'), findsOneWidget);
    await tap(tester, find.text('Delete'));
    expect(player.calls.last, 'stop');
    expect(storage.notes['a'], isEmpty);
    await tap(tester, find.byTooltip('Back'));
    expect(player.calls.last, 'dispose');
  });

  test('lengths of voice messages', () {
    expect(formatLength(const Duration(milliseconds: 5900)), '0:05');
    expect(formatLength(const Duration(seconds: 65)), '1:05');
    expect(formatLength(const Duration(seconds: 3725)), '1:02:05');
  });

  testWidgets('temperature is tracked only for a fever', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough', 'High fever'], DateTime(2026, 1, 5)),
        sick('b', ['Rash'], DateTime(2026, 1, 6)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Rash'));
    expect(find.text('Temperature Tracker'), findsNothing);
    await tap(tester, find.byTooltip('Back'));

    await tap(tester, find.text('Cough, High fever'));
    expect(find.text('Temperature Tracker'), findsOneWidget);
    await tap(tester, find.byTooltip('Add temperature'));
    await type(tester, inputOf('temperature'), '385');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a temperature from 30 to 45'), findsOneWidget);
    await type(tester, inputOf('temperature'), '38.5');
    await tap(tester, find.text('°F'));
    expect(textOf(tester, inputOf('temperature')), '101.3');
    await tap(tester, find.text('°C'));
    await tap(tester, find.text('Save'));
    expect(storage.temperatures['a']!.single.value, 38.5);
    final shown = find.byKey(const ValueKey('shown-temperature'));
    expect(tester.widget<Text>(shown).data, '38.5 °C');
    await tap(tester, shown);
    expect(find.byType(TrackerChart), findsOneWidget);
    expect(find.textContaining('date of birth'), findsNothing);
  });

  testWidgets('a reminder is set for the next temperature', (tester) async {
    final now = DateTime.now();
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Fever or chills'], DateTime(2026, 1, 5)),
      ]
      ..temperatures['a'] = [
        TrackerEntry<TemperatureUnit>(
          at: now.subtract(const Duration(hours: 2)),
          value: 38.0,
          unit: TemperatureUnit.celsius,
        ),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Fever or chills'));
    expect(find.text('No reminder'), findsOneWidget);
    final id = reminderIdFor('a');

    // Nothing is set without permission for alerts.
    alerts.allowed = false;
    await tap(tester, find.text('Remind me'));
    // A wheel from 1 to 12 hours, at 4 to start.
    expect(find.text('4 hours'), findsOneWidget);
    await tap(tester, find.text('6 hours'));
    await tap(tester, find.text('Save'));
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(alerts.scheduled, isEmpty);
    alerts.allowed = true;
    await tap(tester, find.text('Save'));

    // Due six hours after the latest temperature.
    final first = alerts.scheduled[id]!;
    expect(
      first.at.difference(now.add(const Duration(hours: 4))).inMinutes.abs(),
      lessThan(2),
    );
    expect(first.title, 'Temperature check');
    expect(first.body, "It's time to take Sam's temperature.");
    expect(storage.reminders['a']!.everyHours, 6);
    expect(find.text('Every 6 hours'), findsOneWidget);
    expect(find.textContaining('Next at'), findsOneWidget);

    // A new temperature moves it on.
    await tap(tester, find.byTooltip('Add temperature'));
    await type(tester, inputOf('temperature'), '37.8');
    await tap(tester, find.text('Save'));
    final moved = alerts.scheduled[id]!.at;
    expect(moved.difference(first.at).inMinutes, closeTo(120, 2));
    expect(storage.reminders['a']!.next, moved);

    await tap(tester, find.text('Change'));
    await tap(tester, find.text('Turn off reminder'));
    expect(alerts.scheduled, isEmpty);
    expect(storage.reminders, isEmpty);
    expect(find.text('No reminder'), findsOneWidget);

    // Deleting the sickness takes its reminder away.
    await tap(tester, find.text('Remind me'));
    await tap(tester, find.text('Save'));
    expect(alerts.scheduled, contains(id));
    await tap(tester, find.text('Delete sickness'));
    await tap(tester, find.text('Delete'));
    expect(alerts.scheduled, isEmpty);
  });

  testWidgets('a reminder can be every hour or every 12', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Fever'], DateTime(2026, 1, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Fever'));
    await tap(tester, find.text('Remind me'));
    final wheel = find.byKey(const ValueKey('reminder-hours'));
    await tester.drag(wheel, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save'));
    expect(storage.reminders['a']!.everyHours, 1);
    expect(find.text('Every 1 hour'), findsOneWidget);

    await tap(tester, find.text('Change'));
    await tester.drag(wheel, const Offset(0, -800));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save'));
    expect(storage.reminders['a']!.everyHours, 12);
    expect(find.text('Every 12 hours'), findsOneWidget);
  });

  testWidgets('a reminder that is due says so', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Fever'], DateTime(2026, 1, 5)),
      ]
      ..reminders['a'] = TemperatureReminder(
        everyHours: 4,
        next: DateTime.now().subtract(const Duration(minutes: 5)),
      );
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Fever'));
    expect(find.textContaining('Due since'), findsOneWidget);
  });

  testWidgets('a reminder says it is due as soon as it is', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Fever'], DateTime(2026, 1, 5)),
      ]
      ..reminders['a'] = TemperatureReminder(
        everyHours: 4,
        next: DateTime.now().add(const Duration(milliseconds: 1500)),
      );
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Fever'));
    expect(find.textContaining('Next at'), findsOneWidget);
    // The clock the card reads is the real one.
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Due since'), findsOneWidget);
  });

  test("a member's reminders go with them", () async {
    reminders = alerts = FakeReminders();
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Fever'], DateTime(2026, 1, 5)),
        sick('b', ['Cough'], DateTime(2026, 1, 6)),
      ];
    final store = FamilyStore(storage);
    await store.load();
    final stored = store.members.single;
    await store.delete(stored);
    expect(alerts.cancelled, [reminderIdFor('a'), reminderIdFor('b')]);
    expect(alerts.cancelledTags, contains(FamilyStore.medicineTagOf(stored)));
  });

  testWidgets('medicines are added to the schedule, changed and deleted', (
    tester,
  ) async {
    final picker = FakePicker();
    final realPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = realPicker);
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    expect(find.textContaining('No medicines yet'), findsOneWidget);

    await tap(tester, find.byTooltip('Add medicine'));
    await tap(tester, find.text('Type it in'));
    await tap(tester, find.text('Save'));
    expect(find.text('Enter the name of the medicine'), findsOneWidget);
    expect(find.text('Choose when to take it'), findsOneWidget);
    expect(find.text('Choose before or after food'), findsOneWidget);
    expect(
      find.text('Enter how many days to take it, from 1 to 365'),
      findsOneWidget,
    );
    await type(tester, find.byKey(const ValueKey('medicine-name')), ' Syrup ');
    // Optional, and saved tidied.
    await type(tester, find.byKey(const ValueKey('medicine-dose')), ' 5  ml ');
    await type(tester, find.byKey(const ValueKey('medicine-days')), '3');
    picker.next = ['/tmp/strip.jpg'];
    await tap(tester, find.text('Add photo'));
    await tap(tester, find.text('Choose from Photos'));
    expect(find.text('Change'), findsOneWidget);
    await tap(tester, find.text('Night'));
    await tap(tester, find.text('Morning'));
    await tap(tester, find.text('After food'));
    storage.failing = true;
    await tap(tester, find.text('Save'));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't save. Please try again."), findsOneWidget);
    storage.failing = false;
    expect(
      find.text('At 10:00 AM and 9:00 PM for 3 days, with a soft chime.'),
      findsOneWidget,
    );
    alerts.allowed = false;
    await tap(tester, find.text('Save'));
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(storage.medicines['a'], isNull);
    alerts.allowed = true;
    await tap(tester, find.text('Save'));

    final saved = storage.medicines['a']!.single;
    expect(saved.remind, isTrue);
    expect(saved.days, 3);
    final now = DateTime.now();
    final lastNight = DateTime(now.year, now.month, now.day + 2, 21);
    expect(alerts.medicines, isNotEmpty);
    for (final alert in alerts.medicines) {
      expect([(10, 0), (21, 0)], contains((alert.at.hour, alert.at.minute)));
      expect(alert.at.isAfter(now), isTrue);
    }
    // Every day until the last, and no further.
    expect(alerts.medicines.last.at, lastNight);
    expect(alerts.medicines.last.title, 'Night medicine');
    expect(
      alerts.medicines.last.body,
      'Time for Sam to take Syrup (5 ml, last day), after food.',
    );
    expect(alerts.medicines.first.body, contains('Syrup (5 ml),'));
    expect(
      find.textContaining('5 ml · After food · Day 1 of 3'),
      findsNWidgets(2),
    );
    expect(
      alerts.medicines.where((a) => a.at.hour == 10).last.at,
      DateTime(now.year, now.month, now.day + 2, 10),
    );
    expect(find.textContaining('Day 1 of 3'), findsNWidgets(2));
    expect(find.textContaining('10:00\u00a0AM'), findsOneWidget);
    expect(find.textContaining('9:00\u00a0PM'), findsOneWidget);
    expect(saved.name, 'Syrup');
    expect(saved.dose, '5 ml');
    expect(saved.times, [DoseTime.morning, DoseTime.night]);
    expect(saved.food, Food.after);
    expect(storage.medicinePhotos[saved.photo], '/tmp/strip.jpg');
    // Shown at each time of day it's taken.
    expect(find.text('Syrup'), findsNWidgets(2));
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Afternoon'), findsNothing);
    expect(find.text('Night'), findsOneWidget);

    final row = find.byKey(ValueKey('medicine-night-${saved.id}'));
    await tap(tester, row);
    expect(find.text('Edit medicine'), findsOneWidget);
    expect(
      textOf(tester, find.byKey(const ValueKey('medicine-name'))),
      'Syrup',
    );
    await tap(tester, find.text('Remove'));
    expect(find.text('Add photo'), findsOneWidget);
    await tap(tester, find.text('Morning').last);
    await tap(tester, find.text('Afternoon').last);
    await tap(tester, find.text('Before food'));
    await tap(tester, find.text('Save'));
    final changed = storage.medicines['a']!.single;
    expect(changed.id, saved.id);
    expect(changed.photo, isNull);
    expect(changed.times, [DoseTime.afternoon, DoseTime.night]);
    expect(find.textContaining('Before food'), findsNWidgets(2));
    for (final alert in alerts.medicines) {
      expect([(12, 0), (19, 0)], contains((alert.at.hour, alert.at.minute)));
    }
    expect(
      alerts.medicines.last.at,
      DateTime(now.year, now.month, now.day + 2, 19),
    );
    expect(find.textContaining('12:00\u00a0PM'), findsOneWidget);
    expect(find.textContaining('7:00\u00a0PM'), findsOneWidget);
    // Turned off, it stays on the schedule without an alert.
    await tap(tester, row);
    expect(alerts.asked, 3);
    await tap(tester, find.text('Remind me'));
    await tap(tester, find.text('Save'));
    expect(storage.medicines['a']!.single.remind, isFalse);
    expect(alerts.medicines, isEmpty);
    expect(find.textContaining('7:00\u00a0PM'), findsNothing);
    await tap(tester, row);
    await tap(tester, find.text('Remind me'));
    await tap(tester, find.text('Save'));
    expect(alerts.asked, 4);
    expect(alerts.medicines, isNotEmpty);
    expect(find.text('Morning'), findsNothing);

    await tap(tester, row);
    await tap(tester, find.text('Delete medicine'));
    await tap(tester, find.text('Cancel'));
    expect(storage.medicines['a'], hasLength(1));
    await tap(tester, find.text('Delete medicine'));
    await tap(tester, find.text('Delete'));
    expect(storage.medicines['a'], isEmpty);
    expect(alerts.medicines, isEmpty);
    expect(find.textContaining('No medicines yet'), findsOneWidget);
  });

  test('medicine alerts are set for each day until the last', () async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
        sick('b', ['Rash'], DateTime(2026, 1, 5)),
      ];
    final store = FamilyStore(storage);
    await store.load();
    final stored = store.members.single;
    final [a, b] = storage.sicknesses['1']!;
    Medicine med(
      String name,
      DoseTime time,
      Food food,
      int? days, {
      bool remind = true,
    }) => Medicine(
      id: name,
      name: name,
      times: [time],
      food: food,
      addedAt: DateTime(2026, 1, 5, 9),
      remind: remind,
      days: days,
    );
    await store.saveMedicine(
      stored,
      a,
      med('Syrup', DoseTime.night, Food.before, 3),
    );
    await store.saveMedicine(
      stored,
      b,
      med('Cream', DoseTime.night, Food.before, 1),
    );
    await store.saveMedicine(
      stored,
      b,
      med('Quiet', DoseTime.night, Food.before, 9, remind: false),
    );
    await store.saveMedicine(
      stored,
      a,
      med('Tablet', DoseTime.morning, Food.after, 2),
    );

    await store.syncMedicineReminders(now: DateTime(2026, 1, 5, 8));
    expect(
      [
        for (final alert in alerts.medicines)
          (alert.at, alert.title, alert.body),
      ],
      [
        (
          DateTime(2026, 1, 5, 10),
          'Morning medicine',
          'Time for Sam to take Tablet, after food.',
        ),
        (
          DateTime(2026, 1, 5, 19),
          'Night medicines',
          'Time for Sam to take Syrup and Cream (last day), before food.',
        ),
        (
          DateTime(2026, 1, 6, 10),
          'Morning medicine',
          'Time for Sam to take Tablet (last day), after food.',
        ),
        (
          DateTime(2026, 1, 6, 19),
          'Night medicine',
          'Time for Sam to take Syrup, before food.',
        ),
        (
          DateTime(2026, 1, 7, 19),
          'Night medicine',
          'Time for Sam to take Syrup (last day), before food.',
        ),
      ],
    );

    // Times already passed are skipped.
    await store.syncMedicineReminders(now: DateTime(2026, 1, 6, 12));
    expect(alerts.medicines.map((alert) => alert.at), [
      DateTime(2026, 1, 6, 19),
      DateTime(2026, 1, 7, 19),
    ]);
    // Once finished, nothing is left.
    await store.syncMedicineReminders(now: DateTime(2026, 1, 8, 6));
    expect(alerts.medicines, isEmpty);

    // Deleting a sickness takes its medicines out of the alerts.
    await store.deleteSickness(stored, b);
    await store.syncMedicineReminders(now: DateTime(2026, 1, 5, 8));
    expect(
      alerts.medicines[1].body,
      'Time for Sam to take Syrup, before food.',
    );
  });

  test('medicine alerts keep within what the phone holds', () async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    final store = FamilyStore(storage);
    await store.load();
    final stored = store.members.single;
    final sickness = storage.sicknesses['1']!.single;
    await store.saveMedicine(
      stored,
      sickness,
      Medicine(
        id: 'long',
        name: 'Long',
        times: DoseTime.values,
        food: Food.after,
        addedAt: DateTime(2026, 1, 5, 9),
        remind: true,
        days: 60,
      ),
    );
    await store.syncMedicineReminders(now: DateTime(2026, 1, 5, 8));
    expect(alerts.medicines, hasLength(FamilyStore.medicineAlertLimit));
    expect(alerts.medicines.first.at, DateTime(2026, 1, 5, 10));

    // Saved before days were asked: a week at a time.
    await store.saveMedicine(
      stored,
      sickness,
      Medicine(
        id: 'long',
        name: 'Long',
        times: [DoseTime.night],
        food: Food.after,
        addedAt: DateTime(2026, 1, 5, 9),
        remind: true,
      ),
    );
    await store.syncMedicineReminders(now: DateTime(2026, 3, 1, 8));
    expect(alerts.medicines, hasLength(7));
    expect(alerts.medicines.last.at, DateTime(2026, 3, 7, 21));
  });

  testWidgets('finished medicines are listed apart', (tester) async {
    final now = DateTime.now();
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ]
      ..medicines['a'] = [
        Medicine(
          id: 'done',
          name: 'Done syrup',
          times: [DoseTime.morning],
          food: Food.after,
          addedAt: DateTime(now.year, now.month, now.day - 10, 9),
          remind: true,
          days: 3,
        ),
        Medicine(
          id: 'now',
          name: 'Current tablet',
          times: [DoseTime.morning],
          food: Food.before,
          addedAt: DateTime(now.year, now.month, now.day - 1, 9),
          remind: true,
          days: 5,
        ),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    expect(find.text('Finished'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('medicine-finished-done')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('medicine-morning-done')), findsNothing);
    expect(find.textContaining('3 days, until'), findsOneWidget);
    expect(find.textContaining('Day 2 of 5'), findsOneWidget);
    // Set when the app opened.
    expect(alerts.medicines, isNotEmpty);
    expect(
      alerts.medicines.every((a) => a.body.contains('Current tablet')),
      isTrue,
    );
  });

  testWidgets('the medicine schedule is shared as a picture', (tester) async {
    final share = sharing..reset();
    final folder = Directory.systemTemp.createTempSync('schedule');
    shareFolder = () async => folder;
    addTearDown(() {
      shareFolder = getTemporaryDirectory;
      folder.deleteSync(recursive: true);
    });
    final now = DateTime.now();
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough', 'Fever'], DateTime(2026, 1, 5)),
      ]
      ..medicines['a'] = [
        Medicine(
          id: 'syrup',
          name: 'Cough syrup',
          times: [DoseTime.morning, DoseTime.night],
          food: Food.after,
          addedAt: DateTime(now.year, now.month, now.day - 1, 9),
          days: 5,
          photo: 'syrup.jpg',
        ),
        Medicine(
          id: 'tablet',
          name: 'Paracetamol',
          times: [DoseTime.afternoon],
          food: Food.before,
          addedAt: DateTime(now.year, now.month, now.day, 9),
        ),
        Medicine(
          id: 'done',
          name: 'Old drops',
          times: [DoseTime.morning],
          food: Food.after,
          addedAt: DateTime(now.year, now.month, now.day - 10, 9),
          days: 2,
        ),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough, Fever'));
    await tap(tester, find.byTooltip('Share schedule'));

    final card = find.byType(ScheduleCard);
    Finder inCard(String text) =>
        find.descendant(of: card, matching: find.text(text));
    expect(inCard('For Sam'), findsOneWidget);
    expect(inCard('Cough, Fever'), findsOneWidget);
    // Only what is still being taken.
    expect(inCard('Cough syrup'), findsNWidgets(2));
    expect(inCard('Paracetamol'), findsOneWidget);
    expect(inCard('Old drops'), findsNothing);
    expect(inCard('After food · at 10:00 AM'), findsOneWidget);
    expect(inCard('After food · at 9:00 PM'), findsOneWidget);
    expect(inCard('Before food · at 12:00 PM'), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.textContaining('Day 2 of 5')),
      findsNWidgets(2),
    );

    // The picture is drawn and saved for real, outside the test's clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('Share'));
      for (var i = 0; i < 50 && share.shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pump();
    final picture = File(share.shared.single);
    expect(p.basename(picture.path), 'Medicine schedule - Sam.png');
    // A PNG, three times the card's width.
    final bytes = picture.readAsBytesSync();
    expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
    final width = ByteData.sublistView(bytes, 16, 20).getUint32(0);
    // The card, and a white frame around it.
    expect(width, (ScheduleCard.width + 24) * 3);
  });

  testWidgets('a finished schedule has nothing to share', (tester) async {
    final now = DateTime.now();
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ]
      ..medicines['a'] = [
        Medicine(
          id: 'done',
          name: 'Old drops',
          times: [DoseTime.morning],
          food: Food.after,
          addedAt: DateTime(now.year, now.month, now.day - 10, 9),
          days: 2,
        ),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    expect(find.byTooltip('Share schedule'), findsNothing);
  });

  testWidgets('a prescription fills the medicine schedule, once checked', (
    tester,
  ) async {
    final picker = FakePicker();
    final realPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = realPicker);
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    reading.lines['/none/Prescription/rx.jpg'] = [
      'Dr. Meera Rao',
      '1. Tab Paracetamol 500 mg  1-0-1  x 5 days  after food',
      '2. Tab Cetirizine 10 mg  HS  5 days',
      '3. Syp Ascoril 5 ml',
      'Advice: plenty of fluids',
    ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    picker.next = ['/tmp/rx.jpg'];
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, find.byKey(const ValueKey('category-Prescription')));
    await tap(tester, find.text('Take a photo'));

    expect(find.text('Medicines on the prescription'), findsOneWidget);
    expect(find.text('Paracetamol 500 mg'), findsOneWidget);
    expect(find.text('Morning, Night · After food · 5 days'), findsOneWidget);
    expect(
      find.text('Not read: before or after food. Tap to add.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Not read: when to take it, before or after food, how many days. '
        'Tap to add.',
      ),
      findsOneWidget,
    );
    // Only what was read in full is chosen at first.
    expect(find.text('Add 1 medicine'), findsOneWidget);

    // Filling in what's missing chooses it.
    await tap(tester, find.text('Cetirizine 10 mg'));
    expect(find.text('Check medicine'), findsOneWidget);
    expect(
      textOf(tester, find.byKey(const ValueKey('medicine-name'))),
      'Cetirizine 10 mg',
    );
    expect(textOf(tester, find.byKey(const ValueKey('medicine-days'))), '5');
    await tap(tester, find.text('After food').last);
    await tap(tester, find.text('Save'));
    expect(find.text('Check medicine'), findsNothing);
    expect(find.text('Night · After food · 5 days'), findsOneWidget);
    expect(find.text('Add 2 medicines'), findsOneWidget);

    await tap(tester, find.text('Add 2 medicines'));
    expect(find.text('Medicines on the prescription'), findsNothing);
    expect(find.text('Added 2 medicines to the schedule.'), findsOneWidget);
    expect(
      [for (final medicine in storage.medicines['a']!) medicine.name],
      ['Paracetamol 500 mg', 'Cetirizine 10 mg'],
    );
    final cetirizine = storage.medicines['a']![1];
    expect(cetirizine.times, [DoseTime.night]);
    expect(cetirizine.food, Food.after);
    expect(cetirizine.days, 5);
    expect(alerts.medicines, isNotEmpty);
    // The schedule shows them straight away.
    await tester.dragUntilVisible(
      find.byKey(ValueKey('medicine-night-${cetirizine.id}')),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    expect(find.byKey(ValueKey('medicine-night-${cetirizine.id}')), findsOne);
  });

  testWidgets('add medicine reads a prescription chosen and previewed', (
    tester,
  ) async {
    final picker = FakePicker();
    final realPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = realPicker);
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ]
      ..photos['a'] = ['/none/Evidence/rash.jpg', '/none/Prescription/old.jpg'];
    reading.lines['/none/Prescription/old.jpg'] = [
      'Tab Azithral 200 1-0-0 3 days after food',
    ];
    reading.lines['/none/Prescription/new.jpg'] = [
      'Medicines  Frequency  Duration',
      '1  Syrup Ascoril 5 ml  6 hourly  5 Days  After Food',
      '2  Drop Babygesic  6 hourly  SOS  After Food',
    ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    await tap(tester, find.byTooltip('Add medicine'));
    await tap(tester, find.text('From a prescription'));

    // Only prescriptions are offered.
    expect(find.text('Choose a prescription'), findsOneWidget);
    expect(find.byKey(const ValueKey('prescription-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('prescription-1')), findsNothing);

    // Each is previewed first, and another can be chosen.
    await tap(tester, find.byKey(const ValueKey('prescription-0')));
    expect(find.text('Preview'), findsOneWidget);
    await tap(tester, find.text('Choose another'));
    expect(find.text('Choose a prescription'), findsOneWidget);
    expect(reading.readFrom, isEmpty);

    // A new photo is kept as a prescription, then previewed.
    picker.next = ['/tmp/new.jpg'];
    await tap(tester, find.text('Choose from Photos'));
    expect(storage.photos['a'], contains('/none/Prescription/new.jpg'));
    expect(find.text('Preview'), findsOneWidget);
    await tap(tester, find.text('Read this'));
    expect(reading.readFrom, ['/none/Prescription/new.jpg']);
    expect(find.text('Medicines on the prescription'), findsOneWidget);
    expect(find.text('Ascoril 5 ml'), findsOneWidget);
    expect(
      find.text('5 ml · Morning, Afternoon, Night · After food · 5 days'),
      findsOneWidget,
    );
    // Only when needed: not ticked for set times.
    expect(find.textContaining('Only when needed (SOS)'), findsOneWidget);
    expect(find.text('Add 1 medicine'), findsOneWidget);
    await tap(tester, find.text('Add 1 medicine'));
    expect(find.text('Added 1 medicine to the schedule.'), findsOneWidget);
    expect(
      [for (final medicine in storage.medicines['a']!) medicine.name],
      ['Ascoril 5 ml'],
    );
    // The schedule shows it, and the gallery has the new photo.
    expect(find.text('Ascoril 5 ml'), findsWidgets);
    expect(find.text('Gallery (3)'), findsOneWidget);
  });

  testWidgets("a prescription that can't be read adds nothing", (tester) async {
    final picker = FakePicker();
    final realPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = realPicker);
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    reading.fails = true;
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    picker.next = ['/tmp/rx.jpg'];
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, find.byKey(const ValueKey('category-Prescription')));
    await tap(tester, find.text('Take a photo'));
    expect(tester.takeException(), isA<PlatformException>());
    expect(find.textContaining("Couldn't read the prescription"), findsOne);
    await tap(tester, find.text('Close'));
    // The photo is still kept.
    expect(storage.photos['a'], hasLength(1));
    expect(storage.medicines['a'] ?? const [], isEmpty);

    // Other photos aren't read.
    reading.fails = false;
    picker.next = ['/tmp/bill.jpg'];
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, find.byKey(const ValueKey('category-Bills')));
    await tap(tester, find.text('Take a photo'));
    expect(reading.readFrom, ['/none/Prescription/rx.jpg']);
  });

  testWidgets('sample text is shown as an example', (tester) async {
    await pumpScreen(tester, FakeStorage([]));
    await tap(tester, find.text('Add a member').first);
    expect(find.text('Ex: Priya Sharma'), findsOneWidget);
  });

  testWidgets('gender is asked only where the relationship does not say it', (
    tester,
  ) async {
    final storage = FakeStorage([]);
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Add a member').first);
    expect(find.text('Gender (optional)'), findsNothing);
    await tap(tester, find.text('Son'));
    expect(find.text('Gender (optional)'), findsNothing);
    await tap(tester, find.text('Me'));
    expect(find.text('Gender (optional)'), findsOneWidget);
    await tap(tester, find.text('Female'));
    await type(tester, find.byType(TextField).first, 'Pat');
    await tap(tester, find.text('Save'));
    expect(storage.saved.single.gender, Gender.female);
  });

  testWidgets('body and vitals: readings, flags, BMI and ideal weight', (
    tester,
  ) async {
    final storage = FakeStorage([
      FamilyMember(
        name: 'Pat',
        relationship: Relationship.self,
        dateOfBirth: DateTime(1990, 5, 1),
        chosenGender: Gender.male,
      ),
    ]);
    final at = DateTime(2026, 12, 1, 9);
    storage
      ..weights['1'] = [
        TrackerEntry<WeightUnit>(at: at, value: 85, unit: WeightUnit.kg),
      ]
      ..heights['1'] = [
        TrackerEntry<HeightUnit>(at: at, value: 177.8, unit: HeightUnit.cm),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Pat'));
    // The latest of each, at a glance.
    expect(find.text('Body & Vitals'), findsOneWidget);
    expect(find.text('85 kg'), findsOneWidget);
    expect(find.text('26.9'), findsOneWidget);
    expect(find.text('Not added'), findsNWidgets(2));
    expect(find.text('Weight Tracker'), findsNothing);

    await openBodyVitals(tester);
    expect(find.text('BMI 26.9'), findsOneWidget);
    expect(find.text('Overweight'), findsOneWidget);
    expect(find.text('Ideal weight: 73 kg'), findsOneWidget);
    expect(find.text('Healthy range: 58.5 kg to 78.7 kg'), findsOneWidget);
    expect(find.textContaining('For a man of 177.8 cm'), findsOneWidget);

    await tap(tester, find.byTooltip('Add blood pressure'));
    await tap(tester, find.text('Save'));
    expect(find.text('Enter both numbers'), findsOneWidget);
    await type(tester, find.byKey(const ValueKey('pressure-high')), '90');
    await type(tester, find.byKey(const ValueKey('pressure-low')), '120');
    await tap(tester, find.text('Save'));
    expect(find.text('The top number is the bigger one'), findsOneWidget);
    await type(tester, find.byKey(const ValueKey('pressure-high')), '150');
    await type(tester, find.byKey(const ValueKey('pressure-low')), '95');
    await type(tester, find.byKey(const ValueKey('pressure-pulse')), '80');
    await tap(tester, find.text('Save'));
    final reading = storage.pressures['1']!.single;
    expect((reading.value, reading.low, reading.pulse), (150.0, 95.0, 80));
    expect(find.text('150/95 mmHg'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.textContaining('Pulse 80'), findsOneWidget);

    await tap(tester, find.byTooltip('Add blood sugar'));
    await type(tester, find.byKey(const ValueKey('glucose-value')), '98');
    await tap(tester, find.text('Save'));
    expect(find.text('Choose when it was taken'), findsOneWidget);
    await tap(tester, find.text('Fasting'));
    await tap(tester, find.text('Save'));
    expect(storage.sugars['1']!.single.tag, 'fasting');
    expect(find.text('98 mg/dL'), findsOneWidget);
    expect(find.textContaining('Fasting ·'), findsOneWidget);
    // Normal, so not marked.
    expect(find.text('High'), findsOneWidget);

    await tap(tester, find.byTooltip('Back'));
    expect(find.text('150/95 mmHg'), findsOneWidget);
    expect(find.text('98 mg/dL'), findsOneWidget);
  });

  testWidgets('children get no adult ideal weight', (tester) async {
    final storage = FakeStorage([
      FamilyMember(
        name: 'Kid',
        relationship: Relationship.daughter,
        dateOfBirth: DateTime(2022),
      ),
    ]);
    final at = DateTime(2026, 12, 1);
    storage
      ..weights['1'] = [
        TrackerEntry<WeightUnit>(at: at, value: 16, unit: WeightUnit.kg),
      ]
      ..heights['1'] = [
        TrackerEntry<HeightUnit>(at: at, value: 105, unit: HeightUnit.cm),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Kid'));
    await openBodyVitals(tester);
    expect(find.text('BMI 14.5'), findsOneWidget);
    expect(find.text('Underweight'), findsNothing);
    expect(find.textContaining('read on a growth chart'), findsOneWidget);
    expect(find.textContaining('Ideal weight'), findsNothing);
  });

  testWidgets('medicines before food come first at each time', (tester) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    final now = DateTime.now();
    storage.medicines['a'] = [
      Medicine(
        id: 'm1',
        name: 'Syrup',
        times: const [DoseTime.morning],
        food: Food.after,
        addedAt: now,
      ),
      Medicine(
        id: 'm2',
        name: 'Tablet',
        times: const [DoseTime.morning],
        food: Food.before,
        addedAt: now,
      ),
    ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    // Added second, but taken first.
    expect(
      tester.getTopLeft(find.text('Tablet')).dy,
      lessThan(tester.getTopLeft(find.text('Syrup')).dy),
    );
  });

  testWidgets('only one profile can be Me', (tester) async {
    final storage = FakeStorage([
      const FamilyMember(name: 'Arun', relationship: Relationship.self),
    ]);
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Add a member').first);
    expect(find.text('Arun is already Me.'), findsOneWidget);
    await tap(tester, find.text('Me'));
    await type(tester, find.byType(TextField).first, 'Pat');
    await tap(tester, find.text('Save'));
    expect(find.text('Choose a relationship'), findsOneWidget);
    expect(storage.saved, hasLength(1));
    await tap(tester, find.text('Spouse'));
    await tap(tester, find.text('Save'));
    expect(storage.saved, hasLength(2));

    // Arun can still be edited as Me.
    await tap(tester, find.byTooltip('Edit Arun'));
    expect(find.textContaining('is already Me'), findsNothing);
    await tap(tester, find.text('Save'));
    expect(
      storage.saved.where((m) => m.relationship == Relationship.self),
      hasLength(1),
    );
  });

  testWidgets(
    'a reading can be added for an earlier date, newest shown first',
    (tester) async {
      final storage = FakeStorage([sam]);
      final now = DateTime.now();
      storage.weights['1'] = [
        TrackerEntry<WeightUnit>(
          at: now.subtract(const Duration(hours: 1)),
          value: 70,
          unit: WeightUnit.kg,
        ),
      ];
      await pumpScreen(tester, storage);
      await tap(tester, find.text('Sam'));
      await openBodyVitals(tester);
      await tap(tester, find.byTooltip('Add weight'));
      expect(find.text('Now'), findsOneWidget);
      await type(tester, inputOf('weight'), '64');
      // A year back.
      await tap(tester, find.byKey(const ValueKey('reading-when')));
      await tester.drag(
        find.byKey(const ValueKey('year-wheel')),
        const Offset(0, 44),
      );
      await tester.pumpAndSettle();
      // Only the date is asked.
      await tap(tester, find.text('OK'));
      expect(find.text('Now'), findsNothing);
      final lastYear = DateTime(now.year - 1, now.month, now.day, 12);
      final dates = MaterialLocalizations.of(tester.element(find.text('Save')));
      expect(find.text(dates.formatMediumDate(lastYear)), findsOneWidget);
      await tap(tester, find.text('Save'));

      final saved = storage.weights['1']!;
      expect(saved.map((entry) => entry.value), [64.0, 70.0]);
      expect(saved.first.at, lastYear);
      expect(saved.first.dateOnly, isTrue);
      expect(saved.last.dateOnly, isFalse);
      // The latest is still shown, and the list is newest first.
      expect(tester.widget<Text>(shownWeight).data, '70 kg');
      await tap(tester, shownWeight);
      expect(
        tester.getTopLeft(find.text('70 kg').last).dy,
        lessThan(tester.getTopLeft(find.text('64 kg')).dy),
      );
      // Shown with its date alone.
      expect(find.text(dates.formatShortDate(lastYear)), findsWidgets);
      expect(
        find.textContaining('${dates.formatShortDate(lastYear)},'),
        findsNothing,
      );
    },
  );

  test('a reading for an earlier day keeps only its date', () {
    final now = readingTime(null);
    expect(now.dateOnly, isFalse);
    expect(DateTime.now().difference(now.at).inSeconds, lessThan(2));
    final earlier = readingTime(DateTime(2026, 3, 4));
    expect(earlier, (at: DateTime(2026, 3, 4, 12), dateOnly: true));
    final entry = TrackerEntry(
      at: earlier.at,
      dateOnly: true,
      value: 60,
      unit: WeightUnit.kg,
    );
    expect(
      TrackerEntry.fromJson(entry.toJson(), WeightUnit.values).dateOnly,
      isTrue,
    );
    expect(
      TrackerEntry.fromJson({
        'at': '2026-03-04T06:00:00.000Z',
        'value': 60,
        'unit': 'kg',
      }, WeightUnit.values).dateOnly,
      isFalse,
    );
  });

  test('medicine reminder times', () {
    String at(DoseTime time, Food food) => clockLabel(remindAt(time, food));
    expect(at(DoseTime.morning, Food.before), '7:30 AM');
    expect(at(DoseTime.morning, Food.after), '10:00 AM');
    expect(at(DoseTime.afternoon, Food.before), '12:00 PM');
    expect(at(DoseTime.afternoon, Food.after), '2:00 PM');
    expect(at(DoseTime.night, Food.before), '7:00 PM');
    expect(at(DoseTime.night, Food.after), '9:00 PM');
  });

  testWidgets('photos are added, picked, shared and deleted', (tester) async {
    final picker = FakePicker();
    final share = sharing..reset();
    final realPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = picker;
    addTearDown(() {
      ImagePickerPlatform.instance = realPicker;
    });
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    await tap(tester, find.text('Gallery'));
    expect(find.textContaining('No photos yet'), findsOneWidget);
    Finder category(PhotoCategory category) =>
        find.byKey(ValueKey('category-${category.folder}'));
    Finder filter(String label) => find.textContaining(RegExp('^$label \\('));

    // A category has to be chosen first.
    await tap(tester, find.byTooltip('Add photos'));
    expect(find.text('Evidence'), findsOneWidget);
    await tap(tester, find.text('Take a photo'));
    expect(find.text('Choose a category first'), findsOneWidget);
    await tap(tester, find.text('Choose from Photos'));
    expect(picker.sources, isEmpty);

    // Closing the camera without a photo changes nothing.
    await tap(tester, category(PhotoCategory.evidence));
    expect(find.text('Choose a category first'), findsNothing);
    await tap(tester, find.text('Take a photo'));
    expect(picker.sources, [ImageSource.camera]);
    expect(storage.photos, isEmpty);

    await tap(tester, find.text('Details'));
    picker.next = ['/tmp/1.jpg'];
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, category(PhotoCategory.prescription));
    await tap(tester, find.text('Take a photo'));
    // A prescription is read for medicines; this one has none.
    expect(reading.readFrom, ['/none/Prescription/1.jpg']);
    await tap(tester, find.text('Close'));
    expect(find.text('1 photo'), findsOneWidget);
    picker.next = ['/tmp/3.jpg', '/tmp/2.jpg'];
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, category(PhotoCategory.bills));
    await tap(tester, find.text('Choose from Photos'));
    expect(storage.photos['a'], [
      '/none/Bills/3.jpg',
      '/none/Bills/2.jpg',
      '/none/Prescription/1.jpg',
    ]);
    expect(find.text('3 photos'), findsOneWidget);
    expect(find.text('Gallery (3)'), findsOneWidget);
    for (final label in [
      'All (3)',
      'Evidence (0)',
      'Prescription (1)',
      'Bills (2)',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(filter('No category'), findsNothing);

    Finder photo(int index) => find.byKey(ValueKey('photo-$index'));
    expect(find.bySemanticsLabel('Photo 1 of 3, Bills'), findsOneWidget);
    await tap(tester, photo(1));
    expect(find.byType(PhotoViewer), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));
    expect(find.byType(PhotoViewer), findsNothing);
    // Swiped down far enough, it closes; a little, it springs back.
    await tap(tester, photo(1));
    await tester.drag(find.byType(PageView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewer), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewer), findsNothing);
    // Swiping up does nothing.
    await tap(tester, photo(1));
    await tester.drag(find.byType(PageView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewer), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));

    // Filtering.
    await tap(tester, filter('Bills'));
    expect(find.text('2 photos'), findsOneWidget);
    await tap(tester, filter('Evidence'));
    expect(find.text('No Evidence photos yet.'), findsOneWidget);
    expect(find.text('Select'), findsNothing);
    expect(photo(0), findsNothing);
    // Photos added to another category are kept in view.
    picker.next = ['/tmp/4.jpg'];
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, category(PhotoCategory.bills));
    await tap(tester, find.text('Take a photo'));
    expect(find.text('4 photos'), findsOneWidget);
    await tap(tester, find.text('Select'));
    await tap(tester, photo(0));
    await tap(tester, find.byTooltip('Delete selected photos'));
    await tap(tester, find.text('Delete'));
    expect(find.text('3 photos'), findsOneWidget);

    await tap(tester, find.text('Select'));
    await tap(tester, find.text('Share'));
    expect(share.shared, isEmpty);
    await tap(tester, photo(0));
    await tap(tester, photo(2));
    expect(find.text('2 selected'), findsOneWidget);
    // Backing out of sharing keeps what was picked.
    share.status = ShareResultStatus.dismissed;
    await tap(tester, find.text('Share'));
    expect(share.shared, ['/none/Bills/3.jpg', '/none/Prescription/1.jpg']);
    expect(find.text('2 selected'), findsOneWidget);
    share.status = ShareResultStatus.success;
    await tap(tester, find.text('Share'));
    expect(find.text('3 photos'), findsOneWidget);

    // Moving to another category.
    await tap(tester, filter('Bills'));
    await tester.longPress(photo(1));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tap(
      tester,
      find.byTooltip('Move selected photos to another category'),
    );
    expect(find.text('Move photo to'), findsOneWidget);
    await tap(tester, category(PhotoCategory.evidence));
    expect(storage.photos['a']![1], '/none/Evidence/2.jpg');
    expect(find.text('1 photo'), findsOneWidget);
    expect(find.text('Evidence (1)'), findsOneWidget);
    await tap(tester, filter('All'));

    await tester.longPress(photo(1));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Delete selected photos'));
    await tap(tester, find.text('Cancel').last);
    expect(storage.photos['a'], hasLength(3));
    await tap(tester, find.text('Select all'));
    expect(find.text('3 selected'), findsOneWidget);
    await tap(tester, find.text('Select none'));
    await tap(tester, photo(1));
    await tap(tester, find.byTooltip('Delete selected photos'));
    await tap(tester, find.text('Delete'));
    expect(storage.photos['a'], [
      '/none/Bills/3.jpg',
      '/none/Prescription/1.jpg',
    ]);
    expect(find.text('2 photos'), findsOneWidget);
  });

  testWidgets('photos added before categories can be given one', (
    tester,
  ) async {
    final storage = FakeStorage([sam])
      ..sicknesses['1'] = [
        sick('a', ['Cough'], DateTime(2026, 1, 5)),
      ]
      ..photos['a'] = ['/none/2.jpg', '/none/Bills/1.jpg'];
    await pumpScreen(tester, storage);
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Cough'));
    await tap(tester, find.text('Gallery (2)'));
    await tap(tester, find.text('No category (1)'));
    expect(find.text('1 photo'), findsOneWidget);
    await tap(tester, find.text('Select'));
    await tap(tester, find.byKey(const ValueKey('photo-0')));
    storage.failing = true;
    await tap(
      tester,
      find.byTooltip('Move selected photos to another category'),
    );
    await tap(tester, find.byKey(const ValueKey('category-Bills')));
    expect(tester.takeException(), isStateError);
    expect(find.text("Couldn't move. Please try again."), findsOneWidget);
    storage.failing = false;
    await tap(
      tester,
      find.byTooltip('Move selected photos to another category'),
    );
    await tap(tester, find.byKey(const ValueKey('category-Bills')));
    expect(storage.photos['a'], ['/none/Bills/2.jpg', '/none/Bills/1.jpg']);
    // Back to all of them, as the No category filter has gone.
    expect(find.textContaining('No category'), findsNothing);
    expect(find.text('2 photos'), findsOneWidget);
    final all = find.byKey(const ValueKey('filter-all'));
    expect(tester.widget<ChoiceChip>(all).selected, isTrue);
    await tap(tester, find.byTooltip('Add photos'));
    await tap(tester, find.byKey(const ValueKey('category-Bills')));
    expect(
      tester.getSemantics(find.byKey(const ValueKey('category-Bills'))),
      isSemantics(isSelected: true, isButton: true),
    );
  });

  testWidgets('the gallery fits a small phone with large text', (tester) async {
    await pumpScreen(
      tester,
      FakeStorage([sam])
        ..sicknesses['1'] = [
          sick('a', ['Fever'], DateTime(2026, 1, 5)),
        ]
        ..photos['a'] = ['/none/1.jpg', '/none/2.jpg'],
      size: const Size(320, 568),
      textScale: 2,
    );
    await tap(tester, find.text('Sam'));
    await tap(tester, find.text('Fever'));
    await tap(tester, find.text('Gallery (2)'));
    await tap(tester, find.text('Select'));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('photo-0')));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tap(tester, find.byTooltip('Add photos'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sickness screens fit a small phone with large text', (
    tester,
  ) async {
    final long = ['Persistent dry cough', 'Pneumonoultramicroscopic' * 3];
    await pumpScreen(
      tester,
      FakeStorage([sam])
        ..sicknesses['1'] = [sick('a', long, DateTime(2026, 1, 5))]
        ..notes['a'] = [
          Note.typed('Pneumonoultramicroscopic' * 4),
          Note.spoken(const Duration(hours: 1)),
        ]
        ..reminders['a'] = TemperatureReminder(
          everyHours: 12,
          next: DateTime(2026, 12, 30, 23, 45),
        )
        ..medicines['a'] = [
          Medicine.create(
            name: 'Pneumonoultramicroscopic' * 3,
            times: DoseTime.values,
            food: Food.before,
          ),
        ],
      size: const Size(320, 568),
      textScale: 2,
    );
    await tap(tester, find.text('Sam'));
    await tap(tester, find.byTooltip('Add sickness'));
    await tap(tester, find.text('Save'));
    expect(find.text('Choose the date it started'), findsOneWidget);
    Navigator.of(tester.element(find.text('Symptoms'))).pop();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('sickness-a')));
    expect(find.byType(SicknessDetailsScreen), findsOneWidget);
    await tap(tester, find.byTooltip('Edit symptoms'));
    await tap(tester, option('Swollen glands'));
    await tap(tester, find.text('Save'));
    await tap(tester, find.byTooltip('Add medicine'));
    expect(find.text('From a prescription'), findsOneWidget);
    await tap(tester, find.text('Type it in'));
    await tap(tester, find.text('Save'));
    Navigator.of(tester.element(find.text('Add medicine').last)).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Play voice message'));
    await tap(tester, find.byTooltip('Add note'));
    await tap(tester, find.text('Save'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await pumpScreen(
      tester,
      FakeStorage([sam]),
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await tap(tester, find.byTooltip('Edit Sam'));
    await tap(tester, find.byKey(const ValueKey('conditions')));
    await tap(tester, find.text('Other').last);
    expect(tester.takeException(), isNull);
  });

  test('the version shown is the version released', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $appVersion.0+'));
    final changes = File('CHANGELOG.md').readAsStringSync();
    expect(changes, startsWith('# Changes\n\n## v$appVersion\n'));
  });

  testWidgets('lists many members with long names', (tester) async {
    await pumpScreen(
      tester,
      FakeStorage([
        for (var i = 1; i <= 12; i++)
          FamilyMember(
            name: 'Person $i with a very long family name that keeps going',
            relationship: Relationship.grandparent,
            dateOfBirth: DateTime(1950),
            bloodGroup: BloodGroup.abPositive,
          ),
      ]),
      textScale: 1.5,
    );
    expect(find.text('12 members'), findsOneWidget);
    // Always in view, however long the list is.
    expect(find.text('v$appVersion').hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Person 12'), 200);
    expect(tester.takeException(), isNull);
  });
}
