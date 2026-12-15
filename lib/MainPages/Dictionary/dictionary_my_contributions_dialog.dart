// ignore_for_file: lines_longer_than_80_chars

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Shows the signed-in contributor's public community activity (from
/// `DictionaryMemberActivity/{uid}/Items/*`) clearly separated from their
/// private legacy/editorial submissions (`DictionarySuggestions`).
class DictionaryMyContributionsDialog extends StatefulWidget {
  const DictionaryMyContributionsDialog({
    super.key,
    required this.repository,
    this.communityStore,
    this.onOpenEntry,
  });

  final DictionaryRepository repository;
  final DictionaryCommunityStore? communityStore;
  final ValueChanged<String>? onOpenEntry;

  @override
  State<DictionaryMyContributionsDialog> createState() =>
      _DictionaryMyContributionsDialogState();
}

class _DictionaryMyContributionsDialogState
    extends State<DictionaryMyContributionsDialog> {
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  List<DictionaryMemberActivityItem> _publicItems = const [];
  bool _hasMorePublic = false;
  Object? _publicCursor;
  List<Map<String, dynamic>> _privateSuggestions = const [];
  String? _loadedUid;
  bool _loadedCanContribute = false;
  int _requestGen = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final identity = DictionaryContributorIdentity.watch(context);
    if (!identity.canContribute) {
      if (_loadedUid != null ||
          _loadedCanContribute ||
          _loading ||
          _loadingMore ||
          _error != null ||
          _publicItems.isNotEmpty ||
          _hasMorePublic ||
          _publicCursor != null ||
          _privateSuggestions.isNotEmpty) {
        _requestGen += 1;
        _loadedUid = null;
        _loadedCanContribute = false;
        _loading = false;
        _loadingMore = false;
        _error = null;
        _publicItems = const [];
        _hasMorePublic = false;
        _publicCursor = null;
        _privateSuggestions = const [];
      }
      return;
    }
    if (_loadedUid != identity.uid || !_loadedCanContribute) {
      _requestGen += 1;
      final reqGen = _requestGen;
      _loadedUid = identity.uid;
      _loadedCanContribute = true;
      _loading = true;
      _loadingMore = false;
      _error = null;
      _publicItems = const [];
      _hasMorePublic = false;
      _publicCursor = null;
      _privateSuggestions = const [];
      _reload(identity.uid, reqGen, updateLoadingState: false);
    }
  }

  Future<void> _reload(
    String uid,
    int reqGen, {
    bool updateLoadingState = true,
  }) async {
    if (updateLoadingState && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        if (widget.communityStore != null)
          widget.communityStore!
              .loadMyActivityPage(uid)
              .catchError(
                (_) => const DictionaryMemberActivityPage(
                  items: [],
                  hasMore: false,
                ),
              )
        else
          Future.value(
            const DictionaryMemberActivityPage(items: [], hasMore: false),
          ),
        widget.repository.loadMySuggestions(uid),
      ]);
      final current = mounted
          ? DictionaryContributorIdentity.read(context)
          : null;
      if (!mounted ||
          reqGen != _requestGen ||
          _loadedUid != uid ||
          !_loadedCanContribute ||
          current == null ||
          !current.canContribute ||
          current.uid != uid) {
        return;
      }
      final page = results[0] as DictionaryMemberActivityPage;
      final privateItems = results[1] as List<Map<String, dynamic>>;
      setState(() {
        _loading = false;
        _publicItems = page.items;
        _hasMorePublic = page.hasMore;
        _publicCursor = page.nextCursor;
        _privateSuggestions = privateItems;
      });
    } catch (err) {
      final current = mounted
          ? DictionaryContributorIdentity.read(context)
          : null;
      if (!mounted ||
          reqGen != _requestGen ||
          _loadedUid != uid ||
          !_loadedCanContribute ||
          current == null ||
          !current.canContribute ||
          current.uid != uid) {
        return;
      }
      setState(() {
        _loading = false;
        _error = err.toString();
      });
    }
  }

  Future<void> _loadMorePublic(String uid) async {
    if (_loadingMore || !_hasMorePublic || widget.communityStore == null) {
      return;
    }
    final reqGen = _requestGen;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.communityStore!.loadMyActivityPage(
        uid,
        cursor: _publicCursor,
      );
      final current = mounted
          ? DictionaryContributorIdentity.read(context)
          : null;
      if (!mounted ||
          reqGen != _requestGen ||
          _loadedUid != uid ||
          !_loadedCanContribute ||
          current == null ||
          !current.canContribute ||
          current.uid != uid) {
        return;
      }
      final seen = {for (final i in _publicItems) i.itemKey};
      setState(() {
        _loadingMore = false;
        _publicItems = [
          ..._publicItems,
          for (final i in page.items)
            if (!seen.contains(i.itemKey)) i,
        ];
        _hasMorePublic = page.hasMore;
        _publicCursor = page.nextCursor;
      });
    } catch (_) {
      final current = mounted
          ? DictionaryContributorIdentity.read(context)
          : null;
      if (!mounted ||
          reqGen != _requestGen ||
          _loadedUid != uid ||
          !_loadedCanContribute ||
          current == null ||
          !current.canContribute ||
          current.uid != uid) {
        return;
      }
      setState(() => _loadingMore = false);
    }
  }

  static String _kindLabel(String? kind) => switch (kind) {
    'new_term' || 'missing_term' => 'New term',
    'definition' => 'Alternative definition',
    'additional_meaning' => 'Additional meaning',
    'note' => 'Barn note / question',
    'image_contribution' => 'Images',
    'correction' || 'improvement' => 'Improvement',
    'regional_usage' => 'Regional usage',
    'related_term' => 'Related term',
    _ => 'Contribution',
  };

  static (String label, AppStatusTone tone) _statusDisplay(String? status) =>
      switch (status) {
        'under_review' => ('Under review', AppStatusTone.info),
        'added_to_draft' => ('Added to draft', AppStatusTone.info),
        'incorporated' => ('Incorporated', AppStatusTone.success),
        'not_adopted' => ('Not adopted', AppStatusTone.neutral),
        'duplicate' => ('Duplicate', AppStatusTone.neutral),
        'needs_clarification' => ('Needs clarification', AppStatusTone.warning),
        'partially_approved' => ('Partially approved', AppStatusTone.coral),
        'approved' => ('Approved', AppStatusTone.success),
        'published' => ('Published', AppStatusTone.success),
        'rejected' => ('Not accepted', AppStatusTone.error),
        'open' => ('Open', AppStatusTone.info),
        _ => ('Submitted', AppStatusTone.neutral),
      };

  static (String label, AppStatusTone tone) _imageDecisionDisplay(
    String? reviewStatus,
  ) => switch (reviewStatus) {
    'approved' => ('Approved', AppStatusTone.success),
    'rejected' => ('Not accepted', AppStatusTone.error),
    _ => ('Pending review', AppStatusTone.neutral),
  };

  @override
  Widget build(BuildContext context) {
    final identity = DictionaryContributorIdentity.watch(context);
    final secondaryColor = AppTokens.secondaryTextColor(context);
    final theme = Theme.of(context);
    final matchesLoadedAccount =
        identity.canContribute &&
        _loadedCanContribute &&
        _loadedUid == identity.uid;

    return AppGlassDialog(
      maxWidth: 640,
      title: const Text('My Dictionary Contributions'),
      content: !identity.canContribute
          ? DictionaryContributionAuthPrompt(
              identity: identity,
              contributionLabel: 'view your contribution history and status',
            )
          : _loading || !matchesLoadedAccount
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          : _error != null
          ? AppEmptyState(
              icon: Icons.error_outline,
              title: 'Could not load your contributions.',
              description: _error!,
              actionLabel: 'Try again',
              onAction: () => _reload(identity.uid, _requestGen),
            )
          : Builder(
              builder: (context) {
                final publicAuthorPosts = _publicItems
                    .where((i) => i.role == 'author')
                    .toList();
                final privateItems = _privateSuggestions;
                if (publicAuthorPosts.isEmpty &&
                    !_hasMorePublic &&
                    privateItems.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.edit_note_outlined,
                    title: 'No contributions yet',
                    description:
                        'When you post a community definition, ask a question, '
                        'suggest a term, or contribute images, its status will '
                        'appear here.',
                  );
                }
                return Column(
                  key: const Key('dictionaryMyContributionsList'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (publicAuthorPosts.isNotEmpty || _hasMorePublic) ...[
                      Text(
                        'Public Community Contributions',
                        key: const Key('myPublicContributionsHeading'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final item in publicAuthorPosts)
                        _PublicActivityCard(
                          item: item,
                          kindLabel: item.targetType == 'reply'
                              ? 'Reply'
                              : _kindLabel(item.kind),
                          statusDisplay: _statusDisplay(item.reviewStatus),
                          secondaryColor: secondaryColor,
                          onOpenEntry: (target) {
                            Navigator.pop(context);
                            if (widget.onOpenEntry != null) {
                              widget.onOpenEntry!(target);
                            } else {
                              GoRouter.maybeOf(context)?.push(
                                '/Dictionary/${Uri.encodeComponent(target)}',
                              );
                            }
                          },
                          onToggleCredit:
                              widget.communityStore == null ||
                                  item.targetType != 'post' ||
                                  item.visibility == 'removed'
                              ? null
                              : (next) async {
                                  final opUid = identity.uid;
                                  final opGen = _requestGen;
                                  await widget.communityStore!
                                      .updateCreditConsent(
                                        postId: item.targetId,
                                        creditConsent: next,
                                      );
                                  if (!mounted ||
                                      opGen != _requestGen ||
                                      _loadedUid != opUid) {
                                    return;
                                  }
                                  await _reload(opUid, opGen);
                                },
                          onWithdraw:
                              widget.communityStore == null ||
                                  item.visibility == 'removed' ||
                                  (item.targetType != 'post' &&
                                      !(item.targetType == 'reply' &&
                                          (item.postId?.isNotEmpty ?? false)))
                              ? null
                              : () async {
                                  final opUid = identity.uid;
                                  final opGen = _requestGen;
                                  if (item.targetType == 'reply') {
                                    await widget.communityStore!.withdrawReply(
                                      postId: item.postId!,
                                      replyId: item.targetId,
                                    );
                                  } else {
                                    await widget.communityStore!.withdrawPost(
                                      item.targetId,
                                    );
                                  }
                                  if (!mounted ||
                                      opGen != _requestGen ||
                                      _loadedUid != opUid) {
                                    return;
                                  }
                                  await _reload(opUid, opGen);
                                },
                        ),
                      if (_hasMorePublic)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            key: const Key('myContributionsLoadMoreButton'),
                            onPressed: _loadingMore
                                ? null
                                : () => _loadMorePublic(identity.uid),
                            child: Text(
                              _loadingMore
                                  ? 'Loading…'
                                  : 'Load older contributions',
                            ),
                          ),
                        ),
                    ],
                    if (privateItems.isNotEmpty) ...[
                      Text(
                        'Private Submissions to HRC',
                        key: const Key('myPrivateSubmissionsHeading'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final item in privateItems)
                        _ContributionStatusCard(
                          item: item,
                          kindLabel: _kindLabel(item['kind'] as String?),
                          statusDisplay: _statusDisplay(
                            item['status'] as String?,
                          ),
                          imageDecisionDisplay: _imageDecisionDisplay,
                          secondaryColor: secondaryColor,
                        ),
                    ],
                  ],
                );
              },
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _PublicActivityCard extends StatelessWidget {
  const _PublicActivityCard({
    required this.item,
    required this.kindLabel,
    required this.statusDisplay,
    required this.secondaryColor,
    this.onOpenEntry,
    this.onToggleCredit,
    this.onWithdraw,
  });

  final DictionaryMemberActivityItem item;
  final String kindLabel;
  final (String, AppStatusTone) statusDisplay;
  final Color secondaryColor;
  final ValueChanged<String>? onOpenEntry;
  final ValueChanged<bool>? onToggleCredit;
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = item.meaningId ?? item.groupId ?? item.targetId;
    final linkedTarget = (item.linkedEntryId ?? '').trim().isNotEmpty
        ? item.linkedEntryId!.trim()
        : ((item.meaningId ?? '').trim().isNotEmpty
              ? item.meaningId!.trim()
              : null);
    return Container(
      key: Key('myPublicActivityCard_${item.itemKey}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              AppStatusBadge(label: kindLabel, tone: AppStatusTone.info),
              AppStatusBadge(label: statusDisplay.$1, tone: statusDisplay.$2),
              if (item.incorporatedRevision != null)
                AppStatusBadge(
                  key: Key('myContributionRevBadge_${item.itemKey}'),
                  label: 'Rev ${item.incorporatedRevision}',
                  tone: AppStatusTone.success,
                ),
              if (item.visibility != 'visible')
                AppStatusBadge(label: item.visibility),
              if (item.contentLocked)
                const AppStatusBadge(
                  label: 'Locked',
                  tone: AppStatusTone.warning,
                ),
            ],
          ),
          if ((item.resolutionNote ?? '').isNotEmpty)
            Text(
              item.resolutionNote!,
              style: theme.textTheme.bodySmall?.copyWith(color: secondaryColor),
            ),
          if (onToggleCredit != null ||
              onWithdraw != null ||
              (linkedTarget != null && onOpenEntry != null))
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (onToggleCredit != null)
                  FilterChip(
                    label: const Text('Credit on baseline'),
                    selected: item.creditConsent,
                    onSelected: onToggleCredit,
                  ),
                if (linkedTarget != null && onOpenEntry != null)
                  OutlinedButton.icon(
                    key: Key('myContributionOpenEntry_${item.itemKey}'),
                    onPressed: () => onOpenEntry!(linkedTarget),
                    icon: const Icon(Icons.menu_book_outlined, size: 15),
                    label: const Text('View entry'),
                  ),
                if (onWithdraw != null)
                  TextButton(
                    key: Key('myContributionWithdraw_${item.itemKey}'),
                    onPressed: onWithdraw,
                    child: const Text('Withdraw'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ContributionStatusCard extends StatelessWidget {
  const _ContributionStatusCard({
    required this.item,
    required this.kindLabel,
    required this.statusDisplay,
    required this.imageDecisionDisplay,
    required this.secondaryColor,
  });

  final Map<String, dynamic> item;
  final String kindLabel;
  final (String, AppStatusTone) statusDisplay;
  final (String, AppStatusTone) Function(String?) imageDecisionDisplay;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    final term = (item['term'] as String?) ?? 'Dictionary term';
    final proposal = (item['proposal'] as String?) ?? '';
    final images = (item['submittedImages'] as List<dynamic>? ?? [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    return Container(
      key: Key('myContributionCard_${item['id'] ?? term}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                term,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              AppStatusBadge(label: kindLabel, tone: AppStatusTone.info),
              AppStatusBadge(label: statusDisplay.$1, tone: statusDisplay.$2),
            ],
          ),
          if (proposal.isNotEmpty)
            Text(
              proposal,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: secondaryColor),
            ),
          if (images.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < images.length; i++)
                  Builder(
                    builder: (context) {
                      final decision = imageDecisionDisplay(
                        images[i]['reviewStatus'] as String?,
                      );
                      final caption = (images[i]['caption'] as String?)?.trim();
                      final title = (caption != null && caption.isNotEmpty)
                          ? caption
                          : 'Image ${i + 1}';
                      return AppStatusBadge(
                        label: '$title · ${decision.$1}',
                        tone: decision.$2,
                      );
                    },
                  ),
              ],
            ),
          if (item['recognitionConsent'] == true)
            Text(
              ((item['publicName'] as String?)?.trim().isNotEmpty ?? false)
                  ? 'Public credit requested: ${item['publicName']}'
                  : 'Public credit requested (no display name set)',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: secondaryColor),
            ),
        ],
      ),
    );
  }
}
