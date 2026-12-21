import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Opens [photos] full screen at [index]. They can be swiped and zoomed, and
/// swiped down to close.
Future<void> openPhotoViewer(
  BuildContext context,
  List<File> photos,
  int index,
) => Navigator.of(context).push(
  PageRouteBuilder<void>(
    // The screen behind shows through while the photo is swiped away.
    opaque: false,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => PhotoViewer(photos: photos, index: index),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, required this.index});

  final List<File> photos;
  final int index;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer>
    with SingleTickerProviderStateMixin {
  /// How far past this, or how fast, a swipe down closes the photo.
  static const _closeDistance = 120.0;
  static const _closeSpeed = 700.0;

  late final _pages = PageController(initialPage: widget.index);
  final _zoom = TransformationController();
  late int _index = widget.index;
  bool _zoomed = false;

  /// How far the photo has been swiped down.
  double _drag = 0;

  /// Brings the photo back when a swipe wasn't far enough.
  late final _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  double _backFrom = 0;

  @override
  void initState() {
    super.initState();
    _back.addListener(
      () => setState(
        () => _drag =
            _backFrom * (1 - Curves.easeOutCubic.transform(_back.value)),
      ),
    );
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    _back.dispose();
    super.dispose();
  }

  void _dragBy(DragUpdateDetails details) {
    _back.stop();
    setState(
      () => _drag = (_drag + details.delta.dy).clamp(0, double.infinity),
    );
  }

  void _dragEnd(DragEndDetails details) {
    if (_drag > _closeDistance ||
        (_drag > 0 && details.velocity.pixelsPerSecond.dy > _closeSpeed)) {
      Navigator.of(context).pop();
      return;
    }
    _backFrom = _drag;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    // The black fades as the photo is pulled away.
    final fade = (_drag / 400).clamp(0.0, 0.75);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 1 - fade),
        body: Stack(
          children: [
            GestureDetector(
              // A zoomed photo is moved around instead.
              onVerticalDragUpdate: _zoomed ? null : _dragBy,
              onVerticalDragEnd: _zoomed ? null : _dragEnd,
              child: Transform.translate(
                offset: Offset(0, _drag),
                child: Transform.scale(
                  scale: 1 - fade * 0.2,
                  child: PageView.builder(
                    controller: _pages,
                    // Dragging moves around a zoomed photo instead of changing it.
                    physics: _zoomed
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    onPageChanged: (index) {
                      _zoom.value = Matrix4.identity();
                      setState(() => _index = index);
                    },
                    itemCount: widget.photos.length,
                    itemBuilder: (_, index) => InteractiveViewer(
                      transformationController: index == _index ? _zoom : null,
                      // Unzoomed, a drag swipes between photos or closes them.
                      panEnabled: _zoomed,
                      maxScale: 6,
                      child: Image.file(
                        widget.photos[index],
                        semanticLabel:
                            'Photo ${index + 1} of ${widget.photos.length}',
                        errorBuilder: (_, _, _) => const Center(
                          child: Text(
                            "This photo couldn't be opened.",
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
