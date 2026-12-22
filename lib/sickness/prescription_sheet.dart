import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import 'medicine.dart';
import 'medicine_sheet.dart';
import 'photo_viewer.dart';
import 'prescription_reader.dart';
import 'reminders.dart';

/// Reads the medicines on prescription [photos], on the phone, and asks
/// which to add to the schedule, each checked first. Gives how many were
/// added.
Future<int?> showPrescriptionSheet(
  BuildContext context, {
  required List<String> photos,
  required Future<void> Function(List<(Medicine, String?)> medicines) onAdd,
}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.mist,
  builder: (_) => _PrescriptionSheet(photos: photos, onAdd: onAdd),
);

/// A medicine read from the prescription, and what the person made of it.
class _Found {
  // One taken only when needed isn't chosen for set times unless asked.
  _Found(this.draft) : chosen = draft.complete && !draft.asNeeded;

  MedicineDraft draft;

  /// Set once checked in the medicine sheet.
  Medicine? checked;
  String? photo;
  bool chosen;

  /// What would be added, or null while something is missing.
  Medicine? get medicine =>
      checked ??
      (draft.complete
          ? Medicine.create(
              name: draft.name,
              times: [
                for (final time in DoseTime.values)
                  if (draft.times.contains(time)) time,
              ],
              food: draft.food!,
              days: draft.days,
              dose: draft.dose,
            )
          : null);
}

class _PrescriptionSheet extends StatefulWidget {
  const _PrescriptionSheet({required this.photos, required this.onAdd});

  final List<String> photos;
  final Future<void> Function(List<(Medicine, String?)> medicines) onAdd;

  @override
  State<_PrescriptionSheet> createState() => _PrescriptionSheetState();
}

class _PrescriptionSheetState extends State<_PrescriptionSheet> {
  /// Null while reading.
  List<_Found>? _found;
  bool _unreadable = false;
  bool _busy = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final drafts = <MedicineDraft>[];
    try {
      for (final photo in widget.photos) {
        drafts.addAll(readPrescriptionPieces(await textReader.read(photo)));
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) setState(() => _unreadable = true);
      return;
    }
    if (mounted) {
      setState(() => _found = [for (final draft in drafts) _Found(draft)]);
    }
  }

  Future<void> _check(_Found found) => showMedicineSheet(
    context,
    draft: switch (found.checked) {
      final medicine? => MedicineDraft(
        name: medicine.name,
        times: medicine.times.toSet(),
        food: medicine.food,
        days: medicine.days,
        dose: medicine.dose,
      ),
      null => found.draft,
    },
    pickedPhoto: found.photo,
    onSave: (medicine, photo) async {
      setState(() {
        found
          ..checked = medicine
          ..photo = photo
          ..chosen = true;
        _failure = null;
      });
    },
  );

  List<_Found> get _chosen => [
    for (final found in _found ?? const <_Found>[])
      if (found.chosen && found.medicine != null) found,
  ];

  Future<void> _add() async {
    final chosen = _chosen;
    if (chosen.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final medicines = [
        for (final found in chosen) (found.medicine!, found.photo),
      ];
      if (medicines.any((medicine) => medicine.$1.remind) &&
          !await reminders.allow()) {
        if (mounted) {
          setState(() {
            _busy = false;
            _failure =
                'Notifications are off for SwasthyaOne. Turn them on in '
                'Settings to get reminders, or tap each medicine and turn '
                'off Remind me.';
          });
        }
        return;
      }
      await widget.onAdd(medicines);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = "Couldn't add them. Please try again.";
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(chosen.length);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return SingleChildScrollView(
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
              'Medicines on the prescription',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 12),
          _buildPhotos(),
          const SizedBox(height: 16),
          if (_unreadable)
            ..._buildEnd(
              "Couldn't read the prescription. Add its medicines with + in "
              'Medicine Schedule.',
            )
          else if (found == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  CircularProgressIndicator(color: AppColors.green),
                  SizedBox(height: 16),
                  Text('Reading the prescription…'),
                ],
              ),
            )
          else if (found.isEmpty)
            ..._buildEnd(
              'No medicines could be read from the photo. Add them with + '
              'in Medicine Schedule.',
            )
          else ...[
            const Text(
              'Read on this phone. Check each one against the prescription, '
              'and tap one to change it or fill in what is missing.',
              style: TextStyle(fontSize: 14, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 12),
            for (final each in found) _buildFound(each),
            if (_failure case final failure?) ErrorText(failure),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy || _chosen.isEmpty ? null : _add,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
              child: Text(switch (_chosen.length) {
                0 => 'Choose medicines to add',
                1 => 'Add 1 medicine',
                final count => 'Add $count medicines',
              }),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildEnd(String message) => [
    Text(message),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: () => Navigator.of(context).pop(),
      style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
      child: const Text('Close'),
    ),
  ];

  Widget _buildPhotos() => SizedBox(
    height: 88,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: widget.photos.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) => Semantics(
        button: true,
        label: 'View the prescription',
        child: GestureDetector(
          onTap: () => openPhotoViewer(context, [
            for (final photo in widget.photos) File(photo),
          ], index),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(widget.photos[index]),
              width: 88,
              height: 88,
              fit: BoxFit.cover,
              cacheWidth: 264,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => Container(
                width: 88,
                height: 88,
                color: AppColors.leaf,
                child: const Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildFound(_Found found) {
    final medicine = found.medicine;
    final missing = [
      if (found.draft.times.isEmpty && found.checked == null) 'when to take it',
      if (found.draft.food == null && found.checked == null)
        'before or after food',
      if (found.draft.days == null && found.checked == null) 'how many days',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('found-${found.draft.name}'),
          onTap: () => _check(found),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
            child: Row(
              children: [
                Checkbox(
                  value: found.chosen && medicine != null,
                  activeColor: AppColors.green,
                  semanticLabel: 'Add ${(medicine?.name ?? found.draft.name)}',
                  onChanged: medicine == null
                      ? null
                      : (on) => setState(() => found.chosen = on ?? false),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        medicine?.name ?? found.draft.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (found.draft.asNeeded && found.checked == null)
                        const Text(
                          'Only when needed (SOS), so it has no set days. '
                          'Tap to add it with set times.',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.inkSoft,
                          ),
                        )
                      else if (medicine != null)
                        Text(
                          _summary(medicine),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.inkSoft,
                          ),
                        )
                      else
                        Text(
                          'Not read: ${missing.join(', ')}. Tap to add.',
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.alert,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.edit_outlined, color: AppColors.green),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Such as "2.5 ml · Morning, Night · After food · 5 days".
  static String _summary(Medicine medicine) => [
    ?medicine.dose,
    medicine.times.map((time) => time.label).join(', '),
    medicine.food.label,
    if (medicine.days case final days?) days == 1 ? '1 day' : '$days days',
  ].join(' · ');
}
