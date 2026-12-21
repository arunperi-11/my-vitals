import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import '../theme/confirm_dialog.dart';
import 'add_photos_sheet.dart';
import 'photo_category.dart';
import 'photo_viewer.dart';

/// Which photos the gallery shows.
enum PhotoFilter {
  all,
  evidence,
  prescription,
  bills,

  /// Photos added before there were categories.
  none;

  PhotoCategory? get category => switch (this) {
    evidence => PhotoCategory.evidence,
    prescription => PhotoCategory.prescription,
    bills => PhotoCategory.bills,
    _ => null,
  };

  String get label => switch (this) {
    all => 'All',
    none => 'No category',
    _ => category!.label,
  };

  bool matches(File photo) => switch (this) {
    all => true,
    _ => PhotoCategory.of(photo) == category,
  };

  /// Whether a photo of [category] would be shown.
  bool matchesCategory(PhotoCategory category) =>
      this == all || this.category == category;
}

/// Every photo of a sickness, which can be narrowed to one category. Several
/// can be picked to share, move to another category or delete.
class PhotoGallery extends StatefulWidget {
  const PhotoGallery({
    super.key,
    required this.photos,
    required this.filter,
    required this.onFilter,
    required this.onMove,
    required this.onDelete,
  });

  /// Newest first. Null until read.
  final List<File>? photos;
  final PhotoFilter filter;
  final ValueChanged<PhotoFilter> onFilter;
  final Future<void> Function(List<File> photos, PhotoCategory category) onMove;
  final Future<void> Function(List<File> photos) onDelete;

  @override
  State<PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<PhotoGallery> {
  bool _selecting = false;
  final _selected = <String>{};
  String? _failure;
  bool _busy = false;

  List<File> get _all => widget.photos ?? const [];

  /// Those the filter lets through.
  List<File> get _photos => [
    for (final photo in _all)
      if (widget.filter.matches(photo)) photo,
  ];

  /// In the order shown, without any that are gone.
  List<File> get _chosen => [
    for (final photo in _photos)
      if (_selected.contains(photo.path)) photo,
  ];

  void _stopSelecting() => setState(() {
    _selecting = false;
    _selected.clear();
    _failure = null;
  });

  void _toggle(File photo) => setState(() {
    _selecting = true;
    if (!_selected.remove(photo.path)) _selected.add(photo.path);
  });

  /// Runs [action], and stops selecting if it says it's done.
  Future<void> _run(Future<bool> Function() action, String failure) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    var done = false;
    String? problem;
    try {
      done = await action();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      problem = failure;
    }
    if (!mounted) return;
    if (done) _stopSelecting();
    setState(() {
      _busy = false;
      _failure = problem;
    });
  }

