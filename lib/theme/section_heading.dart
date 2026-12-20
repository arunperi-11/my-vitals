import 'package:material_ui/material_ui.dart';

/// The title of a section of the DMV, with a + button beside it.
class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    required this.addTooltip,
    required this.onAdd,
  });

  final String title;
  final String addTooltip;

  /// Null turns the button off.
  final VoidCallback? onAdd;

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
      IconButton.filled(
        onPressed: onAdd,
        tooltip: addTooltip,
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}
