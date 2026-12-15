// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Admin-only G2 Word Groups manifest editor and publisher targeting
/// `moderateDictionaryCommunity(action: 'publish_groups')`.
class DictionaryAdminWordGroupsDialog extends StatefulWidget {
  const DictionaryAdminWordGroupsDialog({
    super.key,
    required this.communityStore,
    required this.repository,
    required this.publishedEntries,
  });

  final DictionaryCommunityStore communityStore;
  final DictionaryRepository repository;
  final List<DictionaryEntry> publishedEntries;

  @override
  State<DictionaryAdminWordGroupsDialog> createState() =>
      _DictionaryAdminWordGroupsDialogState();
}

class _DictionaryAdminWordGroupsDialogState
    extends State<DictionaryAdminWordGroupsDialog> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _statusMessage;

  int _manifestVersion = 0;
  final TextEditingController _minCatalogueController = TextEditingController(
    text: '0',
  );
  final TextEditingController _noteController = TextEditingController();
  List<DictionaryWordGroup> _groups = const [];
  final Set<String> _retiredGroupIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _minCatalogueController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final store = widget.communityStore;
      DictionaryWordGroupsManifest? manifest;
      if (store is InMemoryDictionaryCommunityStore) {
        manifest = store.wordGroupsManifest;
      } else {
        manifest = await widget.repository.loadWordGroups(forceRefresh: true);
      }
      manifest ??= DictionaryWordGroupsRegistry.activeManifest;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _manifestVersion = manifest!.manifestVersion;
        _minCatalogueController.text = '${manifest.minCatalogueVersion}';
        _groups = List<DictionaryWordGroup>.from(manifest.groups);
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _editOrAddGroup({DictionaryWordGroup? existing}) async {
    final result = await showAppGlassDialog<DictionaryWordGroup>(
      context: context,
      builder: (_) => _WordGroupFormDialog(
        existing: existing,
        publishedEntries: widget.publishedEntries,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final idx = _groups.indexWhere((g) => g.groupId == result.groupId);
      if (idx >= 0) {
        _groups = [
          for (var i = 0; i < _groups.length; i++)
            if (i == idx) result else _groups[i],
        ];
      } else {
        _groups = [..._groups, result];
      }
      _retiredGroupIds.remove(result.groupId);
    });
  }

  Future<void> _publish() async {
    final minCat = int.tryParse(_minCatalogueController.text.trim()) ?? 0;
    if (minCat < 0) {
      setState(() => _error = 'minCatalogueVersion must be 0 or greater.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      final res = await widget.communityStore.publishWordGroups(
        expectedManifestVersion: _manifestVersion,
        minCatalogueVersion: minCat,
        groups: _groups,
        retiredGroupIds: _retiredGroupIds.toList(),
        allowEmptyManifest: _groups.isEmpty,
        note: _noteController.text.trim(),
      );
      if (widget.repository.usesDefaultBackend) {
        unawaited(DictionaryRepository.refreshWordGroups());
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _manifestVersion = res.manifestVersion;
        _retiredGroupIds.clear();
        _statusMessage =
            'Published Word Groups manifest v${res.manifestVersion} '
            '(${res.groupCount} ${res.groupCount == 1 ? 'group' : 'groups'}).';
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);

    return AppGlassDialog(
      key: const Key('dictionaryAdminWordGroupsDialog'),
      maxWidth: 740,
      title: Text('Word Groups (G2 · v$_manifestVersion)'),
      content: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  'Group multiple numbered meanings under one shared word (for '
                  'example Pace: Speed & Gait). Renaming a slug automatically '
                  'preserves older shared links in DictionaryGroupsRegistry.',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
                if (_error != null)
                  AppFeedbackBanner(
                    key: const Key('adminWordGroupsError'),
                    message: _error!,
                    tone: AppStatusTone.error,
                  ),
                if (_statusMessage != null)
                  AppFeedbackBanner(
                    key: const Key('adminWordGroupsSuccess'),
                    message: _statusMessage!,
                  ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 210,
                      child: TextField(
                        key: const Key('adminWordGroupsMinCatalogueField'),
                        controller: _minCatalogueController,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'minCatalogueVersion',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 280,
                      child: TextField(
                        key: const Key('adminWordGroupsNoteField'),
                        controller: _noteController,
                        enabled: !_busy,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Release note (optional)',
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('adminAddWordGroupButton'),
                      onPressed: _busy ? null : _editOrAddGroup,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add word group'),
                    ),
                  ],
                ),
                for (final group in _groups)
                  AppSurfaceCard(
                    key: Key('adminWordGroupCard_${group.groupId}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${group.headword} (/Dictionary/${group.slug})',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              group.groupId,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: secondary,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          group.senses
                              .map((s) => '${s.order}. ${s.label} (${s.entryId})')
                              .join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              key: Key('adminEditGroupBtn_${group.groupId}'),
                              onPressed: _busy
                                  ? null
                                  : () => _editOrAddGroup(existing: group),
                              child: const Text('Edit'),
                            ),
                            TextButton(
                              key: Key('adminRetireGroupBtn_${group.groupId}'),
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                      _groups = _groups
                                          .where(
                                            (g) => g.groupId != group.groupId,
                                          )
                                          .toList();
                                      _retiredGroupIds.add(group.groupId);
                                    }),
                              child: const Text('Retire group'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        FilledButton(
          key: const Key('adminPublishWordGroupsButton'),
          onPressed: _busy || _loading ? null : _publish,
          child: Text(_busy ? 'Publishing…' : 'Publish Word Groups'),
        ),
      ],
    );
  }
}

