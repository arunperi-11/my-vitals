import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';

/// A flat line with two heartbeats that is traced from left to right as the
/// app loads.
class PulseLinePainter extends CustomPainter {
  PulseLinePainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  // (x, y) as fractions of the width and half-height; negative y is up.
  static const _points = [
    (0.00, 0.0), (0.22, 0.0), (0.25, -0.25), (0.28, 0.0), (0.31, 0.2),
    (0.35, -1.0), (0.39, 0.8), (0.42, 0.0), (0.58, 0.0), (0.61, -0.25),
    (0.64, 0.0), (0.67, 0.2), (0.71, -1.0), (0.75, 0.8), (0.78, 0.0),
    (1.00, 0.0), //
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final path = Path()..moveTo(0, mid);
    for (final (x, y) in _points.skip(1)) {
      path.lineTo(x * size.width, mid + y * mid);
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, stroke..color = AppColors.leaf);

    final metric = path.computeMetrics().first;
    final end = metric.length * progress.value.clamp(0.0, 1.0);
    canvas.drawPath(
      metric.extractPath(0, end),
      stroke..color = AppColors.green,
    );

    final tip = metric.getTangentForOffset(end)?.position;
    if (tip != null) {
      canvas.drawCircle(
        tip,
        8,
        Paint()..color = AppColors.green.withValues(alpha: 0.2),
      );
      canvas.drawCircle(tip, 4, Paint()..color = AppColors.green);
    }
  }

  @override
  bool shouldRepaint(PulseLinePainter old) => old.progress != progress;
}

/// Two soft rings spreading out from a touch.
class RipplePainter extends CustomPainter {
  const RipplePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final delay in const [0.0, 0.22]) {
      final local = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (local == 0) continue;
      canvas.drawCircle(
        size.center(Offset.zero),
        size.width / 2 * Curves.easeOutCubic.transform(local),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.green.withValues(alpha: 0.45 * (1 - local)),
      );
    }
  }

  @override
  bool shouldRepaint(RipplePainter old) => old.t != t;
}

/// Scale of a resting "lub-dub" heartbeat, for [t] in 0..1.
double heartbeatScale(double t) {
  double bump(double centre, double width) =>
      math.exp(-math.pow((t - centre) / width, 2).toDouble());
  return 1 + 0.05 * bump(0.18, 0.07) + 0.03 * bump(0.40, 0.08);
}
