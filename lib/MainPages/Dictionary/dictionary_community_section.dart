// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_compose_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_report_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_groups.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Renders the primary definition slot on a Dictionary term card under Model C:
/// shows the qualifying top-voted (or admin-pinned) community definition
/// clearly attributed above a one-tap HRC baseline toggle, OR shows HRC's
/// reviewed baseline directly when no community definition leads.
class DictionaryPrimaryDefinitionCard extends StatefulWidget {
  const DictionaryPrimaryDefinitionCard({
    super.key,
    required this.entry,
    required this.resolved,
    required this.examples,
    this.onRefresh,
  });

  final DictionaryEntry entry;
  final ResolvedPrimaryDefinition resolved;
  final List<String> examples;
  final VoidCallback? onRefresh;

  @override
  State<DictionaryPrimaryDefinitionCard> createState() =>
      _DictionaryPrimaryDefinitionCardState();
}

class _DictionaryPrimaryDefinitionCardState
    extends State<DictionaryPrimaryDefinitionCard> {
  bool _showBaselineAlongside = false;

  @override
  void didUpdateWidget(covariant DictionaryPrimaryDefinitionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id ||
        oldWidget.resolved.post?.postId != widget.resolved.post?.postId) {
      _showBaselineAlongside = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTokens.accentColor(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final post = widget.resolved.post;

    if (post == null) {
      return DecoratedBox(
        key: const Key('dictionaryConciseDefinition'),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh.withValues(
            alpha: isDark ? 0.36 : 0.6,
          ),
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border(left: BorderSide(color: accent, width: 3)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (widget.resolved.source ==
                  PrimaryDefinitionSource.adminPinnedBaseline)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const AppStatusBadge(
                      label: 'HRC pinned baseline',
                      tone: AppStatusTone.info,
                    ),
                    if ((widget.resolved.publicReason ?? '').isNotEmpty)
                      Text(
                        widget.resolved.publicReason!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                  ],
                ),
              if (widget.resolved.staleConfigWarning)
                Text(
                  'Community rankings are updating — showing HRC’s reviewed baseline.',
                  key: const Key('dictionaryStaleConfigNotice'),
                  style: theme.textTheme.labelSmall?.copyWith(color: secondary),
                ),
              Text(
                widget.entry.definition,
                style: theme.textTheme.titleMedium?.copyWith(
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (widget.examples.isNotEmpty)
                Text(
                  'Example: ${widget.examples.first}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: secondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final isPinned =
        widget.resolved.source == PrimaryDefinitionSource.adminPinnedPost;
    final attributionHeader = isPinned
        ? 'HRC pinned definition · by ${post.authorDisplayName}'
        : 'Top community definition · ${post.helpfulCount} Helpful · '
              'by ${post.authorDisplayName}';

    return Column(
      key: const Key('dictionaryConciseDefinition'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        DecoratedBox(
          key: const Key('dictionaryPrimaryCommunityBlock'),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh.withValues(
              alpha: isDark ? 0.42 : 0.68,
            ),
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border(left: BorderSide(color: accent, width: 3)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                      attributionHeader,
                      key: const Key('dictionaryPrimaryCommunityAttribution'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.resolved.isOfflineCached)
                      const AppStatusBadge(
                        key: Key('dictionaryOfflineLastSavedBadge'),
                        label: 'Offline · last saved',
                        tone: AppStatusTone.warning,
                      ),
                  ],
                ),
                if (isPinned && (widget.resolved.publicReason ?? '').isNotEmpty)
                  Text(
                    widget.resolved.publicReason!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                    ),
                  ),
                Text(
                  post.definition,
                  style: theme.textTheme.titleMedium?.copyWith(
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (post.explanation.isNotEmpty)
                  Text(
                    post.explanation,
                    style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                  ),
                if (post.examples.isNotEmpty)
                  Text(
                    'Community example: ${post.examples.first}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      key: const Key('dictionaryToggleBaselineButton'),
                      onPressed: () => setState(
                        () => _showBaselineAlongside = !_showBaselineAlongside,
                      ),
                      icon: Icon(
                        _showBaselineAlongside
                            ? Icons.expand_less
                            : Icons.verified_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _showBaselineAlongside
                            ? 'Hide HRC reviewed baseline'
                            : 'View HRC reviewed baseline',
                      ),
                    ),
                    if (widget.resolved.isOfflineCached &&
                        widget.onRefresh != null)
                      TextButton.icon(
                        key: const Key('dictionaryOfflineRefreshButton'),
                        onPressed: widget.onRefresh,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Refresh'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_showBaselineAlongside)
          DecoratedBox(
            key: const Key('dictionaryHrcReviewedBaselineCard'),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withValues(
                alpha: isDark ? 0.35 : 0.72,
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    'HRC reviewed baseline',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: secondary,
                    ),
                  ),
                  Text(
                    widget.entry.definition,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                  if (widget.examples.isNotEmpty)
                    Text(
                      'HRC example: ${widget.examples.first}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Collapsed-by-default Community participation section for a Dictionary entry
/// or grouped G2 word, supporting alternative definitions, additional meanings,
/// notes/questions, 1-level replies, Helpful votes (on posts with content
/// revision guard), supersede flows, and structured reporting.
class DictionaryCommunitySection extends StatefulWidget {
  const DictionaryCommunitySection({
    super.key,
    required this.communityStore,
    required this.entry,
    required this.config,
    this.group,
    this.groupSenses = const [],
    this.onOpenPrivateSuggestion,
    this.onPrimaryChanged,
  });

  final DictionaryCommunityStore communityStore;
  final DictionaryEntry entry;
  final DictionaryCommunityConfig config;
  final DictionaryWordGroup? group;
  final List<ResolvedDictionarySense> groupSenses;
  final VoidCallback? onOpenPrivateSuggestion;
  final VoidCallback? onPrimaryChanged;

  @override
  State<DictionaryCommunitySection> createState() =>
      _DictionaryCommunitySectionState();
}

class _DictionaryCommunitySectionState
    extends State<DictionaryCommunitySection> {
  bool _expanded = false;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  String _scopeFilter = 'all'; // 'all' | 'general' | '<meaningId>'
  List<DictionaryCommunityPost> _posts = const [];
  bool _hasMore = false;
  Object? _cursor;
  Map<String, DictionaryMemberActivityItem> _myActivityByKey = const {};
  final Map<String, List<DictionaryCommunityReply>> _repliesByPostId = {};
  final Map<String, bool> _repliesHasMoreByPostId = {};
  final Map<String, Object?> _repliesCursorByPostId = {};
  final Map<String, String> _replyErrorByPostId = {};
  final Set<String> _loadingReplies = {};
  final Set<String> _loadingMoreReplies = {};
  final Set<String> _expandedReplies = {};
  final Map<String, TextEditingController> _replyControllers = {};
  final Map<String, String> _pendingReplyOpIds = {};
  final Map<String, int> _replyReqGen = {};
  StreamSubscription<int>? _invalidationSub;
  int _postsRequestGen = 0;
  int _activityGen = 0;
  int _watchedPostLimit = 30;
  String? _loadedEntryId;
  String? _loadedUid;

  @override
  void initState() {
    super.initState();
    _loadedEntryId = widget.entry.id;
    _subscribeInvalidation();
    _reloadCountAndActivity();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final identity = DictionaryContributorIdentity.watch(context);
    final uid = identity.uid;
    if (_loadedUid != uid) {
      final switched = _loadedUid != null;
      _loadedUid = uid;
      _activityGen += 1;
      _myActivityByKey = const {};
      _pendingReplyOpIds.clear();
      if (switched) {
        for (final c in _replyControllers.values) {
          c.clear();
        }
      }
      _loadActivity(uid);
    }
  }

  @override
  void didUpdateWidget(covariant DictionaryCommunitySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id ||
        oldWidget.group?.groupId != widget.group?.groupId ||
        oldWidget.communityStore != widget.communityStore) {
      _loadedEntryId = widget.entry.id;
      _scopeFilter = 'all';
      _watchedPostLimit = 30;
      _repliesByPostId.clear();
      _repliesHasMoreByPostId.clear();
      _repliesCursorByPostId.clear();
      _replyErrorByPostId.clear();
      _loadingReplies.clear();
      _expandedReplies.clear();
      _subscribeInvalidation();
      _reloadCountAndActivity();
    } else if (!oldWidget.config.enabled && widget.config.enabled) {
      _reloadCountAndActivity(
        refreshExpandedReplies: true,
        preserveDepth: true,
      );
    }
  }

  @override
  void dispose() {
    _invalidationSub?.cancel();
    for (final c in _replyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _subscribeInvalidation() {
    _invalidationSub?.cancel();
    final scope = _queryScope();
    _invalidationSub = widget.communityStore
        .watchPostsInvalidation(
          meaningIds: scope.meaningIds,
          groupId: scope.groupId,
          watchLimit: _watchedPostLimit,
        )
        .listen((_) {
          if (!mounted) return;
          _reloadCountAndActivity(
            refreshExpandedReplies: true,
            preserveDepth: true,
          );
        });
  }

  Future<void> _loadActivity(
    String uid, [
    List<DictionaryCommunityPost>? posts,
    List<DictionaryCommunityReply>? replies,
  ]) async {
    final reqGen = _activityGen;
    if (uid.isEmpty) {
      if (mounted && _loadedUid == uid && reqGen == _activityGen) {
        setState(() => _myActivityByKey = const {});
      }
      return;
    }
    try {
      final targetPosts = posts ?? _posts;
      final keys = <String>[
        for (final p in targetPosts) ...[
          'post_${p.postId}',
          'vote_post_${p.postId}',
        ],
        if (replies != null)
          for (final r in replies)
            if (r.postId.isNotEmpty)
              DictionaryMemberActivityItem.replyActivityKey(
                r.postId,
                r.replyId,
              )
        else
          for (final entry in _repliesByPostId.entries)
            for (final r in entry.value)
              DictionaryMemberActivityItem.replyActivityKey(
                r.postId.isNotEmpty ? r.postId : entry.key,
                r.replyId,
              ),
      ];
      if (keys.isEmpty) return;
      final map = await widget.communityStore.loadMyActivityByKeys(uid, keys);
      final currentUid = mounted
          ? DictionaryContributorIdentity.read(context).uid
          : '';
      if (!mounted ||
          reqGen != _activityGen ||
          _loadedUid != uid ||
          currentUid != uid) {
        return;
      }
      setState(() {
        _myActivityByKey = {..._myActivityByKey, ...map};
      });
    } catch (_) {
      // Optional activity lookup fails quietly.
    }
  }

  ({List<String> meaningIds, String? groupId}) _queryScope() {
    final group = widget.group;
    if (group == null || widget.groupSenses.length <= 1) {
      return (meaningIds: [widget.entry.id], groupId: null);
    }
    if (_scopeFilter == 'general') {
      return (meaningIds: const [], groupId: group.groupId);
    }
    if (_scopeFilter == 'all') {
      return (
        meaningIds: [for (final s in widget.groupSenses) s.entry.id],
        groupId: group.groupId,
      );
    }
    return (meaningIds: [_scopeFilter], groupId: null);
  }

  Future<void> _reloadCountAndActivity({
    bool refreshExpandedReplies = false,
    bool preserveDepth = false,
  }) async {
    final targetEntryId = widget.entry.id;
    final reqGen = ++_postsRequestGen;
    final desiredPageSize = preserveDepth ? math.max(6, _posts.length) : 6;
    _replyReqGen.clear();
    setState(() {
      _loading = true;
      _loadingMore = false;
      _loadingMoreReplies.clear();
      _error = null;
    });
    try {
      final scope = _queryScope();
      final page = await widget.communityStore.loadPosts(
        meaningIds: scope.meaningIds,
        groupId: scope.groupId,
        pageSize: desiredPageSize,
      );
      if (!mounted ||
          _loadedEntryId != targetEntryId ||
          reqGen != _postsRequestGen) {
        return;
      }
      final validIds = {for (final p in page.items) p.postId};
      setState(() {
        _loading = false;
        _posts = page.items;
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
        _expandedReplies.removeWhere((id) => !validIds.contains(id));
        _repliesByPostId.removeWhere((id, _) => !validIds.contains(id));
        _repliesHasMoreByPostId.removeWhere((id, _) => !validIds.contains(id));
        _repliesCursorByPostId.removeWhere((id, _) => !validIds.contains(id));
        _replyErrorByPostId.removeWhere((id, _) => !validIds.contains(id));
      });
      final uid = DictionaryContributorIdentity.read(context).uid;
      await _loadActivity(uid, page.items);
      if (refreshExpandedReplies && mounted) {
        for (final post in page.items) {
          if (_expandedReplies.contains(post.postId)) {
            await _loadReplies(post, preserveDepth: preserveDepth);
          }
        }
      }
    } catch (err) {
      if (!mounted ||
          _loadedEntryId != targetEntryId ||
          reqGen != _postsRequestGen) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Community notes are unavailable offline.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final reqGen = _postsRequestGen;
    setState(() => _loadingMore = true);
    try {
      final scope = _queryScope();
      final page = await widget.communityStore.loadPosts(
        meaningIds: scope.meaningIds,
        groupId: scope.groupId,
        pageSize: 6,
        cursor: _cursor,
      );
      if (!mounted || reqGen != _postsRequestGen) return;
      final existingIds = {for (final p in _posts) p.postId};
      final combined = [
        ..._posts,
        for (final p in page.items)
          if (!existingIds.contains(p.postId)) p,
      ];
      setState(() {
        _loadingMore = false;
        _posts = combined;
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
      });
      if (combined.length > _watchedPostLimit) {
        _watchedPostLimit = ((combined.length + 29) ~/ 30) * 30;
        _subscribeInvalidation();
      }
      final uid = DictionaryContributorIdentity.read(context).uid;
      await _loadActivity(uid, page.items);
    } catch (_) {
      if (!mounted || reqGen != _postsRequestGen) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _openCompose(
    CommunityComposeMode mode, {
    DictionaryCommunityPost? existingPost,
  }) async {
    DictionaryEntry? targetEntry = widget.entry;
    if (existingPost != null) {
      if (existingPost.meaningId != null) {
        for (final s in widget.groupSenses) {
          if (s.entry.id == existingPost.meaningId) {
            targetEntry = s.entry;
            break;
          }
        }
      }
    } else if (widget.groupSenses.isNotEmpty &&
        _scopeFilter != 'all' &&
        _scopeFilter != 'general') {
      for (final s in widget.groupSenses) {
        if (s.entry.id == _scopeFilter) {
          targetEntry = s.entry;
          break;
        }
      }
    }
    final targetScope = existingPost != null
        ? existingPost.targetScope
        : (widget.group != null &&
                  _scopeFilter == 'general' &&
                  mode != CommunityComposeMode.definition &&
                  mode != CommunityComposeMode.supersedeDefinition
              ? 'group'
              : 'meaning');
    final saved = await showAppGlassDialog<bool>(
      context: context,
      builder: (_) => DictionaryCommunityComposeDialog(
        communityStore: widget.communityStore,
        mode: mode,
        entry: targetEntry,
        groupId: existingPost?.groupId ?? widget.group?.groupId,
        targetScope: targetScope,
        existingPost: existingPost,
        onSendPrivately: widget.onOpenPrivateSuggestion,
      ),
    );
    if ((saved ?? false) && mounted) {
      setState(() => _expanded = true);
      await _reloadCountAndActivity();
      widget.onPrimaryChanged?.call();
    }
  }

  Future<void> _toggleHelpful(DictionaryCommunityPost post) async {
    final identity = DictionaryContributorIdentity.read(context);
    if (!identity.canContribute) {
      await showAppGlassDialog<void>(
        context: context,
        builder: (_) => AppGlassDialog(
          title: const Text('Sign in to vote'),
          content: DictionaryContributionAuthPrompt(
            identity: identity,
            contributionLabel: 'mark helpful Dictionary definitions',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    final voteKey = 'vote_post_${post.postId}';
    final currentlyHelpful =
        (_myActivityByKey[voteKey]?.active ?? false) &&
        _myActivityByKey[voteKey]?.invalidated != true;
    final nextHelpful = !currentlyHelpful;

    try {
      await widget.communityStore.setHelpful(
        postId: post.postId,
        helpful: nextHelpful,
        expectedContentRevision: nextHelpful ? post.contentRevision : null,
        displayName: identity.resolvedPublicDisplayName,
      );
      if (!mounted) return;
      await Future.wait([
        _reloadCountAndActivity(),
        _loadActivity(identity.uid),
      ]);
      widget.onPrimaryChanged?.call();
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString().replaceFirst('Bad state: ', ''))),
      );
    }
  }

  Future<void> _toggleReplies(DictionaryCommunityPost post) async {
    if (_expandedReplies.contains(post.postId)) {
      setState(() => _expandedReplies.remove(post.postId));
      return;
    }
    setState(() => _expandedReplies.add(post.postId));
    await _loadReplies(post);
  }

  Future<void> _loadReplies(
    DictionaryCommunityPost post, {
    bool preserveDepth = false,
  }) async {
    final postsGen = _postsRequestGen;
    final replyGen = (_replyReqGen[post.postId] ?? 0) + 1;
    _replyReqGen[post.postId] = replyGen;
    final existingCount = _repliesByPostId[post.postId]?.length ?? 0;
    final desiredPageSize = preserveDepth ? math.max(25, existingCount) : 25;
    setState(() {
      _loadingReplies.add(post.postId);
      _loadingMoreReplies.remove(post.postId);
      _replyErrorByPostId.remove(post.postId);
    });
    try {
      final page = await widget.communityStore.loadRepliesPage(
        post.postId,
        pageSize: desiredPageSize,
      );
      if (!mounted ||
          postsGen != _postsRequestGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      setState(() {
        _loadingReplies.remove(post.postId);
        _repliesByPostId[post.postId] = page.items;
        _repliesHasMoreByPostId[post.postId] = page.hasMore;
        _repliesCursorByPostId[post.postId] = page.nextCursor;
      });
      final uid = DictionaryContributorIdentity.read(context).uid;
      await _loadActivity(uid, const [], page.items);
    } catch (err) {
      if (!mounted ||
          postsGen != _postsRequestGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      setState(() {
        _loadingReplies.remove(post.postId);
        _replyErrorByPostId[post.postId] =
            'Could not load replies: ${err.toString().replaceFirst('Bad state: ', '')}';
      });
    }
  }

  Future<void> _loadMoreReplies(DictionaryCommunityPost post) async {
    if (_loadingMoreReplies.contains(post.postId) ||
        !(_repliesHasMoreByPostId[post.postId] ?? false)) {
      return;
    }
    final postsGen = _postsRequestGen;
    final replyGen = _replyReqGen[post.postId] ?? 0;
    setState(() {
      _loadingMoreReplies.add(post.postId);
      _replyErrorByPostId.remove(post.postId);
    });
    try {
      final page = await widget.communityStore.loadRepliesPage(
        post.postId,
        cursor: _repliesCursorByPostId[post.postId],
      );
      if (!mounted ||
          postsGen != _postsRequestGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      final existing = _repliesByPostId[post.postId] ?? const [];
      final seen = {for (final r in existing) r.replyId};
      setState(() {
        _loadingMoreReplies.remove(post.postId);
        _repliesByPostId[post.postId] = [
          ...existing,
          for (final r in page.items)
            if (!seen.contains(r.replyId)) r,
        ];
        _repliesHasMoreByPostId[post.postId] = page.hasMore;
        _repliesCursorByPostId[post.postId] = page.nextCursor;
      });
      final uid = DictionaryContributorIdentity.read(context).uid;
      await _loadActivity(uid, const [], page.items);
    } catch (err) {
      if (!mounted ||
          postsGen != _postsRequestGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      setState(() {
        _loadingMoreReplies.remove(post.postId);
        _replyErrorByPostId[post.postId] =
            'Could not load more replies: ${err.toString().replaceFirst('Bad state: ', '')}';
      });
    }
  }

  Future<void> _withdrawReply(
    DictionaryCommunityPost post,
    DictionaryCommunityReply reply,
  ) async {
    try {
      await widget.communityStore.withdrawReply(
        postId: post.postId,
        replyId: reply.replyId,
      );
      if (!mounted) return;
      await _loadReplies(post);
      await _reloadCountAndActivity();
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString().replaceFirst('Bad state: ', ''))),
      );
    }
  }

  Future<void> _submitReply(DictionaryCommunityPost post) async {
    final identity = DictionaryContributorIdentity.read(context);
    if (!identity.canContribute) {
      await showAppGlassDialog<void>(
        context: context,
        builder: (_) => AppGlassDialog(
          title: const Text('Sign in to reply'),
          content: DictionaryContributionAuthPrompt(
            identity: identity,
            contributionLabel: 'reply to Dictionary discussions',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    final controller = _replyControllers.putIfAbsent(
      post.postId,
      TextEditingController.new,
    );
    final body = controller.text.trim();
    if (body.isEmpty) return;

    final submitUid = identity.uid;
    final submittedBody = body;
    final opId = _pendingReplyOpIds.putIfAbsent(
      post.postId,
      () => newCommunityOperationId('rep'),
    );
    try {
      await widget.communityStore.createReply(
        operationId: opId,
        postId: post.postId,
        body: body,
        displayName: identity.resolvedPublicDisplayName,
      );
      if (!mounted) return;
      final currentUid = DictionaryContributorIdentity.read(context).uid;
      final sameOwner = _loadedUid == submitUid && currentUid == submitUid;
      if (sameOwner &&
          _pendingReplyOpIds[post.postId] == opId &&
          controller.text.trim() == submittedBody) {
        _pendingReplyOpIds.remove(post.postId);
        controller.clear();
      }
      if (!sameOwner) return;
      final postsGen = _postsRequestGen;
      final replyGen = (_replyReqGen[post.postId] ?? 0) + 1;
      _replyReqGen[post.postId] = replyGen;
      final existingCount = _repliesByPostId[post.postId]?.length ?? 0;
      final page = await widget.communityStore.loadRepliesPage(
        post.postId,
        pageSize: math.max(25, existingCount),
      );
      if (!mounted ||
          postsGen != _postsRequestGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0) ||
          _loadedUid != submitUid ||
          DictionaryContributorIdentity.read(context).uid != submitUid) {
        return;
      }
      setState(() {
        _loadingMoreReplies.remove(post.postId);
        _repliesByPostId[post.postId] = page.items;
        _repliesHasMoreByPostId[post.postId] = page.hasMore;
        _repliesCursorByPostId[post.postId] = page.nextCursor;
      });
      await _reloadCountAndActivity(preserveDepth: true);
      await _loadActivity(submitUid, const [], page.items);
    } catch (err) {
      if (!mounted ||
          _loadedUid != submitUid ||
          DictionaryContributorIdentity.read(context).uid != submitUid) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString().replaceFirst('Bad state: ', ''))),
      );
    }
  }

  Future<void> _openReport({
    required String targetType,
    required String targetId,
    String? postId,
  }) async {
    final sent = await showAppGlassDialog<bool>(
      context: context,
      builder: (_) => DictionaryCommunityReportDialog(
        communityStore: widget.communityStore,
        targetType: targetType,
        targetId: targetId,
        postId: postId,
      ),
    );
    if ((sent ?? false) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report sent privately to HRC moderators.'),
        ),
      );
    }
  }

  String _senseBadgeForPost(DictionaryCommunityPost post) {
    if (post.targetScope == 'group') return 'General';
    for (final s in widget.groupSenses) {
      if (s.entry.id == post.meaningId) {
        return '${s.spec.order}. ${s.spec.label}';
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final isDark = theme.brightness == Brightness.dark;
    final enabled = widget.config.enabled;

    final countLabel = _loading
        ? 'Loading…'
        : _posts.isEmpty
        ? 'No community posts yet'
        : '${_posts.length}${_hasMore ? '+' : ''} community '
              '${_posts.length == 1 ? 'contribution' : 'contributions'}';

    return DecoratedBox(
      key: const Key('dictionaryCommunitySection'),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withValues(
          alpha: isDark ? 0.24 : 0.45,
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const Key('dictionaryCommunityCollapseToggle'),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              onTap: () {
                final next = !_expanded;
                setState(() => _expanded = next);
                if (next) {
                  _reloadCountAndActivity(refreshExpandedReplies: true);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Icon(Icons.forum_outlined, size: 18),
                        Text(
                          'Community',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '· $countLabel',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondary,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (enabled)
                          TextButton.icon(
                            key: const Key('communityQuickAddDefinitionButton'),
                            onPressed: () =>
                                _openCompose(CommunityComposeMode.definition),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Add definition'),
                          ),
                        Icon(
                          _expanded ? Icons.expand_less : Icons.expand_more,
                          size: 20,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              const Divider(height: 16),
              if (!enabled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Community posting opens soon. You can still send '
                    'private suggestions below.',
                    key: const Key('communityDisabledNotice'),
                    style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                  ),
                ),
              if (widget.group != null && widget.groupSenses.length > 1) ...[
                Wrap(
                  key: const Key('communityGroupScopeChips'),
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _scopeFilter == 'all',
                      onSelected: (_) {
                        setState(() => _scopeFilter = 'all');
                        _subscribeInvalidation();
                        _reloadCountAndActivity();
                      },
                    ),
                    for (final s in widget.groupSenses)
                      ChoiceChip(
                        key: Key('communityScopeChip_${s.spec.entryId}'),
                        label: Text('${s.spec.order}. ${s.spec.label}'),
                        selected: _scopeFilter == s.spec.entryId,
                        onSelected: (_) {
                          setState(() => _scopeFilter = s.spec.entryId);
                          _subscribeInvalidation();
                          _reloadCountAndActivity();
                        },
                      ),
                    ChoiceChip(
                      key: const Key('communityScopeChip_general'),
                      label: const Text('General'),
                      selected: _scopeFilter == 'general',
                      onSelected: (_) {
                        setState(() => _scopeFilter = 'general');
                        _subscribeInvalidation();
                        _reloadCountAndActivity();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (enabled) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('communityAddDefinitionButton'),
                      onPressed: () =>
                          _openCompose(CommunityComposeMode.definition),
                      icon: const Icon(Icons.menu_book_outlined, size: 16),
                      label: const Text('Add definition'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('communitySuggestMeaningButton'),
                      onPressed: () => _openCompose(
                        CommunityComposeMode.additionalMeaning,
                      ),
                      icon: const Icon(Icons.alt_route_outlined, size: 16),
                      label: const Text('Suggest another meaning'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('communityAddNoteButton'),
                      onPressed: () => _openCompose(CommunityComposeMode.note),
                      icon: const Icon(
                        Icons.chat_bubble_outline,
                        size: 16,
                      ),
                      label: const Text('Add note / question'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                )
              else if (_posts.isEmpty && !_loading)
                Text(
                  'Be the first to share a plain-language definition or barn example.',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    for (final post in _posts) _buildPostCard(post),
                  ],
                ),
              if (_hasMore)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      key: const Key('communityLoadMoreButton'),
                      onPressed: _loadingMore ? null : _loadMore,
                      child: Text(
                        _loadingMore ? 'Loading…' : 'Load more',
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPostCard(DictionaryCommunityPost post) {
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final isOwn =
        _myActivityByKey['post_${post.postId}']?.role == 'author';
    final voteItem = _myActivityByKey['vote_post_${post.postId}'];
    final votedHelpful =
        (voteItem?.active ?? false) && voteItem?.invalidated != true;
    final senseLabel = _senseBadgeForPost(post);
    final kindLabel = switch (post.kind) {
      'definition' => 'Alternative definition',
      'additional_meaning' => 'Additional meaning',
      'new_term' => 'New term idea',
      _ => 'Barn note / question',
    };
    final repliesOpen = _expandedReplies.contains(post.postId);
    final replies = _repliesByPostId[post.postId] ?? const [];
    final replyController = _replyControllers.putIfAbsent(
      post.postId,
      TextEditingController.new,
    );

    return DecoratedBox(
      key: Key('communityPostCard_${post.postId}'),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  post.authorDisplayName,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                AppStatusBadge(label: kindLabel, tone: AppStatusTone.info),
                if (senseLabel.isNotEmpty)
                  AppStatusBadge(label: senseLabel),
                if (post.contentLocked)
                  const AppStatusBadge(
                    key: Key('communityPostLockedBadge'),
                    label: 'Locked after votes',
                    tone: AppStatusTone.warning,
                  ),
              ],
            ),
            if (post.definition.isNotEmpty)
              Text(post.definition, style: theme.textTheme.bodyMedium),
            if (post.explanation.isNotEmpty)
              Text(
                post.explanation,
                style: theme.textTheme.bodySmall?.copyWith(color: secondary),
              ),
            if (post.body.isNotEmpty)
              Text(post.body, style: theme.textTheme.bodyMedium),
            if (post.examples.isNotEmpty)
              Text(
                'Example: ${post.examples.join(' · ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!isOwn && widget.config.enabled)
                  TextButton.icon(
                    key: Key('communityHelpfulBtn_${post.postId}'),
                    onPressed: () => _toggleHelpful(post),
                    icon: Icon(
                      votedHelpful
                          ? Icons.thumb_up
                          : Icons.thumb_up_outlined,
                      size: 16,
                    ),
                    label: Text('Helpful (${post.helpfulCount})'),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '${post.helpfulCount} Helpful',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
                TextButton.icon(
                  key: Key('communityRepliesBtn_${post.postId}'),
                  onPressed: () => _toggleReplies(post),
                  icon: const Icon(Icons.reply_outlined, size: 16),
                  label: Text(
                    post.replyCount == 1
                        ? '1 reply'
                        : '${post.replyCount} replies',
                  ),
                ),
                if (isOwn &&
                    widget.config.enabled &&
                    !post.contentLocked &&
                    post.reviewStatus != 'incorporated' &&
                    post.incorporatedRevision == null)
                  TextButton(
                    key: Key('communityEditBtn_${post.postId}'),
                    onPressed: () => _openCompose(
                      CommunityComposeMode.editPost,
                      existingPost: post,
                    ),
                    child: const Text('Edit'),
                  ),
                if (isOwn &&
                    widget.config.enabled &&
                    post.isDefinition &&
                    post.contentLocked)
                  TextButton(
                    key: Key('communitySupersedeBtn_${post.postId}'),
                    onPressed: () => _openCompose(
                      CommunityComposeMode.supersedeDefinition,
                      existingPost: post,
                    ),
                    child: const Text('Submit replacement'),
                  ),
                if (isOwn)
                  TextButton(
                    key: Key('communityWithdrawBtn_${post.postId}'),
                    onPressed: () async {
                      await widget.communityStore.withdrawPost(post.postId);
                      if (!mounted) return;
                      final uid =
                          DictionaryContributorIdentity.read(
                            context,
                          ).uid;
                      await Future.wait([
                        _reloadCountAndActivity(),
                        _loadActivity(uid),
                      ]);
                      widget.onPrimaryChanged?.call();
                    },
                    child: const Text('Withdraw'),
                  ),
                if (!isOwn)
                  TextButton.icon(
                    key: Key('communityReportPostBtn_${post.postId}'),
                    onPressed: () => _openReport(
                      targetType: 'post',
                      targetId: post.postId,
                    ),
                    icon: const Icon(Icons.flag_outlined, size: 15),
                    label: const Text('Report'),
                  ),
              ],
            ),
            if (repliesOpen)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    if (_loadingReplies.contains(post.postId))
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    if (_replyErrorByPostId[post.postId] != null)
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _replyErrorByPostId[post.postId]!,
                            key: Key('communityReplyError_${post.postId}'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                          TextButton(
                            key: Key('communityRetryRepliesBtn_${post.postId}'),
                            onPressed: () => _loadReplies(post),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    for (final reply in replies)
                      Container(
                        key: Key('communityReply_${reply.replyId}'),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  reply.authorDisplayName,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                // Replies NEVER have a Helpful button in V1.
                                if (_myActivityByKey[
                                            DictionaryMemberActivityItem
                                                .replyActivityKey(
                                              post.postId,
                                              reply.replyId,
                                            )]
                                        ?.role ==
                                    'author')
                                  TextButton(
                                    key: Key(
                                      'communityWithdrawReplyBtn_${reply.replyId}',
                                    ),
                                    onPressed: () => _withdrawReply(post, reply),
                                    child: const Text('Withdraw'),
                                  )
                                else
                                  TextButton.icon(
                                    key: Key(
                                      'communityReportReplyBtn_${reply.replyId}',
                                    ),
                                    onPressed: () => _openReport(
                                      targetType: 'reply',
                                      targetId: reply.replyId,
                                      postId: post.postId,
                                    ),
                                    icon: const Icon(
                                      Icons.flag_outlined,
                                      size: 14,
                                    ),
                                    label: const Text('Report'),
                                  ),
                              ],
                            ),
                            Text(
                              reply.body,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    if (_repliesHasMoreByPostId[post.postId] ?? false)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          key: Key('communityLoadMoreRepliesBtn_${post.postId}'),
                          onPressed: _loadingMoreReplies.contains(post.postId)
                              ? null
                              : () => _loadMoreReplies(post),
                          child: Text(
                            _loadingMoreReplies.contains(post.postId)
                                ? 'Loading replies…'
                                : 'Load more replies',
                          ),
                        ),
                      ),
                    if (widget.config.enabled)
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 280,
                            child: TextField(
                              key: Key('communityReplyInput_${post.postId}'),
                              controller: replyController,
                              maxLength: 2000,
                              onChanged: (_) =>
                                  _pendingReplyOpIds.remove(post.postId),
                              decoration: const InputDecoration(
                                isDense: true,
                                labelText: 'Write a reply',
                              ),
                            ),
                          ),
                          FilledButton.tonal(
                            key: Key('communityReplySubmit_${post.postId}'),
                            onPressed: () => _submitReply(post),
                            child: const Text('Reply'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
