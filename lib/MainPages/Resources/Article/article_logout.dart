import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_draft_session.dart';

Future<void> confirmArticleLogout(
  BuildContext context,
  String uid,
  Future<void> Function() logout,
) async {
  final dirty = await ArticleDraftAccounts.hasUnsynced(uid);
  if (!context.mounted) return;
  if (dirty) {
    final leave = await showAppGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsynced article changes'),
        content: const Text(
          'Signing out clears this account’s article recovery copies'
          ' from this device. Stay signed in to save them to the cloud first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay signed in'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear copies and sign out'),
          ),
        ],
      ),
    );
    if (leave != true) return;
  }
  await logout();
}
