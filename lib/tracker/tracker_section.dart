import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../family/form_parts.dart';
import '../sickness/sickness.dart';
import '../theme/app_colors.dart';
import '../theme/confirm_dialog.dart';
import '../theme/motion.dart';
import '../theme/section_heading.dart';
import 'add_entry_sheet.dart';
import 'tracker.dart';
import 'tracker_chart.dart';

/// A section for one [Tracker]. It shows the latest measurement,
/// and opens to a graph and a list of every entry when tapped.
class TrackerSection<U extends Enum> extends StatefulWidget {
  const TrackerSection({
    super.key,
    required this.tracker,
    required this.store,
    required this.member,
    this.sickness,
    this.onEntries,
  });

  final Tracker<U> tracker;
  final FamilyStore store;
  final FamilyMember member;

  /// What the entries belong to. Null when they belong to the member.
  final Sickness? sickness;

  /// Told every entry, oldest first, once read and after every change.
  final ValueChanged<List<TrackerEntry<U>>>? onEntries;

  @override
  State<TrackerSection<U>> createState() => _TrackerSectionState<U>();
}

class _TrackerSectionState<U extends Enum> extends State<TrackerSection<U>> {
  static const _shortList = 3;
  static const _softStyle = TextStyle(fontSize: 14, color: AppColors.inkSoft);

  Tracker<U> get _tracker => widget.tracker;

  /// Oldest first. Null until read.
  List<TrackerEntry<U>>? _entries;
  bool _unreadable = false;
  bool _open = false;
  bool _showAll = false;
  String? _failure;