  Future<void> _share(BuildContext button) => _run(() async {
    // Larger screens open the share sheet beside the button.
    final box = button.findRenderObject()! as RenderBox;
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [for (final photo in _chosen) XFile(photo.path)],
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ),
    );
    return result.status == ShareResultStatus.success;
  }, "Couldn't share. Please try again.");

  Future<void> _move() async {
    final chosen = _chosen;
    final category = await showCategorySheet(context, chosen.length);
    if (category == null || !mounted) return;
    await _run(() async {
      await widget.onMove(chosen, category);
      return true;
    }, "Couldn't move. Please try again.");
  }

  Future<void> _delete() async {
    final chosen = _chosen;
    final count = chosen.length;
    final confirmed = await confirm(
      context,
      title: count == 1 ? 'Delete photo?' : 'Delete $count photos?',
      message:
          'This permanently deletes ${count == 1 ? 'it' : 'them'} from this '
          "app. It can't be undone.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      await widget.onDelete(chosen);
      return true;
    }, "Couldn't delete. Please try again.");
  }

  @override
  Widget build(BuildContext context) {
    if (widget.photos == null) return const SizedBox.shrink();
    final photos = _photos;
    if (_all.isEmpty) {
      return const Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(32),
          child: Text(
            'No photos yet. Press the camera button to add evidence, '
            'prescriptions or bills for this sickness.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: AppColors.inkSoft),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _buildFilters()),
              if (photos.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
                  sliver: SliverToBoxAdapter(child: _buildTopRow(photos)),
                ),
              if (photos.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      widget.filter == PhotoFilter.none
                          ? 'Every photo has a category.'
                          : 'No ${widget.filter.label} photos yet.',
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  0,
                  24,
                  24 + (_selecting ? 0 : MediaQuery.paddingOf(context).bottom),
                ),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 140,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (context, index) => _buildTile(photos, index),
                ),
              ),
            ],
          ),
        ),
        if (_selecting) _buildActions(),
      ],
    );
  }

  Widget _buildFilters() {
    final all = _all;
    int count(PhotoFilter filter) => all.where(filter.matches).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final filter in PhotoFilter.values)
            // Only shown while some photos have no category.
            if (filter != PhotoFilter.none || count(filter) > 0)
              ChoiceChip(
                key: ValueKey('filter-${filter.name}'),
                label: Text('${filter.label} (${count(filter)})'),
                avatar: filter.category == null
                    ? null
                    : Icon(filter.category!.icon, size: 18),
                selected: widget.filter == filter,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                selectedColor: AppColors.leaf,
                backgroundColor: AppColors.white,
                side: BorderSide(
                  color: widget.filter == filter
                      ? AppColors.green
                      : AppColors.leaf,
                ),
                onSelected: (_) {
                  // What was picked may no longer be in view.
                  _stopSelecting();
                  widget.onFilter(filter);
                },
              ),
        ],
      ),
    );
  }

  Widget _buildTopRow(List<File> photos) {
    final count = _chosen.length;
    final all = count == photos.length;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          _selecting
              ? '$count selected'
              : photos.length == 1
              ? '1 photo'
              : '${photos.length} photos',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        if (_selecting)
          Wrap(
            children: [
              TextButton(
                onPressed: () => setState(() {
                  _selected.clear();
                  if (!all) _selected.addAll(photos.map((p) => p.path));
                }),
                child: Text(all ? 'Select none' : 'Select all'),
              ),
              TextButton(
                onPressed: _stopSelecting,
                child: const Text('Cancel'),
              ),
            ],
          )
        else
          TextButton(
            onPressed: photos.isEmpty
                ? null
                : () => setState(() => _selecting = true),
            child: const Text('Select'),
          ),
      ],
    );
  }

  Widget _buildTile(List<File> photos, int index) {
    final photo = photos[index];
    final selected = _selected.contains(photo.path);
    final category = PhotoCategory.of(photo);
    return Semantics(
      container: true,
      button: true,
      image: true,
      selected: _selecting ? selected : null,
      label:
          'Photo ${index + 1} of ${photos.length}, '
          '${category?.label ?? 'no category'}',
      child: Material(
        key: ValueKey('photo-$index'),
        color: AppColors.leaf,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              photo,
              fit: BoxFit.cover,
              cacheWidth: 420,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const Icon(
                Icons.broken_image_outlined,
                color: AppColors.inkSoft,
              ),
            ),
            if (selected) const ColoredBox(color: Color(0x66013237)),
            // Shows what each photo is when they're all in view.
            if (widget.filter == PhotoFilter.all && category != null)
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0xE6FFFFFF),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(category.icon, size: 16, color: AppColors.ink),
                  ),
                ),
              ),
            if (_selecting)
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? AppColors.ink : const Color(0xB3FFFFFF),
                      border: Border.all(
                        color: selected ? AppColors.white : AppColors.ink,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: AppColors.white,
                          )
                        : null,
                  ),
                ),
              ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => _selecting
                    ? _toggle(photo)
                    : openPhotoViewer(context, photos, index),
                onLongPress: () => _toggle(photo),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActions() {
    final ready = _chosen.isNotEmpty && !_busy;
    return Material(
      color: AppColors.white,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          12 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_failure case final failure?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ErrorText(failure),
              ),
            Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (button) => FilledButton.icon(
                      onPressed: ready ? () => _share(button) : null,
                      icon: const Icon(Icons.ios_share_rounded, size: 20),
                      label: const Text('Share'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: ready ? _move : null,
                  tooltip: 'Move selected photos to another category',
                  icon: const Icon(Icons.drive_file_move_outline),
                ),
                IconButton(
                  onPressed: ready ? _delete : null,
                  tooltip: 'Delete selected photos',
                  color: AppColors.alert,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
