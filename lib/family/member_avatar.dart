import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'family_member.dart';

/// A member's initials in a circle, coloured by their place in the list.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.member,
    required this.index,
    this.radius = 28,
  });

  final FamilyMember member;
  final int index;
  final double radius;

  static const _colors = [
    (AppColors.ink, AppColors.white),
    (AppColors.leaf, AppColors.ink),
    (AppColors.green, AppColors.ink),
  ];

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = _colors[index % 3];
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: background,
        child: Text(
          member.initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: foreground,
            fontSize: radius * 0.64,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
