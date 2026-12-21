import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import 'photo_category.dart';

/// Asks what the photos show, then where they come from. A category must be
/// chosen first.
Future<(PhotoCategory, ImageSource)?> showAddPhotosSheet(
  BuildContext context,
) => showModalBottomSheet<(PhotoCategory, ImageSource)>(
  context: context,
  showDragHandle: true,
  backgroundColor: AppColors.mist,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _AddPhotosSheet(),
);

/// Asks which category photos move to.
Future<PhotoCategory?> showCategorySheet(BuildContext context, int count) =>
    showModalBottomSheet<PhotoCategory>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.mist,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                count == 1 ? 'Move photo to' : 'Move $count photos to',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 16),
            CategoryChoice(
              chosen: null,
              onChoose: (category) => Navigator.of(context).pop(category),
            ),
          ],
        ),
      ),
    );

class _AddPhotosSheet extends StatefulWidget {
  const _AddPhotosSheet();

  @override
  State<_AddPhotosSheet> createState() => _AddPhotosSheetState();
}

class _AddPhotosSheetState extends State<_AddPhotosSheet> {
  PhotoCategory? _category;
  bool _checked = false;

  void _pick(ImageSource source) {
    final category = _category;
    if (category == null) {
      setState(() => _checked = true);
      return;
    }
    Navigator.of(context).pop((category, source));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      24 + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: const Text(
            'Add photos',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const FieldLabel('Category'),
        CategoryChoice(
          chosen: _category,
          onChoose: (category) => setState(() => _category = category),
        ),
        if (_checked && _category == null)
          const ErrorText('Choose a category first'),
        const SizedBox(height: 20),
        for (final (icon, label, source) in const [
          (Icons.photo_camera_outlined, 'Take a photo', ImageSource.camera),
          (
            Icons.photo_library_outlined,
            'Choose from Photos',
            ImageSource.gallery,
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FilledButton.icon(
              onPressed: () => _pick(source),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 54),
                backgroundColor: _category == null
                    ? AppColors.leaf
                    : AppColors.ink,
                foregroundColor: _category == null
                    ? AppColors.ink
                    : AppColors.white,
              ),
              icon: Icon(icon, size: 20),
              label: Text(label),
            ),
          ),
      ],
    ),
  );
}

/// The three categories, one of which can be [chosen].
class CategoryChoice extends StatelessWidget {
  const CategoryChoice({
    super.key,
    required this.chosen,
    required this.onChoose,
  });

  final PhotoCategory? chosen;
  final ValueChanged<PhotoCategory> onChoose;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final category in PhotoCategory.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              selected: category == chosen,
              child: Material(
                key: ValueKey('category-${category.folder}'),
                color: category == chosen ? AppColors.leaf : AppColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: fieldRadius,
                  side: BorderSide(
                    color: category == chosen
                        ? AppColors.green
                        : AppColors.leaf,
                    width: 1.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChoose(category),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(category.icon, color: AppColors.green),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                category.label,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                category.description,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.35,
                                  color: AppColors.inkSoft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (category == chosen) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.ink,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
