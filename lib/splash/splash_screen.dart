import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/motion.dart';
import 'splash_painters.dart';

typedef StartupTask = Future<void> Function();

/// The loading screen. It stays up for [minimumDuration] or until every one of
/// [tasks] has finished, whichever takes longer, then calls [onFinished].
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.tasks,
    required this.onFinished,
    this.minimumDuration = const Duration(seconds: 5),
  });

  final List<StartupTask> tasks;
  final VoidCallback onFinished;
  final Duration minimumDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const _finishDuration = Duration(milliseconds: 300);

  /// The line waits here until the real loading is done.
  static const _holdAt = 0.92;

  static const _heart = AssetImage('assets/logo/logo_heart.png');
  static const _cross = AssetImage('assets/logo/logo_cross.png');
  static const _name = AssetImage('assets/logo/logo_name.png');
  static const _byline = AssetImage('assets/logo/logo_byline.png');

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _tapBeat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  // Keeps its real duration even when the system asks for less animation,
  // because it also times the minimum display.
  late final _progress = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );

  final List<({int id, Offset position})> _ripples = [];
  int _nextRipple = 0;
  Offset _tilt = Offset.zero;
  bool _started = false;
  bool _failed = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = prefersReducedMotion(context);
    if (_started) return;
    _started = true;
    unawaited(_playIntro());
    unawaited(_load());
  }

  @override
  void dispose() {
    _intro.dispose();
    _pulse.dispose();
    _tapBeat.dispose();
    _progress.dispose();
    super.dispose();
  }

  Future<void> _playIntro() async {
    // Decode the logo first so that no layer pops in late.
    await Future.wait([
      for (final image in const [_heart, _cross, _name, _byline])
        precacheImage(image, context),
    ]);
    if (!mounted) return;
    if (_reduceMotion) {
      _intro.value = 1;
      return;
    }
    await _intro.forward().orCancel.catchError((_) {});
    if (mounted) unawaited(_pulse.repeat());
  }

  Future<void> _load() async {
    _progress.value = 0;
    try {
      await Future.wait([
        Future.wait([
          for (final task in widget.tasks) task(),
        ], eagerError: true),
        _progress
            .animateTo(
              _holdAt,
              duration: widget.minimumDuration - _finishDuration,
            )
            .orCancel,
      ], eagerError: true);
      if (!mounted) return;
      await _progress.animateTo(1, duration: _finishDuration).orCancel;
    } on TickerCanceled {
      return; // The screen was closed.
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (!mounted) return;
      _progress.stop();
      setState(() => _failed = true);
      return;
    }
    if (mounted) widget.onFinished();
  }

  void _retry() {
    setState(() => _failed = false);
    unawaited(_load());
  }

  void _touch(Offset position, Size size) {
    HapticFeedback.lightImpact();
    if (_reduceMotion) return;
    _tapBeat.forward(from: 0);
    setState(() {
      if (_ripples.length >= 4) _ripples.removeAt(0);
      _ripples.add((id: _nextRipple++, position: position));
    });
    _lean(position, size);
  }

  void _lean(Offset position, Size size) {
    if (_reduceMotion) return;
    setState(() {
      _tilt = Offset(
        (position.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        (position.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _release() => setState(() => _tilt = Offset.zero);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.mist,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final logoWidth = [
              size.width * 0.72,
              size.height * 0.55,
              420.0,
            ].reduce(math.min);
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _touch(e.localPosition, size),
              onPointerMove: (e) => _lean(e.localPosition, size),
              onPointerUp: (_) => _release(),
              onPointerCancel: (_) => _release(),
              child: Stack(
                children: [
                  for (final ripple in _ripples) _buildRipple(ripple),
                  Align(
                    alignment: const Alignment(0, -0.12),
                    child: Semantics(
                      label: 'SwasthyaOne. One family, one health record, one place.',
                      image: true,
                      child: SizedBox(
                        width: logoWidth,
                        child: FittedBox(child: _buildLogo()),
                      ),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, 0.8),
                    child: _failed ? _buildError() : _buildProgress(logoWidth),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRipple(({int id, Offset position}) ripple) {
    const diameter = 260.0;
    return Positioned(
      key: ValueKey(ripple.id),
      left: ripple.position.dx - diameter / 2,
      top: ripple.position.dy - diameter / 2,
      width: diameter,
      height: diameter,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1000),
        onEnd: () => setState(
          () => _ripples.removeWhere((other) => other.id == ripple.id),
        ),
        builder: (_, t, _) => CustomPaint(painter: RipplePainter(t)),
      ),
    );
  }

  Widget _buildProgress(double logoWidth) {
    return Semantics(
      label: 'Loading',
      child: SizedBox(
        width: logoWidth * 0.62,
        height: 36,
        child: CustomPaint(painter: PulseLinePainter(_progress)),
      ),
    );
  }

  Widget _buildError() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          "Couldn't finish loading",
          style: TextStyle(color: AppColors.ink, fontSize: 16),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _retry, child: const Text('Try again')),
      ],
    );
  }

  /// The four logo layers, at the same relative positions as in the artwork.
  Widget _buildLogo() {
    return TweenAnimationBuilder<Offset>(
      tween: Tween(begin: Offset.zero, end: _tilt),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (context, tilt, _) => AnimatedBuilder(
        animation: Listenable.merge([_intro, _pulse, _tapBeat]),
        builder: (context, _) {
          final beat =
              heartbeatScale(_pulse.value) +
              0.10 * math.sin(math.pi * _tapBeat.value);
          final crossIn = _stage(0.45, 0.75, Curves.easeOutBack);
          return SizedBox(
            width: 1202,
            height: 850,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 255,
                  top: 0,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0008)
                      ..rotateX(-tilt.dy * 0.30)
                      ..rotateY(tilt.dx * 0.30)
                      ..scaleByDouble(beat, beat, 1, 1),
                    child: Stack(
                      children: [
                        _sweep(_stage(0, 0.6, Curves.easeInOutCubic)),
                        // The cross floats slightly in front of the heart.
                        Transform.translate(
                          offset: tilt * 23,
                          child: Transform.scale(
                            scale: crossIn,
                            child: _layer(_cross, 733, 539),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _rise(_name, 46, 534, 1152, 244, _stage(0.55, 0.85)),
                _rise(_byline, 0, 802, 1202, 48, _stage(0.7, 1)),
              ],
            ),
          );
        },
      ),
    );
  }

  double _stage(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      Interval(from, to, curve: curve).transform(_intro.value);

  Widget _layer(ImageProvider image, double width, double height) => Image(
    image: image,
    width: width,
    height: height,
    fit: BoxFit.fill,
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    excludeFromSemantics: true,
  );

  /// Draws the heart ribbon around, starting at the small gap on its right.
  Widget _sweep(double t) {
    final heart = _layer(_heart, 733, 539);
    if (t >= 1) return heart;
    if (t <= 0) return Opacity(opacity: 0, child: heart);
    const softness = 0.04;
    final edge = t * (1 + softness);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => SweepGradient(
        colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        stops: [(edge - softness).clamp(0.0, 1.0), edge.clamp(0.0, 1.0)],
        transform: const GradientRotation(-0.19),
      ).createShader(rect),
      child: heart,
    );
  }

  Widget _rise(
    ImageProvider image,
    double left,
    double top,
    double width,
    double height,
    double t,
  ) {
    return Positioned(
      left: left,
      top: top + 53 * (1 - t),
      child: Opacity(opacity: t, child: _layer(image, width, height)),
    );
  }
}
