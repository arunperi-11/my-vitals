import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../theme/app_colors.dart';
import '../theme/section_heading.dart';
import 'medicine.dart';
import 'medicine_sheet.dart';
import 'photo_viewer.dart';
import 'prescription_picker.dart';
import 'prescription_sheet.dart';
import 'schedule_share.dart';
import 'sickness.dart';

/// The medicines of a sickness, as a schedule: what to take in the morning,
/// afternoon and at night.
class MedicineSection extends StatefulWidget {
  const MedicineSection({
    super.key,
    required this.store,
    required this.member,
    required this.sickness,
    this.onPhotoAdded,
  });

  final FamilyStore store;
  final FamilyMember member;
  final Sickness sickness;

  /// Told when a prescription photo is added to the gallery from here.
  final VoidCallback? onPhotoAdded;

  @override
  State<MedicineSection> createState() => _MedicineSectionState();
}

class _MedicineSectionState extends State<MedicineSection> {
  static const _softStyle = TextStyle(fontSize: 14, color: AppColors.inkSoft);

  /// In the order added. Null until read.
  List<Medicine>? _medicines;
  bool _unreadable = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final medicines = await widget.store.loadMedicines(
        widget.member,
        widget.sickness,
      );
      if (mounted) setState(() => _medicines = medicines);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) setState(() => _unreadable = true);
    }
  }

  Future<void> _open([Medicine? medicine]) => showMedicineSheet(
    context,
    editing: medicine,
    photo: medicine?.photo == null ? null : _photoOf(medicine!),
    onSave: (changed, newPhoto) async {
      await widget.store.saveMedicine(
        widget.member,
        widget.sickness,
        changed,
        newPhoto: newPhoto,
      );
      await _load();
    },
    onDelete: medicine == null
        ? null
        : () async {
            await widget.store.deleteMedicine(
              widget.member,
              widget.sickness,
              medicine,
            );
            await _load();
          },
  );

  /// From a prescription, read for checking, or typed in.
  Future<void> _add() async {
    final way = await showAddMedicineChoice(context);
    if (!mounted) return;
    switch (way) {
      case AddMedicineWay.typed:
        await _open();
      case AddMedicineWay.prescription:
        await _fromPrescription();
      case null:
        break;
    }
  }

  Future<void> _fromPrescription() async {
    final photo = await choosePrescription(
      context,
      store: widget.store,
      member: widget.member,
      sickness: widget.sickness,
      onPhotoAdded: widget.onPhotoAdded,
    );
    if (photo == null || !mounted) return;
    final added = await showPrescriptionSheet(
      context,
      photos: [photo.path],
      onAdd: (medicines) async {
        try {
          for (final (medicine, newPhoto) in medicines) {
            await widget.store.saveMedicine(
              widget.member,
              widget.sickness,
              medicine,
              newPhoto: newPhoto,
            );
          }
        } finally {
          await _load();
        }
      },
    );
    if (added == null || added == 0 || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added == 1
                ? 'Added 1 medicine to the schedule.'
                : 'Added $added medicines to the schedule.',
          ),
        ),
      );
  }

  File _photoOf(Medicine medicine) =>
      widget.store.medicinePhoto(widget.member, widget.sickness, medicine);

  @override
  Widget build(BuildContext context) {
    final medicines = _medicines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: 'Medicine Schedule',
          addTooltip: 'Add medicine',
          // Adding to a list that couldn't be read would replace it.
          onAdd: medicines == null ? null : _add,
          extra: switch (medicines
              ?.where((m) => !m.finishedBy(_now))
              .toList()) {
            final current? when current.isNotEmpty => IconButton.filled(
              onPressed: () => openScheduleShare(
                context,
                member: widget.member,
                sickness: widget.sickness,
                medicines: current,
                photoOf: _photoOf,
              ),
              tooltip: 'Share schedule',
              icon: const Icon(Icons.ios_share_rounded),
            ),
            _ => null,
          },
        ),
        const SizedBox(height: 12),
        if (_unreadable)
          const Text(
            "The medicines couldn't be read. They are still on this device.",
            style: TextStyle(fontSize: 14, color: AppColors.alert),
          )
        else if (medicines == null)
          const SizedBox.shrink()
        else if (medicines.isEmpty)
          Material(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(24),
            child: const Padding(
              padding: EdgeInsets.fromLTRB(28, 20, 28, 20),
              child: Text(
                'No medicines yet. Press + to add one, with a photo and '
                'when to take it.',
                style: _softStyle,
              ),
            ),
          )
        else ...[
          for (final time in DoseTime.values)
            if (beforeFoodFirst(
                  medicines.where(
                    (m) => m.times.contains(time) && !m.finishedBy(_now),
                  ),
                )
                case final taken when taken.isNotEmpty)
              _buildTime(time, taken),
          if (medicines.where((m) => m.finishedBy(_now)).toList()
              case final finished when finished.isNotEmpty)
            _buildFinished(finished),
        ],
      ],
    );
  }

  /// Read once a frame, so a schedule left open moves on at midnight when
  /// next drawn.
  DateTime get _now => DateTime.now();

  String _dateOf(DateTime day) =>
      MaterialLocalizations.of(context).formatShortMonthDay(day);

  Widget _buildFinished(List<Medicine> finished) => _card(
    icon: Icons.check_circle_outline_rounded,
    title: 'Finished',
    children: [for (final medicine in finished) _buildMedicine(null, medicine)],
  );

  Widget _buildTime(DoseTime time, List<Medicine> taken) => _card(
    icon: switch (time) {
      DoseTime.morning => Icons.wb_twilight_rounded,
      DoseTime.afternoon => Icons.light_mode_outlined,
      DoseTime.night => Icons.bedtime_outlined,
    },
    title: time.label,
    children: [for (final medicine in taken) _buildMedicine(time, medicine)],
  );

  Widget _card({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(icon, size: 20, color: AppColors.green),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ...children,
          const SizedBox(height: 6),
        ],
      ),
    ),
  );

  /// Such as "Day 2 of 5", or for a finished medicine "5 days, until Dec 25".
  String? _course(Medicine medicine, {required bool finished}) {
    final (days, last) = (medicine.days, medicine.lastDay);
    if (days == null || last == null) return null;
    if (finished) {
      return '$days day${days == 1 ? '' : 's'}, until ${_dateOf(last)}';
    }
    return 'Day ${medicine.dayOf(_now)} of $days';
  }

  /// [time] is null for a finished medicine.
  Widget _buildMedicine(DoseTime? time, Medicine medicine) {
    final photo = medicine.photo == null ? null : _photoOf(medicine);
    final course = _course(medicine, finished: time == null);
    return InkWell(
      key: ValueKey('medicine-${time?.name ?? 'finished'}-${medicine.id}'),
      onTap: () => _open(medicine),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            if (photo == null)
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.mist,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.medication_outlined,
                  color: AppColors.green,
                ),
              )
            else
              Semantics(
                button: true,
                label: 'View photo of ${medicine.name}',
                child: GestureDetector(
                  onTap: () => openPhotoViewer(context, [photo], 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      photo,
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                      cacheWidth: 160,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    medicine.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      text: [medicine.howToTake, ?course].join(' · '),
                      children: [
                        if (medicine.remind && time != null) ...[
                          const TextSpan(text: '\n'),
                          const WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              Icons.notifications_active_outlined,
                              size: 15,
                              color: AppColors.green,
                              semanticLabel: 'Reminder at',
                            ),
                          ),
                          TextSpan(
                            text:
                                // Kept on one line.
                                ' ${clockLabel(remindAt(time, medicine.food)).replaceAll(' ', '\u00a0')}',
                          ),
                        ],
                      ],
                    ),
                    style: _softStyle,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.inkSoft),
          ],
        ),
      ),
    );
  }
}
