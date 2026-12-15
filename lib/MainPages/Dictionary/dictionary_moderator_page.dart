// ignore_for_file: lines_longer_than_80_chars

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_community_store.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Scoped moderator & admin console for reviewing Dictionary community reports,
/// hiding/restoring public content, inspecting author suspension status via
/// `getPostAuthorRef`, suspending contributors, and invalidating fraudulent
/// votes.
///
/// Strictly separated from `DictionaryAdminPage`: never reads or exposes
/// private editorial drafts, revision history, legacy private suggestions, or
/// G2 group manifests.
class DictionaryModeratorPage extends StatefulWidget {
  const DictionaryModeratorPage({super.key, this.communityStore});

  static const String path = '/Dictionary/Moderation';
  static const String name = 'DictionaryModeration';

  final DictionaryCommunityStore? communityStore;

  @override
  State<DictionaryModeratorPage> createState() =>
      _DictionaryModeratorPageState();
}

class _DictionaryModeratorPageState extends State<DictionaryModeratorPage> {
  late final DictionaryCommunityStore _store =
      widget.communityStore ?? FirebaseDictionaryCommunityStore();

  String _statusFilter = 'open'; // 'open' | 'resolved' | 'all'
  bool _loading = true;
  bool _loadingMore = false;
  bool _busy = false;
  String? _error;
  List<DictionaryCommunityReport> _reports = const [];
  bool _hasMore = false;
  Object? _cursor;
  final Map<String, DictionaryCommunityAuthorRef> _authorRefs = {};
  final Map<String, List<DictionaryCommunityReportHistoryEvent>> _historyById =
      {};
  final Set<String> _hiddenTargets = {};
  String? _incompleteUid;
  DictionaryCommunityReport? _incompleteReport;
  int? _lastInvalidatedCount;
  List<String> _lastAffectedMeanings = const [];
  bool _loadedForModerator = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final canModerate =
        context.watch<AppCubit?>()?.state.canAccessAdministration ?? false;
    if (canModerate && !_loadedForModerator) {
      _loadedForModerator = true;
      _load();
    } else if (!canModerate) {
      _loadedForModerator = false;
    }
  }

  String? get _queryStatus => _statusFilter == 'all' ? null : _statusFilter;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      final page = await _store.loadReportsPage(status: _queryStatus);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _reports = page.items;
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _store.loadReportsPage(
        status: _queryStatus,
        cursor: _cursor,
      );
      if (!mounted) return;
      final seen = {for (final r in _reports) r.reportId};
      setState(() {
        _loadingMore = false;
        _reports = [
          ..._reports,
          for (final r in page.items)
            if (!seen.contains(r.reportId)) r,
        ];
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _loadHistory(String reportId) async {
    try {
      final events = await _store.loadReportHistory(reportId);
      if (!mounted) return;
      setState(() => _historyById[reportId] = events);
    } catch (_) {}
  }

  Future<void> _inspectAuthor(DictionaryCommunityReport report) async {
    setState(() => _busy = true);
    try {
      final ref = await _store.getPostAuthorRef(
        targetType: report.targetType,
        targetId: report.targetId,
        postId: report.postId,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _authorRefs[report.reportId] = ref;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _toggleHide(DictionaryCommunityReport report) async {
    final isHidden = _hiddenTargets.contains(report.targetId);
    setState(() => _busy = true);
    try {
      if (isHidden) {
        if (report.targetType == 'reply') {
          await _store.restoreReply(
            postId: report.postId,
            replyId: report.targetId,
            reason: 'Restored after review',
          );
        } else {
          await _store.restorePost(
            postId: report.postId,
            reason: 'Restored after review',
          );
        }
        _hiddenTargets.remove(report.targetId);
      } else {
        if (report.targetType == 'reply') {
          await _store.hideReply(
            postId: report.postId,
            replyId: report.targetId,
            reason: 'Hidden by moderator (${report.reason})',
          );
        } else {
          await _store.hidePost(
            postId: report.postId,
            reason: 'Hidden by moderator (${report.reason})',
          );
        }
        _hiddenTargets.add(report.targetId);
      }
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _restoreDirect(DictionaryCommunityReport report) async {
    setState(() => _busy = true);
    try {
      if (report.targetType == 'reply') {
        await _store.restoreReply(
          postId: report.postId,
          replyId: report.targetId,
          reason: 'Restored after review',
        );
      } else {
        await _store.restorePost(
          postId: report.postId,
          reason: 'Restored after review',
        );
      }
      _hiddenTargets.remove(report.targetId);
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _suspendAuthor(DictionaryCommunityReport report) async {
    setState(() => _busy = true);
    try {
      await _store.suspendContributor(
        targetType: report.targetType,
        targetId: report.targetId,
        postId: report.postId,
        reason: 'Moderator suspension (${report.reason})',
      );
      final refreshed = await _store.getPostAuthorRef(
        targetType: report.targetType,
        targetId: report.targetId,
        postId: report.postId,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _authorRefs[report.reportId] = refreshed;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _unsuspendAuthor(
    DictionaryCommunityReport report,
    String uid,
  ) async {
    setState(() => _busy = true);
    try {
      await _store.restoreContributor(
        uid: uid,
        reason: 'Moderator lifted suspension',
      );
      final refreshed = await _store.getPostAuthorRef(
        targetType: report.targetType,
        targetId: report.targetId,
        postId: report.postId,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _authorRefs[report.reportId] = refreshed;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _invalidateVotes({
    String? uid,
    DictionaryCommunityReport? report,
  }) async {
    setState(() => _busy = true);
    try {
      final result = await _store.invalidateContributorVotes(
        uid: uid,
        targetType: report?.targetType,
        targetId: report?.targetId,
        postId: report?.postId,
        reason: 'Fraudulent or abusive vote cleanup',
      );
      var resolvedUid = result.uid ?? uid;
      if (resolvedUid == null && report != null) {
        resolvedUid = _authorRefs[report.reportId]?.authorUid;
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lastInvalidatedCount = result.invalidatedCount;
        _lastAffectedMeanings = result.affectedMeaningIds;
        _incompleteUid = result.incomplete ? resolvedUid : null;
        _incompleteReport = result.incomplete ? report : null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _resolveReport(
    DictionaryCommunityReport report,
    String resolution,
  ) async {
    setState(() => _busy = true);
    try {
      await _store.resolveReport(
        reportId: report.reportId,
        resolution: resolution,
        note: 'Moderator marked $resolution',
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await _load();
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
    final canModerate = context.select<AppCubit?, bool>(
      (cubit) => cubit?.state.canAccessAdministration ?? false,
    );
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);

    return Scaffold(
      appBar: ThemedAppBar(
        title: const Text('Community Moderation'),
        centerTitle: true,
      ),
      body: AppScaffoldBackdrop(
        child: !canModerate
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppTokens.spaceLg),
                  child: AppEmptyState(
                    key: Key('moderatorAccessDenied'),
                    icon: Icons.lock_outline,
                    title: 'Moderator access required',
                    description:
                        'Only verified HRC moderators or administrators can '
                        'open community moderation tools.',
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(AppTokens.spaceMd),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (final (code, label) in const [
                                  ('open', 'Open reports'),
                                  ('resolved', 'Resolved'),
                                  ('all', 'All reports'),
                                ])
                                  ChoiceChip(
                                    key: Key('modFilter_$code'),
                                    label: Text(label),
                                    selected: _statusFilter == code,
                                    onSelected: (_) {
                                      setState(() => _statusFilter = code);
                                      _load();
                                    },
                                  ),
                              ],
                            ),
                            if (_lastInvalidatedCount != null)
                              AppSurfaceCard(
                                key: const Key('modInvalidationSummaryCard'),
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Invalidated $_lastInvalidatedCount '
                                      'vote(s)'
                                      '${_lastAffectedMeanings.isNotEmpty ? ' across ${_lastAffectedMeanings.join(', ')}' : ''}.',
                                    ),
                                    if (_incompleteUid != null ||
                                        _incompleteReport != null)
                                      FilledButton.tonal(
                                        key: const Key(
                                          'modContinueInvalidateButton',
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => _invalidateVotes(
                                                uid: _incompleteUid,
                                                report: _incompleteReport,
                                              ),
                                        child: const Text(
                                          'Continue invalidating',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (_error != null)
                              Text(
                                _error!,
                                style: TextStyle(color: theme.colorScheme.error),
                              ),
                            if (_loading)
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (_reports.isEmpty)
                              const AppSurfaceCard(
                                child: AppEmptyState(
                                  icon: Icons.verified_user_outlined,
                                  title: 'No matching reports',
                                  description:
                                      'Reported Dictionary posts and replies '
                                      'will appear here for moderator review.',
                                ),
                              )
                            else ...[
                              for (final report in _reports)
                                _buildReportCard(report, secondary),
                              if (_hasMore)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton(
                                    key: const Key('modLoadMoreReportsButton'),
                                    onPressed: _loadingMore ? null : _loadMore,
                                    child: Text(
                                      _loadingMore
                                          ? 'Loading older reports…'
                                          : 'Load older reports',
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildReportCard(DictionaryCommunityReport report, Color secondary) {
    final theme = Theme.of(context);
    final authorRef = _authorRefs[report.reportId];
    final history = _historyById[report.reportId] ?? report.history;
    final isHidden = _hiddenTargets.contains(report.targetId);

    return AppSurfaceCard(
      key: Key('modReportCard_${report.reportId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppStatusBadge(
                label: report.reason,
                tone: report.status == 'open'
                    ? AppStatusTone.warning
                    : AppStatusTone.neutral,
              ),
              AppStatusBadge(
                label: report.status,
                tone: report.status == 'open'
                    ? AppStatusTone.coral
                    : AppStatusTone.success,
              ),
              Text(
                '${report.targetType} · ${report.meaningId ?? report.postId}'
                '${report.reportedContentRevision != null ? ' · rev ${report.reportedContentRevision}' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(color: secondary),
              ),
            ],
          ),
          if (report.snapshotText.isNotEmpty)
            Container(
              key: Key('modSnapshot_${report.reportId}'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Text(
                report.snapshotText,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (report.details.isNotEmpty)
            Text(
              'Reporter note: ${report.details}',
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
          if (authorRef != null)
            Wrap(
              key: Key('modAuthorRef_${report.reportId}'),
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Author: ${authorRef.authorDisplayName} (${authorRef.authorUid})',
                  style: theme.textTheme.labelMedium,
                ),
                AppStatusBadge(
                  label: authorRef.suspended ? 'Suspended' : 'Active account',
                  tone: authorRef.suspended
                      ? AppStatusTone.error
                      : AppStatusTone.success,
                ),
              ],
            ),
          if (history.isNotEmpty)
            Column(
              key: Key('modHistory_${report.reportId}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                for (final ev in history)
                  Text(
                    '• ${ev.event}: ${ev.status}'
                    '${ev.note.isNotEmpty ? ' — ${ev.note}' : ''}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: secondary,
                    ),
                  ),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                key: Key('modHideToggleBtn_${report.reportId}'),
                onPressed: _busy ? null : () => _toggleHide(report),
                icon: Icon(
                  isHidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 16,
                ),
                label: Text(isHidden ? 'Restore' : 'Hide'),
              ),
              if (!isHidden)
                OutlinedButton.icon(
                  key: Key('modRestoreDirectBtn_${report.reportId}'),
                  onPressed: _busy ? null : () => _restoreDirect(report),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Restore'),
                ),
              OutlinedButton.icon(
                key: Key('modInspectAuthorBtn_${report.reportId}'),
                onPressed: _busy ? null : () => _inspectAuthor(report),
                icon: const Icon(Icons.person_search_outlined, size: 16),
                label: const Text('Inspect author'),
              ),
              if (authorRef != null && authorRef.suspended)
                OutlinedButton.icon(
                  key: Key('modUnsuspendBtn_${report.reportId}'),
                  onPressed: _busy
                      ? null
                      : () => _unsuspendAuthor(report, authorRef.authorUid),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Unsuspend contributor'),
                )
              else
                OutlinedButton.icon(
                  key: Key('modSuspendBtn_${report.reportId}'),
                  onPressed: _busy ? null : () => _suspendAuthor(report),
                  icon: const Icon(Icons.block_outlined, size: 16),
                  label: const Text('Suspend contributor'),
                ),
              OutlinedButton.icon(
                key: Key('modInvalidateVotesBtn_${report.reportId}'),
                onPressed: _busy
                    ? null
                    : () => _invalidateVotes(report: report),
                icon: const Icon(Icons.how_to_vote_outlined, size: 16),
                label: const Text('Invalidate votes'),
              ),
              if (history.isEmpty)
                TextButton(
                  onPressed: _busy ? null : () => _loadHistory(report.reportId),
                  child: const Text('Load trail'),
                ),
              if (report.status == 'open') ...[
                FilledButton.tonal(
                  key: Key('modResolveActionBtn_${report.reportId}'),
                  onPressed: _busy
                      ? null
                      : () => _resolveReport(report, 'action_taken'),
                  child: const Text('Resolve: action taken'),
                ),
                TextButton(
                  key: Key('modDismissBtn_${report.reportId}'),
                  onPressed: _busy
                      ? null
                      : () => _resolveReport(report, 'dismissed'),
                  child: const Text('Dismiss'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
