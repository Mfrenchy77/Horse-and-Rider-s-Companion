import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/skill_tree_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_assessment_style.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_icon.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Illustrated Skill Family & compact skill list for Skill Tree 2.0
/// Explore Skills.
///
/// Adapts across viewports without additional Firestore reads:
/// - `< 600px` (mobile) & `>= 900px` (desktop master rail): 1-column cards.
/// - `600px .. < 900px` (tablet, when not searching): 2-column family grid
///   with full-width inline expansion below the active row.
class SkillFamilyListV2 extends StatelessWidget {
  const SkillFamilyListV2({
    super.key,
    required this.state,
    required this.onSelectSkill,
    required this.onToggleFamily,
    this.onSuggestFromSearch,
    this.isAdminEditMode = false,
    this.onEditFamily,
    this.onAddSkillToFamily,
    this.contributorNames = const [],
    this.forceSingleColumn = false,
    this.drillIntoFamily = false,
  });

  final SkillTreeV2State state;
  final ValueChanged<CurriculumSkill> onSelectSkill;
  final ValueChanged<String> onToggleFamily;
  final VoidCallback? onSuggestFromSearch;
  final bool isAdminEditMode;
  final ValueChanged<SkillFamily>? onEditFamily;
  final ValueChanged<SkillFamily>? onAddSkillToFamily;
  final List<String> contributorNames;
  final bool forceSingleColumn;
  final bool drillIntoFamily;

