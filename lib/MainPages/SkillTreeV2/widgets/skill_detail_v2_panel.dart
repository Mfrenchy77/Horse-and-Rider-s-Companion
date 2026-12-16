import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/skill_tree_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/develop_this_skill_section.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_assessment_style.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_icon.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

enum _SkillDetailTab { standards, guide, related }

Key? _snapshotSafeTourKey(BuildContext context, bool active, GlobalKey key) =>
    active && !SkillTreeMotionScope.isSnapshotOf(context) ? key : null;

class SkillDetailV2Panel extends StatefulWidget {
  const SkillDetailV2Panel({
    super.key,
    required this.state,
    required this.skill,
    required this.allResources,
    required this.canSelfAssess,
    required this.selfAssessDisabledReason,
    required this.canVerify,
    required this.onSelectLevel,
    required this.onSelfAssess,
    required this.onVerifyLevel,
    required this.onSelectRelatedSkill,
    required this.onChangeResourceSort,
    this.onSuggestForSkill,
    this.onLogPractice,
    this.isAdminEditMode = false,
    this.onEditSkill,
    this.canEditResource,
    this.onEditResource,
    this.onLinkResourceSkills,
    this.onBack,
    this.onBackToCategory,
  });

  final SkillTreeV2State state;
  final CurriculumSkill skill;
  final List<Resource> allResources;
  final bool canSelfAssess;
  final String? selfAssessDisabledReason;
  final bool canVerify;
  final ValueChanged<DifficultyState> onSelectLevel;
  final void Function(DifficultyState level, LevelState? nextState)
  onSelfAssess;
  final void Function(DifficultyState level, {required bool verified})
  onVerifyLevel;
  final ValueChanged<String> onSelectRelatedSkill;
  final ValueChanged<SkillTreeV2ResourceSort> onChangeResourceSort;
  final VoidCallback? onSuggestForSkill;
  final VoidCallback? onLogPractice;
  final bool isAdminEditMode;
  final VoidCallback? onEditSkill;
  final bool Function(Resource resource)? canEditResource;
  final ValueChanged<Resource>? onEditResource;
  final ValueChanged<Resource>? onLinkResourceSkills;
  final VoidCallback? onBack;
  final VoidCallback? onBackToCategory;

  @override
  State<SkillDetailV2Panel> createState() => _SkillDetailV2PanelState();
}

class _SkillDetailV2PanelState extends State<SkillDetailV2Panel> {
  bool _metaExpanded = false;
  bool _safetyExpanded = false;
  _SkillDetailTab _activeTab = _SkillDetailTab.standards;

