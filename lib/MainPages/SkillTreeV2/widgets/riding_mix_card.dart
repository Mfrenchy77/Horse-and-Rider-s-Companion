import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Optional profile panel displaying how an explicitly selected Rider or Horse
/// profile's marked skills connect with different activities.
///
/// Never framed as a completion percentage, readiness measure, or badge.
class RidingMixCard extends StatefulWidget {
  const RidingMixCard({
    super.key,
    required this.subject,
    required this.profileLabel,
    required this.result,
    required this.activities,
    required this.onExploreActivity,
    required this.onOpenDictionaryForActivity,
    required this.onSelectSkill,
    this.isBrowsingHorseWithoutProfile = false,
  });

  final SkillSubject subject;
  final String? profileLabel;
  final RidingMixResult result;
  final List<SportLensActivity> activities;
  final ValueChanged<String> onExploreActivity;
  final ValueChanged<String> onOpenDictionaryForActivity;
  final void Function(CurriculumSkill skill, DifficultyState? level)
  onSelectSkill;
  final bool isBrowsingHorseWithoutProfile;

  static const Map<String, Color> _activityPalette = {
    'trail_riding': Color(0xFF4F9A6A),
    'working_equitation': Color(0xFFD99A4E),
    'hunter_jumper': Color(0xFF5C8EE6),
    'eventing': Color(0xFF3E9E9E),
    'reining': Color(0xFFD66A5A),
    'working_cow_horse': Color(0xFFC77D3A),
    'dressage': Color(0xFF9B74D6),
    'driving': Color(0xFF7D8FA3),
  };

  static Color colorForActivity(BuildContext context, String activityId) =>
      _activityPalette[activityId] ?? AppTokens.accentColor(context);

  @override
  State<RidingMixCard> createState() => _RidingMixCardState();
}

class _RidingMixCardState extends State<RidingMixCard> {
  bool _showAllActivities = false;

