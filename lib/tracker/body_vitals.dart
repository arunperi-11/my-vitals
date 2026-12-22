import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../family/measurement_field.dart';
import '../theme/app_colors.dart';
import '../theme/detail_screen.dart';
import 'body_measures.dart';
import 'tracker.dart';
import 'tracker_section.dart';

const _softStyle = TextStyle(fontSize: 14, color: AppColors.inkSoft);

Widget _heading(String title) => Semantics(
  header: true,
  child: Text(
    title,
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
  ),
);

/// The latest of everything kept by the trackers of [member]. Any that
/// can't be read are left out.
Future<_Latest> _latest(FamilyStore store, FamilyMember member) async {
  Future<TrackerEntry<U>?> last<U extends Enum>(Tracker<U> tracker) async {
    try {
      final entries = await store.loadEntries(member, tracker);
      return entries.isEmpty ? null : entries.last;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      return null;
    }
  }

  return (
    weight: await last(weightTracker),
    height: await last(heightTracker),
    pressure: await last(pressureTracker),
    glucose: await last(glucoseTracker),
  );
}

/// On the DMV: the latest weight, height, BMI, blood pressure and blood
/// sugar. Tapped, it opens them all.
class BodyVitalsCard extends StatefulWidget {
  const BodyVitalsCard({super.key, required this.store, required this.member});

  final FamilyStore store;
  final FamilyMember member;

  @override
  State<BodyVitalsCard> createState() => _BodyVitalsCardState();
}

