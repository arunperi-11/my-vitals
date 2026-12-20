import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'family_member.dart';
import 'member_avatar.dart';

/// A short summary of a member, used in View Members and at the top of the DMV.
class MemberCard extends StatelessWidget {
  const MemberCard({
    super.key,
    required this.member,
    required this.index,
    required this.onEdit,
    this.onView,
    this.showHealth = false,
  });

  final FamilyMember member;
  final int index;
  final VoidCallback onEdit;

  /// What tapping the card does. Null when it isn't tappable.
  final VoidCallback? onView;

  /// Whether to include health conditions and allergies.
  final bool showHealth;

  @override
  Widget build(BuildContext context) {
    final age = member.ageOn(DateTime.now());
    const detailStyle = TextStyle(fontSize: 14, color: AppColors.inkSoft);
    final details = [
      [member.relationship.label, ?age].join(' · '),
      if (member.bloodGroup case final group?) 'Blood group: ${group.label}',
      if (showHealth && member.conditions.isNotEmpty)
        member.conditions.join(', '),
      if (member.allergies case final allergies?
          when showHealth && allergies.isNotEmpty)
        'Allergies: ${allergies.join(', ')}',
    ];
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        container: true,
        button: onView != null,
        child: InkWell(
          onTap: onView,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
            child: Row(
              children: [
                MemberAvatar(member: member, index: index),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      for (final detail in details) ...[
                        const SizedBox(height: 2),
                        Text(detail, style: detailStyle),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onEdit,
                  tooltip: 'Edit ${member.name}',
                  icon: const Icon(Icons.edit_outlined, color: AppColors.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