  @override
  Widget build(BuildContext context) {
    final visible = state.visibleSkills;
    final isSearching = state.searchQuery.trim().isNotEmpty;
    final isCrossRealmBrowse =
        isSearching || (state.selectedActivity != null && state.realm == null);

    // Group visible skills by familyId in a single pass.
    final skillsByFamilyId = <String, List<CurriculumSkill>>{};
    for (final skill in visible) {
      skillsByFamilyId.putIfAbsent(skill.familyId, () => []).add(skill);
    }
    for (final list in skillsByFamilyId.values) {
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }

    final candidateFamilies = isCrossRealmBrowse
        ? (state.families
              .where(
                (f) =>
                    f.subject == state.subject &&
                    (skillsByFamilyId[f.id]?.isNotEmpty ?? false),
              )
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : state.realmFamilies;

    final visibleFamilies = [
      for (final family in candidateFamilies)
        if ((skillsByFamilyId[family.id]?.isNotEmpty ?? false) ||
            (isAdminEditMode && !isCrossRealmBrowse))
          family,
    ];

    if (visibleFamilies.isEmpty) {
      final activityLabel = state.selectedActivity?.label;
      return AppSurfaceCard(
        child: Column(
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 36,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              isSearching
                  ? 'No matching skills'
                  : activityLabel != null
                  ? 'No $activityLabel skills in this category'
                  : 'No skills in this category yet.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTokens.spaceXs),
            Text(
              isSearching
                  ? 'Try another equestrian term or switch between Rider and '
                        'Horse.'
                  : activityLabel != null
                  ? 'Try another category or switch to All Activities.'
                  : 'Skills for this area will appear here once added.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (isSearching && onSuggestFromSearch != null) ...[
              const SizedBox(height: AppTokens.spaceXs),
              TextButton(
                key: const Key('skillTreeV2SuggestFromSearch'),
                onPressed: onSuggestFromSearch,
                child: const Text('Suggest a name or example'),
              ),
            ],
          ],
        ),
      );
    }

    // Only the chosen family remains on the compact skills screen. Search
    // and the desktop accordion always retain their complete family lists.
    if (drillIntoFamily && state.expandedFamilyIds.isNotEmpty) {
      final active = visibleFamilies
          .where((family) => state.expandedFamilyIds.contains(family.id))
          .firstOrNull;
      if (active != null) visibleFamilies.retainWhere((f) => f.id == active.id);
    }
    final familyEntries = [
      for (var i = 0; i < visibleFamilies.length; i++)
        _FamilyRenderEntry(
          index: i,
          family: visibleFamilies[i],
          skills: skillsByFamilyId[visibleFamilies[i].id] ?? const [],
          expanded:
              isSearching ||
              state.expandedFamilyIds.contains(visibleFamilies[i].id),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final isTabletGrid =
            !forceSingleColumn &&
            !isSearching &&
            constraints.maxWidth >= 520 &&
            viewportWidth < 900;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppTokens.spaceMd,
          children: [
            if (isTabletGrid)
              ..._buildTabletGridRows(context, familyEntries)
            else
              for (final entry in familyEntries)
                _buildSingleColumnCard(
                  entry,
                  showSelectionHighlight: viewportWidth >= 900,
                ),
            if (contributorNames.isNotEmpty)
              _ContributorsFooter(names: contributorNames),
          ],
        );
      },
    );
  }

  Widget _buildSingleColumnCard(
    _FamilyRenderEntry entry, {
    required bool showSelectionHighlight,
  }) {
    final hasSelectedSkill =
        showSelectionHighlight &&
        entry.skills.any((s) => s.id == state.selectedSkillId);
    final isSearching =
        state.searchQuery.trim().isNotEmpty ||
        (state.selectedActivity != null && state.realm == null);
    final headerTile = _FamilyHeaderTile(
      drillIntoFamily: drillIntoFamily,
      family: entry.family,
      skillCount: entry.skills.length,
      expanded: entry.expanded,
      hasSelectedSkill: hasSelectedSkill,
      isSearching: isSearching,
      isAdminEditMode: isAdminEditMode,
      onToggle: () => onToggleFamily(entry.family.id),
      onEditFamily: onEditFamily == null
          ? null
          : () => onEditFamily!(entry.family),
    );
    final card = SkillTreeMotionAnchor(
      id: 'familyCard:${entry.family.id}',
      morphContainer: true,
      morphSurfaceOnly: true,
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      decorationBuilder: AppSurfaceCard.surfaceDecoration,
      child: Builder(
        builder: (context) => AppSurfaceCard(
          key: SkillTreeMotionScope.isSnapshotOf(context)
              ? null
              : Key('skillFamily_${entry.family.id}'),
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkillTreeMotionAnchor(
                id: 'family:${entry.family.id}',
                morphContainer: !entry.expanded,
                zOrder: 2,
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                decorationBuilder: entry.expanded
                    ? null
                    : AppSurfaceCard.surfaceDecoration,
                child: headerTile,
              ),
              if (entry.expanded)
                _ExpandedFamilySkillsPanel(
                  entry: entry,
                  searchQuery: state.searchQuery,
                  selectedSkillId: state.selectedSkillId,
                  progressBySkillId: state.progressBySkillId,
                  verificationsBySkillId: state.verificationsBySkillId,
                  isAdminEditMode: isAdminEditMode,
                  onSelectSkill: onSelectSkill,
                  onAddSkillToFamily: onAddSkillToFamily,
                ),
            ],
          ),
        ),
      ),
    );

    if (entry.index != 0) return card;
    return _wrapWithFamilyTourKey(card);
  }

  List<Widget> _buildTabletGridRows(
    BuildContext context,
    List<_FamilyRenderEntry> entries,
  ) {
    final rows = <Widget>[];
    for (var i = 0; i < entries.length; i += 2) {
      final left = entries[i];
      final right = i + 1 < entries.length ? entries[i + 1] : null;
      rows.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppTokens.spaceSm,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildGridTileCard(context, left)),
                  const SizedBox(width: AppTokens.spaceMd),
                  Expanded(
                    child: right == null
                        ? const SizedBox.shrink()
                        : _buildGridTileCard(context, right),
                  ),
                ],
              ),
            ),
            if (left.expanded) _buildTabletExpandedDrawer(context, left),
            if (right != null && right.expanded)
              _buildTabletExpandedDrawer(context, right),
          ],
        ),
      );
    }
    return rows;
  }

  Widget _buildGridTileCard(BuildContext context, _FamilyRenderEntry entry) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
    final activeBorder = entry.expanded ? accent.withValues(alpha: 0.65) : null;
    final isSnapshot = SkillTreeMotionScope.isSnapshotOf(context);
    final tile = SkillTreeMotionAnchor(
      id: 'familyCard:${entry.family.id}',
      morphContainer: true,
      morphSurfaceOnly: true,
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      decorationBuilder: (ctx) =>
          AppSurfaceCard.surfaceDecoration(ctx, borderColor: activeBorder),
      child: AppSurfaceCard(
        key: isSnapshot ? null : Key('skillFamily_${entry.family.id}'),
        padding: EdgeInsets.zero,
        borderColor: activeBorder,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: SkillTreeMotionAnchor(
            id: 'family:${entry.family.id}',
            morphContainer: !entry.expanded,
            zOrder: 2,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            decorationBuilder: entry.expanded
                ? null
                : (ctx) => AppSurfaceCard.surfaceDecoration(
                    ctx,
                    borderColor: activeBorder,
                  ),
            child: _FamilyHeaderTile(
              family: entry.family,
              skillCount: entry.skills.length,
              expanded: entry.expanded,
              hasSelectedSkill: false,
              isSearching: false,
              isAdminEditMode: isAdminEditMode,
              onToggle: () => onToggleFamily(entry.family.id),
              onEditFamily: onEditFamily == null
                  ? null
                  : () => onEditFamily!(entry.family),
            ),
          ),
        ),
      ),
    );

    if (entry.index != 0) return tile;
    return _wrapWithFamilyTourKey(tile);
  }

  Widget _buildTabletExpandedDrawer(
    BuildContext context,
    _FamilyRenderEntry entry,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
    return AppSurfaceCard(
      padding: EdgeInsets.zero,
      borderColor: accent.withValues(alpha: 0.45),
      child: _ExpandedFamilySkillsPanel(
        entry: entry,
        searchQuery: state.searchQuery,
        selectedSkillId: state.selectedSkillId,
        progressBySkillId: state.progressBySkillId,
        verificationsBySkillId: state.verificationsBySkillId,
        isAdminEditMode: isAdminEditMode,
        onSelectSkill: onSelectSkill,
        onAddSkillToFamily: onAddSkillToFamily,
        showTopDivider: false,
      ),
    );
  }

  Widget _wrapWithFamilyTourKey(Widget child) {
    return ValueListenableBuilder<bool>(
      valueListenable: SkillTreeSpotlightTour.isTourActive,
      builder: (context, isMemberTourActive, inner) {
        if (SkillTreeMotionScope.isSnapshotOf(context)) {
          return inner!;
        }
        return KeyedSubtree(
          key: isMemberTourActive
              ? SkillTreeSpotlightTour.familyKey
              : GuestSpotlightTour.skillTreeFamilyKey,
          child: inner!,
        );
      },
      child: child,
    );
  }
}

