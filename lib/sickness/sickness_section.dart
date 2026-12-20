import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import '../theme/section_heading.dart';
import 'sickness_sheet.dart';
import 'sickness.dart';
import 'sickness_details_screen.dart';

/// The Sickness Tracker section of the DMV. Tapping an entry opens it.
class SicknessSection extends StatefulWidget {
  const SicknessSection({super.key, required this.store, required this.member});

  final FamilyStore store;
  final FamilyMember member;

  @override
  State<SicknessSection> createState() => _SicknessSectionState();
}

class _SicknessSectionState extends State<SicknessSection> {
  static const _shortList = 3;
  static const _softStyle = TextStyle(fontSize: 14, color: AppColors.inkSoft);

  /// The one that started last comes first. Null until read.
  List<Sickness>? _sicknesses;
  bool _failed = false;
  int _unreadable = 0;
  bool _showAll = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final loaded = await widget.store.loadSicknesses(widget.member);
      if (!mounted) return;
      setState(() {
        _sicknesses = _sorted(loaded.sicknesses);
        _unreadable = loaded.unreadable;
      });
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) setState(() => _failed = true);
    }
  }

  static List<Sickness> _sorted(Iterable<Sickness> sicknesses) =>
      sicknesses.toList()..sort((a, b) {
        final byStart = b.startedOn.compareTo(a.startedOn);
        return byStart != 0 ? byStart : b.addedAt.compareTo(a.addedAt);
      });

  Future<void> _add(Sickness sickness) async {
    await widget.store.addSickness(widget.member, sickness);
    if (mounted) {
      setState(() => _sicknesses = _sorted([...?_sicknesses, sickness]));
    }
  }

  void _showEdited(Sickness edited) {
    if (!mounted) return;
    setState(
      () => _sicknesses = _sorted([
        for (final other in _sicknesses ?? const <Sickness>[])
          other.id == edited.id ? edited : other,
      ]),
    );
  }

  Future<void> _open(Sickness sickness) async {
    final deleted = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SicknessDetailsScreen(
          store: widget.store,
          member: widget.member,
          sickness: sickness,
          onEdited: _showEdited,
        ),
      ),
    );
    if (!(deleted ?? false) || !mounted) return;
    setState(
      () => _sicknesses = [
        ...?_sicknesses?.where((other) => other.id != sickness.id),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final sicknesses = _sicknesses;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: 'Sickness Tracker',
          addTooltip: 'Add sickness',
          onAdd: sicknesses == null
              ? null
              : () => showSicknessSheet(
                  context,
                  member: widget.member,
                  onSave: _add,
                ),
        ),
        const SizedBox(height: 8),
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: sicknesses == null || sicknesses.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _failed
                      ? const ErrorText(
                          "The sickness history couldn't be read. It is still "
                          'on this device.',
                        )
                      : Text(
                          sicknesses == null
                              ? ''
                              : 'No sickness added yet. Press + to add the '
                                    'first one.',
                          style: _softStyle,
                        ),
                )
              : _buildList(sicknesses),
        ),
        if (_unreadable > 0)
          ErrorText(
            _unreadable == 1
                ? "1 sickness couldn't be read. It is still on this device."
                : "$_unreadable sicknesses couldn't be read. They are still "
                      'on this device.',
          ),
      ],
    );
  }

  Widget _buildList(List<Sickness> sicknesses) {
    final shown = _showAll ? sicknesses : sicknesses.take(_shortList);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, sickness) in shown.indexed) ...[
          if (index > 0)
            const Divider(
              height: 1.5,
              thickness: 1.5,
              indent: 16,
              endIndent: 16,
              color: AppColors.mist,
            ),
          _buildEntry(sickness),
        ],
        if (sicknesses.length > _shortList)
          TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(
              _showAll ? 'Show less' : 'Show all ${sicknesses.length}',
            ),
          ),
      ],
    );
  }

  Widget _buildEntry(Sickness sickness) {
    final started = MaterialLocalizations.of(context)
        .formatShortDate(sickness.startedOn);
    final age = widget.member.exactAgeOn(sickness.startedOn);
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        key: ValueKey('sickness-${sickness.id}'),
        onTap: () => _open(sickness),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sickness.symptoms.join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'Started $started',
                        if (age != null) 'Age $age',
                      ].join(' · '),
                      style: _softStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.chevron_right_rounded, color: AppColors.green),
            ],
          ),
        ),
      ),
    );
  }
}
