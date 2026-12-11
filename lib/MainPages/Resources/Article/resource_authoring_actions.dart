import 'package:flutter/material.dart';

/// Shared entry choice for the floating button and desktop overflow menu.
Future<String?> chooseResourceAction(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Write an article'),
              onTap: () => Navigator.pop(context, 'write'),
            ),
            ListTile(
              leading: const Icon(Icons.drafts_outlined),
              title: const Text('My Drafts'),
              onTap: () => Navigator.pop(context, 'drafts'),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Share a link or upload a PDF'),
              onTap: () => Navigator.pop(context, 'share'),
            ),
          ],
        ),
      ),
    );