class _BodyVitalsCardState extends State<BodyVitalsCard> {
  _Latest? _latestReadings;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final latest = await _latest(widget.store, widget.member);
    if (mounted) setState(() => _latestReadings = latest);
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            BodyVitalsScreen(store: widget.store, member: widget.member),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final latest = _latestReadings;
    final weight = latest?.weight;
    final height = latest?.height;
    final pressure = latest?.pressure;
    final glucose = latest?.glucose;
    final bmi = weight != null && height != null ? bmiOf(weight, height) : null;
    final tiles = [
      (
        'Weight',
        weight == null ? null : weightTracker.format(weight.value, weight.unit),
      ),
      (
        'Height',
        height == null ? null : heightTracker.format(height.value, height.unit),
      ),
      ('BMI', bmi?.toStringAsFixed(1)),
      (
        'Blood pressure',
        pressure == null ? null : pressureTracker.formatEntry!(pressure),
      ),
      (
        'Blood sugar',
        glucose == null
            ? null
            : glucoseTracker.format(glucose.value, glucose.unit),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Body & Vitals'),
        const SizedBox(height: 8),
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            button: true,
            label: 'Open Body & Vitals',
            child: InkWell(
              key: const ValueKey('body-vitals'),
              onTap: _open,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => Wrap(
                          runSpacing: 14,
                          children: [
                            for (final (label, value) in tiles)
                              SizedBox(
                                width: constraints.maxWidth / 2,
                                child: MergeSemantics(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(label, style: _softStyle),
                                      Text(
                                        value ?? 'Not added',
                                        style: value == null
                                            ? _softStyle
                                            : const TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w700,
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.green,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

typedef _Latest = ({
  TrackerEntry<WeightUnit>? weight,
  TrackerEntry<HeightUnit>? height,
  TrackerEntry<PressureUnit>? pressure,
  TrackerEntry<GlucoseUnit>? glucose,
});

/// Weight, height, BMI with the ideal weight, blood pressure and blood
/// sugar of one member.
class BodyVitalsScreen extends StatefulWidget {
  const BodyVitalsScreen({
    super.key,
    required this.store,
    required this.member,
  });

  final FamilyStore store;

  /// As they were when the screen opened. The latest details come from
  /// the store.
  final FamilyMember member;

  @override
  State<BodyVitalsScreen> createState() => _BodyVitalsScreenState();
}

class _BodyVitalsScreenState extends State<BodyVitalsScreen> {
  TrackerEntry<WeightUnit>? _weight;
  TrackerEntry<HeightUnit>? _height;

  @override
  Widget build(BuildContext context) => DetailScreen(
    title: 'Body & Vitals',
    body: DetailScroll(
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final member = widget.store.members.firstWhere(
            (other) => other.id == widget.member.id,
            orElse: () => widget.member,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TrackerSection(
                tracker: weightTracker,
                store: widget.store,
                member: member,
                onEntries: (entries) => setState(
                  () => _weight = entries.isEmpty ? null : entries.last,
                ),
              ),
              const SizedBox(height: 24),
              TrackerSection(
                tracker: heightTracker,
                store: widget.store,
                member: member,
                onEntries: (entries) => setState(
                  () => _height = entries.isEmpty ? null : entries.last,
                ),
              ),
              const SizedBox(height: 24),
              BmiSection(weight: _weight, height: _height, member: member),
              const SizedBox(height: 24),
              TrackerSection(
                tracker: pressureTracker,
                store: widget.store,
                member: member,
              ),
              const SizedBox(height: 24),
              TrackerSection(
                tracker: glucoseTracker,
                store: widget.store,
                member: member,
              ),
              const SizedBox(height: 16),
              const Text(
                'High and Low are marked from common adult ranges, as a '
                "guide. They aren't a diagnosis: ask your doctor about any "
                'reading that worries you.',
                style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// The BMI from the latest weight and height, and the ideal weight for the
/// height.
class BmiSection extends StatelessWidget {
  const BmiSection({
    super.key,
    required this.weight,
    required this.height,
    required this.member,
  });

  final TrackerEntry<WeightUnit>? weight;
  final TrackerEntry<HeightUnit>? height;
  final FamilyMember member;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading('BMI & Ideal Weight'),
      const SizedBox(height: 8),
      Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _buildContent(),
          ),
        ),
      ),
    ],
  );

  List<Widget> _buildContent() {
    final weight = this.weight;
    final height = this.height;
    if (height == null) {
      return const [
        Text(
          'Add a weight and a height to see the BMI and ideal weight.',
          style: _softStyle,
        ),
      ];
    }
    final now = DateTime.now();
    final unit = weight?.unit ?? WeightUnit.kg;
    final bmi = weight == null ? null : bmiOf(weight, height);
    final range = bmi == null ? null : bmiRange(bmi, member, now);
    final ideal = idealWeightOf(height, member, now);
    final heightText = heightTracker.format(height.value, height.unit);
    return [
      if (weight != null && bmi != null) ...[
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'BMI ${formatMeasurement(bmi)}',
              key: const ValueKey('shown-bmi'),
              style: const TextStyle(
                fontSize: 28,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (range == 'Healthy')
              const _HealthyChip()
            else if (range != null)
              FlagChip(range),
          ],
        ),
        Text(
          'From ${weightTracker.format(weight.value, weight.unit)} and '
          '$heightText.',
          style: _softStyle,
        ),
      ] else
        const Text('Add a weight to see the BMI.', style: _softStyle),
      const SizedBox(height: 14),
      if (ideal == null)
        const Text(
          "For children, BMI and a healthy weight depend on age and gender, "
          'so they are read on a growth chart. Ask your doctor.',
          style: _softStyle,
        )
      else ...[
        if (ideal.ideal case final kg?)
          Text(
            'Ideal weight: ${formatWeight(kg, unit)}',
            key: const ValueKey('ideal-weight'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        Text(
          'Healthy range: ${formatWeight(ideal.from, unit)} to '
          '${formatWeight(ideal.to, unit)}',
          key: const ValueKey('healthy-range'),
          style: ideal.ideal == null
              ? const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)
              : _softStyle,
        ),
        const SizedBox(height: 4),
        Text(switch ((ideal.ideal, member.gender)) {
          (_?, final gender?) =>
            'For ${gender == Gender.male ? 'a man' : 'a woman'} of '
                '$heightText (Devine formula). The healthy range is a BMI '
                'of 18.5 to 24.9.',
          (null, null) =>
            'A BMI of 18.5 to 24.9 for $heightText. Add a gender to the '
                'profile to see the ideal weight.',
          _ =>
            'A BMI of 18.5 to 24.9 for $heightText. The ideal weight '
                'formula is for heights of 5 feet and over.',
        }, style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
      ],
    ];
  }
}

class _HealthyChip extends StatelessWidget {
  const _HealthyChip();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.leaf,
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_rounded, size: 14, color: AppColors.ink),
        SizedBox(width: 3),
        Text(
          'Healthy',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ],
    ),
  );
}
