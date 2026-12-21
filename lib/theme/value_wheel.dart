import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// A wheel of [labels] to turn to one, like the iPhone's own pickers. Tap a
/// row to turn to it.
class ValueWheel extends StatefulWidget {
  const ValueWheel({
    super.key,
    required this.title,
    required this.labels,
    required this.initialIndex,
    required this.onChanged,
  });

  final String title;
  final List<String> labels;
  final int initialIndex;
  final ValueChanged<int> onChanged;

  @override
  State<ValueWheel> createState() => _ValueWheelState();
}

class _ValueWheelState extends State<ValueWheel> {
  static const _rowHeight = 44.0;

  late final _controller = FixedExtentScrollController(
    initialItem: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollTo(int index) => _controller.animateToItem(
    index,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    final hasNext = _index < labels.length - 1;
    final hasPrevious = _index > 0;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.title,
      value: labels[_index],
      increasedValue: hasNext ? labels[_index + 1] : null,
      decreasedValue: hasPrevious ? labels[_index - 1] : null,
      onIncrease: hasNext ? () => _scrollTo(_index + 1) : null,
      onDecrease: hasPrevious ? () => _scrollTo(_index - 1) : null,
      child: Column(
        children: [
          Text(
            widget.title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: _rowHeight * 5,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: _rowHeight,
                  decoration: BoxDecoration(
                    color: AppColors.leaf,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                ListWheelScrollView.useDelegate(
                  controller: _controller,
                  itemExtent: _rowHeight,
                  diameterRatio: 1.6,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (index) {
                    setState(() => _index = index);
                    widget.onChanged(index);
                  },
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: labels.length,
                    builder: (_, index) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _scrollTo(index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labels[index],
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: index == _index
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: index == _index
                                  ? AppColors.ink
                                  : AppColors.inkSoft,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
