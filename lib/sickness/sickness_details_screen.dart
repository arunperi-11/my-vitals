import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import '../theme/confirm_dialog.dart';
import '../theme/detail_screen.dart';
import '../tracker/tracker.dart';
import '../tracker/tracker_section.dart';
import 'add_photos_sheet.dart';
import 'known_symptoms.dart';
import 'medicine_section.dart';
import 'notes_section.dart';
import 'photo_category.dart';
import 'photo_gallery.dart';
import 'prescription_sheet.dart';
import 'sickness.dart';
import 'sickness_sheet.dart';
import 'temperature_reminder_card.dart';

/// Screen 4, "Sickness details": one sickness, opened from the DMV. Closes with
/// true when it was deleted.
class SicknessDetailsScreen extends StatefulWidget {
  const SicknessDetailsScreen({
    super.key,
    required this.store,
    required this.member,
    required this.sickness,
    required this.onEdited,
  });

  final FamilyStore store;
  final FamilyMember member;
  final Sickness sickness;

  /// Told of every change to [sickness].
  final ValueChanged<Sickness> onEdited;

  @override
  State<SicknessDetailsScreen> createState() => _SicknessDetailsScreenState();
}

class _SicknessDetailsScreenState extends State<SicknessDetailsScreen>
    with SingleTickerProviderStateMixin {
  static const _galleryTab = 1;

  late final _tabs = TabController(length: 2, vsync: this)
    ..addListener(() => setState(() {}));

  late Sickness _sickness = widget.sickness;

  /// Keeps temperatures in view if the fever is taken off the symptoms.
  bool _hasTemperatures = false;
  TemperatureReading _latestTemperature = const TemperatureReading.unknown();

  /// Null until read.
  List<File>? _photos;
  PhotoFilter _filter = PhotoFilter.all;

  /// Changed to read the medicines again, after some are added here.
  int _medicinesRead = 0;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPhotos());
    if (!_sickness.hasFever) unawaited(_checkTemperatures());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _checkTemperatures() async {
    var any = true;
    try {
      final entries = await widget.store.loadEntries(
        widget.member,
        temperatureTracker,
        sickness: _sickness,
      );
      any = entries.isNotEmpty;
    } catch (_) {
      // The tracker itself says that they can't be read.
    }
    if (mounted) setState(() => _hasTemperatures = any);
  }

  Future<void> _edit() => showSicknessSheet(
    context,
    member: widget.member,
    editing: _sickness,
    onSave: (edited) async {
      await widget.store.updateSickness(widget.member, edited);
      widget.onEdited(edited);
      await _checkTemperatures();
      if (!mounted) return;
      setState(() => _sickness = edited);
      // Their folder may have a new name.
      await _loadPhotos();
    },
  );

  Future<void> _loadPhotos() async {
    try {
      final photos = await widget.store.loadPhotos(widget.member, _sickness);
      if (mounted) setState(() => _photos = photos);
    } catch (error, stack) {
      _report(error, stack, "The photos couldn't be read.");
    }
  }

  void _report(Object error, StackTrace stack, String message) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    _say(message);
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addPhotos() async {
    final choice = await showAddPhotosSheet(context);
    if (choice == null || !mounted) return;
    final (category, source) = choice;

    final List<XFile> picked;
    try {
      // Without the full metadata, iOS needs no access to the whole library.
      final picker = ImagePicker();
      picked = source == ImageSource.camera
          ? [
              ?await picker.pickImage(
                source: source,
                requestFullMetadata: false,
              ),
            ]
          : await picker.pickMultiImage(requestFullMetadata: false);
    } on PlatformException catch (error, stack) {
      if (error.code.startsWith('camera_access')) {
        _say('To take photos, allow the camera for SwasthyaOne in Settings.');
      } else {
        _report(error, stack, "Couldn't get the photo. Please try again.");
      }
      return;
    }
    if (picked.isEmpty || !mounted) return;
    _tabs.animateTo(_galleryTab);
    final paths = [for (final photo in picked) photo.path];
    final before = {for (final photo in _photos ?? const <File>[]) photo.path};
    try {
      await widget.store.addPhotos(widget.member, _sickness, paths, category);
      // Keep the new photos in view.
      if (!_filter.matchesCategory(category)) {
        setState(() => _filter = PhotoFilter.all);
      }
    } catch (error, stack) {
      _report(error, stack, "Couldn't save the photo. Please try again.");
      await _loadPhotos();
      return;
    }
    await _loadPhotos();
    // The picked files are gone once copied in; read the copies kept.
    final added = [
      for (final photo in _photos ?? const <File>[])
        if (!before.contains(photo.path)) photo.path,
    ];
    if (category == PhotoCategory.prescription && added.isNotEmpty && mounted) {
      await _fillSchedule(added);
    }
  }

  /// Reads the medicines on a prescription into the schedule, once checked.
  Future<void> _fillSchedule(List<String> photos) async {
    final sickness = _sickness;
    final added = await showPrescriptionSheet(
      context,
      photos: photos,
      onAdd: (medicines) async {
        for (final (medicine, photo) in medicines) {
          await widget.store.saveMedicine(
            widget.member,
            sickness,
            medicine,
            newPhoto: photo,
          );
        }
      },
    );
    if (added == null || added == 0 || !mounted) return;
    setState(() => _medicinesRead++);
    _tabs.animateTo(0);
    _say(
      added == 1
          ? 'Added 1 medicine to the schedule.'
          : 'Added $added medicines to the schedule.',
    );
  }

  Future<void> _movePhotos(List<File> photos, PhotoCategory category) async {
    try {
      await widget.store.movePhotos(photos, category);
    } finally {
      await _loadPhotos();
    }
    // Its chip is gone once every photo has a category.
    if (mounted &&
        _filter == PhotoFilter.none &&
        !(_photos ?? const []).any(PhotoFilter.none.matches)) {
      setState(() => _filter = PhotoFilter.all);
    }
  }

  Future<void> _deletePhotos(List<File> photos) async {
    try {
      await widget.store.deletePhotos(photos);
    } finally {
      await _loadPhotos();
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: 'Delete sickness?',
      message:
          'This permanently deletes this sickness with its temperatures, '
          'reminder, medicines, '
          "notes and photos. It can't be undone.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.store.deleteSickness(widget.member, _sickness);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final count = _photos?.length ?? 0;
    return DetailScreen(
      title: 'Sickness details',
      action: IconButton.filled(
        onPressed: _busy ? null : _addPhotos,
        tooltip: 'Add photos',
        icon: const Icon(Icons.photo_camera_rounded),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            controller: _tabs,
            labelColor: AppColors.ink,
            unselectedLabelColor: AppColors.inkSoft,
            indicatorColor: AppColors.green,
            dividerColor: AppColors.leaf,
            tabs: [
              const Tab(text: 'Details'),
              Tab(text: count == 0 ? 'Gallery' : 'Gallery ($count)'),
            ],
          ),
          Expanded(
            // Keeps both as they were when switching between them.
            child: IndexedStack(
              index: _tabs.index,
              sizing: StackFit.expand,
              children: [
                DetailScroll(child: _buildDetails()),
                PhotoGallery(
                  photos: _photos,
                  filter: _filter,
                  onFilter: (filter) => setState(() => _filter = filter),
                  onMove: _movePhotos,
                  onDelete: _deletePhotos,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetails() {
    final sickness = _sickness;
    final age = widget.member.exactAgeOn(sickness.startedOn);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetail('Member', widget.member.name),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: _Label('Symptoms')),
                    IconButton(
                      onPressed: _busy ? null : _edit,
                      tooltip: 'Edit symptoms',
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final symptom in sickness.symptoms)
                  _SymptomRow(
                    name: symptom,
                    description: knownSymptom(symptom)?.description,
                  ),
                const SizedBox(height: 16),
                _buildDetail(
                  'Date started',
                  MaterialLocalizations.of(context)
                      .formatShortDate(sickness.startedOn),
                ),
                if (age != null) ...[
                  const SizedBox(height: 16),
                  _buildDetail('Age at the time', age),
                ],
              ],
            ),
          ),
        ),
        if (sickness.hasFever || _hasTemperatures) ...[
          const SizedBox(height: 24),
          TrackerSection(
            tracker: temperatureTracker,
            store: widget.store,
            member: widget.member,
            sickness: sickness,
            onEntries: (entries) => setState(
              () => _latestTemperature = TemperatureReading(
                entries.isEmpty ? null : entries.last.at,
              ),
            ),
          ),
          TemperatureReminderCard(
            store: widget.store,
            member: widget.member,
            sickness: sickness,
            latest: _latestTemperature,
          ),
        ],
        const SizedBox(height: 24),
        MedicineSection(
          key: ValueKey(_medicinesRead),
          onPhotoAdded: _loadPhotos,
          store: widget.store,
          member: widget.member,
          sickness: sickness,
        ),
        const SizedBox(height: 24),
        NotesSection(
          store: widget.store,
          member: widget.member,
          sickness: sickness,
        ),
        if (_failed) const ErrorText("Couldn't delete. Please try again."),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: _busy ? null : _delete,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.alert,
            minimumSize: const Size(48, 48),
          ),
          icon: const Icon(Icons.delete_outline_rounded, size: 20),
          label: const Text('Delete sickness'),
        ),
      ],
    );
  }

  Widget _buildDetail(String label, String value) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
  );
}

/// A symptom, with what it means when it's one from the list.
class _SymptomRow extends StatelessWidget {
  const _SymptomRow({required this.name, required this.description});

  final String name;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final description = this.description;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.mist,
          border: const Border(
            left: BorderSide(color: AppColors.green, width: 3),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (description != null) ...[
              const SizedBox(height: 2),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
