import 'package:flutter/widgets.dart';

import 'app_colors.dart';
import 'motion.dart';

/// The app's wallpaper: a pale green wash, a soft glow in the top corner, and
/// low hills with a faint heartbeat travelling above them. It stays in place
/// while [child] scrolls over it.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.showPulse = true, required this.child});

  final bool showPulse;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(child: CustomPaint(painter: _WallpaperPainter())),
      if (showPulse) const RepaintBoundary(child: _MovingPulse()),
      child,
    ],
  );
}

class _WallpaperPainter extends CustomPainter {
  const _WallpaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: w, height: h) = size;
    final area = Offset.zero & size;
    canvas.clipRect(area);

    canvas.drawRect(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF8FDF7), AppColors.mist],
        ).createShader(area),
    );

    final glow = Rect.fromCircle(
      center: Offset(w * 0.95, h * 0.04),
      radius: size.shortestSide * 0.8,
    );
    canvas.drawRect(
      area,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.leaf.withValues(alpha: 0.55),
            AppColors.leaf.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );

    void hill(double left, double crest, double right, double alpha) {
      canvas.drawPath(
        Path()
          ..moveTo(0, h * left)
          ..cubicTo(
            w * 0.3,
            h * crest,
            w * 0.6,
            h * (right + 0.07),
            w,
            h * right,
          )
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = AppColors.leaf.withValues(alpha: alpha),
      );
    }

    hill(0.87, 0.79, 0.83, 0.40);
    hill(0.90, 0.98, 0.87, 0.55);
    hill(0.97, 0.89, 0.94, 0.90);
  }

  @override
  bool shouldRepaint(_WallpaperPainter oldDelegate) => false;
}

/// A heartbeat line that drifts slowly from left to right. It holds still when
/// the phone is set to reduce motion.
class _MovingPulse extends StatefulWidget {
  const _MovingPulse();

  @override
  State<_MovingPulse> createState() => _MovingPulseState();
}

class _MovingPulseState extends State<_MovingPulse>
    with SingleTickerProviderStateMixin {
  late final _travel = AnimationController(
    vsync: this,
    // About 50 points a second, one whole run of beats per cycle.
    duration: Duration(milliseconds: (PulsePainter.period / 50 * 1000).round()),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (prefersReducedMotion(context)) {
      _travel.value = 0.8;
    } else if (!_travel.isAnimating) {
      _travel.repeat();
    }
  }

  @override
  void dispose() {
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: PulsePainter(_travel), size: Size.infinite);
}

class PulsePainter extends CustomPainter {
  PulsePainter(this.travel) : super(repaint: travel);

  final Animation<double> travel;

  /// Distance between beats.
  static const _gap = 115.0;

  /// The height of each beat in a run, like a real trace: some big, some
  /// small.
  static const _sizes = [1.0, 0.45, 0.7, 0.3, 0.85, 0.5];

  /// The length of one run. The line moves this far per animation cycle, so
  /// the loop has no visible seam.
  static const period = _gap * 6;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * 0.76;
    final line = Path()..moveTo(-period, y);
    for (
      var start = (travel.value - 1) * period;
      start < size.width + period;
      start += period
    ) {
      for (final (index, scale) in _sizes.indexed) {
        final x = start + index * _gap;
        // The width stays the same; only the height changes.
        const w = 24.0;
        final h = 24.0 * scale;
        line
          ..lineTo(x - w * 1.6, y)
          ..lineTo(x - w * 1.2, y - h * 0.4)
          ..lineTo(x - w * 0.8, y)
          ..lineTo(x - w * 0.5, y + h * 0.3)
          ..lineTo(x, y - h * 1.6)
          ..lineTo(x + w * 0.5, y + h * 1.1)
          ..lineTo(x + w * 0.9, y)
          // A gentle bump after each beat.
          ..quadraticBezierTo(x + w * 1.5, y - h * 0.45, x + w * 2.1, y);
      }
    }
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = AppColors.leaf.withValues(alpha: 0.8),
      );
  }

  @override
  bool shouldRepaint(PulsePainter oldDelegate) => oldDelegate.travel != travel;
}
