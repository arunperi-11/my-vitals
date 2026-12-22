import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../theme/app_colors.dart';
import 'photo_category.dart';
import 'sickness.dart';

/// How a medicine is to be added.
enum AddMedicineWay { prescription, typed }

/// Asks whether to add a medicine from a prescription or type it in.
Future<AddMedicineWay?> showAddMedicineChoice(BuildContext context) =>
    showModalBottomSheet<AddMedicineWay>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.mist,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Add medicine',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 16),
            for (final (way, icon, title, detail) in const [
              (
                AddMedicineWay.prescription,
                Icons.document_scanner_outlined,
                'From a prescription',
                'Choose a photo of it, and its medicines are read for you '
                    'to check.',
              ),
              (
                AddMedicineWay.typed,
                Icons.edit_outlined,
                'Type it in',
                'Enter the name, dose, when to take it and for how many days.',
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Icon(icon, color: AppColors.green, size: 28),
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(detail),
                    onTap: () => Navigator.of(context).pop(way),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

/// Asks which prescription to read: one in the gallery, or a new photo,
/// each previewed first. Gives the photo chosen, kept in the gallery.
Future<File?> choosePrescription(
  BuildContext context, {
  required FamilyStore store,
  required FamilyMember member,
  required Sickness sickness,
  VoidCallback? onPhotoAdded,
}) => Navigator.of(context).push(
  MaterialPageRoute<File>(
    builder: (_) => PrescriptionPicker(
      store: store,
      member: member,
      sickness: sickness,
      onPhotoAdded: onPhotoAdded,
    ),
  ),
);

class PrescriptionPicker extends StatefulWidget {
  const PrescriptionPicker({
    super.key,
    required this.store,
    required this.member,
    required this.sickness,
    this.onPhotoAdded,
  });

  final FamilyStore store;
  final FamilyMember member;
  final Sickness sickness;

  /// Told when a new photo is kept in the gallery.
  final VoidCallback? onPhotoAdded;

  @override
  State<PrescriptionPicker> createState() => _PrescriptionPickerState();
}

class _PrescriptionPickerState extends State<PrescriptionPicker> {
  /// Null until read.
  List<File>? _photos;
  bool _busy = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<List<File>> _all() =>
      widget.store.loadPhotos(widget.member, widget.sickness);

  Future<void> _load() async {
    try {
      final photos = await _all();
      if (!mounted) return;
      setState(
        () => _photos = [
          for (final photo in photos)
            if (PhotoCategory.of(photo) == PhotoCategory.prescription) photo,
        ],
      );
    } catch (error, stack) {
      _report(error, stack, "The photos couldn't be read.");
      if (mounted) setState(() => _photos = []);
    }
  }

  void _report(Object error, StackTrace stack, String message) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    if (mounted) setState(() => _failure = message);
  }

  /// Shows [photo] large, to be sure it's the right one.
  Future<void> _preview(File photo) async {
    final chosen = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PrescriptionPreview(photo: photo)),
    );
    if (chosen == true && mounted) Navigator.of(context).pop(photo);
  }

  Future<void> _add(ImageSource source) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      // Without the full metadata, iOS needs no access to the whole library.
      final picked = await ImagePicker().pickImage(
        source: source,
        requestFullMetadata: false,
      );
      if (picked == null) return;
      final before = {for (final photo in await _all()) photo.path};
      await widget.store.addPhotos(widget.member, widget.sickness, [
        picked.path,
      ], PhotoCategory.prescription);
      widget.onPhotoAdded?.call();
      // The picked file is gone once copied in; the copy is kept.
      final added = (await _all()).where(
        (photo) => !before.contains(photo.path),
      );
      await _load();
      if (added.isNotEmpty && mounted) await _preview(added.first);
    } on PlatformException catch (error, stack) {
      if (error.code.startsWith('camera_access')) {
        if (mounted) {
          setState(
            () => _failure =
                'To take photos, allow the camera for SwasthyaOne in Settings.',
          );
        }
      } else {
        _report(error, stack, "Couldn't get the photo. Please try again.");
      }
    } catch (error, stack) {
      _report(error, stack, "Couldn't save the photo. Please try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    return Scaffold(
      backgroundColor: AppColors.mist,
      appBar: AppBar(
        backgroundColor: AppColors.mist,
        title: const Text('Choose a prescription'),
      ),
      body: photos == null
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      photos.isEmpty
                          ? 'No prescriptions in the gallery yet. Take a '
                                'photo of one, or choose it from Photos.'
                          : 'Tap a prescription to see it larger, then read '
                                'it. Or add a new photo of one.',
                      style: const TextStyle(color: AppColors.inkSoft),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 180,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 3 / 4,
                        ),
                    itemCount: photos.length,
                    itemBuilder: (context, index) => Semantics(
                      button: true,
                      label: 'Prescription ${index + 1} of ${photos.length}',
                      child: GestureDetector(
                        key: ValueKey('prescription-$index'),
                        onTap: () => _preview(photos[index]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            photos[index],
                            fit: BoxFit.cover,
                            cacheWidth: 360,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: AppColors.leaf,
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_failure case final failure?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    failure,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.alert),
                  ),
                ),
              Row(
                children: [
                  for (final (icon, label, source) in const [
                    (
                      Icons.photo_camera_outlined,
                      'Take a photo',
                      ImageSource.camera,
                    ),
                    (
                      Icons.photo_library_outlined,
                      'Choose from Photos',
                      ImageSource.gallery,
                    ),
                  ]) ...[
                    if (source == ImageSource.gallery) const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _add(source),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 54),
                          side: const BorderSide(color: AppColors.green),
                        ),
                        icon: Icon(icon, size: 20),
                        label: Text(label, textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A prescription shown large, to zoom in and be sure it's the right one
/// before it's read.
class PrescriptionPreview extends StatelessWidget {
  const PrescriptionPreview({super.key, required this.photo});

  final File photo;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: const Text('Preview'),
    ),
    body: InteractiveViewer(
      maxScale: 5,
      child: Center(
        child: Image.file(
          photo,
          semanticLabel: 'The prescription',
          errorBuilder: (_, _, _) => const Icon(
            Icons.broken_image_outlined,
            color: Colors.white,
            size: 48,
          ),
        ),
      ),
    ),
    bottomNavigationBar: ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 54),
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                  ),
                  child: const Text('Choose another'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 54),
                    backgroundColor: AppColors.green,
                  ),
                  child: const Text('Read this'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
