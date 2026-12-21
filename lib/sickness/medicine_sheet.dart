import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import 'medicine.dart';

/// Asks for a medicine's name, photo, when it's taken and whether before or
/// after food. Or for changes to it when [editing], which can also delete it.
Future<void> showMedicineSheet(
  BuildContext context, {
  Medicine? editing,
  File? photo,
  required Future<void> Function(Medicine medicine, String? newPhoto) onSave,
  Future<void> Function()? onDelete,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.mist,
  builder: (_) => _MedicineSheet(
    editing: editing,
    photo: photo,
    onSave: onSave,
    onDelete: onDelete,
  ),
);

class _MedicineSheet extends StatefulWidget {
  const _MedicineSheet({
    required this.editing,
    required this.photo,
    required this.onSave,
    required this.onDelete,
  });

  final Medicine? editing;
  final File? photo;
  final Future<void> Function(Medicine medicine, String? newPhoto) onSave;
  final Future<void> Function()? onDelete;

  @override
  State<_MedicineSheet> createState() => _MedicineSheetState();
}

class _MedicineSheetState extends State<_MedicineSheet> {
  late final _name = TextEditingController(text: widget.editing?.name);
  late final Set<DoseTime> _times = {...?widget.editing?.times};
  late Food? _food = widget.editing?.food;

  /// The photo kept, or null once removed.
  late File? _kept = widget.photo;

  /// A photo just taken or chosen.
  String? _picked;
  bool _checked = false;
  bool _busy = false;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _typed => _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<void> _pickPhoto() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.mist,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (icon, label, source) in const [
              (Icons.photo_camera_outlined, 'Take a photo', ImageSource.camera),
              (
                Icons.photo_library_outlined,
                'Choose from Photos',
                ImageSource.gallery,
              ),
            ])
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(icon, color: AppColors.green),
                title: Text(label),
                onTap: () => Navigator.of(context).pop(source),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        requestFullMetadata: false,
        maxWidth: 1600,
      );
      if (picked != null && mounted) setState(() => _picked = picked.path);
    } on PlatformException catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(
          () => _failure = error.code.startsWith('camera_access')
              ? 'To take photos, allow the camera for My Vitals in Settings.'
              : "Couldn't get the photo. Please try again.",
        );
      }
    }
  }

  void _removePhoto() => setState(() {
    _picked = null;
    _kept = null;
  });

  Future<void> _save() async {
    if (_busy) return;
    final name = _typed;
    final food = _food;
    setState(() {
      _checked = true;
      _failure = null;
    });
    if (name.isEmpty || _times.isEmpty || food == null) return;
    final times = [
      for (final time in DoseTime.values)
        if (_times.contains(time)) time,
    ];
    final editing = widget.editing;
    final medicine = editing == null
        ? Medicine.create(name: name, times: times, food: food)
        : editing.copyWith(
            name: name,
            times: times,
            food: food,
            // A new photo is named when saved.
            photo: () => _kept == null ? null : editing.photo,
          );
    await _run(() => widget.onSave(medicine, _picked));
  }

  Future<void> _delete() async {
    final onDelete = widget.onDelete;
    if (onDelete == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete medicine?'),
        content: Text(
          'This permanently deletes ${widget.editing!.name} and its photo. '
          "It can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.alert),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(onDelete, failure: "Couldn't delete. Please try again.");
  }

  Future<void> _run(
    Future<void> Function() action, {
    String failure = "Couldn't save. Please try again.",
  }) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = failure;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _buildPhoto() {
    final picked = _picked;
    final file = picked == null ? _kept : File(picked);
    if (file == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _pickPhoto,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 54),
            side: const BorderSide(color: AppColors.green),
          ),
          icon: const Icon(Icons.add_a_photo_outlined, size: 20),
          label: const Text('Add photo'),
        ),
      );
    }
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.file(
            file,
            width: 96,
            height: 96,
            fit: BoxFit.cover,
            cacheWidth: 300,
            semanticLabel: 'Photo of the medicine',
            errorBuilder: (_, _, _) => Container(
              width: 96,
              height: 96,
              color: AppColors.leaf,
              child: const Icon(Icons.broken_image_outlined),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Wrap(
            spacing: 4,
            children: [
              TextButton(onPressed: _pickPhoto, child: const Text('Change')),
              TextButton(
                onPressed: _removePhoto,
                style: TextButton.styleFrom(foregroundColor: AppColors.alert),
                child: const Text('Remove'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  ChoiceChip _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) => ChoiceChip(
    label: Text(label),
    avatar: icon == null ? null : Icon(icon, size: 18),
    selected: selected,
    showCheckmark: false,
    selectedColor: AppColors.leaf,
    backgroundColor: AppColors.white,
    side: BorderSide(color: selected ? AppColors.green : AppColors.leaf),
    onSelected: (_) => onTap(),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.editing == null ? 'Add medicine' : 'Edit medicine',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const FieldLabel('Name'),
        TextField(
          key: const ValueKey('medicine-name'),
          controller: _name,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Paracetamol 500 mg',
            counterText: '',
          ),
        ),
        if (_checked && _typed.isEmpty)
          const ErrorText('Enter the name of the medicine'),
        const FieldLabel('Photo'),
        _buildPhoto(),
        const FieldLabel('When to take it'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (time, icon) in const [
              (DoseTime.morning, Icons.wb_twilight_rounded),
              (DoseTime.afternoon, Icons.light_mode_outlined),
              (DoseTime.night, Icons.bedtime_outlined),
            ])
              _chip(
                label: time.label,
                icon: icon,
                selected: _times.contains(time),
                onTap: () => setState(() {
                  if (!_times.remove(time)) _times.add(time);
                }),
              ),
          ],
        ),
        if (_checked && _times.isEmpty)
          const ErrorText('Choose when to take it'),
        const FieldLabel('Food'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final food in Food.values)
              _chip(
                label: food.label,
                selected: _food == food,
                onTap: () => setState(() => _food = food),
              ),
          ],
        ),
        if (_checked && _food == null)
          const ErrorText('Choose before or after food'),
        if (_failure case final failure?) ErrorText(failure),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
          child: const Text('Save'),
        ),
        if (widget.onDelete != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              onPressed: _busy ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: AppColors.alert),
              child: const Text('Delete medicine'),
            ),
          ),
      ],
    ),
  );
}