  String get _heading {
    if (widget.subject == SkillSubject.horse) {
      final name = widget.profileLabel?.trim();
      if (name != null && name.isNotEmpty) {
        return "$name's Riding Mix";
      }
      return 'Horse Riding Mix';
    }
    return 'Your Riding Mix';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = widget.result;

    return AppSurfaceCard(
      key: const Key('ridingMixCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppTokens.spaceSm,
        children: [
          Row(
            children: [
              Icon(
                Icons.pie_chart_outline_rounded,
                size: 20,
                color: AppTokens.accentColor(context),
              ),
              const SizedBox(width: AppTokens.spaceXs),
              Expanded(
                child: Text(
                  _heading,
                  key: const Key('ridingMixHeading'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Text(
            'See how your marked skills connect with different activities.',
            style: theme.textTheme.bodyMedium,
          ),
          Text(
            "These shares describe your marked skills. They don't measure "
            'readiness for an activity.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTokens.secondaryTextColor(context),
            ),
          ),
          switch (result.state) {
            RidingMixState.unavailable => _buildUnavailable(context),
            RidingMixState.newProfile => _buildNewProfile(context),
            RidingMixState.everydayHorsemanship => _buildFoundationsOnly(
              context,
            ),
            RidingMixState.unmapped => _buildUnmapped(context),
            RidingMixState.mix => _buildMix(context, result),
          },
        ],
      ),
    );
  }

  Widget _buildUnavailable(BuildContext context) {
    final theme = Theme.of(context);
    final message = widget.isBrowsingHorseWithoutProfile
        ? "Select a specific horse's profile to see that horse's Riding Mix. "
              'You can still browse activities publicly in Explore Skills.'
        : 'Riding Mix is currently unavailable for this profile.';
    return Container(
      key: const Key('ridingMixUnavailable'),
      padding: const EdgeInsets.all(AppTokens.spaceSm),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppTokens.secondaryTextColor(context),
        ),
      ),
    );
  }

  Widget _buildNewProfile(BuildContext context) {
    return Column(
      key: const Key('ridingMixNewProfile'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceSm,
      children: [
        const Text('Mark a few skills to see your mix.'),
        _buildPublicActivityLinks(context),
      ],
    );
  }

  Widget _buildFoundationsOnly(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('ridingMixEverydayHorsemanship'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceSm,
      children: [
        Text(
          'Everyday Horsemanship — your foundations fit every activity!',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (widget.result.foundationSkills.isNotEmpty)
          _buildEvidenceList(
            context,
            title: 'Your marked foundation skills',
            items: widget.result.foundationSkills,
          ),
        _buildPublicActivityLinks(context),
      ],
    );
  }

  Widget _buildUnmapped(BuildContext context) {
    return Column(
      key: const Key('ridingMixUnmapped'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceSm,
      children: [
        const Text("These marked skills aren't linked to your mix yet."),
        if (widget.result.unmappedSkills.isNotEmpty)
          _buildEvidenceList(
            context,
            title: 'Your marked skills',
            items: widget.result.unmappedSkills,
          ),
        _buildPublicActivityLinks(context),
      ],
    );
  }

  Widget _buildMix(BuildContext context, RidingMixResult result) {
    final theme = Theme.of(context);
    final allShares = result.shares;
    final visibleShares = _showAllActivities || allShares.length <= 3
        ? allShares
        : allShares.take(3).toList(growable: false);
    final hiddenCount = allShares.length - visibleShares.length;

    return Column(
      key: const Key('ridingMixActive'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppTokens.spaceSm,
      children: [
        if (result.earlyMix)
          Container(
            key: const Key('ridingMixEarlyNotice'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceSm,
              vertical: AppTokens.spaceXs,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.4,
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Text(
              'Early mix — based on just a few marked skills.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        // Segmented proportional bar (never a completion bar).
        Semantics(
          label:
              'Riding Mix across ${allShares.length} '
              '${allShares.length == 1 ? 'activity' : 'activities'}, '
              'based on ${result.distinctiveSkillCount} marked '
              '${result.distinctiveSkillCount == 1 ? 'skill' : 'skills'}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (final share in allShares)
                    Expanded(
                      flex: (share.percent * 100).round().clamp(1, 10000),
                      child: Container(
                        color: RidingMixCard.colorForActivity(
                          context,
                          share.activity.id,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        for (final share in visibleShares)
          _buildShareRow(context, share, result.distinctiveSkillCount),
        if (hiddenCount > 0 || (_showAllActivities && allShares.length > 3))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('ridingMixToggleAllButton'),
              onPressed: () =>
                  setState(() => _showAllActivities = !_showAllActivities),
              icon: Icon(
                _showAllActivities ? Icons.expand_less : Icons.expand_more,
                size: 18,
              ),
              label: Text(
                _showAllActivities
                    ? 'Show top 3 activities'
                    : 'Show all activities (+$hiddenCount more)',
              ),
            ),
          ),
        Text(
          _mixFootnote(result),
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppTokens.secondaryTextColor(context),
          ),
        ),
        const Divider(height: 16),
        _buildEvidenceList(
          context,
          title: 'Marked skills in your mix',
          items: result.evidence,
        ),
      ],
    );
  }

  String _mixFootnote(RidingMixResult result) {
    final skillWord = result.distinctiveSkillCount == 1 ? 'skill' : 'skills';
    final base =
        'Approximate shares based on ${result.distinctiveSkillCount} '
        'marked $skillWord.';
    if (result.unmappedSkillCount <= 0) return base;
    final otherWord = result.unmappedSkillCount == 1
        ? 'skill does'
        : 'skills do';
    return '$base ${result.unmappedSkillCount} other marked $otherWord '
        'not yet contribute.';
  }

  Widget _buildShareRow(
    BuildContext context,
    RidingMixShare share,
    int evidenceCount,
  ) {
    final theme = Theme.of(context);
    final color = RidingMixCard.colorForActivity(context, share.activity.id);

    return Semantics(
      label:
          '${share.activity.label}: ${share.displayPercent} '
          '(from $evidenceCount marked '
          '${evidenceCount == 1 ? 'skill' : 'skills'})',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Wrap(
          spacing: AppTokens.spaceSm,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  share.activity.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  share.displayPercent,
                  key: Key('ridingMixShare_${share.activity.id}'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTokens.accentColor(context),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  key: Key('ridingMixExplore_${share.activity.id}'),
                  onPressed: () => widget.onExploreActivity(share.activity.id),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Explore skills'),
                ),
                TextButton(
                  key: Key('ridingMixDict_${share.activity.id}'),
                  onPressed: () =>
                      widget.onOpenDictionaryForActivity(share.activity.id),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Terms'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEvidenceList(
    BuildContext context, {
    required String title,
    required List<RidingMixSkillEvidence> items,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppTokens.secondaryTextColor(context),
          ),
        ),
        for (final item in items)
          InkWell(
            key: Key('ridingMixEvidence_${item.skill.id}'),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            onTap: () => widget.onSelectSkill(
              item.skill,
              item.levels.isEmpty ? null : item.levels.first.level,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    item.skill.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final levelEv in item.levels)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh
                            .withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${difficultyDisplayLabel(levelEv.level)} · '
                        '${levelEv.state == LevelState.PROFICIENT ? 'Proficient' : 'Learning'}', // ignore: lines_longer_than_80_chars
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPublicActivityLinks(BuildContext context) {
    if (widget.activities.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final activity in widget.activities)
          ActionChip(
            key: Key('ridingMixPublicActivity_${activity.id}'),
            label: Text(activity.label),
            onPressed: () => widget.onExploreActivity(activity.id),
          ),
      ],
    );
  }
}
