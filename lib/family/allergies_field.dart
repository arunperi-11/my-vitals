import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'form_parts.dart';
import 'typed_list.dart';

/// Asks whether there are any allergies, and for what they are after a yes.
class AllergiesField extends StatelessWidget {
  const AllergiesField({
    super.key,
    required this.answer,
    required this.allergies,
    required this.typed,
    required this.onAnswered,
    required this.onChanged,
    required this.onTyped,
  });

  /// Null until answered.
  final bool? answer;
  final List<String> allergies;

  /// Holds what is in the box but not added yet.
  final TextEditingController typed;

  final ValueChanged<bool?> onAnswered;
  final ValueChanged<List<String>> onChanged;
  final VoidCallback onTyped;

  void _add() {
    final text = typed.text;
    if (text.trim().isEmpty) return;
    // The keyboard would cover what was just added.
    FocusManager.instance.primaryFocus?.unfocus();
    typed.clear();
    onChanged(withTyped(allergies, text));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final (label, value) in const [('Yes', true), ('No', false)])
            OptionChip(
              key: ValueKey('allergies-$label'),
              label: label,
              selected: answer == value,
              onSelected: (on) => onAnswered(on ? value : null),
            ),
        ],
      ),
      if (answer ?? false) ...[
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('allergy'),
                controller: typed,
                minLines: 1,
                maxLines: 4,
                maxLength: 300,
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onChanged: (_) => onTyped(),
                onSubmitted: (_) => _add(),
                decoration: const InputDecoration(
                  hintText: 'Ex: Peanuts, penicillin',
                  helperText: 'Separate with commas',
                  helperMaxLines: 3,
                  helperStyle: TextStyle(
                    fontSize: 13,
                    color: AppColors.inkSoft,
                  ),
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: _add,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
              child: const Text('Add'),
            ),
          ],
        ),
        RemovableChips(
          labels: allergies,
          onRemove: (allergy) =>
              onChanged([...allergies.where((other) => other != allergy)]),
        ),
      ],
    ],
  );
}