  /// Picked on the graph. Null shows the latest.
  int? _selected;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final entries = await widget.store.loadEntries(
        widget.member,
        _tracker,
        sickness: widget.sickness,
      );
      if (mounted) setState(() => _entries = entries);
      widget.onEntries?.call(entries);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) setState(() => _unreadable = true);
    }
  }

  Future<void> _replace(List<TrackerEntry<U>> entries) async {
    entries.sort((a, b) => a.at.compareTo(b.at));
    await widget.store.saveEntries(
      widget.member,
      _tracker,
      entries,
      sickness: widget.sickness,
    );
    widget.onEntries?.call(entries);
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _selected = null;
      _failure = null;
    });
  }

  Future<void> _delete(TrackerEntry<U> entry) async {
    final confirmed = await confirm(
      context,
      title: 'Delete ${_tracker.noun}?',
      message:
          'This permanently deletes the entry from ${_whenOf(entry)}. '
          "It can't be undone.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    try {
      await _replace([..._entries!.where((other) => other != entry)]);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(() => _failure = "Couldn't delete. Please try again.");
      }
    }
  }

  Future<void> _add(List<TrackerEntry<U>> entries) {
    final unit = entries.isEmpty ? _tracker.units.first : entries.last.unit;
    Future<void> save(TrackerEntry<U> entry) => _replace([...entries, entry]);
    return switch (_tracker.addEntry) {
      final addEntry? => addEntry(
        context,
        unit,
        save,
        bornOn: widget.member.dateOfBirth,
      ),
      null => showAddEntrySheet(
        context,
        tracker: _tracker,
        unit: unit,
        onSave: save,
        bornOn: widget.member.dateOfBirth,
      ),
    };
  }

  void _toggle() => setState(() {
    _open = !_open;
    // Closed, it always shows the latest.
    _selected = null;
    _showAll = false;
  });

  String _date(DateTime at) =>
      MaterialLocalizations.of(context).formatShortDate(at);

  String _time(DateTime at) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(at),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );

  String _when(DateTime at) => '${_date(at)}, ${_time(at)}';

  String? _ageOn(DateTime at) =>
      _tracker.showsAge ? widget.member.exactAgeOn(at) : null;

  /// The date, and the time when it's known.
  String _whenOf(TrackerEntry<U> entry) =>
      entry.dateOnly ? _date(entry.at) : _when(entry.at);

  String _details(TrackerEntry<U> entry) => [
    ..._tracker.notesOf(entry),
    _whenOf(entry),
    if (_ageOn(entry.at) case final age?) 'Age $age',
  ].join(' · ');

  String? _flag(TrackerEntry<U> entry) => _tracker.flagOf(entry, widget.member);

  // Everything is shown in the unit used last, so it can be compared.
  U get _unit => _entries!.last.unit;

  double _valueOf(TrackerEntry<U> entry) =>
      _tracker.convert(entry.value, entry.unit, _unit);

  String _format(TrackerEntry<U> entry) =>
      _tracker.formatEntry?.call(entry) ??
      _tracker.format(_valueOf(entry), _unit);

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: _tracker.title,
          addTooltip: 'Add ${_tracker.noun}',
          // Adding to a history that couldn't be read would replace it.
          onAdd: entries == null ? null : () => _add(entries),
        ),
        const SizedBox(height: 8),
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: entries == null || entries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _unreadable
                      ? ErrorText(
                          "The ${_tracker.noun} history couldn't be read. It "
                          'is still on this device.',
                        )
                      : Text(
                          entries == null
                              ? ''
                              : 'No ${_tracker.noun} added yet. Press + to '
                                    'add the first one.',
                          style: _softStyle,
                        ),
                )
              : _buildCard(entries),
        ),
      ],
    );
  }

  Widget _buildCard(List<TrackerEntry<U>> entries) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSummary(entries[_selected ?? entries.length - 1]),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _buildHistory(entries),
          ),
      ],
    );
    // AnimatedSize can't run with no duration, so it is left out instead.
    return prefersReducedMotion(context)
        ? content
        : AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: content,
          );
  }

  /// All that shows while closed. Tapping it opens the rest.
  Widget _buildSummary(TrackerEntry<U> entry) => Semantics(
    container: true,
    button: true,
    expanded: _open,
    child: InkWell(
      onTap: _toggle,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _format(entry),
                        key: ValueKey('shown-${_tracker.noun}'),
                        style: const TextStyle(
                          fontSize: 28,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_flag(entry) case final flag?) FlagChip(flag),
                    ],
                  ),
                  Text(_details(entry), style: _softStyle),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              _open
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              color: AppColors.green,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildHistory(List<TrackerEntry<U>> entries) {
    final unit = _unit;
    final first = entries.first;
    final last = entries.last;
    final sameDay = _date(first.at) == _date(last.at);
    String end(TrackerEntry<U> entry) => [
      sameDay && !entry.dateOnly ? _time(entry.at) : _date(entry.at),
      if (_ageOn(entry.at) case final age?) 'Age $age',
    ].join('\n');
    final name =
        '${_tracker.noun[0].toUpperCase()}${_tracker.noun.substring(1)} graph';
    final newestFirst = entries.reversed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrackerChart(
          points: [for (final entry in entries) (entry.at, _valueOf(entry))],
          lowPoints: entries.every((entry) => entry.low != null)
              ? [for (final entry in entries) (entry.at, entry.low!)]
              : null,
          formatTick: (value) => _tracker.formatTick(value, unit),
          tickSteps: _tracker.tickSteps(unit),
          startLabel: end(first),
          endLabel: end(last),
          selected: _selected,
          onSelected: (index) => setState(() => _selected = index),
          semanticLabel: entries.length == 1
              ? '$name with 1 entry'
              : '$name with ${entries.length} entries, from '
                    '${_format(first)} on ${_date(first.at)} to '
                    '${_format(last)} on ${_date(last.at)}',
        ),
        if (_tracker.showsAge && widget.member.dateOfBirth == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Add a date of birth to see age on the graph.',
              style: _softStyle,
            ),
          ),
        if (_failure case final failure?) ErrorText(failure),
        const SizedBox(height: 12),
        for (final entry
            in _showAll ? newestFirst : newestFirst.take(_shortList))
          _buildEntry(entry),
        if (entries.length > _shortList)
          TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(_showAll ? 'Show less' : 'Show all ${entries.length}'),
          ),
      ],
    );
  }

  Widget _buildEntry(TrackerEntry<U> entry) => Container(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.mist, width: 1.5)),
    ),
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [_format(entry), ?_flag(entry)].join(' · '),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _details(entry),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          onPressed: () => _delete(entry),
          tooltip: 'Delete ${_format(entry)} from ${_whenOf(entry)}',
          icon: const Icon(
            Icons.delete_outline_rounded,
            size: 20,
            color: AppColors.inkSoft,
          ),
        ),
      ],
    ),
  );
}

/// "High" or "Low" beside a reading: words and an icon, not colour alone.
class FlagChip extends StatelessWidget {
  const FlagChip(this.flag, {super.key});

  final String flag;

  @override
  Widget build(BuildContext context) {
    final low = flag == 'Low' || flag == 'Underweight';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.alert.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            low ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
            size: 14,
            color: AppColors.alert,
          ),
          const SizedBox(width: 3),
          Text(
            flag,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.alert,
            ),
          ),
        ],
      ),
    );
  }
}
