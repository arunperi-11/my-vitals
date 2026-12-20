import 'package:material_ui/material_ui.dart';

/// The title of a section of the DMV, with a + button beside it.
class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    required this.addTooltip,
    required this.onAdd,
    this.extra,
  });

  final String title;
  final String addTooltip;

  /// Null turns the button off.
  final VoidCallback? onAdd;

  /// A second button, before the + one.
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      ?extra,
      IconButton.filled(
        onPressed: onAdd,
        tooltip: addTooltip,
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}
