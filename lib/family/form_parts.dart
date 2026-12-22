import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Shared look of the boxes on the member form.
const fieldRadius = BorderRadius.all(Radius.circular(18));
const fieldShape = RoundedRectangleBorder(
  borderRadius: fieldRadius,
  side: BorderSide(color: AppColors.leaf, width: 1.5),
);

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  );
}

class ErrorText extends StatelessWidget {
  const ErrorText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, color: AppColors.alert),
      ),
    ),
  );
}

/// A box that looks like a text field but opens something when tapped.
class TapField extends StatelessWidget {
  const TapField({
    super.key,
    required this.text,
    required this.isEmpty,
    required this.icon,
    required this.onTap,
    this.expanded,
  });

  final String text;
  final bool isEmpty;
  final IconData icon;
  final VoidCallback onTap;

  /// For boxes that open in place: whether it is open now.
  final bool? expanded;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: expanded,
    child: Material(
      color: AppColors.white,
      shape: fieldShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 16,
                    color: isEmpty ? AppColors.inkSoft : AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Icon(icon, size: 22, color: AppColors.green),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One of a few options shown side by side.
class OptionChip extends StatelessWidget {
  const OptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;

  /// Null turns it off.
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: onSelected,
    showCheckmark: false,
    backgroundColor: AppColors.white,
    selectedColor: AppColors.ink,
    side: BorderSide(
      color: selected ? AppColors.ink : AppColors.leaf,
      width: 1.5,
    ),
    shape: const StadiumBorder(),
    labelStyle: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: selected ? AppColors.white : AppColors.ink,
    ),
  );
}

/// Everything chosen so far, each with a button to take it off again.
class RemovableChips extends StatelessWidget {
  const RemovableChips({
    super.key,
    required this.labels,
    required this.onRemove,
  });

  final List<String> labels;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) => labels.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 8,
            children: [
              for (final label in labels)
                Chip(
                  label: Text(label),
                  onDeleted: () => onRemove(label),
                  deleteButtonTooltipMessage: 'Remove $label',
                  deleteIconColor: AppColors.ink,
                  backgroundColor: AppColors.leaf,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.ink,
                  ),
                ),
            ],
          ),
        );
}