class _FamilyRenderEntry {
  const _FamilyRenderEntry({
    required this.index,
    required this.family,
    required this.skills,
    required this.expanded,
  });

  final int index;
  final SkillFamily family;
  final List<CurriculumSkill> skills;
  final bool expanded;
}

class _FamilyHeaderTile extends StatelessWidget {
  const _FamilyHeaderTile({
    required this.family,
    required this.skillCount,
    required this.expanded,
    required this.hasSelectedSkill,
    required this.isSearching,
    required this.isAdminEditMode,
    required this.onToggle,
    this.drillIntoFamily = false,
    this.onEditFamily,
  });

  final SkillFamily family;
  final int skillCount;
  final bool expanded;
  final bool hasSelectedSkill;
  final bool isSearching;
  final bool isAdminEditMode;
  final VoidCallback onToggle;
  final bool drillIntoFamily;
  final VoidCallback? onEditFamily;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final countLabel = '$skillCount ${skillCount == 1 ? 'skill' : 'skills'}';
    final categoryLabel = realmDisplayLabel(family.realm);
    final selected = expanded || hasSelectedSkill;

    return Semantics(
      button: !isSearching,
      header: isSearching,
      expanded: drillIntoFamily || isSearching ? null : expanded,
      child: InkWell(
        key: Key('skillFamilyHeader_${family.id}'),
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        onTap: isSearching ? null : onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.spaceMd,
            vertical: AppTokens.spaceMd,
          ),
          child: Row(
            children: [
              SkillFamilyIconBadge(
                familyId: family.id,
                fallbackRealm: family.realm,
                badgeSize: 54,
                iconSize: 38,
                state: selected
                    ? SkillFamilyIconState.selected
                    : SkillFamilyIconState.normal,
              ),
              const SizedBox(width: AppTokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isSearching) ...[
                      Text(
                        categoryLabel,
                        key: Key('familySearchCategory_${family.id}'),
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 14,
                          color: isDark
                              ? AppTokens.coralAccent
                              : theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                    ],
                    Text(
                      family.name,
                      maxLines: drillIntoFamily ? null : 2,
                      overflow: drillIntoFamily ? null : TextOverflow.ellipsis,
                      style:
                          (drillIntoFamily && expanded
                                  ? theme.textTheme.titleLarge
                                  : theme.textTheme.titleMedium)
                              ?.copyWith(
                                fontSize: drillIntoFamily && expanded ? 23 : 17,
                                fontWeight: FontWeight.w700,
                              ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      countLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        color: isDark
                            ? AppTokens.secondaryTextDark
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (isAdminEditMode && onEditFamily != null)
                IconButton(
                  key: Key('editFamilyButton_${family.id}'),
                  tooltip: 'Edit family',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEditFamily,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
              const SizedBox(width: AppTokens.spaceXs),
              if (drillIntoFamily)
                Icon(
                  expanded ? Icons.expand_less : Icons.chevron_right,
                  color: theme.colorScheme.onSurfaceVariant,
                )
              else
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0.0,
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Icons.expand_more,
                    color: selected
                        ? (isDark
                              ? AppTokens.coralAccent
                              : theme.colorScheme.primary)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpandedFamilySkillsPanel extends StatelessWidget {
  const _ExpandedFamilySkillsPanel({
    required this.entry,
    required this.searchQuery,
    required this.selectedSkillId,
    required this.progressBySkillId,
    required this.verificationsBySkillId,
    required this.isAdminEditMode,
    required this.onSelectSkill,
    this.onAddSkillToFamily,
    this.showTopDivider = true,
  });

  final _FamilyRenderEntry entry;
  final String searchQuery;
  final String? selectedSkillId;
  final Map<String, SkillProgressRecord> progressBySkillId;
  final Map<String, SkillVerificationRecord> verificationsBySkillId;
  final bool isAdminEditMode;
  final ValueChanged<CurriculumSkill> onSelectSkill;
  final ValueChanged<SkillFamily>? onAddSkillToFamily;
  final bool showTopDivider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasDescription = entry.family.description.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceMd,
        0,
        AppTokens.spaceMd,
        AppTokens.spaceMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTopDivider)
            Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: isDark ? 0.3 : 0.18),
            ),
          if (!showTopDivider) const SizedBox(height: AppTokens.spaceMd),
          if (hasDescription) ...[
            if (showTopDivider) const SizedBox(height: AppTokens.spaceSm),
            Text(
              entry.family.description,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                color: isDark
                    ? AppTokens.secondaryTextDark
                    : theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: AppTokens.spaceSm),
          for (
            var skillIdx = 0;
            skillIdx < entry.skills.length;
            skillIdx++
          ) ...[
            if (skillIdx > 0) const SizedBox(height: AppTokens.spaceXs),
            _buildSkillRow(
              entry.skills[skillIdx],
              isFirstTourTarget: entry.index == 0 && skillIdx == 0,
            ),
          ],
          if (isAdminEditMode && onAddSkillToFamily != null) ...[
            const SizedBox(height: AppTokens.spaceSm),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: Key('addSkillButton_${entry.family.id}'),
                onPressed: () => onAddSkillToFamily!(entry.family),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add skill to family'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSkillRow(
    CurriculumSkill skill, {
    required bool isFirstTourTarget,
  }) {
    final row = SkillTreeMotionAnchor(
      id: 'skillCard:${skill.id}',
      morphContainer: true,
      morphSurfaceOnly: true,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      decorationBuilder: (ctx) =>
          _skillRowDecoration(ctx, selected: selectedSkillId == skill.id),
      child: _SkillRowCard(
        skill: skill,
        searchQuery: searchQuery,
        selected: selectedSkillId == skill.id,
        progress: progressBySkillId[skill.id],
        verification: verificationsBySkillId[skill.id],
        onTap: () {
          GuestSpotlightTour.notifySkillSelected();
          onSelectSkill(skill);
        },
      ),
    );
    if (!isFirstTourTarget) return row;

    return ValueListenableBuilder<bool>(
      valueListenable: SkillTreeSpotlightTour.isTourActive,
      builder: (context, isMemberTourActive, inner) {
        if (SkillTreeMotionScope.isSnapshotOf(context)) {
          return inner!;
        }
        return KeyedSubtree(
          key: isMemberTourActive
              ? SkillTreeSpotlightTour.skillRowKey
              : GuestSpotlightTour.skillTreeSkillRowKey,
          child: inner!,
        );
      },
      child: row,
    );
  }
}

class _ContributorsFooter extends StatelessWidget {
  const _ContributorsFooter({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppSurfaceCard(
      key: const Key('communityContributorsCard'),
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.diversity_3_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: AppTokens.spaceXs),
              Text(
                'Community Contributors',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.spaceXs),
          Text(
            'With contributions from ${names.join(', ')} and other members '
            'who help refine the horsemanship curriculum.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _skillRowDecoration(
  BuildContext context, {
  required bool selected,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
  final bgColor = selected
      ? accent.withValues(alpha: isDark ? 0.14 : 0.08)
      : (isDark
            ? AppTokens.midnightBase.withValues(alpha: 0.45)
            : theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.7));
  final borderColor = selected
      ? accent.withValues(alpha: 0.72)
      : theme.dividerColor.withValues(alpha: isDark ? 0.35 : 0.2);
  return BoxDecoration(
    color: bgColor,
    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
    border: Border.all(color: borderColor),
  );
}

class _SkillRowCard extends StatelessWidget {
  const _SkillRowCard({
    required this.skill,
    required this.searchQuery,
    required this.selected,
    required this.progress,
    required this.verification,
    required this.onTap,
  });

  final CurriculumSkill skill;
  final String searchQuery;
  final bool selected;
  final SkillProgressRecord? progress;
  final SkillVerificationRecord? verification;
  final VoidCallback onTap;

  String? get _searchMatchHint {
    final query = normalizeSearchText(searchQuery);
    if (query.isEmpty || normalizeSearchText(skill.name).contains(query)) {
      return null;
    }
    for (final level in skill.availableLevels) {
      for (final component
          in skill.levels[level]?.components ?? const <SkillComponent>[]) {
        if (normalizeSearchText(component.title).contains(query)) {
          return 'Includes: ${component.title} · '
              '${difficultyDisplayLabel(level)}';
        }
      }
    }
    for (final alias in skill.aliases) {
      if (normalizeSearchText(alias).contains(query)) {
        return 'Matches: ${alias.trim()}';
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final searchMatchHint = _searchMatchHint;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
    final decoration = _skillRowDecoration(context, selected: selected);
    final bgColor = decoration.color;
    final borderColor =
        decoration.border?.top.color ??
        theme.dividerColor.withValues(alpha: isDark ? 0.35 : 0.2);

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        key: SkillTreeMotionScope.isSnapshotOf(context)
            ? null
            : Key('skillCard_${skill.id}'),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      SkillTreeMotionAnchor(
                        id: 'skill:${skill.id}',
                        zOrder: 3,
                        child: Text(
                          skill.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (searchMatchHint != null)
                        Text(
                          searchMatchHint,
                          key: Key('skillSearchMatch_${skill.id}'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14,
                            color: AppTokens.secondaryTextColor(context),
                          ),
                        ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final level in skill.availableLevels)
                            _LevelStatusPill(
                              key: Key(
                                'skillRowLevelPill_${skill.id}_${level.name}',
                              ),
                              level: level,
                              state: progress?.levels[level]?.state,
                              verified:
                                  verification?.levels.containsKey(level) ??
                                  false,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTokens.spaceXs),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelStatusPill extends StatelessWidget {
  const _LevelStatusPill({
    super.key,
    required this.level,
    required this.state,
    required this.verified,
  });

  final DifficultyState level;
  final LevelState? state;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortLevel = shortDifficultyLabel(level);
    final fullLevel = difficultyDisplayLabel(level);
    final kind = SkillAssessmentStyle.classify(
      selfState: state,
      verified: verified,
    );
    final style = SkillAssessmentStyle.of(context, kind);

    final (String text, String semanticsLabel) = switch (kind) {
      SkillAssessmentVisualKind.verified => (
        '$shortLevel · Verified',
        '$fullLevel: Instructor Verified',
      ),
      SkillAssessmentVisualKind.proficient => (
        '$shortLevel · Proficient',
        '$fullLevel: Proficient',
      ),
      SkillAssessmentVisualKind.learning => (
        '$shortLevel · Learning',
        '$fullLevel: Learning',
      ),
      SkillAssessmentVisualKind.notStarted => (
        shortLevel,
        '$fullLevel: Not Started',
      ),
    };

    return Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: verified
              ? 9
              : style.pillIcon != null
              ? 8
              : 7,
          vertical: verified ? 3 : 2.5,
        ),
        decoration: BoxDecoration(
          color: style.pillGradient == null ? style.pillBackground : null,
          gradient: style.pillGradient,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: style.pillBorder,
            width: verified ? 1.5 : 1,
          ),
          boxShadow: style.pillShadows,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (style.pillIcon != null) ...[
              Icon(
                style.pillIcon,
                size: verified ? 15 : 13.5,
                color: style.pillIconColor,
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 13,
                  color: style.pillForeground,
                  fontWeight: verified
                      ? FontWeight.w800
                      : style.pillIcon != null
                      ? FontWeight.w700
                      : FontWeight.w600,
                  letterSpacing: verified ? 0.15 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
