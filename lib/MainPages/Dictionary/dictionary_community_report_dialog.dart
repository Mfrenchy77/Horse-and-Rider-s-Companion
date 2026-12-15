// ignore_for_file: lines_longer_than_80_chars

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Structured report dialog for flagging trolling, abuse, misinformation, or
/// unsafe horse/rider advice to HRC moderators privately.
class DictionaryCommunityReportDialog extends StatefulWidget {
  const DictionaryCommunityReportDialog({
    super.key,
    required this.communityStore,
    required this.targetType,
    required this.targetId,
    this.postId,
  });

  final DictionaryCommunityStore communityStore;
  final String targetType; // 'post' | 'reply'
  final String targetId;
  final String? postId;

  @override
  State<DictionaryCommunityReportDialog> createState() =>
      _DictionaryCommunityReportDialogState();
}

class _DictionaryCommunityReportDialogState
    extends State<DictionaryCommunityReportDialog> {
  static const List<(String code, String label)> _reasons = [
    ('unsafe_advice', 'Unsafe horse or rider advice'),
    ('misinformation', 'Incorrect or misleading information'),
    ('spam', 'Spam or advertising'),
    ('harassment', 'Harassment or trolling'),
    ('off_topic', 'Off-topic'),
    ('other', 'Other issue'),
  ];

  String _reason = 'unsafe_advice';
  final _details = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit(DictionaryContributorIdentity identity) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.communityStore.reportContent(
        targetType: widget.targetType,
        targetId: widget.targetId,
        postId: widget.postId,
        reason: _reason,
        details: _details.text.trim(),
        displayName: identity.resolvedPublicDisplayName,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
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
    final identity = DictionaryContributorIdentity.fromContext(context);
    final secondary = AppTokens.secondaryTextColor(context);

    return AppGlassDialog(
      title: const Text('Report to HRC moderators'),
      content: !identity.canContribute
          ? DictionaryContributionAuthPrompt(
              identity: identity,
              contributionLabel: 'report a post or reply',
            )
          : !identity.hasSuitablePublicName
          ? const Text(
              'Please add a display name on your profile before sending a report.',
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  'Reports go privately to HRC moderators for review. Your '
                  'name is never shared with the poster.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: secondary),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (code, label) in _reasons)
                      ChoiceChip(
                        key: Key('reportReason_$code'),
                        label: Text(label),
                        selected: _reason == code,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _reason = code),
                      ),
                  ],
                ),
                TextField(
                  key: const Key('reportDetailsField'),
                  controller: _details,
                  enabled: !_busy,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Helpful details for moderators (optional)',
                    hintText: 'Explain what seems unsafe, inaccurate, or abusive.',
                  ),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    key: const Key('reportDialogError'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        if (identity.canContribute && identity.hasSuitablePublicName)
          FilledButton(
            key: const Key('reportSubmitButton'),
            onPressed: _busy ? null : () => _submit(identity),
            child: Text(_busy ? 'Sending…' : 'Send report'),
          ),
      ],
    );
  }
}