  @override
  void didUpdateWidget(covariant SkillDetailV2Panel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.skill.id != widget.skill.id) {
      _metaExpanded = false;
      _safetyExpanded = false;
      _activeTab = _SkillDetailTab.standards;
    }
  }

  List<String> _visibleAliases(CurriculumSkill skill) {
    final primaryLower = skill.name.trim().toLowerCase();
    final seen = <String>{};
    final visibleAliases = <String>[];
    for (final raw in skill.aliases) {
      final trimmed = raw.trim();
      final lower = trimmed.toLowerCase();
      if (trimmed.isEmpty || lower == primaryLower || !seen.add(lower)) {
        continue;
      }
      visibleAliases.add(trimmed);
    }
    return visibleAliases;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final skill = widget.skill;
    final theme = Theme.of(context);
    final selectedLevel = state.effectiveSelectedLevel;
    final levelDef = selectedLevel == null
        ? null
        : skill.levelDefinition(selectedLevel);
    final progress = state.progressBySkillId[skill.id];
    final verification = state.verificationsBySkillId[skill.id];
    final family = state.families
        .where((f) => f.id == skill.familyId)
        .firstOrNull;
    final skillEvents = state.verificationEvents
        .where((e) => e.skillId == skill.id)
        .toList();
    final isRetired = skill.status == CurriculumSkillStatus.retired;
    final relatedSkills = [
      for (final relation in skill.relatedSkills)
        for (final candidate in state.skills)
          if (candidate.id == relation.skillId &&
              candidate.subject == skill.subject)
            candidate,
    ];
    final replacementSkill = skill.replacedBy == null
        ? null
        : state.skills.where((s) => s.id == skill.replacedBy).firstOrNull;

    final hasGuide = skill.learningGuide?.hasContent ?? false;
    final visibleAliases = _visibleAliases(skill);
    final hasPurpose = skill.purpose.trim().isNotEmpty;
    final hasMeta = hasPurpose || visibleAliases.isNotEmpty;
    final metaLabel = switch ((hasPurpose, visibleAliases.isNotEmpty)) {
      (true, true) => 'Purpose & other names (${visibleAliases.length})',
      (true, false) => 'Purpose',
      (false, true) => 'Other names (${visibleAliases.length})',
      (false, false) => '',
    };

    final effectiveTab = _activeTab == _SkillDetailTab.guide && !hasGuide
        ? _SkillDetailTab.standards
        : _activeTab;

    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final breadcrumbText =
        '${subjectDisplayLabel(skill.subject)} · '
        '${realmDisplayLabel(skill.realm)}'
        '${family == null ? '' : ' · ${family.name}'}';
    final showFamilyIconBadge = isCompact || widget.onBack != null;

    final isSnapshot = SkillTreeMotionScope.isSnapshotOf(context);
    return SkillTreeMotionAnchor(
      id: 'skillCard:${skill.id}',
      morphContainer: true,
      morphSurfaceOnly: true,
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      decorationBuilder: AppSurfaceCard.surfaceDecoration,
      child: AppSurfaceCard(
        key: isSnapshot ? null : Key('skillDetailV2_${skill.id}'),
        padding: EdgeInsets.all(
          isCompact ? AppTokens.spaceMd : AppTokens.spaceLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppTokens.spaceMd,
          children: [
            if (widget.onBackToCategory != null && family != null)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SkillTreeMotionAnchor(
                    id: 'category:${skill.realm.name}',
                    zOrder: 2,
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: CompactCategoryParentLink(
                      subject: skill.subject,
                      realm: skill.realm,
                      onPressed: widget.onBackToCategory,
                      showBackChevron: false,
                      dense: true,
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 16),
                  SkillTreeMotionAnchor(
                    id: 'family:${family.id}',
                    zOrder: 2,
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: TextButton(
                      key: isSnapshot
                          ? null
                          : const Key('skillDetailV2BackButton'),
                      onPressed: widget.onBack,
                      child: Text(family.name),
                    ),
                  ),
                ],
              )
          else if (widget.onBack != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('skillDetailV2BackButton'),
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back to skills'),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTokens.spaceXs,
            children: [
              if (widget.onBackToCategory != null && family != null)
                Text(
                  subjectDisplayLabel(skill.subject),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppTokens.secondaryTextColor(context),
                  ),
                )
              else if (showFamilyIconBadge)
                Row(
                  children: [
                    SkillFamilyIconBadge(
                      key: Key('skillDetailV2FamilyIcon_${skill.familyId}'),
                      familyId: skill.familyId,
                      fallbackRealm: skill.realm,
                      badgeSize: 38,
                      iconSize: 26,
                      state: SkillFamilyIconState.selected,
                      semanticLabel: family == null
                          ? realmDisplayLabel(skill.realm)
                          : '${family.name} family icon',
                    ),
                    const SizedBox(width: AppTokens.spaceSm),
                    Expanded(
                      child: Text(
                        breadcrumbText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppTokens.secondaryTextColor(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              else
                Text(
                  breadcrumbText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppTokens.secondaryTextColor(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SkillTreeMotionAnchor(
                      id: 'skill:${skill.id}',
                      zOrder: 3,
                      child: Text(
                        skill.name,
                        style: AppTokens.sectionTitleStyle(
                          context,
                        ).copyWith(fontSize: 22),
                      ),
                    ),
                  ),
                  if (widget.isAdminEditMode && widget.onEditSkill != null)
                    OutlinedButton.icon(
                      key: Key('editSkillButton_${skill.id}'),
                      onPressed: widget.onEditSkill,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit Skill'),
                    ),
                ],
              ),
              ValueListenableBuilder<bool>(
                valueListenable: SkillTreeSpotlightTour.isTourActive,
                builder: (context, tourActive, child) => KeyedSubtree(
                  key: _snapshotSafeTourKey(
                    context,
                    tourActive &&
                        skill.id == SkillTreeSpotlightTour.activeSkillId,
                    SkillTreeSpotlightTour.descriptionKey,
                  ),
                  child: child!,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppTokens.spaceXs,
                  children: [
                    if (skill.summary.trim().isNotEmpty)
                      ContextualDictionaryText(text: skill.summary),
                    if (hasMeta)
                      _SkillHeaderMetaToggle(
                        metaLabel: metaLabel,
                        expanded: _metaExpanded,
                        purpose: hasPurpose ? skill.purpose : null,
                        visibleAliases: visibleAliases,
                        onToggle: () =>
                            setState(() => _metaExpanded = !_metaExpanded),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (isRetired)
            Container(
              key: const Key('retiredSkillBanner'),
              padding: const EdgeInsets.all(AppTokens.spaceSm),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer.withValues(
                  alpha: 0.45,
                ),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppTokens.spaceXs,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.archive_outlined,
                        size: 18,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: AppTokens.spaceSm),
                      Expanded(
                        child: Text(
                          'This skill has been retired. Historical '
                          'progress and instructor verifications remain '
                          'preserved.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  if (replacementSkill != null)
                    OutlinedButton.icon(
                      key: const Key('retiredSkillReplacementButton'),
                      onPressed: () =>
                          widget.onSelectRelatedSkill(replacementSkill.id),
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: Text('View replacement: ${replacementSkill.name}'),
                    ),
                ],
              ),
            ),
          if (skill.safety.isNotEmpty)
            _CollapsibleSafetyStrip(
              safety: skill.safety,
              expanded: _safetyExpanded,
              onToggle: () =>
                  setState(() => _safetyExpanded = !_safetyExpanded),
            ),
          if (skill.availableLevels.isNotEmpty)
            ValueListenableBuilder<bool>(
              valueListenable: SkillTreeSpotlightTour.isTourActive,
              builder: (context, skillTourActive, child) =>
                  ValueListenableBuilder<int?>(
                    valueListenable: GuestSpotlightTour.activeStep,
                    builder: (context, tourStep, innerChild) => KeyedSubtree(
                      key:
                          _snapshotSafeTourKey(
                            context,
                            skillTourActive &&
                                skill.id ==
                                    SkillTreeSpotlightTour.activeSkillId,
                            SkillTreeSpotlightTour.difficultyKey,
                          ) ??
                          _snapshotSafeTourKey(
                            context,
                            tourStep == 3 &&
                                skill.id ==
                                    GuestSpotlightTour.activeDifficultySkillId,
                            GuestSpotlightTour.skillTreeDifficultyKey,
                          ),
                      child: innerChild!,
                    ),
                    child: child,
                  ),
              child: Builder(
                builder: (context) {
                  final credited = widget.state
                      .creditedLevelsForSelectedActivity(skill.id);
                  final displayedLevels =
                      (credited != null && credited.isNotEmpty)
                      ? [
                          for (final level in skill.availableLevels)
                            if (credited.contains(level)) level,
                        ]
                      : skill.availableLevels;
                  final levelsToShow = displayedLevels.isNotEmpty
                      ? displayedLevels
                      : skill.availableLevels;
                  return Wrap(
                    spacing: AppTokens.spaceXs,
                    runSpacing: AppTokens.spaceXs,
                    children: [
                      for (final level in levelsToShow)
                        _buildLevelChoiceChip(
                          context: context,
                          skill: skill,
                          level: level,
                          selected: selectedLevel == level,
                          selfState: progress?.levels[level]?.state,
                          isVerified:
                              verification?.levels.containsKey(level) ?? false,
                        ),
                    ],
                  );
                },
              ),
            ),
          Wrap(
            spacing: AppTokens.spaceXs,
            runSpacing: AppTokens.spaceXs,
            children: [
              _DetailSectionTabChip(
                key: const Key('skillDetailTabStandards'),
                label: 'Standards & Progress',
                selected: effectiveTab == _SkillDetailTab.standards,
                onSelected: () =>
                    setState(() => _activeTab = _SkillDetailTab.standards),
              ),
              if (hasGuide)
                _DetailSectionTabChip(
                  key: const Key('skillDetailTabGuide'),
                  label: 'Practice Guide',
                  selected: effectiveTab == _SkillDetailTab.guide,
                  onSelected: () =>
                      setState(() => _activeTab = _SkillDetailTab.guide),
                ),
              _DetailSectionTabChip(
                key: const Key('skillDetailTabRelated'),
                label: relatedSkills.isEmpty
                    ? 'Resources'
                    : 'Related (${relatedSkills.length})',
                selected: effectiveTab == _SkillDetailTab.related,
                onSelected: () =>
                    setState(() => _activeTab = _SkillDetailTab.related),
              ),
            ],
          ),
          if (effectiveTab == _SkillDetailTab.standards &&
              selectedLevel != null &&
              levelDef != null)
            _LevelDetailSection(
              skill: skill,
              level: selectedLevel,
              definition: levelDef,
              selfState: progress?.levels[selectedLevel]?.state,
              verification: verification?.levels[selectedLevel],
              canSelfAssess: widget.canSelfAssess,
              selfAssessDisabledReason: widget.selfAssessDisabledReason,
              canVerify: widget.canVerify,
              isSubmitting: state.isSubmitting,
              onSelfAssess: (nextState) =>
                  widget.onSelfAssess(selectedLevel, nextState),
              onVerifyLevel: ({required verified}) =>
                  widget.onVerifyLevel(selectedLevel, verified: verified),
            )
          else if (effectiveTab == _SkillDetailTab.guide && hasGuide)
            DevelopThisSkillSection(
              skill: skill,
              selectedLevel: selectedLevel,
              allSkills: state.skills,
              onSelectRelatedSkill: widget.onSelectRelatedSkill,
            )
          else if (effectiveTab == _SkillDetailTab.related) ...[
            if (relatedSkills.isNotEmpty) ...[
              Text(
                'Related skills',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Wrap(
                spacing: AppTokens.spaceXs,
                runSpacing: AppTokens.spaceXs,
                children: [
                  for (final related in relatedSkills)
                    ActionChip(
                      key: Key('relatedSkillChip_${skill.id}_${related.id}'),
                      label: Text(
                        related.realm == skill.realm
                            ? related.name
                            : '${related.name} · '
                                  '${realmDisplayLabel(related.realm)}',
                      ),
                      onPressed: () => widget.onSelectRelatedSkill(related.id),
                    ),
                ],
              ),
            ],
            if (skillEvents.isNotEmpty) ...[
              Text(
                'Verification audit history',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final event in skillEvents.take(5))
                Text(
                  [
                    if (event.type == VerificationEventType.verified)
                      'Verified'
                    else
                      'Revoked',
                    '(${difficultyDisplayLabel(event.level)}) by',
                    event.actorName,
                    if (event.reason != null && event.reason!.isNotEmpty)
                      '— ${event.reason}',
                  ].join(' '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTokens.secondaryTextColor(context),
                  ),
                ),
            ],
            _SkillV2ResourcesSection(
              skill: skill,
              fallbackResources: widget.allResources,
              sort: state.resourceSort,
              onChangeResourceSort: widget.onChangeResourceSort,
              canEditResource: widget.canEditResource,
              onEditResource: widget.onEditResource,
              onLinkResourceSkills: widget.onLinkResourceSkills,
            ),
          ],
          if (widget.onLogPractice != null || widget.onSuggestForSkill != null)
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceXs,
              children: [
                if (widget.onLogPractice != null && !isRetired)
                  OutlinedButton.icon(
                    key: const Key('skillDetailV2LogPracticeButton'),
                    onPressed: widget.onLogPractice,
                    icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                    label: const Text('Log Practice'),
                  ),
                if (widget.onSuggestForSkill != null)
                  ValueListenableBuilder<bool>(
                    valueListenable: SkillTreeSpotlightTour.isTourActive,
                    builder: (context, tourActive, child) => KeyedSubtree(
                      key: _snapshotSafeTourKey(
                        context,
                        tourActive &&
                            skill.id == SkillTreeSpotlightTour.activeSkillId,
                        SkillTreeSpotlightTour.suggestKey,
                      ),
                      child: child!,
                    ),
                    child: OutlinedButton.icon(
                      key: const Key('skillDetailV2SuggestButton'),
                      onPressed: widget.onSuggestForSkill,
                      icon: const Icon(Icons.lightbulb_outline, size: 18),
                      label: const Text('Suggest Improvement for This Skill'),
                    ),
                  ),
              ],
            ),
        ],
        ),
      ),
    );
  }

  Widget _buildLevelChoiceChip({
    required BuildContext context,
    required CurriculumSkill skill,
    required DifficultyState level,
    required bool selected,
    required LevelState? selfState,
    required bool isVerified,
  }) {
    final theme = Theme.of(context);
    final baseLabel = difficultyDisplayLabel(level);
    final style = SkillAssessmentStyle.forLevel(
      context,
      selfState: selfState,
      verified: isVerified,
    );
    final (Icon? avatar, String label) = isVerified
        ? (
            Icon(Icons.verified, size: 18, color: style.pillIconColor),
            '$baseLabel · Verified',
          )
        : switch (selfState) {
            LevelState.PROFICIENT => (
              Icon(
                Icons.check_circle_rounded,
                size: 16,
                color: style.pillIconColor,
              ),
              '$baseLabel · Proficient',
            ),
            LevelState.LEARNING => (
              Icon(Icons.school_rounded, size: 16, color: style.pillIconColor),
              '$baseLabel · Learning',
            ),
            _ => (null, baseLabel),
          };

    final chip = ChoiceChip(
      key: Key('levelTab_${skill.id}_${level.name}'),
      avatar: avatar,
      label: Text(label),
      selected: selected,
      color: isVerified
          ? const WidgetStatePropertyAll(Colors.transparent)
          : null,
      side: isVerified
          ? BorderSide(
              color: selected ? style.chipSelectedBorder : style.pillBorder,
              width: selected ? 2.0 : 1.45,
            )
          : null,
      shape: isVerified
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
          : null,
      labelStyle: isVerified
          ? theme.textTheme.labelMedium?.copyWith(
              color: style.pillForeground,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.15,
            )
          : null,
      onSelected: (_) => widget.onSelectLevel(level),
    );
    if (!isVerified) return chip;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? style.chipSelectedBackground : style.pillBackground,
        gradient: style.pillGradient,
        borderRadius: BorderRadius.circular(10),
        boxShadow: selected ? style.prominentShadows : style.pillShadows,
      ),
      child: chip,
    );
  }
}

class _SkillHeaderMetaToggle extends StatelessWidget {
  const _SkillHeaderMetaToggle({
    required this.metaLabel,
    required this.expanded,
    required this.purpose,
    required this.visibleAliases,
    required this.onToggle,
  });

  final String metaLabel;
  final bool expanded;
  final String? purpose;
  final List<String> visibleAliases;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = theme.textTheme.bodySmall?.copyWith(
      color: AppTokens.secondaryTextColor(context),
    );
    final accent = AppTokens.accentColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppTokens.spaceXs,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            key: const Key('skillDetailMetaToggle'),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Flexible(
                    child: Text(
                      metaLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: accent,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...[
          if (purpose != null)
            ContextualDictionaryText(
              text: 'Purpose: $purpose',
              style: baseStyle,
            ),
          if (visibleAliases.isNotEmpty)
            Text.rich(
              key: const Key('skillDetailAliasesText'),
              TextSpan(
                style: baseStyle,
                children: [
                  TextSpan(
                    text: 'Also known as: ',
                    style: baseStyle?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: visibleAliases.join(' · ')),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _CollapsibleSafetyStrip extends StatelessWidget {
  const _CollapsibleSafetyStrip({
    required this.safety,
    required this.expanded,
    required this.onToggle,
  });

  final List<String> safety;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppTokens.radiusSm);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: radius,
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: expanded,
              child: InkWell(
                key: const Key('skillDetailSafetyToggle'),
                borderRadius: radius,
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceSm,
                    vertical: AppTokens.spaceXs + 2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.health_and_safety_outlined,
                        size: 18,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: AppTokens.spaceSm),
                      Expanded(
                        child: Text.rich(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          TextSpan(
                            style: theme.textTheme.bodySmall,
                            children: [
                              TextSpan(
                                text: 'Safety notes (${safety.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (!expanded)
                                TextSpan(
                                  text: ' · ${safety.first}',
                                  style: TextStyle(
                                    color: AppTokens.secondaryTextColor(
                                      context,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        size: 18,
                        color: AppTokens.secondaryTextColor(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceSm,
                  0,
                  AppTokens.spaceSm,
                  AppTokens.spaceSm,
                ),
                child: ContextualDictionaryText(
                  text: safety.join(' • '),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailSectionTabChip extends StatelessWidget {
  const _DetailSectionTabChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTokens.accentColor(context);

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: accent.withValues(alpha: isDark ? 0.22 : 0.14),
      side: BorderSide(
        color: selected
            ? accent
            : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
      ),
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        color: selected ? accent : AppTokens.primaryTextColor(context),
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

class _SkillV2ResourcesSection extends StatefulWidget {
  const _SkillV2ResourcesSection({
    required this.skill,
    required this.fallbackResources,
    required this.sort,
    required this.onChangeResourceSort,
    this.canEditResource,
    this.onEditResource,
    this.onLinkResourceSkills,
  });

  final CurriculumSkill skill;
  final List<Resource> fallbackResources;
  final SkillTreeV2ResourceSort sort;
  final ValueChanged<SkillTreeV2ResourceSort> onChangeResourceSort;
  final bool Function(Resource resource)? canEditResource;
  final ValueChanged<Resource>? onEditResource;
  final ValueChanged<Resource>? onLinkResourceSkills;

  @override
  State<_SkillV2ResourcesSection> createState() =>
      _SkillV2ResourcesSectionState();
}

class _SkillV2ResourcesSectionState extends State<_SkillV2ResourcesSection> {
  final Map<String, List<Resource>> _resourcesByLookupId = {};
  Set<String> _loadedLookupIds = const {};
  int _fetchGeneration = 0;
  bool _isLoading = false;

  void _ensureResourcesFetched({
    required bool hasCatalogue,
    required Set<String> lookupIds,
    required ResourcesStore? store,
  }) {
    if (hasCatalogue || store == null) {
      if (_loadedLookupIds.isNotEmpty || _isLoading) {
        _fetchGeneration++;
        _loadedLookupIds = const {};
        _resourcesByLookupId.clear();
        _isLoading = false;
      }
      return;
    }
    if (_loadedLookupIds.length == lookupIds.length &&
        _loadedLookupIds.containsAll(lookupIds)) {
      return;
    }
    _resourcesByLookupId.clear();
    _loadedLookupIds = lookupIds;
    if (lookupIds.isEmpty) {
      _isLoading = false;
      return;
    }
    final generation = ++_fetchGeneration;
    _isLoading = true;

    unawaited(() async {
      final fetched = <String, List<Resource>>{};
      await Future.wait(
        lookupIds.map((id) async {
          try {
            fetched[id] = await store.getResourcesForSkill(skillId: id).first;
          } catch (_) {
            fetched[id] = const <Resource>[];
          }
        }),
      );
      if (!mounted || generation != _fetchGeneration) return;
      setState(() {
        _resourcesByLookupId
          ..clear()
          ..addAll(fetched);
        _isLoading = false;
      });
    }());
  }

  List<Resource> _deduplicatedStreamedResources() {
    final byKey = <String, Resource>{};
    for (final list in _resourcesByLookupId.values) {
      for (final resource in list) {
        final key =
            resource.id ??
            '${resource.url ?? ''}|${resource.name ?? ''}|${resource.hashCode}';
        byKey[key] = resource;
      }
    }
    return byKey.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCatalogue = context.select(
      (AppCubit c) => c.state.hasResourceCatalogue,
    );
    final catalogueResources = context.select(
      (AppCubit c) => c.state.resources,
    );
    final allSkills = context.select((AppCubit c) => c.state.allSkills);
    final store =
        context.read<ResourcesStore?>() ?? context.read<ResourcesRepository?>();
    final lookupIds = effectiveResourceLookupIds(
      skill: widget.skill,
      legacySkills: allSkills,
    );

    _ensureResourcesFetched(
      hasCatalogue: hasCatalogue,
      lookupIds: lookupIds,
      store: store,
    );

    // An empty catalogue is authoritative after the last Resource is deleted.
    final candidateResources = hasCatalogue
        ? catalogueResources
        : (store != null
              ? _deduplicatedStreamedResources()
              : widget.fallbackResources);

    final relatedResources = filterAndRankResourcesForSkill(
      skill: widget.skill,
      allResources: candidateResources,
      legacySkills: allSkills,
      sort: widget.sort,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppTokens.spaceSm,
      children: [
        Wrap(
          spacing: AppTokens.spaceSm,
          runSpacing: AppTokens.spaceXs,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'Related Resources (${relatedResources.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            SegmentedButton<SkillTreeV2ResourceSort>(
              segments: const [
                ButtonSegment(
                  value: SkillTreeV2ResourceSort.helpfulness,
                  label: Text('Helpful'),
                ),
                ButtonSegment(
                  value: SkillTreeV2ResourceSort.newest,
                  label: Text('Newest'),
                ),
              ],
              selected: {widget.sort},
              onSelectionChanged: (sel) =>
                  widget.onChangeResourceSort(sel.first),
            ),
          ],
        ),
        if (_isLoading && relatedResources.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (relatedResources.isEmpty)
          Text(
            'No resources linked to this skill yet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTokens.secondaryTextColor(context),
            ),
          )
        else
          Column(
            spacing: AppTokens.spaceSm,
            children: [
              for (final resource in relatedResources)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppTokens.spaceXs,
                  children: [
                    ResourcesItem(
                      resource: resource,
                      isResourceList: true,
                      fromSkillTree: true,
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

class _LevelDetailSection extends StatelessWidget {
  const _LevelDetailSection({
    required this.skill,
    required this.level,
    required this.definition,
    required this.selfState,
    required this.verification,
    required this.canSelfAssess,
    required this.selfAssessDisabledReason,
    required this.canVerify,
    required this.isSubmitting,
    required this.onSelfAssess,
    required this.onVerifyLevel,
  });

  final CurriculumSkill skill;
  final DifficultyState level;
  final SkillLevelDefinition definition;
  final LevelState? selfState;
  final LevelVerification? verification;
  final bool canSelfAssess;
  final String? selfAssessDisabledReason;
  final bool canVerify;
  final bool isSubmitting;
  final ValueChanged<LevelState?> onSelfAssess;
  final void Function({required bool verified}) onVerifyLevel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isVerified = verification != null;
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(AppTokens.radiusMd);

    return Container(
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      decoration: isDark
          ? AppTokens.selectedSurfaceDecoration(radius)
          : BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: radius,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppTokens.spaceSm,
        children: [
          Wrap(
            spacing: AppTokens.spaceSm,
            runSpacing: AppTokens.spaceXs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${difficultyDisplayLabel(level)} Level',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (isVerified)
                _VerifiedByBadge(
                  key: Key('verifiedByBadge_${skill.id}_${level.name}'),
                  verifiedByName: verification?.verifiedByName,
                ),
            ],
          ),
          if (isVerified &&
              verification!.standardVersion < definition.standardVersion)
            Text(
              'Verified under Standard v${verification!.standardVersion} '
              '(current: v${definition.standardVersion}).',
              key: const Key('verificationEarlierStandardNote'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTokens.secondaryTextColor(context),
              ),
            ),
          ValueListenableBuilder<bool>(
            valueListenable: SkillTreeSpotlightTour.isTourActive,
            builder: (context, tourActive, child) => KeyedSubtree(
              key: _snapshotSafeTourKey(
                context,
                tourActive && skill.id == SkillTreeSpotlightTour.activeSkillId,
                SkillTreeSpotlightTour.criteriaKey,
              ),
              child: child!,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppTokens.spaceSm,
              children: [
                if (definition.overview.trim().isNotEmpty)
                  ContextualDictionaryText(text: definition.overview),
                _CriteriaBlock(
                  title: 'While learning',
                  body: definition.learning,
                ),
                _CriteriaBlock(
                  title: 'What Proficient looks like',
                  body: definition.proficient,
                ),
              ],
            ),
          ),
          const AppOrnamentalDivider(),
          ValueListenableBuilder<bool>(
            valueListenable: SkillTreeSpotlightTour.isTourActive,
            builder: (context, tourActive, child) => KeyedSubtree(
              key: _snapshotSafeTourKey(
                context,
                tourActive && skill.id == SkillTreeSpotlightTour.activeSkillId,
                SkillTreeSpotlightTour.selfAssessKey,
              ),
              child: child!,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppTokens.spaceSm,
              children: [
                Wrap(
                  spacing: AppTokens.spaceSm,
                  runSpacing: AppTokens.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Progress for this level',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    _SelfAssessStateBadge(
                      key: Key(
                        'selfAssessStatusBadge_${skill.id}_${level.name}',
                      ),
                      selfState: selfState,
                    ),
                  ],
                ),
                Wrap(
                  spacing: AppTokens.spaceSm,
                  runSpacing: AppTokens.spaceXs,
                  children: [
                    _buildSelfAssessChoiceChip(
                      context: context,
                      chipKey: Key('assessLearning_${skill.id}_${level.name}'),
                      label: 'Learning',
                      targetState: LevelState.LEARNING,
                      selected: selfState == LevelState.LEARNING,
                      enabled: canSelfAssess && !isSubmitting,
                      onSelected: (_) => onSelfAssess(LevelState.LEARNING),
                    ),
                    _buildSelfAssessChoiceChip(
                      context: context,
                      chipKey: Key(
                        'assessProficient_${skill.id}_${level.name}',
                      ),
                      label: 'Proficient',
                      targetState: LevelState.PROFICIENT,
                      selected: selfState == LevelState.PROFICIENT,
                      enabled: canSelfAssess && !isSubmitting,
                      onSelected: (_) => onSelfAssess(LevelState.PROFICIENT),
                    ),
                    if (selfState != null)
                      ActionChip(
                        key: Key('assessClear_${skill.id}_${level.name}'),
                        label: const Text('Clear'),
                        onPressed: canSelfAssess && !isSubmitting
                            ? () => onSelfAssess(null)
                            : null,
                      ),
                  ],
                ),
                if (!canSelfAssess &&
                    selfAssessDisabledReason != null &&
                    (canVerify || isVerified))
                  Text(
                    selfAssessDisabledReason!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTokens.secondaryTextColor(context),
                    ),
                  ),
              ],
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: SkillTreeSpotlightTour.isTourActive,
            builder: (context, tourActive, child) => KeyedSubtree(
              key: _snapshotSafeTourKey(
                context,
                tourActive && skill.id == SkillTreeSpotlightTour.activeSkillId,
                SkillTreeSpotlightTour.verificationKey,
              ),
              child: child!,
            ),
            child: canVerify
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppTokens.spaceSm,
                    children: [
                      const AppOrnamentalDivider(),
                      Text(
                        'Instructor verification',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Wrap(
                        spacing: AppTokens.spaceXs,
                        runSpacing: AppTokens.spaceXs,
                        children: [
                          if (!isVerified)
                            FilledButton.tonalIcon(
                              key: Key('verifyLevel_${skill.id}_${level.name}'),
                              onPressed: isSubmitting
                                  ? null
                                  : () => onVerifyLevel(verified: true),
                              icon: const Icon(Icons.verified_outlined),
                              label: const Text('Verify Proficient'),
                            ),
                          if (isVerified)
                            OutlinedButton.icon(
                              key: Key('revokeLevel_${skill.id}_${level.name}'),
                              onPressed: isSubmitting
                                  ? null
                                  : () => onVerifyLevel(verified: false),
                              icon: const Icon(Icons.remove_circle_outline),
                              label: const Text('Revoke verification'),
                            ),
                        ],
                      ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: isVerified
                        ? Row(
                            children: [
                              Icon(
                                Icons.verified,
                                size: 15,
                                color: SkillAssessmentStyle.of(
                                  context,
                                  SkillAssessmentVisualKind.verified,
                                ).pillIconColor,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Instructor verified by '
                                  '${verification?.verifiedByName ?? 'Coach'}.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: SkillAssessmentStyle.of(
                                      context,
                                      SkillAssessmentVisualKind.verified,
                                    ).pillForeground,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            !canSelfAssess
                                ? (selfAssessDisabledReason ??
                                      'Sign in to record progress and '
                                          'instructor verification.')
                                : 'Instructor verification is recorded by a '
                                      'connected instructor.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTokens.secondaryTextColor(context),
                            ),
                          ),
                  ),
          ),
          if (definition.components.isNotEmpty)
            ValueListenableBuilder<bool>(
              valueListenable: SkillTreeSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: _snapshotSafeTourKey(
                  context,
                  tourActive &&
                      skill.id == SkillTreeSpotlightTour.activeSkillId,
                  SkillTreeSpotlightTour.guidanceKey,
                ),
                child: child!,
              ),
              child: _EducationalComponentsSection(
                key: ValueKey(
                  'educationalComponents_${skill.id}_${level.name}',
                ),
                definition: definition,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSelfAssessChoiceChip({
    required BuildContext context,
    required Key chipKey,
    required String label,
    required LevelState targetState,
    required bool selected,
    required bool enabled,
    required ValueChanged<bool> onSelected,
  }) {
    final theme = Theme.of(context);
    final kind = targetState == LevelState.PROFICIENT
        ? SkillAssessmentVisualKind.proficient
        : SkillAssessmentVisualKind.learning;
    final style = SkillAssessmentStyle.of(context, kind);
    final fg = !enabled
        ? theme.disabledColor
        : (selected ? style.chipSelectedForeground : style.chipForeground);
    final borderColor = !enabled
        ? theme.disabledColor.withValues(alpha: 0.35)
        : (selected ? style.chipSelectedBorder : style.chipBorder);

    final bg = !enabled
        ? style.chipBackground.withValues(alpha: 0.55)
        : (selected ? style.chipSelectedBackground : style.chipBackground);

    return ChoiceChip(
      key: chipKey,
      showCheckmark: false,
      avatar: Icon(
        selected ? style.chipSelectedIcon : style.chipIcon,
        size: 18,
        color: fg,
      ),
      label: Text(label),
      selected: selected,
      color: WidgetStatePropertyAll(bg),
      backgroundColor: style.chipBackground,
      selectedColor: style.chipSelectedBackground,
      disabledColor: style.chipBackground.withValues(alpha: 0.55),
      elevation: selected ? (targetState == LevelState.PROFICIENT ? 2 : 1) : 0,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      side: BorderSide(
        color: borderColor,
        width: selected ? style.chipBorderWidth : 1.0,
      ),
      labelStyle: theme.textTheme.labelLarge?.copyWith(
        color: fg,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: enabled ? onSelected : null,
    );
  }
}

class _VerifiedByBadge extends StatelessWidget {
  const _VerifiedByBadge({super.key, required this.verifiedByName});

  final String? verifiedByName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = SkillAssessmentStyle.of(
      context,
      SkillAssessmentVisualKind.verified,
    );
    final label = 'Verified by ${verifiedByName ?? 'Instructor'}';

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
        decoration: BoxDecoration(
          color: style.pillGradient == null ? style.pillBackground : null,
          gradient: style.pillGradient,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: style.pillBorder, width: 1.75),
          boxShadow: style.prominentShadows,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified, size: 19, color: style.pillIconColor),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 13,
                  color: style.pillForeground,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelfAssessStateBadge extends StatelessWidget {
  const _SelfAssessStateBadge({super.key, required this.selfState});

  final LevelState? selfState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = SkillAssessmentStyle.classify(
      selfState: selfState,
      verified: false,
    );
    final style = SkillAssessmentStyle.of(context, kind);
    final (IconData icon, String label) = switch (kind) {
      SkillAssessmentVisualKind.proficient => (
        Icons.check_circle_rounded,
        'Status: Proficient',
      ),
      SkillAssessmentVisualKind.learning => (
        Icons.school_rounded,
        'Status: Learning',
      ),
      SkillAssessmentVisualKind.notStarted ||
      SkillAssessmentVisualKind.verified => (
        Icons.radio_button_unchecked_rounded,
        'Status: Not Started',
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: style.pillBackground,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: style.pillBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: style.pillForeground),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: style.pillForeground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _EducationalComponentsSection extends StatefulWidget {
  const _EducationalComponentsSection({required this.definition, super.key});

  final SkillLevelDefinition definition;

  @override
  State<_EducationalComponentsSection> createState() =>
      _EducationalComponentsSectionState();
}

class _EducationalComponentsSectionState
    extends State<_EducationalComponentsSection> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    SkillTreeSpotlightTour.expandGuidanceRevision.addListener(_onTourExpand);
  }

  @override
  void dispose() {
    SkillTreeSpotlightTour.expandGuidanceRevision.removeListener(_onTourExpand);
    super.dispose();
  }

  void _onTourExpand() {
    if (!mounted || _expanded) return;
    setState(() => _expanded = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expandDuration = AppTokens.motionDuration(context);
    final expandedContent = _expanded
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Examples and practice ideas, not a separate checklist.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTokens.secondaryTextColor(context),
                ),
              ),
              for (final component in widget.definition.components)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '• ${component.title}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (component.description.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: ContextualDictionaryText(
                            text: component.description,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          )
        : const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppOrnamentalDivider(),
        Semantics(
          button: true,
          expanded: _expanded,
          label: 'What this level includes',
          child: InkWell(
            key: const Key('educationalComponentsToggle'),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverOverlay(context),
            highlightColor: AppTokens.pressOverlay(context),
            focusColor: AppTokens.focusOverlay(context),
            splashColor: AppTokens.pressOverlay(context),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'What this level includes',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceXs),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: expandDuration,
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more,
                      color: AppTokens.secondaryTextColor(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expandDuration == Duration.zero)
          expandedContent
        else
          ClipRect(
            child: AnimatedSize(
              duration: expandDuration,
              reverseDuration: AppTokens.motionDuration(
                context,
                const Duration(milliseconds: 150),
              ),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: expandedContent,
            ),
          ),
      ],
    );
  }
}

class _CriteriaBlock extends StatelessWidget {
  const _CriteriaBlock({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (body.trim().isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        ContextualDictionaryText(text: body, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
