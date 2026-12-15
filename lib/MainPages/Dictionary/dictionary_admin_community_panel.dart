// ignore_for_file: lines_longer_than_80_chars

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Admin-only console for live `DictionaryConfig/community` settings, Model C
/// Safety Pin primary overrides, non-incorporated post outcomes, and
/// launching atomic baseline incorporation in the Dictionary entry editor.
class DictionaryAdminCommunityDialog extends StatefulWidget {
  const DictionaryAdminCommunityDialog({
    super.key,
    required this.communityStore,
    required this.publishedEntries,
    required this.onIncorporatePost,
    this.dictionaryRepository,
  });

  final DictionaryCommunityStore communityStore;
  final List<DictionaryEntry> publishedEntries;
  final DictionaryRepository? dictionaryRepository;
  final Future<void> Function(
    DictionaryCommunityPost post, {
    String? initialNote,
  })
  onIncorporatePost;

  @override
  State<DictionaryAdminCommunityDialog> createState() =>
      _DictionaryAdminCommunityDialogState();
}

class _DictionaryAdminCommunityDialogState
    extends State<DictionaryAdminCommunityDialog> {
  int _sectionIndex = 0; // 0: Settings, 1: Safety Pin, 2: Review & Incorporate
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _statusMessage;

  // Settings
  bool _enabled = false;
  late final TextEditingController _minVotesController = TextEditingController(
    text: '5',
  );
  int _rankingConfigVersion = 1;
  bool _configRecomputeIncomplete = false;
  int _configRecomputeCount = 0;
  final TextEditingController _configReasonController = TextEditingController();

  // Safety Pin + Editorial Review
  String _selectedScopeMode = 'meaning'; // 'meaning' | 'group' | 'new_term'
  late String _selectedMeaningId = widget.publishedEntries.isNotEmpty
      ? widget.publishedEntries.first.id
      : 'half-halt';
  List<DictionaryWordGroup> _groups = const [];
  String _selectedGroupId = '';
  DictionaryCommunitySummary? _summary;
  DictionaryCommunityPost? _activePrimaryPost;
  List<DictionaryCommunityPost> _posts = const [];
  bool _hasMore = false;
  Object? _cursor;
  bool _loadingMore = false;
  int _loadGen = 0;
  final TextEditingController _pinReasonController = TextEditingController();
  final Map<String, TextEditingController> _noteControllers = {};

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _minVotesController.dispose();
    _configReasonController.dispose();
    _pinReasonController.dispose();
    for (final c in _noteControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cfg = await widget.communityStore.loadConfig();
      DictionaryWordGroupsManifest? manifest;
      try {
        if (widget.dictionaryRepository != null) {
          manifest = await widget.dictionaryRepository!.loadWordGroups();
        } else {
          final store = widget.communityStore;
          if (store is InMemoryDictionaryCommunityStore) {
            manifest = store.wordGroupsManifest;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      _enabled = cfg.enabled;
      _minVotesController.text = '${cfg.minPrimaryVotes}';
      _rankingConfigVersion = cfg.rankingConfigVersion;
      _groups = manifest?.groups ?? const [];
      if (_selectedGroupId.isEmpty && _groups.isNotEmpty) {
        _selectedGroupId = _groups.first.groupId;
      }
      await _loadMeaningData();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _loadMeaningData() async {
    final reqGen = ++_loadGen;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
      _hasMore = false;
      _cursor = null;
      _activePrimaryPost = null;
    });
    try {
      if (_selectedScopeMode == 'new_term') {
        final page = await widget.communityStore.loadPosts(
          targetScope: 'new_term',
          pageSize: 30,
        );
        if (!mounted || reqGen != _loadGen) return;
        setState(() {
          _loading = false;
          _summary = null;
          _posts = page.items;
          _hasMore = page.hasMore;
          _cursor = page.nextCursor;
        });
        return;
      }
      if (_selectedScopeMode == 'group') {
        if (_selectedGroupId.isEmpty) {
          if (!mounted || reqGen != _loadGen) return;
          setState(() {
            _loading = false;
            _summary = null;
            _posts = const [];
          });
          return;
        }
        final page = await widget.communityStore.loadPosts(
          groupId: _selectedGroupId,
          pageSize: 30,
        );
        if (!mounted || reqGen != _loadGen) return;
        setState(() {
          _loading = false;
          _summary = null;
          _posts = page.items;
          _hasMore = page.hasMore;
          _cursor = page.nextCursor;
        });
        return;
      }
      final summary = await widget.communityStore.loadSummary(
        _selectedMeaningId,
      );
      final postsPage = await widget.communityStore.loadPosts(
        meaningIds: [_selectedMeaningId],
        pageSize: 30,
      );
      DictionaryCommunityPost? activePost;
      final activeId = summary?.activePrimaryPostId;
      if (activeId != null &&
          !postsPage.items.any((p) => p.postId == activeId)) {
        activePost = await widget.communityStore.loadPostById(activeId);
      }
      if (!mounted || reqGen != _loadGen) return;
      setState(() {
        _loading = false;
        _summary = summary;
        _activePrimaryPost = activePost;
        _posts = postsPage.items;
        _hasMore = postsPage.hasMore;
        _cursor = postsPage.nextCursor;
      });
    } catch (err) {
      if (!mounted || reqGen != _loadGen) return;
      setState(() {
        _loading = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _loadMorePosts() async {
    if (_loadingMore || !_hasMore) return;
    final reqGen = _loadGen;
    setState(() => _loadingMore = true);
    try {
      final DictionaryCommunityPostsPage page;
      if (_selectedScopeMode == 'new_term') {
        page = await widget.communityStore.loadPosts(
          targetScope: 'new_term',
          pageSize: 30,
          cursor: _cursor,
        );
      } else if (_selectedScopeMode == 'group') {
        page = await widget.communityStore.loadPosts(
          groupId: _selectedGroupId,
          pageSize: 30,
          cursor: _cursor,
        );
      } else {
        page = await widget.communityStore.loadPosts(
          meaningIds: [_selectedMeaningId],
          pageSize: 30,
          cursor: _cursor,
        );
      }
      if (!mounted || reqGen != _loadGen) return;
      final seen = {for (final p in _posts) p.postId};
      setState(() {
        _loadingMore = false;
        _posts = [
          ..._posts,
          for (final p in page.items)
            if (!seen.contains(p.postId)) p,
        ];
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
      });
    } catch (err) {
      if (!mounted || reqGen != _loadGen) return;
      setState(() {
        _loadingMore = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _saveConfig() async {
    final parsed = int.tryParse(_minVotesController.text.trim());
    if (parsed == null || parsed < 5 || parsed > 50) {
      setState(() => _error = 'Minimum votes must be between 5 and 50.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      final result = await widget.communityStore.setCommunityConfig(
        enabled: _enabled,
        minPrimaryVotes: parsed,
        reason: _configReasonController.text.trim(),
      );
      final updated = result.config;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _enabled = updated.enabled;
        _minVotesController.text = '${updated.minPrimaryVotes}';
        _rankingConfigVersion = updated.rankingConfigVersion;
        _configRecomputeIncomplete = result.incomplete;
        _configRecomputeCount = result.recomputedCount;
        _statusMessage =
            'Saved config (enabled: ${updated.enabled}, '
            'min votes: ${updated.minPrimaryVotes}, '
            'ranking v${updated.rankingConfigVersion}; '
            'recomputed ${result.recomputedCount}${result.incomplete ? ', more remaining' : ''}).';
      });
      await _loadMeaningData();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _continueRecompute() async {
    setState(() {
      _busy = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      final result = await widget.communityStore.recomputeCommunitySummaries();
      final updated = result.config;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _enabled = updated.enabled;
        _minVotesController.text = '${updated.minPrimaryVotes}';
        _rankingConfigVersion = updated.rankingConfigVersion;
        _configRecomputeIncomplete = result.incomplete;
        _configRecomputeCount += result.recomputedCount;
        _statusMessage =
            'Recomputed ${result.recomputedCount} summaries against live config '
            '(enabled: ${updated.enabled}, min votes: ${updated.minPrimaryVotes}, '
            'ranking v${updated.rankingConfigVersion}'
            '${result.incomplete ? '; more remaining' : ''}).';
      });
      await _loadMeaningData();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _applyOverride(
    String mode, {
    DictionaryCommunityPost? post,
  }) async {
    final reason = _pinReasonController.text.trim();
    if (mode != 'auto' && reason.isEmpty) {
      setState(() {
        _error = 'Enter a short public reason before pinning.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      await widget.communityStore.setPrimaryOverride(
        meaningId: _selectedMeaningId,
        mode: mode,
        postId: post?.postId,
        expectedContentRevision: post?.contentRevision,
        publicReason: mode == 'auto' ? null : reason,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = 'Updated Safety Pin mode to $mode for $_selectedMeaningId.';
      });
      await _loadMeaningData();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _setOutcome(
    DictionaryCommunityPost post,
    String status, {
    String? linkedEntryId,
    String? duplicateOfPostId,
  }) async {
    final note = (_noteControllers[post.postId]?.text ?? '').trim();
    if ((status == 'not_adopted' || status == 'duplicate') && note.isEmpty) {
      setState(() {
        _error = 'Add an explanation note before marking $status.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      await widget.communityStore.setPostOutcome(
        postId: post.postId,
        reviewStatus: status,
        resolutionNote: note,
        linkedEntryId: linkedEntryId ?? post.meaningId,
        duplicateOfPostId: duplicateOfPostId,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = 'Marked ${post.postId} as $status.';
      });
      await _loadMeaningData();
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
      key: const Key('dictionaryAdminCommunityDialog'),
      maxWidth: 760,
      title: const Text('Community & Safety Pin Controls'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                key: const Key('adminCommTab_settings'),
                label: const Text('Launch & Threshold'),
                selected: _sectionIndex == 0,
                onSelected: (_) => setState(() => _sectionIndex = 0),
              ),
              ChoiceChip(
                key: const Key('adminCommTab_pin'),
                label: const Text('Safety Pin'),
                selected: _sectionIndex == 1,
                onSelected: (_) {
                  setState(() {
                    _sectionIndex = 1;
                    _selectedScopeMode = 'meaning';
                  });
                  _loadMeaningData();
                },
              ),
              ChoiceChip(
                key: const Key('adminCommTab_incorporate'),
                label: const Text('Editorial Outcomes & Incorporate'),
                selected: _sectionIndex == 2,
                onSelected: (_) {
                  setState(() => _sectionIndex = 2);
                  _loadMeaningData();
                },
              ),
            ],
          ),
          if (_error != null)
            AppFeedbackBanner(
              key: const Key('adminCommErrorBanner'),
              message: _error!,
              tone: AppStatusTone.error,
            ),
          if (_statusMessage != null)
            AppFeedbackBanner(
              key: const Key('adminCommSuccessBanner'),
              message: _statusMessage!,
            ),
          if (_sectionIndex == 0)
            _buildSettingsSection(theme, secondary)
          else ...[
            _buildTargetPicker(),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_sectionIndex == 1)
              _buildSafetyPinSection(theme, secondary)
            else
              _buildEditorialSection(theme, secondary),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildSettingsSection(ThemeData theme, Color secondary) => AppSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        SwitchListTile(
          key: const Key('adminCommEnabledSwitch'),
          contentPadding: EdgeInsets.zero,
          value: _enabled,
          onChanged: _busy ? null : (val) => setState(() => _enabled = val),
          title: const Text('Enable public Dictionary community posting'),
          subtitle: Text(
            'Keep OFF until release acceptance passes. Ranking config v$_rankingConfigVersion.',
            style: theme.textTheme.bodySmall?.copyWith(color: secondary),
          ),
        ),
        TextFormField(
          key: const Key('adminCommMinVotesField'),
          controller: _minVotesController,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Minimum Helpful votes for primary winner (5–50)',
            helperText:
                'Adopted policy minimum is 5 votes. Changing this bumps rankingConfigVersion.',
          ),
        ),
        TextFormField(
          key: const Key('adminCommConfigReasonField'),
          controller: _configReasonController,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Change note (optional)',
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              key: const Key('adminCommSaveConfigButton'),
              onPressed: _busy ? null : _saveConfig,
              child: const Text('Save community settings'),
            ),
            if (_configRecomputeIncomplete)
              FilledButton.tonal(
                key: const Key('adminCommContinueRecomputeButton'),
                onPressed: _busy ? null : _continueRecompute,
                child: Text(
                  'Continue recomputing remaining summaries ($_configRecomputeCount done)',
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _buildTargetPicker() {
    final ids = [
      for (final e in widget.publishedEntries) e.id,
    ];
    if (!ids.contains(_selectedMeaningId) && ids.isNotEmpty) {
      _selectedMeaningId = ids.first;
    }
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_sectionIndex == 2) ...[
          ChoiceChip(
            key: const Key('adminCommScope_meaning'),
            label: const Text('Existing meaning'),
            selected: _selectedScopeMode == 'meaning',
            onSelected: (_) {
              setState(() => _selectedScopeMode = 'meaning');
              _loadMeaningData();
            },
          ),
          if (_groups.isNotEmpty)
            ChoiceChip(
              key: const Key('adminCommScope_group'),
              label: const Text('Word group'),
              selected: _selectedScopeMode == 'group',
              onSelected: (_) {
                setState(() => _selectedScopeMode = 'group');
                _loadMeaningData();
              },
            ),
          ChoiceChip(
            key: const Key('adminCommScope_newTerm'),
            label: const Text('Missing-term requests'),
            selected: _selectedScopeMode == 'new_term',
            onSelected: (_) {
              setState(() => _selectedScopeMode = 'new_term');
              _loadMeaningData();
            },
          ),
        ],
        if (_selectedScopeMode == 'meaning' && ids.isNotEmpty)
          DropdownButton<String>(
            key: const Key('adminCommMeaningDropdown'),
            value: _selectedMeaningId,
            items: [
              for (final e in widget.publishedEntries)
                DropdownMenuItem(value: e.id, child: Text('${e.term} (${e.id})')),
            ],
            onChanged: _busy
                ? null
                : (val) {
                    if (val == null) return;
                    setState(() => _selectedMeaningId = val);
                    _loadMeaningData();
                  },
          ),
        if (_selectedScopeMode == 'group' && _groups.isNotEmpty)
          DropdownButton<String>(
            key: const Key('adminCommGroupDropdown'),
            value: _groups.any((g) => g.groupId == _selectedGroupId)
                ? _selectedGroupId
                : _groups.first.groupId,
            items: [
              for (final g in _groups)
                DropdownMenuItem(
                  value: g.groupId,
                  child: Text('${g.headword} (${g.groupId})'),
                ),
            ],
            onChanged: _busy
                ? null
                : (val) {
                    if (val == null) return;
                    setState(() => _selectedGroupId = val);
                    _loadMeaningData();
                  },
          ),
      ],
    );
  }

  Widget _buildSafetyPinSection(ThemeData theme, Color secondary) {
    final mode = _summary?.primaryOverride.mode ?? 'auto';
    final defPosts = <DictionaryCommunityPost>[
      if (_activePrimaryPost != null &&
          _activePrimaryPost!.isVisible &&
          _activePrimaryPost!.kind == 'definition')
        _activePrimaryPost!,
      ..._posts.where(
        (p) =>
            p.isVisible &&
            p.kind == 'definition' &&
            p.postId != _activePrimaryPost?.postId,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Current primary mode: $mode',
                    key: const Key('adminPinCurrentModeLabel'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_summary?.activePrimaryPostId != null)
                    AppStatusBadge(
                      label: 'Active winner: ${_summary!.activePrimaryPostId}',
                      tone: AppStatusTone.info,
                    ),
                ],
              ),
              TextFormField(
                key: const Key('adminPinPublicReasonField'),
                controller: _pinReasonController,
                enabled: !_busy,
                maxLength: 240,
                decoration: const InputDecoration(
                  labelText: 'Public Safety Pin reason (required when pinning)',
                  hintText: 'For example: Inaccurate rider cue under review',
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    key: const Key('adminPinBaselineButton'),
                    onPressed:
                        _busy ? null : () => _applyOverride('pin_baseline'),
                    child: const Text('Pin HRC baseline'),
                  ),
                  OutlinedButton(
                    key: const Key('adminPinAutoButton'),
                    onPressed: _busy ? null : () => _applyOverride('auto'),
                    child: const Text('Return to automatic ranking'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (defPosts.isEmpty)
          const AppSurfaceCard(
            child: Text('No visible alternative definitions for this meaning yet.'),
          )
        else
          for (final post in defPosts)
            AppSurfaceCard(
              key: Key('adminPinCandidate_${post.postId}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    '${post.authorDisplayName} · ${post.helpfulCount} Helpful · '
                    'rev ${post.contentRevision}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: secondary,
                    ),
                  ),
                  Text(post.definition),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: Key('adminPinPostBtn_${post.postId}'),
                      onPressed: _busy
                          ? null
                          : () => _applyOverride('pin_post', post: post),
                      icon: const Icon(Icons.push_pin_outlined, size: 16),
                      label: const Text('Pin this definition'),
                    ),
                  ),
                ],
              ),
            ),
        if (_hasMore)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: const Key('adminCommLoadMorePostsButton'),
              onPressed: _loadingMore ? null : _loadMorePosts,
              child: Text(_loadingMore ? 'Loading…' : 'Load more posts'),
            ),
          ),
      ],
    );
  }

  Future<void> _openDuplicateDialog(DictionaryCommunityPost post) async {
    final note = (_noteControllers[post.postId]?.text ?? '').trim();
    if (note.isEmpty) {
      setState(() {
        _error = 'Add an explanation note before marking duplicate.';
      });
      return;
    }
    var targetKind = widget.publishedEntries.isNotEmpty ? 'entry' : 'post';
    var selectedEntryId =
        post.meaningId ??
        (widget.publishedEntries.isNotEmpty
            ? widget.publishedEntries.first.id
            : '');
    final otherPosts = _posts.where((p) => p.postId != post.postId).toList();
    var selectedPostId = otherPosts.isNotEmpty ? otherPosts.first.postId : '';
    final manualPostCtrl = TextEditingController();

    final result =
        await showAppGlassDialog<({String? entryId, String? postId})>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) => AppGlassDialog(
              key: const Key('adminDuplicateTargetDialog'),
              maxWidth: 480,
              title: const Text('Select duplicate target'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  const Text(
                    'Choose the published Dictionary entry or existing community submission this duplicates:',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (widget.publishedEntries.isNotEmpty)
                        ChoiceChip(
                          key: const Key('duplicateKindEntryChip'),
                          label: const Text('Published entry'),
                          selected: targetKind == 'entry',
                          onSelected: (_) =>
                              setDialogState(() => targetKind = 'entry'),
                        ),
                      ChoiceChip(
                        key: const Key('duplicateKindPostChip'),
                        label: const Text('Another post'),
                        selected: targetKind == 'post',
                        onSelected: (_) =>
                            setDialogState(() => targetKind = 'post'),
                      ),
                    ],
                  ),
                  if (targetKind == 'entry' && widget.publishedEntries.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: const Key('duplicateEntryDropdown'),
                      isExpanded: true,
                      initialValue:
                          widget.publishedEntries.any(
                            (e) => e.id == selectedEntryId,
                          )
                          ? selectedEntryId
                          : widget.publishedEntries.first.id,
                      items: [
                        for (final e in widget.publishedEntries)
                          DropdownMenuItem(
                            value: e.id,
                            child: Text(
                              '${e.term} (${e.id})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedEntryId = val);
                        }
                      },
                    )
                  else if (otherPosts.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: const Key('duplicatePostDropdown'),
                      isExpanded: true,
                      initialValue: selectedPostId,
                      items: [
                        for (final p in otherPosts)
                          DropdownMenuItem(
                            value: p.postId,
                            child: Text(
                              '${p.proposedTerm ?? p.authorDisplayName} (${p.postId})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedPostId = val);
                        }
                      },
                    )
                  else
                    TextField(
                      key: const Key('duplicateManualPostField'),
                      controller: manualPostCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Existing post ID',
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const Key('duplicateConfirmButton'),
                  onPressed: () {
                    if (targetKind == 'entry') {
                      Navigator.pop(ctx, (
                        entryId: selectedEntryId,
                        postId: null,
                      ));
                    } else {
                      final pid = otherPosts.isNotEmpty
                          ? selectedPostId
                          : manualPostCtrl.text.trim();
                      if (pid.isEmpty) return;
                      Navigator.pop(ctx, (entryId: null, postId: pid));
                    }
                  },
                  child: const Text('Confirm duplicate'),
                ),
              ],
            ),
          ),
        );
    manualPostCtrl.dispose();
    if (result == null || !mounted) return;
    await _setOutcome(
      post,
      'duplicate',
      linkedEntryId: result.entryId,
      duplicateOfPostId: result.postId,
    );
  }

  Widget _buildEditorialSection(ThemeData theme, Color secondary) {
    if (_posts.isEmpty) {
      return const AppSurfaceCard(
        child: Text('No visible community posts in this scope.'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          '“Incorporated” cannot be set manually — open Draft & Incorporate to '
          'publish atomically through Dictionary review.',
          style: theme.textTheme.bodySmall?.copyWith(color: secondary),
        ),
        for (final post in _posts)
          Builder(
            builder: (context) {
              final ctrl = _noteControllers.putIfAbsent(
                post.postId,
                () => TextEditingController(text: post.resolutionNote ?? ''),
              );
              final isIncorporated = post.reviewStatus == 'incorporated';
              return AppSurfaceCard(
                key: Key('adminCommPostCard_${post.postId}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AppStatusBadge(label: post.kind, tone: AppStatusTone.info),
                        AppStatusBadge(label: post.reviewStatus),
                        if (post.incorporatedRevision != null)
                          AppStatusBadge(
                            label: 'Rev ${post.incorporatedRevision}',
                            tone: AppStatusTone.success,
                          ),
                        AppStatusBadge(
                          label: post.creditConsent
                              ? 'Credit consented'
                              : 'No public credit',
                          tone: post.creditConsent
                              ? AppStatusTone.success
                              : AppStatusTone.neutral,
                        ),
                        Text(
                          '${post.authorDisplayName} · ${post.helpfulCount} Helpful',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: secondary,
                          ),
                        ),
                      ],
                    ),
                    if ((post.proposedTerm ?? '').isNotEmpty)
                      Text(
                        'Requested term: ${post.proposedTerm}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Text(
                      post.definition.isNotEmpty ? post.definition : post.body,
                    ),
                    TextField(
                      key: Key('adminOutcomeNote_${post.postId}'),
                      controller: ctrl,
                      enabled: !_busy && !isIncorporated,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Contributor feedback / outcome note',
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          key: Key('adminIncorporatePostBtn_${post.postId}'),
                          onPressed: _busy || isIncorporated
                              ? null
                              : () async {
                                  final note = ctrl.text.trim();
                                  Navigator.pop(context);
                                  await widget.onIncorporatePost(
                                    post,
                                    initialNote: note.isEmpty ? null : note,
                                  );
                                },
                          icon: const Icon(Icons.edit_document, size: 16),
                          label: Text(
                            isIncorporated
                                ? 'Incorporated'
                                : 'Draft & Incorporate',
                          ),
                        ),
                        OutlinedButton(
                          key: Key('adminOutcomeUnderReview_${post.postId}'),
                          onPressed: _busy || isIncorporated
                              ? null
                              : () => _setOutcome(post, 'under_review'),
                          child: const Text('Under review'),
                        ),
                        OutlinedButton(
                          key: Key('adminOutcomeNotAdopted_${post.postId}'),
                          onPressed: _busy || isIncorporated
                              ? null
                              : () => _setOutcome(post, 'not_adopted'),
                          child: const Text('Not adopted'),
                        ),
                        OutlinedButton(
                          key: Key('adminOutcomeDuplicate_${post.postId}'),
                          onPressed: _busy || isIncorporated
                              ? null
                              : () => _openDuplicateDialog(post),
                          child: const Text('Mark duplicate'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        if (_hasMore)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: const Key('adminCommLoadMorePostsButton'),
              onPressed: _loadingMore ? null : _loadMorePosts,
              child: Text(_loadingMore ? 'Loading…' : 'Load more posts'),
            ),
          ),
      ],
    );
  }
}
