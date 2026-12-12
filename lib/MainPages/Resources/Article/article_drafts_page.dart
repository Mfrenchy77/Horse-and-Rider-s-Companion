import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';

class ArticleDraftsPage extends StatelessWidget {
  const ArticleDraftsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My Drafts')),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, auth) {
        final user = auth.data;
        if (user == null || !user.emailVerified) {
          return const Center(
            child: Text('Sign in and verify your email to open drafts.'),
          );
        }
        return _DraftList(key: ValueKey(user.uid), uid: user.uid);
      },
    ),
  );
}

class _DraftList extends StatefulWidget {
  const _DraftList({super.key, required this.uid});
  final String uid;
  @override
  State<_DraftList> createState() => _DraftListState();
}

class _DraftListState extends State<_DraftList> {
  final _store = FirebaseArticleStore();
  late final _drafts = _store.watchMine(widget.uid);
  late Future<List<ArticleRecoveryRecord>> _local = PreferencesArticleRecovery
      .shared
      .list(widget.uid);

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ResourceDraft>>(
    stream: _drafts,
    builder: (context, snapshot) => FutureBuilder<List<ArticleRecoveryRecord>>(
      future: _local,
      builder: (context, local) {
        final localRecords = {
          for (final r in local.data ?? <ArticleRecoveryRecord>[])
            r.draft.draftId: r,
        };
        final copies = {
          for (final entry in localRecords.entries)
            entry.key: entry.value.draft,
        };
        final cloudDrafts = {
          for (final d in snapshot.data ?? <ResourceDraft>[])
            if (d.status == 'editing') d.draftId: d,
        };
        final drafts = {...cloudDrafts};
        for (final entry in copies.entries) {
          drafts.putIfAbsent(entry.key, () => entry.value);
        }
        if (!snapshot.hasData &&
            !snapshot.hasError &&
            local.connectionState != ConnectionState.done) {
          return const ShimmerSkeletonScope(
            semanticsLabel: 'Loading drafts',
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerSkeletonBox(height: 18, width: 220),
                  SizedBox(height: 8),
                  ShimmerSkeletonBox(height: 13, width: 140, subtle: true),
                  SizedBox(height: 20),
                  ShimmerSkeletonBox(height: 18, width: 260),
                  SizedBox(height: 8),
                  ShimmerSkeletonBox(height: 13, width: 160, subtle: true),
                  SizedBox(height: 20),
                  ShimmerSkeletonBox(height: 18, width: 190),
                  SizedBox(height: 8),
                  ShimmerSkeletonBox(height: 13, width: 120, subtle: true),
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            setState(
              () => _local = PreferencesArticleRecovery.shared.list(widget.uid),
            );
            await _local;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (snapshot.hasError)
                const ListTile(
                  title: Text(
                    'Cloud drafts are unavailable.'
                    ' Device recovery copies are shown below.',
                  ),
                ),
              if (drafts.isEmpty)
                const ListTile(
                  title: Text('Your saved private drafts will appear here.'),
                ),
              for (final draft in drafts.values)
                ListTile(
                  title: Text(
                    draft.title.trim().isEmpty
                        ? 'Untitled article'
                        : draft.title,
                  ),
                  subtitle: Text(
                    copies.containsKey(draft.draftId)
                        ? 'Device recovery available'
                        : draft.linkedResourceId != null
                        ? 'Private edit of published article'
                        : 'Private draft',
                  ),
                  onTap: () =>
                      context.push('/Resources/Write/${draft.draftId}'),
                  trailing: IconButton(
                    tooltip: 'Delete draft',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final remove = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Delete this private draft?'),
                          content: const Text(
                            'The published article will stay unchanged.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Keep draft'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Delete draft'),
                            ),
                          ],
                        ),
                      );
                      if (remove != true) return;
                      final localRecord = localRecords[draft.draftId];
                      final isDeviceOnly =
                          !snapshot.hasError &&
                          !cloudDrafts.containsKey(draft.draftId) &&
                          localRecord != null &&
                          localRecord.baseDraftRevision == 0;
                      try {
                        if (!isDeviceOnly) {
                          await _store.deleteDraft(draft.draftId);
                        }
                        await PreferencesArticleRecovery.shared.remove(
                          widget.uid,
                          draft.draftId,
                        );
                        if (mounted) {
                          setState(
                            () => _local = PreferencesArticleRecovery.shared
                                .list(widget.uid),
                          );
                        }
                      } on Object {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not delete this draft.'
                                ' Try again when connected.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
