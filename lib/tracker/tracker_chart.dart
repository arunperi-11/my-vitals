import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Round numbers for the side of a graph that hold every one of [values].
///
/// It always covers at least a tenth of the value, so that ordinary daily
/// changes don't look dramatic.
///
/// [steps] are the gaps to choose from, smallest first. Without them it uses
/// 1, 2 or 5 and their tens.
List<double> axisTicks(List<double> values, [List<double>? steps]) {
  final low = values.reduce(math.min);
  final high = values.reduce(math.max);
  final spare = math.max(0, high * 0.1 - (high - low)) / 2;
  final from = low - spare;
  final to = high + spare;
  final rough = (to - from) / 3;
  bool fits(double step) => step >= rough - 1e-9;
  final double step;
  if (steps != null) {
    step = steps.firstWhere(fits, orElse: () => steps.last);
  } else {
    final digits = (math.log(rough) / math.ln10).floor();
    final power = math.pow(10, digits).toDouble();
    step = [
      power,
      2 * power,
      5 * power,
    ].firstWhere(fits, orElse: () => 10 * power);
  }
  final first = (from / step + 1e-9).floor();
  final last = (to / step - 1e-9).ceil();
  return [for (var i = first; i <= last; i++) i * step];
}

/// Measurements over time. Dragging or tapping picks the nearest entry.
class TrackerChart extends StatelessWidget {
  const TrackerChart({
    super.key,
    required this.points,
    this.lowPoints,
    required this.formatTick,
    this.tickSteps,
    required this.startLabel,
    required this.endLabel,
    required this.selected,
    required this.onSelected,
    required this.semanticLabel,
  });

  /// Oldest first, all in the same unit.
  final List<(DateTime at, double value)> points;

  /// A second line under the first, at the same times: the bottom number
  /// of a blood pressure.
  final List<(DateTime at, double value)>? lowPoints;

  final String Function(double value) formatTick;

  /// See [axisTicks].
  final List<double>? tickSteps;

  /// Shown under the two ends of the graph.
  final String startLabel;
  final String endLabel;

  final int? selected;
  final ValueChanged<int> onSelected;
  final String semanticLabel;

  static const _labelStyle = TextStyle(
    fontSize: 12,
    height: 1.35,
    color: AppColors.inkSoft,
  );

  @override
  Widget build(BuildContext context) {
    // Beside the graph, very large labels would leave no room for it.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final style = DefaultTextStyle.of(context).style.merge(_labelStyle);
    final ticks = axisTicks([
      for (final (_, value) in points) value,
      for (final (_, value) in lowPoints ?? const <(DateTime, double)>[]) value,
    ], tickSteps);
    TextPainter paintText(String text) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final tickLabels = [for (final tick in ticks) paintText(formatTick(tick))];
    final gutter = tickLabels.map((label) => label.width).reduce(math.max) + 10;

    return Semantics(
      label: semanticLabel,
      image: true,
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: 170,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Room around the plot for the end markers.
                  final plot = Rect.fromLTRB(
                    gutter + 6,
                    10,
                    constraints.maxWidth - 8,
                    160,
                  );
                  final places = _place(plot, ticks, points);
                  final lowPlaces = switch (lowPoints) {
                    final low? => _place(plot, ticks, low),
                    null => null,
                  };
                  void pick(Offset touch) {
                    var nearest = 0;
                    for (var i = 1; i < places.length; i++) {
                      if ((places[i].dx - touch.dx).abs() <=
                          (places[nearest].dx - touch.dx).abs()) {
                        nearest = i;
                      }
                    }
                    onSelected(nearest);
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => pick(details.localPosition),
                    onHorizontalDragStart: (details) =>
                        pick(details.localPosition),
                    onHorizontalDragUpdate: (details) =>
                        pick(details.localPosition),
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _ChartPainter(
                        plot: plot,
                        places: places,
                        lowPlaces: lowPlaces,
                        tickLabels: tickLabels,
                        selected: selected,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: EdgeInsets.only(left: gutter),
              child: points.length == 1
                  ? Center(
                      child: Text(
                        endLabel,
                        textAlign: TextAlign.center,
                        style: _labelStyle,
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(startLabel, style: _labelStyle)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            endLabel,
                            textAlign: TextAlign.end,
                            style: _labelStyle,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Where each point goes. Gaps are true to the time between entries.
  List<Offset> _place(
    Rect plot,
    List<double> ticks,
    List<(DateTime, double)> line,
  ) {
    final start = points.first.$1;
    final span = points.last.$1.difference(start).inMilliseconds;
    return [
      for (final (at, value) in line)
        Offset(
          span == 0
              ? plot.center.dx
              : plot.left +
                    plot.width * at.difference(start).inMilliseconds / span,
          plot.bottom -
              plot.height * (value - ticks.first) / (ticks.last - ticks.first),
        ),
    ];
  }
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.plot,
    required this.places,
    this.lowPlaces,
    required this.tickLabels,
    required this.selected,
  });

  final Rect plot;
  final List<Offset> places;
  final List<Offset>? lowPlaces;
  final List<TextPainter> tickLabels;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = AppColors.mist
      ..strokeWidth = 1.5;
    for (final (index, label) in tickLabels.indexed) {
      final y = plot.bottom - plot.height * index / (tickLabels.length - 1);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      label.paint(
        canvas,
        Offset(plot.left - 12 - label.width, y - label.height / 2),
      );
    }

    final picked = selected;
    if (picked != null) {
      canvas.drawLine(
        Offset(places[picked].dx, plot.top),
        Offset(places[picked].dx, plot.bottom),
        Paint()
          ..color = AppColors.green
          ..strokeWidth = 1.5,
      );
    }

    void line(List<Offset> places, Color color) {
      canvas.drawPath(
        Path()..addPolygon(places, false),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );

      // With many entries the dots would merge into a smear.
      final roomy = places.length <= 24;
      for (final (index, place) in places.indexed) {
        final emphasised = index == (picked ?? places.length - 1);
        if (!roomy && !emphasised) continue;
        final radius = emphasised ? 5.5 : 4.0;
        canvas.drawCircle(place, radius + 2, Paint()..color = AppColors.white);
        canvas.drawCircle(place, radius, Paint()..color = color);
      }
    }

    if (lowPlaces case final low?) line(low, AppColors.green);
    line(places, AppColors.ink);
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}
