import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_label.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class UpdateResourceSkills extends StatefulWidget {
  const UpdateResourceSkills({super.key, required this.resource});

  final Resource resource;

  @override
  State<UpdateResourceSkills> createState() => _UpdateResourceSkillsState();
}

class _UpdateResourceSkillsState extends State<UpdateResourceSkills> {
  late final _original = widget.resource.skillTreeIds.toSet();
  late final _selected = {..._original};
  bool _isManaging = false;
  String _query = '';
  String? _error;
  bool _saving = false;
  SkillCategory? _category;
  DifficultyState? _difficulty;

  Future<List<CurriculumSkill>>? _v2SkillsFuture;
  List<CurriculumSkill> _v2Skills = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_v2SkillsFuture == null) {
      SkillTreeV2Repository? v2Repo;
      try {
        v2Repo = context.read<SkillTreeV2Repository?>();
      } on ProviderNotFoundException {
        v2Repo = null;
      }
      if (v2Repo != null) {
        _v2SkillsFuture =
            ResourceSkillCatalog.loadActiveSkills(repository: v2Repo)
              ..then((skills) {
                if (!mounted) return;
                setState(() => _v2Skills = skills);
              });
      }
    }
  }

  bool _canEdit(AppCubit cubit) =>
      !cubit.state.isGuest &&
      (cubit.state.isAdmin ||
          cubit.state.isEditor ||
          (cubit.state.usersProfile?.editor ?? false) ||
          cubit.canEditResource(widget.resource));

  String _skillDetails(Skill skill) =>
      '${resourceSkillContextLabel(skill)} · ${skill.difficulty.name}';

  Future<void> _save() async {
    final id = widget.resource.id;
    if (_saving || id == null || !_canEdit(context.read<AppCubit>())) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await (context.read<ResourcesStore?>() ??
              context.read<ResourcesRepository>())
          .updateSkillLinks(
            id: id,
            added: _selected.difference(_original),
            removed: _original.difference(_selected),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save the skill links. Try again.';
      });
    }
  }

  Future<void> _openSkill(Skill skill) async {
    final router = GoRouter.of(context);
    final route = ModalRoute.of(context);
    Navigator.of(context).pop();
    await route?.completed;
    SkillTreePage.openSkill(
      router,
      skill.id,
      level: skill.difficulty == DifficultyState.All ? null : skill.difficulty,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppCubit>()..ensureLegacySkillsLoaded();
    final canEdit = _canEdit(app) && (widget.resource.id?.isNotEmpty ?? false);
    final v2ById = {for (final v2 in _v2Skills) v2.id: v2};
    final legacySkills = app.state.allSkills.whereType<Skill>().toList();
    final skills = _v2Skills.isNotEmpty
        ? ResourceSkillCatalog.mergeCatalogWithLegacySelection(
            v2Skills: _v2Skills,
            legacySelection: legacySkills,
          )
        : (legacySkills..sort((a, b) => a.skillName.compareTo(b.skillName)));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final linked = ResourceSkillCatalog.resolveSkillsForResource(
      skillTreeIds: _original.toList(),
      v2Skills: _v2Skills,
      legacySkills: skills,
    );
    final matches = skills.where(
      (skill) =>
          ResourceSkillCatalog.matchesSearch(skill, _query, v2ById: v2ById) &&
          (_category == null || skill.category == _category) &&
          (_difficulty == null || skill.difficulty == _difficulty),
    );
    final changed =
        _selected.length != _original.length ||
        !_selected.containsAll(_original);
    final isEditingLinks = canEdit && _isManaging;

    void cancelManaging() {
      setState(() {
        _selected
          ..clear()
          ..addAll(_original);
        _query = '';
        _category = null;
        _difficulty = null;
        _error = null;
        _isManaging = false;
      });
    }

    return PopScope(
      canPop: !_saving,
      child: AppGlassDialog(
        title: const Text('Associated skills'),
        highlightFocusedFields: isEditingLinks,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              widget.resource.name ?? 'Resource',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (linked.isNotEmpty)
              Text('Linked skills', style: theme.textTheme.titleSmall),
            if (_original.isEmpty)
              const Text('No associated skills yet.')
            else if (linked.isEmpty)
              const Text('No associated skills to display.')
            else
              for (final skill in linked)
                Material(
                  color: Color.alphaBlend(
                    colors.primary.withValues(alpha: .12),
                    colors.surface,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Icon(Icons.link, color: colors.primary),
                    title: Text(
                      skill.skillName,
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: Text(_skillDetails(skill)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _saving ? null : () => _openSkill(skill),
                  ),
                ),
            if (isEditingLinks) ...[
              const Divider(),
              Text('Manage links', style: theme.textTheme.titleSmall),
              TextField(
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search skills',
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  DropdownButton<SkillCategory>(
                    value: _category,
                    hint: const Text('All categories'),
                    items: [
                      const DropdownMenuItem(child: Text('All categories')),
                      for (final value in SkillCategory.values)
                        DropdownMenuItem(
                          value: value,
                          child: Text(realmDisplayLabel(value)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _category = value),
                  ),
                  DropdownButton<DifficultyState>(
                    value: _difficulty,
                    hint: const Text('All difficulties'),
                    items: [
                      const DropdownMenuItem(child: Text('All difficulties')),
                      for (final value in DifficultyState.values)
                        if (value != DifficultyState.All)
                          DropdownMenuItem(
                            value: value,
                            child: Text(value.name),
                          ),
                    ],
                    onChanged: (value) => setState(() => _difficulty = value),
                  ),
                ],
              ),
              if (skills.isEmpty)
                const Text('The skill catalogue is unavailable.')
              else if (matches.isEmpty)
                const Text('No skills match these filters.'),
              for (final skill in matches)
                AppSelectionHighlight(
                  selected: _selected.contains(skill.id),
                  child: CheckboxListTile(
                    key: ValueKey('resource-skill-${skill.id}'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    value: _selected.contains(skill.id),
                    title: Text(skill.skillName),
                    subtitle: Text(_skillDetails(skill)),
                    onChanged: _saving
                        ? null
                        : (selected) {
                            setState(() {
                              if (selected ?? false) {
                                _selected.add(skill.id);
                              } else {
                                _selected.remove(skill.id);
                              }
                            });
                          },
                  ),
                ),
            ],
            if (_error != null)
              Text(_error!, style: TextStyle(color: colors.error)),
          ],
        ),
        actions: [
          if (isEditingLinks) ...[
            TextButton(
              onPressed: _saving ? null : cancelManaging,
              child: Text(changed ? 'Cancel' : 'Done'),
            ),
            FilledButton(
              onPressed: changed && !_saving ? _save : null,
              child: Text(_saving ? 'Saving…' : 'Update'),
            ),
          ] else ...[
            TextButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            if (canEdit)
              FilledButton.tonalIcon(
                key: const Key('manageSkillLinksButton'),
                onPressed: _saving
                    ? null
                    : () => setState(() => _isManaging = true),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Manage Links'),
              ),
          ],
        ],
      ),
    );
  }
}