class _WordGroupFormDialog extends StatefulWidget {
  const _WordGroupFormDialog({
    required this.publishedEntries,
    this.existing,
  });

  final DictionaryWordGroup? existing;
  final List<DictionaryEntry> publishedEntries;

  @override
  State<_WordGroupFormDialog> createState() => _WordGroupFormDialogState();
}

class _WordGroupFormDialogState extends State<_WordGroupFormDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _groupId = TextEditingController(
    text: widget.existing?.groupId ?? 'grp_',
  );
  late final TextEditingController _headword = TextEditingController(
    text: widget.existing?.headword ?? '',
  );
  late final TextEditingController _slug = TextEditingController(
    text: widget.existing?.slug ?? '',
  );
  late final TextEditingController _lookupKeys = TextEditingController(
    text: (widget.existing?.lookupKeys ?? const []).join(', '),
  );
  late final TextEditingController _senses = TextEditingController(
    text: (widget.existing?.senses ?? const [])
        .map((s) => '${s.order}|${s.label}|${s.entryId}')
        .join('\n'),
  );

  @override
  void dispose() {
    _groupId.dispose();
    _headword.dispose();
    _slug.dispose();
    _lookupKeys.dispose();
    _senses.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final keys = _lookupKeys.text
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();
    final parsedSenses = <DictionarySenseSpec>[];
    for (final line in _senses.text.split('\n')) {
      final parts = line.split('|').map((e) => e.trim()).toList();
      if (parts.length != 3) continue;
      final order = int.tryParse(parts[0]);
      if (order == null) continue;
      parsedSenses.add(
        DictionarySenseSpec(order: order, label: parts[1], entryId: parts[2]),
      );
    }
    if (parsedSenses.length < 2) return;
    Navigator.pop(
      context,
      DictionaryWordGroup(
        groupId: _groupId.text.trim().toLowerCase(),
        headword: _headword.text.trim(),
        slug: _slug.text.trim().toLowerCase(),
        lookupKeys: keys.isEmpty ? [_slug.text.trim().toLowerCase()] : keys,
        routeAliases: widget.existing?.routeAliases ?? const [],
        senses: parsedSenses,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppGlassDialog(
    maxWidth: 560,
    title: Text(widget.existing == null ? 'Add word group' : 'Edit word group'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          TextFormField(
            key: const Key('groupFormIdField'),
            controller: _groupId,
            enabled: widget.existing == null,
            decoration: const InputDecoration(
              labelText: 'Stable groupId (grp_name)',
            ),
            validator: (v) {
              final s = v?.trim() ?? '';
              return RegExp(r'^grp_[a-z0-9_]{2,60}$').hasMatch(s)
                  ? null
                  : 'Use grp_ followed by lowercase letters/digits/underscores.';
            },
          ),
          TextFormField(
            key: const Key('groupFormHeadwordField'),
            controller: _headword,
            decoration: const InputDecoration(labelText: 'Headword (e.g. Pace)'),
            validator: (v) =>
                (v?.trim().isEmpty ?? true) ? 'Headword is required.' : null,
          ),
          TextFormField(
            key: const Key('groupFormSlugField'),
            controller: _slug,
            decoration: const InputDecoration(labelText: 'Canonical route slug'),
            validator: (v) {
              final s = v?.trim().toLowerCase() ?? '';
              return RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(s)
                  ? null
                  : 'Use lowercase letters, numbers, and hyphens.';
            },
          ),
          TextFormField(
            key: const Key('groupFormKeysField'),
            controller: _lookupKeys,
            decoration: const InputDecoration(
              labelText: 'Lookup keys (comma separated)',
            ),
          ),
          TextFormField(
            key: const Key('groupFormSensesField'),
            controller: _senses,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Senses (one per line: order|Label|published-entry-id)',
              hintText: '1|Speed|pace-speed\n2|Gait|pace-gait',
            ),
            validator: (v) {
              final lines = (v ?? '')
                  .split('\n')
                  .where((l) => l.trim().isNotEmpty)
                  .toList();
              return lines.length < 2
                  ? 'Provide at least 2 published senses.'
                  : null;
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('groupFormSaveButton'),
        onPressed: _submit,
        child: const Text('Save group'),
      ),
    ],
  );
}
