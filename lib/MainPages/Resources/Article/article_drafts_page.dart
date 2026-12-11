import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
  late final _drafts = FirebaseArticleStore().watchMine(widget.uid);
  @override
  Widget build(BuildContext context) => StreamBuilder<List<ResourceDraft>>(
    stream: _drafts,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text('Could not load drafts. Please reopen My Drafts.'),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final drafts = snapshot.data!
          .where((d) => d.status == 'editing')
          .toList();
      if (drafts.isEmpty) {
        return const Center(
          child: Text('Your saved private drafts will appear here.'),
        );
      }
      return ListView(
        children: [
          for (final draft in drafts)
            ListTile(
              title: Text(
                draft.title.trim().isEmpty ? 'Untitled article' : draft.title,
              ),
              subtitle: const Text('Private draft'),
              onTap: () => context.push('/Resources/Write/${draft.draftId}'),
            ),
        ],
      );
    },
  );
}
