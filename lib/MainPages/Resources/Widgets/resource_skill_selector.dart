import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Shared modern skill selector used by Quick Share and Edit Resource.
class ResourceSkillSelector extends StatefulWidget {
  const ResourceSkillSelector({
    super.key,
    required this.state,
    required this.enabled,
    required this.onSearchChanged,
    required this.onSubjectFilterChanged,
    this.onCategoryFilterChanged,
    required this.onToggleSkill,
    required this.onSelectSuggestedSkill,
    required this.onRetryLoadSkills,
    this.helperText,
    this.showCategoryFilter = false,
  });

  final CreateResourceDialogState state;
  final bool enabled;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<SkillSubject?> onSubjectFilterChanged;
  final ValueChanged<CategoryFilter?>? onCategoryFilterChanged;
  final ValueChanged<String> onToggleSkill;
  final ValueChanged<String> onSelectSuggestedSkill;
  final VoidCallback onRetryLoadSkills;
  final String? helperText;
  final bool showCategoryFilter;

  @override
  State<ResourceSkillSelector> createState() => _ResourceSkillSelectorState();
}

class _ResourceSkillSelectorState extends State<ResourceSkillSelector> {
  bool _showAllAvailable = false;

  static String _categoryLabel(CategoryFilter filter) => switch (filter) {
    CategoryFilter.All => 'All',
    CategoryFilter.In_Hand => 'In-Hand',
    CategoryFilter.Husbandry => 'Husbandry',
    CategoryFilter.Mounted => 'Mounted',
    CategoryFilter.Other => 'Other',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = AppTokens.accentColor(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final state = widget.state;

    final selected = state.resourceSkills?.whereType<Skill>().toList() ?? [];
    final available =
        state.filteredSkills
            ?.whereType<Skill>()
            .where(
              (skill) =>
                  skill.id.isNotEmpty && !selected.any((s) => s.id == skill.id),
            )
            .toList() ??
        [];
    final suggested = state.suggestedSkills
        .where((skill) => !selected.any((s) => s.id == skill.id))
        .toList();
    final baseLimit = state.skillSearchQuery.trim().isEmpty ? 10 : 24;
    final visibleAvailable = _showAllAvailable
        ? available
        : available.take(baseLimit).toList();
    final hasMoreAvailable = !_showAllAvailable && available.length > baseLimit;
    final canCollapseAvailable =
        _showAllAvailable && available.length > baseLimit;
    final hasResourceContext =
        state.title.trim().isNotEmpty ||
        state.description.trim().isNotEmpty ||
        state.url.value.trim().isNotEmpty;

    String skillChipLabel(Skill skill) {
      final role = skill.rider ? 'Rider' : 'Horse';
      if (skill.skillName.contains('($role)')) {
        return skill.skillName;
      }
      return '${skill.skillName} · $role';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Related skills', style: theme.textTheme.titleMedium),
        if (widget.helperText != null && widget.helperText!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            widget.helperText!,
            style: theme.textTheme.bodySmall?.copyWith(color: secondary),
          ),
        ],
        const SizedBox(height: 12),
        if (state.skillsStatus == SkillsCatalogStatus.loading &&
            state.skills.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Loading Skill Tree skills…'),
              ],
            ),
          )
        else if (state.skillsStatus == SkillsCatalogStatus.error &&
            state.skills.isEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  state.skillsError.isNotEmpty
                      ? state.skillsError
                      : 'Skills are unavailable.',
                ),
              ),
              TextButton.icon(
                key: const Key('retrySkillsButton'),
                onPressed: widget.enabled ? widget.onRetryLoadSkills : null,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          )
        else ...[
          // 1. Selected skills (persisted with this Resource)
          Text(
            'Selected skills (${selected.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppTokens.primaryTextColor(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          if (selected.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final skill in selected)
                  InputChip(
                    key: Key('selectedSkill_${skill.id}'),
                    selected: true,
                    showCheckmark: true,
                    checkmarkColor: accent,
                    selectedColor: accent.withValues(alpha: 0.16),
                    side: BorderSide(color: accent.withValues(alpha: 0.65)),
                    deleteIcon: Icon(
                      Icons.close,
                      size: 16,
                      color: AppTokens.primaryTextColor(context),
                    ),
                    label: Text(
                      skillChipLabel(skill),
                      style: TextStyle(
                        color: AppTokens.primaryTextColor(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onDeleted: widget.enabled
                        ? () => widget.onToggleSkill(skill.id)
                        : null,
                  ),
              ],
            )
          else
            Text(
              'No skills selected yet.',
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),

          // 2. Recommended for this Resource
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Recommended for this Resource',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (suggested.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final skill in suggested)
                  ActionChip(
                    key: Key('suggestedSkill_${skill.id}'),
                    tooltip: 'Add to selected skills',
                    avatar: Icon(Icons.add, size: 16, color: accent),
                    side: BorderSide(color: accent.withValues(alpha: 0.45)),
                    label: Text(skillChipLabel(skill)),
                    onPressed: widget.enabled
                        ? () => widget.onSelectSuggestedSkill(skill.id)
                        : null,
                  ),
              ],
            )
          else
            Text(
              hasResourceContext
                  ? 'No confident skill matches yet — browse or search below '
                        'to add skills.'
                  : 'Add a link, title, or description to see skill '
                        'recommendations.',
              key: const Key('noRecommendedSkillsMessage'),
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),

          // 3. Browse all skills
          const SizedBox(height: 14),
          Text(
            'Browse all skills',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppTokens.primaryTextColor(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('skillSearchField'),
            enabled: widget.enabled,
            onChanged: widget.onSearchChanged,
            decoration: const InputDecoration(
              labelText: 'Search skills',
              hintText: 'Search by skill name, synonym, Rider, or Horse',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                key: const Key('skillFilter_all'),
                label: const Text('All'),
                selected: state.skillSubjectFilter == null,
                onSelected: widget.enabled
                    ? (_) => widget.onSubjectFilterChanged(null)
                    : null,
              ),
              ChoiceChip(
                key: const Key('skillFilter_rider'),
                label: const Text('Rider'),
                selected: state.skillSubjectFilter == SkillSubject.rider,
                onSelected: widget.enabled
                    ? (_) => widget.onSubjectFilterChanged(SkillSubject.rider)
                    : null,
              ),
              ChoiceChip(
                key: const Key('skillFilter_horse'),
                label: const Text('Horse'),
                selected: state.skillSubjectFilter == SkillSubject.horse,
                onSelected: widget.enabled
                    ? (_) => widget.onSubjectFilterChanged(SkillSubject.horse)
                    : null,
              ),
            ],
          ),
          if (widget.showCategoryFilter &&
              widget.onCategoryFilterChanged != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final category in CategoryFilter.values)
                  FilterChip(
                    key: Key('skillCategory_${category.name}'),
                    visualDensity: VisualDensity.compact,
                    label: Text(_categoryLabel(category)),
                    selected: state.categoryFilter == category,
                    onSelected: widget.enabled
                        ? (_) => widget.onCategoryFilterChanged!(category)
                        : null,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          if (visibleAvailable.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final skill in visibleAvailable)
                  ActionChip(
                    key: Key('availableSkill_${skill.id}'),
                    label: Text(skill.skillName),
                    onPressed: widget.enabled
                        ? () => widget.onToggleSkill(skill.id)
                        : null,
                  ),
                if (hasMoreAvailable)
                  ActionChip(
                    key: const Key('showMoreSkillsButton'),
                    avatar: Icon(Icons.expand_more, size: 16, color: accent),
                    label: Text('Show all (${available.length})'),
                    side: BorderSide(color: colors.outlineVariant),
                    onPressed: widget.enabled
                        ? () => setState(() => _showAllAvailable = true)
                        : null,
                  )
                else if (canCollapseAvailable)
                  ActionChip(
                    key: const Key('showFewerSkillsButton'),
                    avatar: Icon(Icons.expand_less, size: 16, color: accent),
                    label: const Text('Show fewer'),
                    side: BorderSide(color: colors.outlineVariant),
                    onPressed: widget.enabled
                        ? () => setState(() => _showAllAvailable = false)
                        : null,
                  ),
              ],
            )
          else
            Text(
              state.skills.isEmpty
                  ? 'Skills are unavailable.'
                  : 'No matching skills.',
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
        ],
      ],
    );
  }
}
