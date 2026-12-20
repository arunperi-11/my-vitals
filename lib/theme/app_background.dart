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
    duration: const Duration(seconds: 6),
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

  /// Distance between beats. The line moves this far per animation cycle, so
  /// the loop has no visible seam.
  static const _spacing = 300.0;

  @override
  void paint(Canvas canvas, Size size) {
    const beat = 24.0;
    final y = size.height * 0.76;
    final line = Path()..moveTo(-2 * _spacing, y);
    for (
      var x = (travel.value - 1) * _spacing;
      x < size.width + _spacing;
      x += _spacing
    ) {
      line
        ..lineTo(x - beat * 1.6, y)
        ..lineTo(x - beat * 1.2, y - beat * 0.4)
        ..lineTo(x - beat * 0.8, y)
        ..lineTo(x - beat * 0.5, y + beat * 0.3)
        ..lineTo(x, y - beat * 1.6)
        ..lineTo(x + beat * 0.5, y + beat * 1.1)
        ..lineTo(x + beat * 0.9, y);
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
