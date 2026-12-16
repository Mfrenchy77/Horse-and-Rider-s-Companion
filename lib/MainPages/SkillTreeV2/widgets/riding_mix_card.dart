import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Optional profile panel displaying how an explicitly selected Rider or Horse
/// profile's marked skills connect with different activities.
///
/// Kept compact and plain-language; never framed as a completion bar or
/// readiness score.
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
        ? "Open a horse's profile to see that horse's Riding Mix. "
              'You can still browse activities in Explore Skills.'
        : 'Riding Mix is currently unavailable for this profile.';
    return Text(
      message,
      key: const Key('ridingMixUnavailable'),
      style: theme.textTheme.bodySmall?.copyWith(
        color: AppTokens.secondaryTextColor(context),
      ),
    );
  }

  Widget _buildNewProfile(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('ridingMixNewProfile'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceSm,
      children: [
        Text(
          'Mark a few skills to see how they connect with different '
          'activities.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTokens.secondaryTextColor(context),
          ),
        ),
        _buildPublicActivityLinks(context),
      ],
    );
  }

  Widget _buildFoundationsOnly(BuildContext context) {
    final theme = Theme.of(context);
    final count = widget.result.recordedSkillCount;
    final countPhrase = count == 1
        ? 'Your marked skill is a core foundation'
        : 'All $count of your marked skills are core foundations';
    return Column(
      key: const Key('ridingMixEverydayHorsemanship'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceSm,
      children: [
        Text(
          'Everyday Horsemanship',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppTokens.accentColor(context),
          ),
        ),
        Text(
          '$countPhrase that fits every riding style. Mark a specialty skill '
          '(like Jumping, Shoulder-In, Sliding Stop, or Trail Planning) to '
          'see your activity mix.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTokens.secondaryTextColor(context),
          ),
        ),
        _buildPublicActivityLinks(context),
      ],
    );
  }

  Widget _buildUnmapped(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('ridingMixUnmapped'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceSm,
      children: [
        Text(
          "Your marked skills aren't linked to an activity mix yet.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTokens.secondaryTextColor(context),
          ),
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
          Text(
            'Early mix — based on just a few marked skills.',
            key: const Key('ridingMixEarlyNotice'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTokens.secondaryTextColor(context),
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
              height: 10,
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
                    ? 'Show top 3'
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
        if (result.evidence.isNotEmpty) ...[
          const Divider(height: 12),
          Text(
            'Skills in this mix',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppTokens.secondaryTextColor(context),
            ),
          ),
          for (final item in result.evidence.take(3))
            _buildEvidenceTile(context, item),
          Theme(
            // Keep the tile's expanded state separate from the page offset.
            key: const PageStorageKey('ridingMixEvidence'),
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('ridingMixEvidenceExpansion'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              dense: true,
              title: Text(
                result.evidence.length > 3
                    ? 'Show more skills in this mix '
                          '(+${result.evidence.length - 3})'
                    : 'How these skills count '
                          '(${result.distinctiveSkillCount})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppTokens.secondaryTextColor(context),
                ),
              ),
              children: [
                if (result.evidence.length > 3)
                  for (final item in result.evidence.skip(3))
                    _buildEvidenceTile(context, item)
                else
                  for (final item in result.evidence)
                    _buildEvidenceSummaryNote(context, item),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _mixFootnote(RidingMixResult result) {
    final skillWord = result.distinctiveSkillCount == 1 ? 'skill' : 'skills';
    return 'Approximate mix from ${result.distinctiveSkillCount} '
        'marked $skillWord — just a fun snapshot, not a readiness score.';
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  share.activity.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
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
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                key: Key('ridingMixExplore_${share.activity.id}'),
                onPressed: () => widget.onExploreActivity(share.activity.id),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Explore'),
              ),
              TextButton.icon(
                key: Key('ridingMixDictionary_${share.activity.id}'),
                onPressed: () =>
                    widget.onOpenDictionaryForActivity(share.activity.id),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.menu_book_outlined, size: 15),
                label: const Text('Dictionary'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEvidenceTile(BuildContext context, RidingMixSkillEvidence item) {
    final theme = Theme.of(context);
    final levelBorderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: 0.55,
    );
    return InkWell(
      key: Key('ridingMixEvidence_${item.skill.id}'),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      onTap: () => widget.onSelectSkill(
        item.skill,
        item.levels.isEmpty ? null : item.levels.first.level,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Text(
              item.skill.name,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (item.levels.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final l in item.levels)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        border: Border.all(color: levelBorderColor),
                      ),
                      child: Text(
                        '${difficultyDisplayLabel(l.level)} · '
                        '${l.state == LevelState.PROFICIENT ? 'Proficient' : 'Learning'}', // ignore: lines_longer_than_80_chars
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTokens.secondaryTextColor(context),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEvidenceSummaryNote(
    BuildContext context,
    RidingMixSkillEvidence item,
  ) {
    final theme = Theme.of(context);
    final levelLabels = item.levels
        .map(
          (l) =>
              '${difficultyDisplayLabel(l.level)} '
              '(${l.state == LevelState.PROFICIENT ? 'Proficient' : 'Learning'})', // ignore: lines_longer_than_80_chars
        )
        .join(', ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Text(
        '${item.skill.name}: $levelLabels',
        style: theme.textTheme.labelSmall?.copyWith(
          color: AppTokens.secondaryTextColor(context),
        ),
      ),
    );
  }

  Widget _buildPublicActivityLinks(BuildContext context) {
    if (widget.activities.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final activity in widget.activities)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ActionChip(
                key: Key('ridingMixPublicActivity_${activity.id}'),
                label: Text(activity.label),
                onPressed: () => widget.onExploreActivity(activity.id),
              ),
            ),
        ],
      ),
    );
  }
}
