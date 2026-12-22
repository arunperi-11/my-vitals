import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_version.dart';
import '../theme/app_background.dart';
import '../theme/app_colors.dart';
import 'family_store.dart';
import 'member_card.dart';
import 'member_form_screen.dart';
import 'detailed_member_view.dart';

/// Screen 2, "View Members": everyone in the family, or a banner when nobody is
/// added yet.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key, required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    void addMember() => openMemberForm(context, store);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: AppBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          bottomNavigationBar: const SafeArea(
            top: false,
            minimum: EdgeInsets.only(bottom: 8),
            child: Text(
              'v$appVersion',
              textAlign: TextAlign.center,
              semanticsLabel: 'Version $appVersion',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
            ),
          ),
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListenableBuilder(
                  listenable: store,
                  builder: (context, _) {
                    final members = store.members;
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                      children: [
                        _Header(onAdd: addMember),
                        const SizedBox(height: 28),
                        Semantics(
                          header: true,
                          child: const Text(
                            'Your family',
                            style: TextStyle(
                              fontSize: 32,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (members.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            members.length == 1
                                ? '1 member'
                                : '${members.length} members',
                            style: const TextStyle(
                              fontSize: 15,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        if (store.unreadable > 0)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              store.unreadable == 1
                                  ? "1 member's details couldn't be read. "
                                        'Their folder is still on this device.'
                                  : "${store.unreadable} members' details "
                                        "couldn't be read. Their folders are "
                                        'still on this device.',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.alert,
                              ),
                            ),
                          ),
                        if (members.isEmpty)
                          _EmptyBanner(onAdd: addMember)
                        else
                          for (final (index, member) in members.indexed)
                            Padding(
                              key: ValueKey(member.id),
                              padding: const EdgeInsets.only(bottom: 12),
                              child: MemberCard(
                                member: member,
                                index: index,
                                onView: () => openDetailedMemberView(
                                  context,
                                  store,
                                  member,
                                ),
                                onEdit: () =>
                                    openMemberForm(context, store, member),
                              ),
                            ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Semantics(
          label: 'SwasthyaOne',
          image: true,
          child: const SizedBox(
            width: 61,
            height: 45,
            child: Stack(
              children: [
                Image(
                  image: AssetImage('assets/logo/logo_heart.png'),
                  excludeFromSemantics: true,
                  filterQuality: FilterQuality.medium,
                ),
                Image(
                  image: AssetImage('assets/logo/logo_cross.png'),
                  excludeFromSemantics: true,
                  filterQuality: FilterQuality.medium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Add a member'),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyBanner extends StatelessWidget {
  const _EmptyBanner({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.leaf,
        borderRadius: BorderRadius.circular(32),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add your first family member',
            style: TextStyle(
              fontSize: 22,
              height: 1.25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Start with yourself or someone you care for. Their health '
            'records will stay on this device.',
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 54),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Add a member'),
          ),
        ],
      ),
    );
  }
}
