// ignore_for_file: lines_longer_than_80_chars

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Modes supported by [DictionaryCommunityComposeDialog].
enum CommunityComposeMode {
  definition,
  supersedeDefinition,
  additionalMeaning,
  note,
  newTerm,
  editPost,
}

/// Verified-member composer for public Dictionary definitions, additional
/// meanings, notes/questions, missing terms, and edits/replacements.
class DictionaryCommunityComposeDialog extends StatefulWidget {
  const DictionaryCommunityComposeDialog({
    super.key,
    required this.communityStore,
    required this.mode,
    this.entry,
    this.groupId,
    this.targetScope,
    this.existingPost,
    this.initialProposedTerm,
    this.onSendPrivately,
  });

  final DictionaryCommunityStore communityStore;
  final CommunityComposeMode mode;
  final DictionaryEntry? entry;
  final String? groupId;
  final String? targetScope;
  final DictionaryCommunityPost? existingPost;
  final String? initialProposedTerm;
  final VoidCallback? onSendPrivately;

  @override
  State<DictionaryCommunityComposeDialog> createState() =>
      _DictionaryCommunityComposeDialogState();
}

class _DictionaryCommunityComposeDialogState
    extends State<DictionaryCommunityComposeDialog> {
  final _formKey = GlobalKey<FormState>();
  String _operationId = newCommunityOperationId('post');
  late final TextEditingController _proposedTerm = TextEditingController(
    text: widget.existingPost?.proposedTerm ?? widget.initialProposedTerm ?? '',
  );
  late final TextEditingController _definition = TextEditingController(
    text: widget.existingPost?.definition ?? '',
  );
  late final TextEditingController _explanation = TextEditingController(
    text: widget.existingPost?.explanation ?? '',
  );
  late final TextEditingController _usage = TextEditingController(
    text: widget.existingPost?.usage ?? '',
  );
  late final TextEditingController _examples = TextEditingController(
    text: (widget.existingPost?.examples ?? const []).join('\n'),
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.existingPost?.body ?? '',
  );
  late final TextEditingController _displayName = TextEditingController();

  bool _creditConsent = false;
  bool _displayNameSeeded = false;
  String? _activeIdentityUid;
  int _submitGen = 0;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final identity = DictionaryContributorIdentity.watch(context);
    final nextUid = identity.canContribute ? identity.uid : '';
    if (!_displayNameSeeded) {
      _displayNameSeeded = true;
      _activeIdentityUid = nextUid;
      final resolved = identity.resolvedPublicDisplayName;
      if (resolved.isNotEmpty) {
        _displayName.text = resolved;
      }
      if (widget.mode == CommunityComposeMode.editPost &&
          widget.existingPost != null) {
        _creditConsent = widget.existingPost!.creditConsent;
      }
      return;
    }
    if (_activeIdentityUid != nextUid) {
      _activeIdentityUid = nextUid;
      _submitGen += 1;
      _operationId = newCommunityOperationId('post');
      _proposedTerm.clear();
      _definition.clear();
      _explanation.clear();
      _usage.clear();
      _examples.clear();
      _body.clear();
      _displayName.text = identity.canContribute
          ? identity.resolvedPublicDisplayName
          : '';
      _creditConsent = false;
      _busy = false;
      _error = null;
    }
  }

  @override
  void dispose() {
    _proposedTerm.dispose();
    _definition.dispose();
    _explanation.dispose();
    _usage.dispose();
    _examples.dispose();
    _body.dispose();
    _displayName.dispose();
    super.dispose();
  }

  String get _title => switch (widget.mode) {
    CommunityComposeMode.definition =>
      'Write a definition${widget.entry != null ? ' for ${widget.entry!.term}' : ''}',
    CommunityComposeMode.supersedeDefinition =>
      'Submit a replacement definition',
    CommunityComposeMode.additionalMeaning => 'Suggest another meaning',
    CommunityComposeMode.note => 'Add a barn note or question',
    CommunityComposeMode.newTerm => 'Suggest a missing Dictionary term',
    CommunityComposeMode.editPost => 'Edit your contribution',
  };

  bool get _isDefinitionLike =>
      widget.mode == CommunityComposeMode.definition ||
      widget.mode == CommunityComposeMode.supersedeDefinition ||
      widget.mode == CommunityComposeMode.additionalMeaning ||
      widget.mode == CommunityComposeMode.newTerm ||
      (widget.mode == CommunityComposeMode.editPost &&
          widget.existingPost?.kind != 'note');

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final identity = DictionaryContributorIdentity.read(context);
    if (!identity.canContribute || identity.uid != _activeIdentityUid) {
      return;
    }
    final submitGen = _submitGen;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final examplesList = _examples.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final name = _displayName.text.trim();
      if (widget.mode == CommunityComposeMode.editPost &&
          widget.existingPost != null) {
        final existing = widget.existingPost!;
        await widget.communityStore.editPost(
          postId: existing.postId,
          expectedContentRevision: existing.contentRevision,
          proposedTerm: existing.kind == 'new_term'
              ? _proposedTerm.text.trim()
              : null,
          definition: _definition.text.trim(),
          explanation: _explanation.text.trim(),
          usage: _usage.text.trim(),
          regionalUsage: existing.regionalUsage,
          examples: examplesList,
          synonyms: existing.synonyms,
          sourceLinks: existing.sourceLinks,
          body: _body.text.trim(),
        );
      } else {
        final kind = switch (widget.mode) {
          CommunityComposeMode.definition ||
          CommunityComposeMode.supersedeDefinition => 'definition',
          CommunityComposeMode.additionalMeaning => 'additional_meaning',
          CommunityComposeMode.newTerm => 'new_term',
          _ => 'note',
        };
        final existingForSupersede =
            widget.mode == CommunityComposeMode.supersedeDefinition
            ? widget.existingPost
            : null;
        final scope =
            existingForSupersede?.targetScope ??
            widget.targetScope ??
            (widget.mode == CommunityComposeMode.newTerm
                ? 'new_term'
                : (widget.entry != null
                      ? 'meaning'
                      : (widget.groupId != null ? 'group' : 'new_term')));
        final targetMeaningId = scope == 'meaning'
            ? (existingForSupersede?.meaningId ?? widget.entry?.id)
            : null;
        final targetGroupId = scope == 'group'
            ? (existingForSupersede?.groupId ?? widget.groupId)
            : null;
        await widget.communityStore.createPost(
          operationId: _operationId,
          kind: kind,
          targetScope: scope,
          meaningId: targetMeaningId,
          groupId: targetGroupId,
          proposedTerm: scope == 'new_term' ? _proposedTerm.text.trim() : null,
          definition: _definition.text.trim(),
          explanation: _explanation.text.trim(),
          usage: _usage.text.trim(),
          regionalUsage: existingForSupersede?.regionalUsage ?? '',
          examples: examplesList,
          synonyms: existingForSupersede?.synonyms ?? const [],
          sourceLinks: existingForSupersede?.sourceLinks ?? const [],
          body: _body.text.trim(),
          displayName: name,
          creditConsent: _creditConsent,
          supersedesPostId: existingForSupersede?.postId,
        );
      }
      if (!mounted || submitGen != _submitGen) return;
      Navigator.pop(context, true);
    } catch (err) {
      if (!mounted || submitGen != _submitGen) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final identity = DictionaryContributorIdentity.watch(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final theme = Theme.of(context);

    return AppGlassDialog(
      maxWidth: 600,
      title: Text(_title),
      content: !identity.canContribute
          ? DictionaryContributionAuthPrompt(
              identity: identity,
              contributionLabel: 'post to the Dictionary community',
            )
          : Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (widget.mode == CommunityComposeMode.supersedeDefinition)
                    DecoratedBox(
                      key: const Key('dictionarySupersedeBanner'),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'Your current definition already has Helpful votes, '
                          'so its wording stays locked. Posting this '
                          'replacement starts at 0 votes and withdraws your '
                          'earlier version.',
                        ),
                      ),
                    ),
                  if (widget.mode == CommunityComposeMode.newTerm ||
                      (widget.mode == CommunityComposeMode.editPost &&
                          widget.existingPost?.kind == 'new_term'))
                    TextFormField(
                      key: const Key('communityProposedTermField'),
                      controller: _proposedTerm,
                      enabled: !_busy,
                      maxLength: 120,
                      decoration: const InputDecoration(
                        labelText: 'Word or phrase',
                        hintText: 'For example: Quarter Sheet',
                      ),
                      validator: (value) {
                        final v = value?.trim() ?? '';
                        if (v.isEmpty) return 'Enter the missing term.';
                        if (v.contains('@')) {
                          return 'Do not include email addresses.';
                        }
                        return null;
                      },
                    ),
                  if (_isDefinitionLike) ...[
                    TextFormField(
                      key: const Key('communityDefinitionField'),
                      controller: _definition,
                      enabled: !_busy,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: InputDecoration(
                        labelText: widget.mode == CommunityComposeMode.note
                            ? 'Definition'
                            : 'Plain-language definition',
                        hintText:
                            'Explain clearly in everyday horse-barn English.',
                      ),
                      validator: (value) {
                        final v = value?.trim() ?? '';
                        if ((widget.mode == CommunityComposeMode.definition ||
                                widget.mode ==
                                    CommunityComposeMode.supersedeDefinition) &&
                            v.isEmpty) {
                          return 'Write a clear definition.';
                        }
                        if (v.contains('@')) {
                          return 'Public definitions must not contain emails.';
                        }
                        return null;
                      },
                    ),
                    TextFormField(
                      key: const Key('communityExplanationField'),
                      controller: _explanation,
                      enabled: !_busy,
                      minLines: 2,
                      maxLines: 5,
                      maxLength: 4000,
                      decoration: const InputDecoration(
                        labelText: 'Helpful details or context (optional)',
                        hintText: 'How riders or trainers spot or use this.',
                      ),
                    ),
                    TextFormField(
                      key: const Key('communityExamplesField'),
                      controller: _examples,
                      enabled: !_busy,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Barn examples (optional, one per line)',
                      ),
                    ),
                    TextFormField(
                      key: const Key('communityUsageField'),
                      controller: _usage,
                      enabled: !_busy,
                      maxLines: 2,
                      maxLength: 1500,
                      decoration: const InputDecoration(
                        labelText: 'Discipline or regional notes (optional)',
                      ),
                    ),
                  ] else
                    TextFormField(
                      key: const Key('communityNoteBodyField'),
                      controller: _body,
                      enabled: !_busy,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 4000,
                      decoration: const InputDecoration(
                        labelText: 'Your note or question',
                        hintText:
                            'Share how this word is used at your barn or ask a question.',
                      ),
                      validator: (value) {
                        final v = value?.trim() ?? '';
                        if (v.isEmpty) return 'Enter your note or question.';
                        if (v.contains('@')) {
                          return 'Public posts must not contain email addresses.';
                        }
                        return null;
                      },
                    ),
                  if (widget.mode != CommunityComposeMode.editPost) ...[
                    TextFormField(
                      key: const Key('communityConfirmedDisplayNameField'),
                      controller: _displayName,
                      enabled: !_busy,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Public name shown on your post',
                        hintText: 'First and last name or trainer handle',
                        helperText:
                            'Your email and private account ID stay hidden.',
                      ),
                      validator: (value) {
                        final clean =
                            DictionaryContributorIdentity.sanitizePublicDisplayName(
                              value,
                              uid: identity.uid,
                            );
                        if (clean.isEmpty) {
                          return 'Enter a public display name without an email or "guest".';
                        }
                        return null;
                      },
                    ),
                    CheckboxListTile(
                      key: const Key('communityBaselineCreditCheckbox'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _creditConsent,
                      onChanged: _busy
                          ? null
                          : (val) => setState(() => _creditConsent = val ?? false),
                      title: const Text(
                        'Credit me on HRC’s baseline entry if HRC adopts this wording',
                      ),
                    ),
                    Text(
                      'Anyone using Horse & Rider’s Companion (including signed-out visitors) can read public posts under your public name, and HRC may adapt them if incorporated.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                    if (widget.onSendPrivately != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('communitySendPrivatelyButton'),
                          onPressed: _busy
                              ? null
                              : () {
                                  Navigator.pop(context, false);
                                  widget.onSendPrivately!();
                                },
                          icon: const Icon(Icons.lock_outline, size: 16),
                          label: const Text('Send privately to HRC instead'),
                        ),
                      ),
                  ],
                  if (_error != null)
                    Text(
                      _error!,
                      key: const Key('communityComposeError'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        if (identity.canContribute)
          FilledButton(
            key: const Key('communityComposeSubmitButton'),
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy
                  ? 'Saving…'
                  : (widget.mode == CommunityComposeMode.editPost
                        ? 'Save changes'
                        : 'Post to community'),
            ),
          ),
      ],
    );
  }
}
