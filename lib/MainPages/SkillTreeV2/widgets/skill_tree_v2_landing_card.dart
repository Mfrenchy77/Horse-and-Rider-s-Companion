import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_recommendations.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class SkillTreeV2LandingCard extends StatefulWidget {
  const SkillTreeV2LandingCard({
    super.key,
    required this.subject,
    required this.skills,
    required this.progressBySkillId,
    required this.verificationsBySkillId,
    required this.linkedResourceCount,
    required this.onOpen,
    this.fetchLinkedResourceCount,
    this.isGuest = false,
    this.initialShowDiscovery = false,
  });

  final SkillSubject subject;
  final List<CurriculumSkill> skills;
  final Map<String, SkillProgressRecord> progressBySkillId;
  final Map<String, SkillVerificationRecord> verificationsBySkillId;
  final int Function(CurriculumSkill) linkedResourceCount;
  final Future<int> Function(CurriculumSkill)? fetchLinkedResourceCount;
  final void Function(CurriculumSkill, DifficultyState) onOpen;
  final bool isGuest;
  final bool initialShowDiscovery;

  @override
  State<SkillTreeV2LandingCard> createState() => _SkillTreeV2LandingCardState();
}

class _SkillTreeV2LandingCardState extends State<SkillTreeV2LandingCard> {
  late bool _showDiscovery;
  int _discoveryIndex = 0;
  final _resourceCounts = <String, Future<int>>{};

  @override
  void initState() {
    super.initState();
    _showDiscovery = widget.initialShowDiscovery;
  }

  @override
  void didUpdateWidget(covariant SkillTreeV2LandingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialShowDiscovery != oldWidget.initialShowDiscovery) {
      _showDiscovery = widget.initialShowDiscovery;
      if (_showDiscovery) {
        _discoveryIndex = 0;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = buildSkillTreeLandingSuggestions(
      subject: widget.subject,
      skills: widget.skills,
      progressBySkillId: widget.progressBySkillId,
      verificationsBySkillId: widget.verificationsBySkillId,
      linkedResourceCount: widget.linkedResourceCount,
    );
    final (title, actionLabel) = switch (options.mode) {
      SkillTreeLandingMode.start => (
        'Where would you like to start?',
        'Read this skill',
      ),
      SkillTreeLandingMode.continuePracticing => (
        'Continue practicing',
        'Continue',
      ),
      SkillTreeLandingMode.tryNext => ('Try next', 'Read this skill'),
    };
    final isStart = options.mode == SkillTreeLandingMode.start;
    final discoveryAvailable = isStart && options.discovery.isNotEmpty;
    final showDiscovery = discoveryAvailable && _showDiscovery;
    final suggestion = showDiscovery
        ? options.discovery[_discoveryIndex % options.discovery.length]
        : options.primary;
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: AppTokens.secondaryTextColor(context),
    );
    final resourceCount = suggestion == null
        ? 0
        : widget.linkedResourceCount(suggestion.skill);
    final fetchCount = widget.fetchLinkedResourceCount;

    return AppSurfaceCard(
      key: const Key('skillTreeV2LandingCard'),
      frameStyle: AppCardFrameStyle.fieldGuide,
      frameLabel: 'SUGGESTED NEXT STEP',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppTokens.spaceSm,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          if (discoveryAvailable)
            Wrap(
              spacing: AppTokens.spaceSm,
              children: [
                ChoiceChip(
                  key: const Key('skillTreeV2LandingEssentials'),
                  label: const Text('Starting with the essentials'),
                  selected: !showDiscovery,
                  onSelected: (_) => setState(() => _showDiscovery = false),
                ),
                ChoiceChip(
                  key: const Key('skillTreeV2LandingExperienced'),
                  label: const Text('Already experienced'),
                  selected: showDiscovery,
                  onSelected: (_) => setState(() => _showDiscovery = true),
                ),
              ],
            ),
          if (isStart && suggestion != null)
            Text(
              showDiscovery
                  ? 'Discover a skill to work on.'
                  : 'New to horses or brushing up on the basics.',
              style: secondary,
            ),
          if (suggestion != null) ...[
            Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppTokens.spaceXs,
                children: [
                  Text(
                    suggestion.skill.name,
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    '${realmDisplayLabel(suggestion.skill.realm)} · '
                    '${difficultyDisplayLabel(suggestion.level)}',
                    style: secondary,
                  ),
                  if (suggestion.cue.isNotEmpty)
                    Text(
                      suggestion.cue,
                      style: theme.textTheme.bodyMedium,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (resourceCount > 0)
                    Text(
                      '$resourceCount linked '
                      '${resourceCount == 1 ? 'resource' : 'resources'}',
                      style: secondary,
                    )
                  else if (fetchCount != null)
                    FutureBuilder<int>(
                      future: _resourceCounts.putIfAbsent(
                        suggestion.skill.id,
                        () => fetchCount(suggestion.skill),
                      ),
                      builder: (context, snapshot) {
                        final count = snapshot.data ?? 0;
                        if (snapshot.connectionState != ConnectionState.done ||
                            count == 0) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          '$count linked '
                          '${count == 1 ? 'resource' : 'resources'}',
                          style: secondary,
                        );
                      },
                    ),
                ],
              ),
            ),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceXs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  key: const Key('skillTreeV2LandingOpen'),
                  onPressed: () =>
                      widget.onOpen(suggestion.skill, suggestion.level),
                  child: Text(actionLabel),
                ),
                if (showDiscovery && options.discovery.length > 1)
                  TextButton(
                    key: const Key('skillTreeV2LandingShowAnother'),
                    onPressed: () => setState(() {
                      _discoveryIndex =
                          (_discoveryIndex + 1) % options.discovery.length;
                    }),
                    child: const Text('Show another'),
                  ),
              ],
            ),
            if (isStart)
              Text(
                'Read at your own pace and explore any linked '
                'videos or articles.'
                '${widget.isGuest ? ' Sign in to track progress.' : ''}',
                style: secondary,
              ),
          ] else
            Text(
              'Choose a category or search for a skill.',
              style: theme.textTheme.bodyMedium,
            ),
        ],
      ),
    );
  }
}
