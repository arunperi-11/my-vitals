import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Opens [photos] full screen at [index]. They can be swiped and zoomed.
Future<void> openPhotoViewer(
  BuildContext context,
  List<File> photos,
  int index,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => PhotoViewer(photos: photos, index: index),
  ),
);

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, required this.index});

  final List<File> photos;
  final int index;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _pages = PageController(initialPage: widget.index);
  final _zoom = TransformationController();
  late int _index = widget.index;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            // Dragging moves around a zoomed photo instead of changing it.
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
            onPageChanged: (index) {
              _zoom.value = Matrix4.identity();
              setState(() => _index = index);
            },
            itemCount: widget.photos.length,
            itemBuilder: (_, index) => InteractiveViewer(
              transformationController: index == _index ? _zoom : null,
              maxScale: 6,
              child: Image.file(
                widget.photos[index],
                semanticLabel: 'Photo ${index + 1} of ${widget.photos.length}',
                errorBuilder: (_, _, _) => const Center(
                  child: Text(
                    "This photo couldn't be opened.",
                    style: TextStyle(color: Colors.white),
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
