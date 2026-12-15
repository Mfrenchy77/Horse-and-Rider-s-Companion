import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ArticleDraftsPage extends StatelessWidget {
  const ArticleDraftsPage({super.key, this.auth, this.store});
  final FirebaseAuth? auth;
  final ArticleStore? store;

  FirebaseAuth get _auth => auth ?? FirebaseAuth.instance;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My Drafts')),
    body: StreamBuilder<User?>(
      stream: _auth.authStateChanges(),
      initialData: _auth.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null || !user.emailVerified) {
          return const Center(
            child: Text('Sign in and verify your email to open drafts.'),
          );
        }
        return _DraftList(
          key: ValueKey(user.uid),
          uid: user.uid,
          auth: _auth,
          store: store,
        );
      },
    ),
  );
}

class _DraftList extends StatefulWidget {
  const _DraftList({
    super.key,
    required this.uid,
    required this.auth,
    required this.store,
  });
  final FirebaseAuth auth;
  final ArticleStore? store;
  final String uid;
  @override
  State<_DraftList> createState() => _DraftListState();
}

class _DraftListState extends State<_DraftList> {
  late final _store = widget.store ?? FirebaseArticleStore();
  final _deleting = <String>{};
  late final _drafts = _store.watchMine(widget.uid);
  late Future<List<ArticleRecoveryRecord>> _local = PreferencesArticleRecovery
      .shared
      .list(widget.uid);

  bool get _sameAccount {
    if (!mounted) return false;
    final user = widget.auth.currentUser;
    return user != null && user.emailVerified && user.uid == widget.uid;
  }

  Future<void> _delete(ResourceDraft draft, {required bool deviceOnly}) async {
    final id = draft.draftId;
    final uid = widget.uid;
    if (!_sameAccount || draft.draftOwnerUid != uid || _deleting.contains(id)) {
      return;
    }
    final edit = draft.linkedResourceId != null;
    final remove = await showAppGlassDialog<bool>(
      context: context,
      builder: (dialog) => AppGlassDialog(
        title: Text(edit ? 'Delete private edit?' : 'Delete private draft?'),
        content: Text(
          edit
              ? 'You’ll lose your private changes and any recovery copy '
                    'on this device. The published article will stay the same.'
              : 'You’ll lose this unpublished draft and any recovery copy '
                    'on this device. You can’t undo this.',
        ),
        actions: [
          AppOutlinedButton(
            onPressed: () => Navigator.pop(dialog, false),
            label: edit ? 'Keep edit' : 'Keep draft',
          ),
          AppDestructiveButton(
            onPressed: () => Navigator.pop(dialog, true),
            label: edit ? 'Delete edit' : 'Delete draft',
          ),
        ],
      ),
    );
    if (remove != true || !mounted || !_sameAccount || _deleting.contains(id)) {
      return;
    }
    setState(() => _deleting.add(id));
    final messenger = ScaffoldMessenger.of(context);
    String message;
    var removingCopy = false;
    try {
      if (!deviceOnly) await _store.deleteDraft(id);
      // Capture the original owner even if the page closes during the write.
      removingCopy = true;
      await PreferencesArticleRecovery.shared.remove(
        uid,
        id,
        checkResult: true,
      );
      if (!_sameAccount) return;
      setState(() {
        _local = PreferencesArticleRecovery.shared.list(uid);
      });
      message = edit
          ? 'Private edit deleted. The published article is unchanged.'
          : 'Private draft deleted.';
    } on Object {
      message = removingCopy
          ? 'Could not remove the copy on this device. Try again.'
          : edit
          ? 'Could not delete this private edit. Try again when connected.'
          : 'Could not delete this draft. Try again when connected.';
    } finally {
      if (mounted) setState(() => _deleting.remove(id));
    }
    if (_sameAccount) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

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
            setState(() {
              _local = PreferencesArticleRecovery.shared.list(widget.uid);
            });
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
                    [
                      if (draft.linkedResourceId != null)
                        'Private edit of published article'
                      else
                        'Private draft',
                      if (copies.containsKey(draft.draftId))
                        'Device recovery available',
                    ].join(' · '),
                  ),
                  enabled: !_deleting.contains(draft.draftId),
                  onTap: () =>
                      context.push('/Resources/Write/${draft.draftId}'),
                  trailing: IconButton(
                    tooltip: draft.linkedResourceId == null
                        ? 'Delete draft'
                        : 'Delete private edit',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _deleting.contains(draft.draftId)
                        ? null
                        : () => _delete(
                            draft,
                            deviceOnly:
                                !snapshot.hasError &&
                                !cloudDrafts.containsKey(draft.draftId) &&
                                localRecords[draft.draftId]
                                        ?.baseDraftRevision ==
                                    0,
                          ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
