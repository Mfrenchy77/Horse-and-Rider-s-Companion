// ignore_for_file: lines_longer_than_80_chars

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';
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
  });

  final DictionaryCommunityStore communityStore;
  final List<DictionaryEntry> publishedEntries;
  final Future<void> Function(DictionaryCommunityPost post) onIncorporatePost;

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
  final TextEditingController _configReasonController = TextEditingController();

  // Safety Pin + Editorial Review
  String _selectedScopeMode = 'meaning'; // 'meaning' | 'new_term'
  late String _selectedMeaningId = widget.publishedEntries.isNotEmpty
      ? widget.publishedEntries.first.id
      : 'half-halt';
  DictionaryCommunitySummary? _summary;
  List<DictionaryCommunityPost> _posts = const [];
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
      if (!mounted) return;
      _enabled = cfg.enabled;
      _minVotesController.text = '${cfg.minPrimaryVotes}';
      _rankingConfigVersion = cfg.rankingConfigVersion;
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_selectedScopeMode == 'new_term') {
        final page = await widget.communityStore.loadPosts(
          targetScope: 'new_term',
          pageSize: 30,
        );
        if (!mounted) return;
        setState(() {
          _loading = false;
          _summary = null;
          _posts = page.items;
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
      if (!mounted) return;
      setState(() {
        _loading = false;
        _summary = summary;
        _posts = postsPage.items;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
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
      final updated = await widget.communityStore.setCommunityConfig(
        enabled: _enabled,
        minPrimaryVotes: parsed,
        reason: _configReasonController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _enabled = updated.enabled;
        _rankingConfigVersion = updated.rankingConfigVersion;
        _statusMessage =
            'Saved config (enabled: ${updated.enabled}, '
            'min votes: ${updated.minPrimaryVotes}, '
            'ranking v${updated.rankingConfigVersion}).';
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
                onSelected: (_) => setState(() {
                  _sectionIndex = 1;
                  _selectedScopeMode = 'meaning';
                }),
              ),
              ChoiceChip(
                key: const Key('adminCommTab_incorporate'),
                label: const Text('Editorial Outcomes & Incorporate'),
                selected: _sectionIndex == 2,
                onSelected: (_) => setState(() => _sectionIndex = 2),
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
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('adminCommSaveConfigButton'),
            onPressed: _busy ? null : _saveConfig,
            child: const Text('Save community settings'),
          ),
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
      ],
    );
  }

  Widget _buildSafetyPinSection(ThemeData theme, Color secondary) {
    final mode = _summary?.primaryOverride.mode ?? 'auto';
    final defPosts = _posts
        .where((p) => p.isVisible && p.kind == 'definition')
        .toList();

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
      ],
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
                      enabled: !_busy,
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
                          onPressed: _busy
                              ? null
                              : () async {
                                  Navigator.pop(context);
                                  await widget.onIncorporatePost(post);
                                },
                          icon: const Icon(Icons.edit_document, size: 16),
                          label: const Text('Draft & Incorporate'),
                        ),
                        OutlinedButton(
                          key: Key('adminOutcomeUnderReview_${post.postId}'),
                          onPressed: _busy
                              ? null
                              : () => _setOutcome(post, 'under_review'),
                          child: const Text('Under review'),
                        ),
                        OutlinedButton(
                          key: Key('adminOutcomeNotAdopted_${post.postId}'),
                          onPressed: _busy
                              ? null
                              : () => _setOutcome(post, 'not_adopted'),
                          child: const Text('Not adopted'),
                        ),
                        if (post.meaningId != null || _posts.length > 1)
                          OutlinedButton(
                            key: Key('adminOutcomeDuplicate_${post.postId}'),
                            onPressed: _busy
                                ? null
                                : () => _setOutcome(
                                    post,
                                    'duplicate',
                                    linkedEntryId: post.meaningId,
                                    duplicateOfPostId: post.meaningId == null
                                        ? _posts
                                              .firstWhere(
                                                (p) => p.postId != post.postId,
                                              )
                                              .postId
                                        : null,
                                  ),
                            child: const Text('Mark duplicate'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
