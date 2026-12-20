import 'package:material_ui/material_ui.dart';

import '../sickness/sickness_section.dart';
import '../theme/detail_screen.dart';
import '../tracker/tracker.dart';
import '../tracker/tracker_section.dart';
import 'family_member.dart';
import 'family_store.dart';
import 'member_card.dart';
import 'member_form_screen.dart';

Future<void> openDetailedMemberView(
  BuildContext context,
  FamilyStore store,
  FamilyMember member,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DetailedMemberView(store: store, member: member),
  ),
);

/// Screen 3, "DMV" (Detailed Member View): everything kept about one person, in sections.
class DetailedMemberView extends StatelessWidget {
  const DetailedMemberView({
    super.key,
    required this.store,
    required this.member,
  });

  final FamilyStore store;

  /// As they were when the screen opened. The latest details come from [store].
  final FamilyMember member;

  @override
  Widget build(BuildContext context) => DetailScreen(
    title: 'Member details',
    body: DetailScroll(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => _buildSections(context),
      ),
    ),
  );

  Widget _buildSections(BuildContext context) {
    final index = store.members.indexWhere((other) => other.id == member.id);
    // Missing only while this screen closes after a delete.
    final current = index < 0 ? member : store.members[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: const Text(
            'User profile',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 12),
        MemberCard(
          member: current,
          index: index,
          showHealth: true,
          onEdit: () => openMemberForm(context, store, current),
        ),
        const SizedBox(height: 24),
        TrackerSection(tracker: weightTracker, store: store, member: current),
        const SizedBox(height: 24),
        TrackerSection(tracker: heightTracker, store: store, member: current),
        const SizedBox(height: 24),
        SicknessSection(store: store, member: current),
      ],
    );
  }
}
