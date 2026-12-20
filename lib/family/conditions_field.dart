import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'family_member.dart';
import 'form_parts.dart';

/// Adds a typed condition to [selected]. Uses the listed spelling when it is a
/// known one, and ignores blanks and repeats.
List<String> withTypedCondition(List<String> selected, String typed) {
  final cleaned = typed
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .characters
      .take(maxConditionLength)
      .string;
  bool same(String other) => other.toLowerCase() == cleaned.toLowerCase();
  if (cleaned.isEmpty || selected.any(same)) return selected;
  return [...selected, knownConditions.firstWhere(same, orElse: () => cleaned)];
}

/// A drop-down where several conditions can be ticked. "Other" opens a box for
/// one that isn't listed. Everything chosen is shown below as removable chips.
class ConditionsField extends StatefulWidget {
  const ConditionsField({
    super.key,
    required this.selected,
    required this.other,
    required this.onTyped,
    required this.onChanged,
  });

  final List<String> selected;

  /// Holds what is typed under "Other".
  final TextEditingController other;
  final VoidCallback onTyped;
  final ValueChanged<List<String>> onChanged;

  @override
  State<ConditionsField> createState() => _ConditionsFieldState();
}

class _ConditionsFieldState extends State<ConditionsField> {
  final _scroll = ScrollController();
  bool _open = false;
  bool _otherOpen = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toggleList() {
    FocusScope.of(context).unfocus();
    setState(() => _open = !_open);
    if (!_open) return;
    // The list opens below the box, which may be past the end of the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.1,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _toggle(String condition) => widget.onChanged(
    widget.selected.contains(condition)
        ? [...widget.selected.where((other) => other != condition)]
        : [...widget.selected, condition],
  );

  void _addOther() {
    final typed = widget.other.text;
    if (typed.trim().isEmpty) return;
    widget.other.clear();
    widget.onChanged(withTypedCondition(widget.selected, typed));
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TapField(
          key: const ValueKey('conditions'),
          text: selected.isEmpty
              ? 'Select conditions'
              : '${selected.length} selected',
          isEmpty: selected.isEmpty,
          icon: _open
              ? Icons.keyboard_arrow_up_rounded
              : Icons.keyboard_arrow_down_rounded,
          expanded: _open,
          onTap: _toggleList,
        ),
        if (_open) ...[const SizedBox(height: 8), _buildList()],
        if (_open && _otherOpen) ...[const SizedBox(height: 8), _buildOther()],
        RemovableChips(labels: selected, onRemove: _toggle),
      ],
    );
  }

  Widget _buildList() {
    Widget option(String label, bool ticked, VoidCallback onTap) =>
        CheckboxListTile(
          value: ticked,
          onChanged: (_) => onTap(),
          title: Text(label, style: const TextStyle(fontSize: 16)),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          visualDensity: VisualDensity.compact,
        );
    return Material(
      color: AppColors.white,
      shape: fieldShape,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 290),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            primary: false,
            child: Column(
              children: [
                for (final condition in knownConditions)
                  option(
                    condition,
                    widget.selected.contains(condition),
                    () => _toggle(condition),
                  ),
                option(
                  'Other',
                  _otherOpen,
                  () => setState(() => _otherOpen = !_otherOpen),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOther() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: TextField(
          key: const ValueKey('other-condition'),
          controller: widget.other,
          autofocus: true,
          maxLength: maxConditionLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: (_) => widget.onTyped(),
          onSubmitted: (_) => _addOther(),
          decoration: const InputDecoration(hintText: 'Other condition'),
        ),
      ),
      const SizedBox(width: 12),
      FilledButton(
        onPressed: _addOther,
        style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
        child: const Text('Add'),
      ),
    ],
  );
}
