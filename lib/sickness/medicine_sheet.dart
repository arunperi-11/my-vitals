import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import 'medicine.dart';
import 'prescription_reader.dart';
import 'reminders.dart';

/// Asks for a medicine's name, photo, when it's taken and whether before or
/// after food. Or for changes to it when [editing], which can also delete it.
/// A [draft] read from a prescription fills it in, to be checked.
Future<void> showMedicineSheet(
  BuildContext context, {
  Medicine? editing,
  MedicineDraft? draft,
  File? photo,
  String? pickedPhoto,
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
    draft: draft,
    photo: photo,
    pickedPhoto: pickedPhoto,
    onSave: onSave,
    onDelete: onDelete,
  ),
);

class _MedicineSheet extends StatefulWidget {
  const _MedicineSheet({
    required this.editing,
    required this.draft,
    required this.photo,
    required this.pickedPhoto,
    required this.onSave,
    required this.onDelete,
  });

  final Medicine? editing;
  final MedicineDraft? draft;
  final File? photo;

  /// A photo chosen earlier and not yet saved.
  final String? pickedPhoto;
  final Future<void> Function(Medicine medicine, String? newPhoto) onSave;
  final Future<void> Function()? onDelete;

  @override
  State<_MedicineSheet> createState() => _MedicineSheetState();
}

class _MedicineSheetState extends State<_MedicineSheet> {
  late final _name = TextEditingController(
    text: widget.editing?.name ?? widget.draft?.name,
  );
  late final _dose = TextEditingController(
    text: widget.editing?.dose ?? widget.draft?.dose,
  );
  late final _days = TextEditingController(
    text: (widget.editing?.days ?? widget.draft?.days)?.toString(),
  );
  late final Set<DoseTime> _times = {
    ...?widget.editing?.times,
    ...?widget.draft?.times,
  };
  late Food? _food = widget.editing?.food ?? widget.draft?.food;
  late bool _remind = widget.editing?.remind ?? true;

  /// Notifications are turned off for the app.
  bool _denied = false;

  /// The photo kept, or null once removed.
  late File? _kept = widget.photo;

  /// A photo just taken or chosen.
  late String? _picked = widget.pickedPhoto;
  bool _checked = false;
  bool _busy = false;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _days.dispose();
    super.dispose();
  }

  String get _typed => _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// From 1 to 365, or null.
  int? get _dayCount => switch (int.tryParse(_days.text.trim())) {
    final days? when days >= 1 && days <= 365 => days,
    _ => null,
  };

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
              ? 'To take photos, allow the camera for SwasthyaOne in Settings.'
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
    final days = _dayCount;
    if (name.isEmpty || _times.isEmpty || food == null || days == null) {
      return;
    }
    if (_remind && widget.editing?.remind != true && !await _allowed()) {
      return;
    }
    final times = [
      for (final time in DoseTime.values)
        if (_times.contains(time)) time,
    ];
    final editing = widget.editing;
    final typedDose = _dose.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final dose = typedDose.isEmpty ? null : typedDose;
    final medicine = editing == null
        ? Medicine.create(
            name: name,
            times: times,
            food: food,
            days: days,
            dose: dose,
          )
        : editing.copyWith(
            days: days,
            dose: () => dose,
            name: name,
            times: times,
            food: food,
            // A new photo is named when saved.
            photo: () => _kept == null ? null : editing.photo,
          );
    final changed = medicine.copyWith(remind: _remind);
    await _run(() => widget.onSave(changed, _picked));
  }

  Future<bool> _allowed() async {
    setState(() => _busy = true);
    var allowed = false;
    try {
      allowed = await reminders.allow();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _denied = !allowed;
      });
    }
    return allowed && mounted;
  }

  /// Such as "At 7:30 AM and 7:00 PM, with a soft chime."
  String get _when {
    final food = _food;
    if (food == null || _times.isEmpty) {
      return 'A soft chime at each time to take it, until the last day.';
    }
    final clocks = [
      for (final time in DoseTime.values)
        if (_times.contains(time)) clockLabel(remindAt(time, food)),
    ];
    final listed = clocks.length == 1
        ? clocks.single
        : '${clocks.sublist(0, clocks.length - 1).join(', ')} '
              'and ${clocks.last}';
    final days = _dayCount;
    final until = days == null
        ? ''
        : days == 1
        ? ' for 1 day'
        : ' for $days days';
    return 'At $listed$until, with a soft chime.';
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

  String _dateOf(DateTime day) =>
      MaterialLocalizations.of(context).formatShortMonthDay(day);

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
  Widget build(BuildContext context) => Padding(
    // Above the keyboard, so the field being typed in can scroll into view.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.editing != null
                  ? 'Edit medicine'
                  : widget.draft != null
                  ? 'Check medicine'
                  : 'Add medicine',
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
              hintText: 'Ex: Paracetamol 500 mg',
              counterText: '',
            ),
          ),
          if (_checked && _typed.isEmpty)
            const ErrorText('Enter the name of the medicine'),
          const FieldLabel('Dose (optional)'),
          TextField(
            key: const ValueKey('medicine-dose'),
            controller: _dose,
            maxLength: 30,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              hintText: 'Ex: 5 ml or 1 tablet',
              helperText: 'How much to take each time.',
              counterText: '',
            ),
          ),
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
          const FieldLabel('For how many days'),
          TextField(
            key: const ValueKey('medicine-days'),
            controller: _days,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 3,
            onChanged: (_) => setState(() {}),
            // The number pad has no key to close it.
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: InputDecoration(
              hintText: 'Ex: 5',
              counterText: '',
              suffixText: 'days',
              helperText: switch (widget.editing) {
                final editing? =>
                  'Counted from ${_dateOf(editing.startedOn)}, '
                      'when it was added.',
                null => 'Counted from today.',
              },
            ),
          ),
          if (_checked && _dayCount == null)
            const ErrorText('Enter how many days to take it, from 1 to 365'),
          const SizedBox(height: 16),
          Material(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              value: _remind,
              onChanged: (on) => setState(() {
                _remind = on;
                _denied = false;
              }),
              activeTrackColor: AppColors.green,
              secondary: const Icon(
                Icons.notifications_active_outlined,
                color: AppColors.green,
              ),
              title: const Text('Remind me'),
              subtitle: Text(_when),
            ),
          ),
          if (_denied)
            const ErrorText(
              'Notifications are off for SwasthyaOne. Turn them on in Settings '
              'to get reminders, or turn off Remind me.',
            ),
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
    ),
  );
}
