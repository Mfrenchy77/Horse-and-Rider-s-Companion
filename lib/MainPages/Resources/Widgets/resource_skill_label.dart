import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Subject and Category distinguish records sharing a canonical skill title.
String resourceSkillContextLabel(Skill skill) =>
    '${skill.rider ? 'Rider' : 'Horse'} · ${realmDisplayLabel(skill.category)}';

/// Keeps a skill's canonical title separate from its identifying context.
class ResourceSkillLabel extends StatelessWidget {
  const ResourceSkillLabel({
    super.key,
    required this.skill,
    this.selected = false,
  });

  final Skill skill;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          skill.skillName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelMedium?.copyWith(
            color: AppTokens.primaryTextColor(context),
            fontWeight: selected ? FontWeight.w600 : null,
          ),
        ),
        Text(
          resourceSkillContextLabel(skill),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(
            color: AppTokens.secondaryTextColor(context),
          ),
        ),
      ],
    );
  }
}
