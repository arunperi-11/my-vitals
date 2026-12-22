import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../family/family_member.dart';
import '../theme/app_colors.dart';
import 'medicine.dart';
import 'sickness.dart';

/// Where the picture is saved before sharing. Swapped in tests.
Future<Directory> Function() shareFolder = getTemporaryDirectory;

/// Shows [medicines] as one picture, with their photos, to share with
/// whoever is looking after [member], such as over WhatsApp.
Future<void> openScheduleShare(
  BuildContext context, {
  required FamilyMember member,
  required Sickness sickness,
  required List<Medicine> medicines,
  required File Function(Medicine medicine) photoOf,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => ScheduleShareScreen(
      member: member,
      sickness: sickness,
      medicines: medicines,
      photoOf: photoOf,
    ),
  ),
);

class ScheduleShareScreen extends StatefulWidget {
  const ScheduleShareScreen({
    super.key,
    required this.member,
    required this.sickness,
    required this.medicines,
    required this.photoOf,
  });

  final FamilyMember member;
  final Sickness sickness;
  final List<Medicine> medicines;
  final File Function(Medicine medicine) photoOf;

  @override
  State<ScheduleShareScreen> createState() => _ScheduleShareScreenState();
}

class _ScheduleShareScreenState extends State<ScheduleShareScreen> {
  final _picture = GlobalKey();
  bool _busy = false;
  String? _failure;

  /// Today, kept for the whole visit so the picture matches the preview.
  final _now = DateTime.now();

  Future<void> _share(BuildContext button) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    String? problem;
    try {
      final box = button.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(Offset.zero) & box.size;
      final file = await _save();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          title: 'Medicine schedule for ${widget.member.name}',
          sharePositionOrigin: origin,
        ),
      );
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      problem = "Couldn't share. Please try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = problem;
    });
  }

  /// The picture as a PNG file, sharp enough to read when zoomed in.
  Future<File> _save() async {
    final boundary =
        _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final ByteData? bytes;
    try {
      bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    } finally {
      image.dispose();
    }
    final folder = await shareFolder();
    final name = widget.member.name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '');
    final file = File(p.join(folder.path, 'Medicine schedule - $name.png'));
    await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    return file;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.mist,
    appBar: AppBar(
      backgroundColor: AppColors.mist,
      title: const Text('Share schedule'),
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        children: [
          const Text(
            'This picture is what will be shared. Send it to whoever is '
            'looking after them.',
            style: TextStyle(fontSize: 14, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 16),
          // Shrinks on small phones; the picture keeps its own size.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: RepaintBoundary(
              key: _picture,
              // Solid all over: WhatsApp turns see-through corners black.
              child: ColoredBox(
                color: AppColors.white,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ScheduleCard(
                    member: widget.member,
                    sickness: widget.sickness,
                    medicines: widget.medicines,
                    photoOf: widget.photoOf,
                    now: _now,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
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
            Builder(
              builder: (button) => FilledButton.icon(
                onPressed: _busy ? null : () => _share(button),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Share'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The schedule as it appears in the shared picture: who it's for, and what
/// to give at each time of day, with photos to tell the medicines apart.
class ScheduleCard extends StatelessWidget {
  const ScheduleCard({
    super.key,
    required this.member,
    required this.sickness,
    required this.medicines,
    required this.photoOf,
    required this.now,
  });

  /// Wide enough for a phone screen, so the picture reads without zooming.
  static const width = 400.0;

  final FamilyMember member;
  final Sickness sickness;
  final List<Medicine> medicines;
  final File Function(Medicine medicine) photoOf;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    // Its own text size, so the picture is the same whoever shares it.
    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 15, color: AppColors.ink),
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: AppColors.mist,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.leaf, width: 2),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Image.asset(
                    'assets/logo/logo_heart.png',
                    width: 36,
                    height: 36,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Medicine schedule',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'For ${member.name}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sickness.symptoms.join(', '),
                style: const TextStyle(color: AppColors.inkSoft),
              ),
              const SizedBox(height: 2),
              Text(
                'Shared ${dates.formatMediumDate(now)}',
                style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
              ),
              const SizedBox(height: 12),
              for (final time in DoseTime.values)
                if (beforeFoodFirst(
                      medicines.where((m) => m.times.contains(time)),
                    )
                    case final taken when taken.isNotEmpty)
                  _buildTime(context, time, taken),
              const SizedBox(height: 4),
              const Text(
                'Made with SwasthyaOne',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTime(
    BuildContext context,
    DoseTime time,
    List<Medicine> taken,
  ) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              switch (time) {
                DoseTime.morning => Icons.wb_twilight_rounded,
                DoseTime.afternoon => Icons.light_mode_outlined,
                DoseTime.night => Icons.bedtime_outlined,
              },
              size: 22,
              color: AppColors.green,
            ),
            const SizedBox(width: 8),
            Text(
              time.label,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        for (final medicine in taken) _buildMedicine(context, time, medicine),
      ],
    ),
  );

  Widget _buildMedicine(
    BuildContext context,
    DoseTime time,
    Medicine medicine,
  ) {
    final dates = MaterialLocalizations.of(context);
    final (days, last) = (medicine.days, medicine.lastDay);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 84,
              height: 84,
              child: medicine.photo == null
                  ? _noPhoto()
                  : Image.file(
                      photoOf(medicine),
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => _noPhoto(),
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
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${medicine.howToTake} · at '
                  '${clockLabel(remindAt(time, medicine.food))}',
                ),
                if (days != null && last != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Day ${medicine.dayOf(now).clamp(1, days)} of $days · '
                    'last day ${dates.formatShortMonthDay(last)}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _noPhoto() => const ColoredBox(
    color: AppColors.mist,
    child: Icon(Icons.medication_outlined, size: 36, color: AppColors.green),
  );
}
