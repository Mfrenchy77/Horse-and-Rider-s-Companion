// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_compose_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_report_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Public discovery, voting, and discussion board for community-proposed
/// missing Dictionary terms (`targetScope: 'new_term'`).
class DictionaryTermRequestsDialog extends StatefulWidget {
  const DictionaryTermRequestsDialog({
    super.key,
    required this.communityStore,
    required this.config,
    this.initialQuery = '',
    this.onSendPrivately,
  });

  final DictionaryCommunityStore communityStore;
  final DictionaryCommunityConfig config;
  final String initialQuery;
  final VoidCallback? onSendPrivately;

  @override
  State<DictionaryTermRequestsDialog> createState() =>
      _DictionaryTermRequestsDialogState();
}

class _DictionaryTermRequestsDialogState
    extends State<DictionaryTermRequestsDialog> {
  late final TextEditingController _filter = TextEditingController(
    text: widget.initialQuery,
  );
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<DictionaryCommunityPost> _posts = const [];
  bool _hasMore = false;
  Object? _cursor;
  Map<String, DictionaryMemberActivityItem> _activity = const {};
  final Map<String, List<DictionaryCommunityReply>> _repliesByPost = {};
  final Map<String, bool> _repliesHasMore = {};
  final Map<String, Object?> _repliesCursor = {};
  final Map<String, String> _replyErrorByPost = {};
  final Set<String> _loadingReplies = {};
  final Set<String> _loadingMoreReplies = {};
  final Set<String> _expandedReplies = {};
  final Map<String, TextEditingController> _replyControllers = {};
  final Map<String, String> _pendingReplyOps = {};
  final Map<String, int> _replyReqGen = {};
  StreamSubscription<int>? _invalidationSub;
  StreamSubscription<DictionaryCommunityConfig>? _configSub;
  late DictionaryCommunityConfig _config = widget.config;
  int _watchedPostLimit = 30;
  int _loadGen = 0;
  int _activityGen = 0;
  String? _loadedUid;

  @override
  void initState() {
    super.initState();
    _configSub = widget.communityStore.watchConfig().listen((cfg) {
      if (!mounted) return;
      final reenabled = !_config.enabled && cfg.enabled;
      setState(() => _config = cfg);
      if (reenabled) {
        _load(refreshExpandedReplies: true, preserveDepth: true);
      }
    });
    _subscribeInvalidation();
    _load();
  }

  void _subscribeInvalidation() {
    _invalidationSub?.cancel();
    _invalidationSub = widget.communityStore
        .watchPostsInvalidation(
          targetScope: 'new_term',
          watchLimit: _watchedPostLimit,
        )
        .listen((_) {
          if (!mounted) return;
          _load(refreshExpandedReplies: true, preserveDepth: true);
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uid = DictionaryContributorIdentity.watch(context).uid;
    if (_loadedUid != uid) {
      final switched = _loadedUid != null;
      _loadedUid = uid;
      _activityGen += 1;
      _activity = const {};
      _pendingReplyOps.clear();
      if (switched) {
        for (final c in _replyControllers.values) {
          c.clear();
        }
      }
      _loadActivity(_posts);
    }
  }

  @override
  void dispose() {
    _configSub?.cancel();
    _invalidationSub?.cancel();
    _filter.dispose();
    for (final c in _replyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadActivity(
    List<DictionaryCommunityPost> posts, [
    List<DictionaryCommunityReply> replies = const [],
  ]) async {
    final uid = DictionaryContributorIdentity.read(context).uid;
    final reqGen = _activityGen;
    if (uid.isEmpty) {
      if (mounted && _loadedUid == uid && reqGen == _activityGen) {
        setState(() => _activity = const {});
      }
      return;
    }
    if (posts.isEmpty && replies.isEmpty) return;
    try {
      final keys = <String>[
        for (final p in posts) ...['post_${p.postId}', 'vote_post_${p.postId}'],
        if (replies.isNotEmpty)
          for (final r in replies)
            if (r.postId.isNotEmpty)
              DictionaryMemberActivityItem.replyActivityKey(
                r.postId,
                r.replyId,
              )
        else
          for (final entry in _repliesByPost.entries)
            for (final r in entry.value)
              DictionaryMemberActivityItem.replyActivityKey(
                r.postId.isNotEmpty ? r.postId : entry.key,
                r.replyId,
              ),
      ];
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
      setState(() => _activity = {..._activity, ...map});
    } catch (_) {}
  }

  Future<void> _load({
    bool refreshExpandedReplies = false,
    bool preserveDepth = false,
  }) async {
    final reqGen = ++_loadGen;
    final desiredPageSize = preserveDepth ? math.max(10, _posts.length) : 10;
    _replyReqGen.clear();
    setState(() {
      _loading = true;
      _loadingMore = false;
      _loadingMoreReplies.clear();
      _error = null;
    });
    try {
      final page = await widget.communityStore.loadPosts(
        targetScope: 'new_term',
        pageSize: desiredPageSize,
      );
      if (!mounted || reqGen != _loadGen) return;
      final validIds = {for (final p in page.items) p.postId};
      setState(() {
        _loading = false;
        _posts = page.items;
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
        _expandedReplies.removeWhere((id) => !validIds.contains(id));
        _repliesByPost.removeWhere((id, _) => !validIds.contains(id));
        _repliesHasMore.removeWhere((id, _) => !validIds.contains(id));
        _repliesCursor.removeWhere((id, _) => !validIds.contains(id));
        _replyErrorByPost.removeWhere((id, _) => !validIds.contains(id));
      });
      await _loadActivity(page.items);
      if (refreshExpandedReplies && mounted) {
        for (final post in page.items) {
          if (_expandedReplies.contains(post.postId)) {
            await _loadReplies(post, preserveDepth: preserveDepth);
          }
        }
      }
    } catch (_) {
      if (!mounted || reqGen != _loadGen) return;
      setState(() {
        _loading = false;
        _error = 'Community term requests are unavailable offline.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final reqGen = _loadGen;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.communityStore.loadPosts(
        targetScope: 'new_term',
        cursor: _cursor,
      );
      if (!mounted || reqGen != _loadGen) return;
      final seen = {for (final p in _posts) p.postId};
      final combined = [
        ..._posts,
        for (final p in page.items)
          if (!seen.contains(p.postId)) p,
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
      await _loadActivity(page.items);
    } catch (_) {
      if (!mounted || reqGen != _loadGen) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _openSuggest({DictionaryCommunityPost? existingPost}) async {
    final saved = await showAppGlassDialog<bool>(
      context: context,
      builder: (_) => DictionaryCommunityComposeDialog(
        communityStore: widget.communityStore,
        mode: existingPost != null
            ? CommunityComposeMode.editPost
            : CommunityComposeMode.newTerm,
        targetScope: 'new_term',
        existingPost: existingPost,
        initialProposedTerm:
            existingPost == null ? _filter.text.trim() : null,
        onSendPrivately: widget.onSendPrivately,
      ),
    );
    if ((saved ?? false) && mounted) {
      await _load();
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
            contributionLabel: 'vote on missing Dictionary term requests',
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
    final voteItem = _activity['vote_post_${post.postId}'];
    final currentlyHelpful =
        (voteItem?.active ?? false) && voteItem?.invalidated != true;
    final nextHelpful = !currentlyHelpful;
    try {
      await widget.communityStore.setHelpful(
        postId: post.postId,
        helpful: nextHelpful,
        expectedContentRevision: nextHelpful ? post.contentRevision : null,
        displayName: identity.resolvedPublicDisplayName,
      );
      if (!mounted) return;
      await _load();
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
    final reqGen = _loadGen;
    final replyGen = (_replyReqGen[post.postId] ?? 0) + 1;
    _replyReqGen[post.postId] = replyGen;
    final existingCount = _repliesByPost[post.postId]?.length ?? 0;
    final desiredPageSize = preserveDepth ? math.max(25, existingCount) : 25;
    setState(() {
      _loadingReplies.add(post.postId);
      _loadingMoreReplies.remove(post.postId);
      _replyErrorByPost.remove(post.postId);
    });
    try {
      final page = await widget.communityStore.loadRepliesPage(
        post.postId,
        pageSize: desiredPageSize,
      );
      if (!mounted ||
          reqGen != _loadGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      setState(() {
        _loadingReplies.remove(post.postId);
        _repliesByPost[post.postId] = page.items;
        _repliesHasMore[post.postId] = page.hasMore;
        _repliesCursor[post.postId] = page.nextCursor;
      });
      await _loadActivity(const [], page.items);
    } catch (err) {
      if (!mounted ||
          reqGen != _loadGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      setState(() {
        _loadingReplies.remove(post.postId);
        _replyErrorByPost[post.postId] =
            'Could not load replies: ${err.toString().replaceFirst('Bad state: ', '')}';
      });
    }
  }

  Future<void> _loadMoreReplies(DictionaryCommunityPost post) async {
    if (_loadingMoreReplies.contains(post.postId) ||
        !(_repliesHasMore[post.postId] ?? false)) {
      return;
    }
    final reqGen = _loadGen;
    final replyGen = _replyReqGen[post.postId] ?? 0;
    setState(() {
      _loadingMoreReplies.add(post.postId);
      _replyErrorByPost.remove(post.postId);
    });
    try {
      final page = await widget.communityStore.loadRepliesPage(
        post.postId,
        cursor: _repliesCursor[post.postId],
      );
      if (!mounted ||
          reqGen != _loadGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      final existing = _repliesByPost[post.postId] ?? const [];
      final seen = {for (final r in existing) r.replyId};
      setState(() {
        _loadingMoreReplies.remove(post.postId);
        _repliesByPost[post.postId] = [
          ...existing,
          for (final r in page.items)
            if (!seen.contains(r.replyId)) r,
        ];
        _repliesHasMore[post.postId] = page.hasMore;
        _repliesCursor[post.postId] = page.nextCursor;
      });
      await _loadActivity(const [], page.items);
    } catch (err) {
      if (!mounted ||
          reqGen != _loadGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0)) {
        return;
      }
      setState(() {
        _loadingMoreReplies.remove(post.postId);
        _replyErrorByPost[post.postId] =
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
      await _load();
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString().replaceFirst('Bad state: ', ''))),
      );
    }
  }

  Future<void> _submitReply(DictionaryCommunityPost post) async {
    final identity = DictionaryContributorIdentity.read(context);
    if (!identity.canContribute) return;
    final ctrl = _replyControllers.putIfAbsent(
      post.postId,
      TextEditingController.new,
    );
    final body = ctrl.text.trim();
    if (body.isEmpty) return;
    final submitUid = identity.uid;
    final submittedBody = body;
    final opId = _pendingReplyOps.putIfAbsent(
      post.postId,
      () => newCommunityOperationId('reqrep'),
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
          _pendingReplyOps[post.postId] == opId &&
          ctrl.text.trim() == submittedBody) {
        _pendingReplyOps.remove(post.postId);
        ctrl.clear();
      }
      if (!sameOwner) return;
      final reqGen = _loadGen;
      final replyGen = (_replyReqGen[post.postId] ?? 0) + 1;
      _replyReqGen[post.postId] = replyGen;
      final existingCount = _repliesByPost[post.postId]?.length ?? 0;
      final page = await widget.communityStore.loadRepliesPage(
        post.postId,
        pageSize: math.max(25, existingCount),
      );
      if (!mounted ||
          reqGen != _loadGen ||
          replyGen != (_replyReqGen[post.postId] ?? 0) ||
          _loadedUid != submitUid ||
          DictionaryContributorIdentity.read(context).uid != submitUid) {
        return;
      }
      setState(() {
        _loadingMoreReplies.remove(post.postId);
        _repliesByPost[post.postId] = page.items;
        _repliesHasMore[post.postId] = page.hasMore;
        _repliesCursor[post.postId] = page.nextCursor;
      });
      await _load(preserveDepth: true);
      await _loadActivity(const [], page.items);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final query = _filter.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _posts
        : _posts.where((p) {
            final term = (p.proposedTerm ?? '').toLowerCase();
            final def = p.definition.toLowerCase();
            final exp = p.explanation.toLowerCase();
            return term.contains(query) ||
                def.contains(query) ||
                exp.contains(query);
          }).toList();

    return AppGlassDialog(
      maxWidth: 680,
      title: const Text('Community Term Requests'),
      content: Column(
        key: const Key('dictionaryTermRequestsDialog'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Vote Helpful or add notes on words members want added to the '
            'Equestrian Dictionary.',
            style: theme.textTheme.bodySmall?.copyWith(color: secondary),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  key: const Key('termRequestsSearchField'),
                  controller: _filter,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Filter requested words',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _filter.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () => setState(_filter.clear),
                            icon: const Icon(Icons.clear, size: 16),
                          ),
                  ),
                ),
              ),
              if (_config.enabled)
                FilledButton.tonalIcon(
                  key: const Key('termRequestsSuggestButton'),
                  onPressed: _openSuggest,
                  icon: const Icon(Icons.add_comment_outlined, size: 18),
                  label: const Text('Suggest a Missing Term'),
                ),
            ],
          ),
          if (!_config.enabled)
            Text(
              'Public posting is paused. You can still browse, report '
              'existing requests, or send private suggestions to HRC.',
              key: const Key('termRequestsPausedNotice'),
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_error != null)
            AppEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Term requests unavailable',
              description: _error!,
              actionLabel: 'Retry',
              onAction: _load,
            )
          else if (filtered.isEmpty)
            AppEmptyState(
              icon: Icons.forum_outlined,
              title: query.isEmpty
                  ? 'No missing-term requests yet'
                  : 'No requests match "$query"',
              description:
                  'Ask the community for a word or submit a missing Dictionary term.',
            )
          else
            for (final post in filtered) _buildPostCard(post, theme, secondary),
          if (_hasMore)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('termRequestsLoadMoreButton'),
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Loading…' : 'Load more'),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildPostCard(
    DictionaryCommunityPost post,
    ThemeData theme,
    Color secondary,
  ) {
    final isOwn = _activity['post_${post.postId}']?.role == 'author';
    final voteItem = _activity['vote_post_${post.postId}'];
    final voted =
        (voteItem?.active ?? false) && voteItem?.invalidated != true;
    final repliesOpen = _expandedReplies.contains(post.postId);
    final replies = _repliesByPost[post.postId] ?? const [];
    final replyCtrl = _replyControllers.putIfAbsent(
      post.postId,
      TextEditingController.new,
    );

    return AppSurfaceCard(
      key: Key('termReqCard_${post.postId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                post.proposedTerm ?? 'Requested term',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'by ${post.authorDisplayName}',
                style: theme.textTheme.labelSmall?.copyWith(color: secondary),
              ),
            ],
          ),
          if (post.definition.isNotEmpty) Text(post.definition),
          if (post.explanation.isNotEmpty)
            Text(
              post.explanation,
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!isOwn && _config.enabled)
                TextButton.icon(
                  key: Key('termReqHelpfulBtn_${post.postId}'),
                  onPressed: () => _toggleHelpful(post),
                  icon: Icon(
                    voted ? Icons.thumb_up : Icons.thumb_up_outlined,
                    size: 16,
                  ),
                  label: Text('Helpful (${post.helpfulCount})'),
                )
              else
                Text(
                  '${post.helpfulCount} Helpful',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: secondary,
                  ),
                ),
              TextButton.icon(
                key: Key('termReqRepliesBtn_${post.postId}'),
                onPressed: () => _toggleReplies(post),
                icon: const Icon(Icons.reply_outlined, size: 16),
                label: Text('${post.replyCount} replies'),
              ),
              if (isOwn &&
                  _config.enabled &&
                  !post.contentLocked &&
                  post.reviewStatus != 'incorporated' &&
                  post.incorporatedRevision == null)
                TextButton(
                  key: Key('termReqEditBtn_${post.postId}'),
                  onPressed: () => _openSuggest(existingPost: post),
                  child: const Text('Edit'),
                ),
              if (isOwn)
                TextButton(
                  key: Key('termReqWithdrawBtn_${post.postId}'),
                  onPressed: () async {
                    await widget.communityStore.withdrawPost(post.postId);
                    if (mounted) await _load();
                  },
                  child: const Text('Withdraw'),
                ),
              if (!isOwn)
                TextButton.icon(
                  key: Key('termReqReportBtn_${post.postId}'),
                  onPressed: () => _openReport(
                    targetType: 'post',
                    targetId: post.postId,
                  ),
                  icon: const Icon(Icons.flag_outlined, size: 15),
                  label: const Text('Report'),
                ),
            ],
          ),
          if (repliesOpen) ...[
            const Divider(height: 12),
            if (_loadingReplies.contains(post.postId))
              const LinearProgressIndicator(minHeight: 2),
            if (_replyErrorByPost[post.postId] != null)
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _replyErrorByPost[post.postId]!,
                    key: Key('termReqReplyError_${post.postId}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  TextButton(
                    key: Key('termReqRetryRepliesBtn_${post.postId}'),
                    onPressed: () => _loadReplies(post),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            for (final reply in replies)
              Padding(
                padding: const EdgeInsets.only(left: 10, bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          reply.authorDisplayName,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_activity[DictionaryMemberActivityItem
                                        .replyActivityKey(
                                  post.postId,
                                  reply.replyId,
                                )]
                                ?.role ==
                            'author')
                          TextButton(
                            key: Key('termReqWithdrawReplyBtn_${reply.replyId}'),
                            onPressed: () => _withdrawReply(post, reply),
                            child: const Text('Withdraw'),
                          )
                        else
                          TextButton(
                            key: Key('termReqReportReplyBtn_${reply.replyId}'),
                            onPressed: () => _openReport(
                              targetType: 'reply',
                              targetId: reply.replyId,
                              postId: post.postId,
                            ),
                            child: const Text('Report'),
                          ),
                      ],
                    ),
                    Text(reply.body, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            if (_repliesHasMore[post.postId] ?? false)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('termReqLoadMoreRepliesBtn_${post.postId}'),
                  onPressed: () => _loadMoreReplies(post),
                  child: const Text('Load more replies'),
                ),
              ),
            if (_config.enabled)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      key: Key('termReqReplyInput_${post.postId}'),
                      controller: replyCtrl,
                      maxLength: 2000,
                      onChanged: (_) => _pendingReplyOps.remove(post.postId),
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Reply to this request',
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    key: Key('termReqReplySubmit_${post.postId}'),
                    onPressed: () => _submitReply(post),
                    child: const Text('Reply'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
