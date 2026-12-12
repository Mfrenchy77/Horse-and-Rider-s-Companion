// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_body.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_draft_session.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_media_editor.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_selector.dart';

class ArticleEditorPage extends StatelessWidget {
  const ArticleEditorPage({
    super.key,
    this.draftId,
    this.resourceId,
    this.autoRestoreRecovery = false,
  });

  /// Test-only hook allowing router-backed widget tests to mount the real
  /// `/Resources/Write` and `/Resources/Write/:draftId` routes without live
  /// FirebaseAuth/Firestore instances. Always `null` in production.
  @visibleForTesting
  static ({
    String uid,
    ArticleStore store,
    ArticleRecoveryStore? recovery,
    bool skillSelector,
  })?
  testSessionOverride;

  static Future<bool> Function()? _activeExitGuard;

  /// `GoRoute.onExit` handler for `/Resources/Write` and
  /// `/Resources/Write/:draftId`, ensuring browser Back and programmatic route
  /// exits run the same dirty/busy guard as Editor Back and `PopScope`.
  static Future<bool> handleRouteExit(
    BuildContext context,
    GoRouterState state,
  ) async {
    final guard = _activeExitGuard;
    if (guard == null) return true;
    return guard();
  }

  final String? draftId;
  final String? resourceId;
  final bool autoRestoreRecovery;
  @override
  Widget build(BuildContext context) {
    final override = testSessionOverride;
    if (override != null) {
      return ArticleEditorView(
        key: ValueKey('${override.uid}:$draftId:$resourceId'),
        uid: override.uid,
        draftId: draftId,
        resourceId: resourceId,
        autoRestoreRecovery: autoRestoreRecovery,
        store: override.store,
        recovery: override.recovery,
        skillSelector: override.skillSelector,
      );
    }
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null || !user.emailVerified) {
          return Scaffold(
            appBar: AppBar(title: const Text('Write an article')),
            body: const Center(
              child: Text('Sign in and verify your email to write an article.'),
            ),
          );
        }
        return ArticleEditorView(
          key: ValueKey('${user.uid}:$draftId:$resourceId'),
          uid: user.uid,
          draftId: draftId,
          resourceId: resourceId,
          autoRestoreRecovery: autoRestoreRecovery,
          store: FirebaseArticleStore(),
        );
      },
    );
  }
}

class ArticleEditorView extends StatefulWidget {
  const ArticleEditorView({
    super.key,
    required this.uid,
    required this.store,
    this.draftId,
    this.skillSelector = true,
    this.resourceId,
    this.recovery,
    this.autoRestoreRecovery = false,
  });
  final String uid;
  final String? draftId;
  final ArticleStore store;
  final String? resourceId;
  final ArticleRecoveryStore? recovery;
  final bool skillSelector;
  final bool autoRestoreRecovery;
  @override
  State<ArticleEditorView> createState() => _ArticleEditorViewState();
}

class _ArticleEditorViewState extends State<ArticleEditorView> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  late final quill.QuillController _controller;
  final _focus = FocusNode();
  final _scroll = ScrollController();
  CreateResourceDialogCubit? _skills;
  late final String _id;
  int _revision = 0;
  bool _busy = false;
  bool _loading = false;
  bool _loadFailed = false;
  bool _dirty = false;
  bool _preview = false;
  bool _published = false;
  bool _leavingApproved = false;
  bool _exitCheckInFlight = false;
  String? _error;
  String? _mediaValidationError;
  String? _operation;
  String _saved = 'Private draft · Not saved';
  List<String> _skillIds = [];
  ResourceDraft? _meta;
  ArticleDraftSession? _session;
  ArticleRecoveryRecord? _recoverable;
  String? _conflict;
  late final ArticleRecoveryStore _recovery =
      widget.recovery ?? PreferencesArticleRecovery.shared;

  @override
  void initState() {
    super.initState();
    _id = widget.draftId ?? widget.store.newId();
    _controller = quill.QuillController.basic(
      config: quill.QuillControllerConfig(
        clipboardConfig: quill.QuillClipboardConfig(
          onClipboardPaste: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            if (!mounted || _busy) return true;
            final selection = _controller.selection;
            if (data?.text != null && selection.isValid) {
              final text = articlePlainPaste(data!.text!);
              _controller.replaceText(
                selection.start,
                selection.end - selection.start,
                text,
                TextSelection.collapsed(offset: selection.start + text.length),
              );
            }
            // Never fall through to HTML, Delta or image clipboard paste.
            return true;
          },
        ),
      ),
    );
    _controller.addListener(_changed);
    _title.addListener(_changed);
    _summary.addListener(_changed);
    _loading = true;
    ArticleEditorPage._activeExitGuard = _confirmExit;
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.skillSelector && _skills == null) {
      final app = context.read<AppCubit>().state;
      SkillTreeV2Repository? v2;
      try {
        v2 = context.read<SkillTreeV2Repository>();
      } on ProviderNotFoundException {
        /* Legacy skill fallback. */
      }
      _skills = CreateResourceDialogCubit(
        isEdit: false,
        resource: Resource(skillTreeIds: _skillIds),
        skills: app.allSkills,
        usersProfile: app.usersProfile,
        resourcesRepository: ResourcesRepository(),
        skillTreeV2Repository: v2,
      );
    }
  }

  Future<void> _load() async {
    try {
      ResourceDraft? draft;
      try {
        draft = widget.resourceId != null
            ? await createArticleEditDraft(
                widget.store,
                widget.resourceId!,
                widget.uid,
                draftId: _id,
              )
            : widget.draftId != null
            ? await widget.store.get(_id)
            : null;
      } on Object {
        final backup = await _recovery.read(widget.uid, _id);
        if (backup == null) rethrow;
        draft = backup.draft.copyWith(draftRevision: backup.baseDraftRevision);
        _recoverable = backup;
      }
      if (!mounted) return;
      draft ??= widget.draftId == null
          ? ResourceDraft(
              draftId: _id,
              draftOwnerUid: widget.uid,
              draftRevision: 0,
            )
          : null;
      if (draft == null) {
        final backup = await _recovery.read(widget.uid, _id);
        if (backup != null) {
          draft = backup.draft.copyWith(
            draftRevision: backup.baseDraftRevision,
          );
          _recoverable = backup;
        }
      }
      if (draft == null || draft.draftOwnerUid != widget.uid) {
        throw StateError('Draft not found.');
      }
      if (draft.status != 'editing') {
        throw StateError('This draft has already been published.');
      }
      _meta = draft;
      ArticleDelta.parse(draft.content, allowEmpty: true);
      _controller.document = quill.Document.fromJson(
        jsonDecode(draft.content) as List,
      );
      _title.text = draft.title;
      _summary.text = draft.summary;
      _revision = draft.draftRevision;
      _skillIds = draft.skillTreeIds;
      for (final id in _skillIds) {
        if (!(_skills?.state.resource?.skillTreeIds.contains(id) ?? true)) {
          _skills?.resourceSkillsChanged(id);
        }
      }
      _dirty = false;
      _loadFailed = false;
      _error = null;
      _saved = _revision > 0
          ? 'Private draft · Saved to cloud'
          : 'Private draft · Not saved';
      _session?.removeListener(_sessionChanged);
      _session?.dispose();
      _session = ArticleDraftSession(
        draft: draft,
        revision: _revision,
        store: widget.store,
        recovery: _recovery,
      )..addListener(_sessionChanged);
      _recoverable ??= await _recovery.read(widget.uid, _id);
      if (_recoverable != null &&
          widget.autoRestoreRecovery &&
          _recoverable!.baseDraftRevision == _revision) {
        _recoverable = null;
        _controller.readOnly = false;
        _session!.edit(draft);
      } else {
        if (_recoverable != null) {
          _saved = 'Device recovery available · Review before saving';
        }
        _controller.readOnly = _recoverable != null;
      }
    } on Object catch (e) {
      if (mounted) {
        _loadFailed = true;
        _error = '$e';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _sessionChanged() {
    if (!mounted || _session == null || !_session!.active) return;
    setState(() {
      _dirty = _session!.dirty;
      if (_revision != _session!.revision) _operation = null;
      _revision = _session!.revision;
      _saved = _session!.status;
      if (_conflict == null) _error = _session!.error;
    });
  }

  ResourceDraft _snapshot() {
    final base =
        _meta ?? ResourceDraft(draftId: _id, draftOwnerUid: widget.uid);
    final ids = _skills?.state.resource?.skillTreeIds ?? _skillIds;
    final sorted = List<String>.of(ids)..sort();
    final original = List<String>.of(base.baseSkillTreeIds)..sort();
    return base.copyWith(
      title: _title.text,
      summary: _summary.text,
      content: _content,
      skillTreeIds: List.of(ids),
      skillTreeIdsDirty:
          base.linkedResourceId != null &&
          (sorted.length != original.length ||
              !List.generate(
                sorted.length,
                (i) => sorted[i] == original[i],
              ).every((v) => v)),
    );
  }

  void _changed() {
    if (!mounted || _loading || _session == null || _recoverable != null) {
      return;
    }
    _session!.edit(_snapshot());
  }

  Future<void> _restore() async {
    final record = _recoverable!;
    // An older local base must become a separate draft,
    // never overwrite newer cloud work.
    if (record.baseDraftRevision != _revision) {
      final id = widget.store.newId();
      final copy = ResourceDraft(
        draftId: id,
        draftOwnerUid: widget.uid,
        title:
            // ignore: lines_longer_than_80_chars
            '${record.draft.title.length > 170 ? record.draft.title.substring(0, 170) : record.draft.title} (recovery copy)',
        videoId: record.draft.videoId,
        videoStartSeconds: record.draft.videoStartSeconds,
        summary: record.draft.summary,
        content: record.draft.content,
        skillTreeIds: record.draft.skillTreeIds,
        draftRevision: 0,
      );
      await _recovery.write(
        ArticleRecoveryRecord(draft: copy, baseDraftRevision: 0),
      );
      await _recovery.remove(widget.uid, _id);
      if (mounted) _approvedGo('/Resources/Write/$id?recovered=1');
      return;
    }
    _loading = true;
    _meta = _meta?.copyWith(
      coverImage: record.draft.coverImage,
      articleImages: record.draft.articleImages,
      videoId: record.draft.videoId,
      videoStartSeconds: record.draft.videoStartSeconds,
    );
    _title.text = record.draft.title;
    _summary.text = record.draft.summary;
    _controller.document = quill.Document.fromJson(
      jsonDecode(record.draft.content) as List,
    );
    _skillIds = record.draft.skillTreeIds;
    for (final id in {
      ...?_skills?.state.resource?.skillTreeIds,
      ..._skillIds,
    }) {
      if ((_skills?.state.resource?.skillTreeIds.contains(id) ?? false) !=
          _skillIds.contains(id)) {
        _skills?.resourceSkillsChanged(id);
      }
    }
    _recoverable = null;
    _loading = false;
    _controller.readOnly = false;
    _changed();
    setState(() {});
  }

  String get _content {
    // Quill may decorate URLs automatically. V1 retains their plain text only.
    final ops = _controller.document.toDelta().toJson().map((raw) {
      final op = Map<String, dynamic>.from(raw);
      if (op['attributes'] is Map) {
        final attrs = Map<String, dynamic>.from(op['attributes'] as Map)
          ..remove('link');
        if (attrs.isEmpty) {
          op.remove('attributes');
        } else {
          op['attributes'] = attrs;
        }
      }
      return op;
    }).toList();
    return jsonEncode(ops);
  }

  Future<bool> _save() async {
    if (_mediaValidationError != null) {
      setState(() => _error = _mediaValidationError);
      return false;
    }
    if (_busy) return false;
    _controller.readOnly = true;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      ArticleDelta.parse(_content, allowEmpty: true);
      if (_session == null || !_session!.active || _recoverable != null) {
        return false;
      }
      if (_revision == 0 && !_session!.dirty) _session!.edit(_snapshot());
      final result = await _session!.flush();
      if (!mounted) return false;
      _revision = _session!.revision;
      _dirty = _session!.dirty;
      _saved = _session!.status;
      if (result) {
        _operation = null;
        _meta = _snapshot();
      } else {
        _error = _session!.error;
      }
      return result;
    } on Object catch (e) {
      if (mounted) _error = 'Could not save: $e';
      return false;
    } finally {
      if (mounted) {
        _controller.readOnly = false;
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _publish() async {
    if (_mediaValidationError != null) {
      setState(() => _error = _mediaValidationError);
      return;
    }
    try {
      ArticleDelta.parse(_content);
      if (_title.text.trim().isEmpty) {
        throw const FormatException('Add a title.');
      }
    } on Object catch (e) {
      setState(() => _error = '$e');
      return;
    }
    if ((_dirty || _revision == 0) && !await _save()) return;
    if (!mounted || _session?.active != true) return;
    _controller.readOnly = true;
    setState(() {
      _busy = true;
      _error = null;
    });
    // Reuse on timeout; a retry must not create a second article.
    _operation ??= widget.store.newId();
    try {
      final id = await widget.store.publish(
        _id,
        _revision,
        _operation!,
        expectedArticleRevision: _meta?.baseArticleRevision ?? 0,
      );
      if (!mounted) return;
      _dirty = false;
      _published = true;
      _session?.invalidate();
      await _recovery.remove(widget.uid, _id);
      if (mounted) _approvedGo('/Resources/Article/$id');
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _conflict = [
            'article_changed',
            'skills_changed',
            'target_deleted',
          ].where((c) => '$e'.contains(c)).firstOrNull;
          _error = switch (_conflict) {
            'article_changed' =>
              'The published article changed. Your draft is safe.'
                  ' Review the latest article before publishing.',
            'skills_changed' =>
              'The article’s skill links changed. Your draft is safe.'
                  ' Review the current links before publishing.',
            'target_deleted' =>
              'The published article was deleted.'
                  ' Your private draft is still saved.',
            _ => 'Could not publish: $e',
          };
        });
      }
    } finally {
      if (mounted) {
        _controller.readOnly = false;
        setState(() => _busy = false);
      }
    }
  }

  void _approvedGo(String location) {
    _leavingApproved = true;
    context.go(location);
  }

  Future<bool> _confirmExit() async {
    if (!mounted || _leavingApproved || _published || _loadFailed) {
      return true;
    }
    if (_busy || _exitCheckInFlight) return false;
    _exitCheckInFlight = true;
    try {
      if (!_dirty) {
        await _session?.persist();
        _leavingApproved = true;
        return true;
      }
      if (await _save()) {
        _leavingApproved = true;
        return true;
      }
      if (!mounted) return false;
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Save your draft?'),
          content: const Text(
            'Your latest changes have not been saved to the cloud. '
            'You can keep a copy on this device or keep writing.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'cancel'),
              child: const Text('Keep writing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Keep device copy and leave'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Save draft'),
            ),
          ],
        ),
      );
      if (choice == null ||
          choice == 'cancel' ||
          (choice == 'save' && !await _save())) {
        return false;
      }
      await _session?.persist();
      if (mounted && ((_session?.localSaved ?? false) || !_dirty)) {
        setState(() => _dirty = false);
        _leavingApproved = true;
        return true;
      }
      return false;
    } finally {
      _exitCheckInFlight = false;
    }
  }

  Future<void> _leave() async {
    if (await _confirmExit() && mounted) {
      _approvedGo('/Resources');
    }
  }

  @override
  void dispose() {
    if (identical(ArticleEditorPage._activeExitGuard, _confirmExit)) {
      ArticleEditorPage._activeExitGuard = null;
    }
    final session = _session;
    if (session != null) {
      session
        ..removeListener(_sessionChanged)
        ..cancelAutosave();
      unawaited(session.persist().whenComplete(session.dispose));
    }
    _controller.removeListener(_changed);
    _controller.dispose();
    _title.dispose();
    _summary.dispose();
    _focus.dispose();
    _scroll.dispose();
    _skills?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty && !_busy,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          _meta?.linkedResourceId != null ? 'Edit article' : 'Write an article',
        ),
        leading: IconButton(
          onPressed: _leave,
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: _loading
          ? ShimmerSkeletonScope(
              semanticsLabel: 'Loading draft editor',
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ShimmerSkeletonBox(height: 14, width: 150),
                        SizedBox(height: 16),
                        ShimmerSkeletonBox(height: 52),
                        SizedBox(height: 12),
                        ShimmerSkeletonBox(height: 52, subtle: true),
                        SizedBox(height: 16),
                        ShimmerSkeletonBox(height: 180, subtle: true),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : _loadFailed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error ?? 'Could not open this draft.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _loadFailed = false;
                              _error = null;
                            });
                            _load();
                          },
                          child: const Text('Retry'),
                        ),
                        FilledButton(
                          onPressed: () => _approvedGo('/Resources/Drafts'),
                          child: const Text('Back to My Drafts'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(_saved),
                    if (_recoverable != null)
                      Column(
                        children: [
                          Text(
                            _revision == 0
                                ? 'Device-only draft found.'
                                      ' Continue editing this copy,'
                                      ' or discard it.'
                                : _recoverable!.baseDraftRevision != _revision
                                ? 'Cloud has a newer draft. Restore text, video'
                                      ' and skill links as a separate article'
                                      ' draft, or keep the cloud version.'
                                      ' Photos need reselecting in the'
                                      ' separate copy.'
                                : 'Unsaved changes were found on this device.'
                                      ' Restore them,'
                                      ' or keep the cloud version.',
                          ),
                          TextButton(
                            onPressed: _restore,
                            child: Text(
                              _revision == 0
                                  ? 'Continue editing'
                                  : 'Restore device copy',
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await _recovery.remove(widget.uid, _id);
                              if (!context.mounted) return;
                              if (_revision == 0) {
                                _approvedGo('/Resources/Drafts');
                                return;
                              }
                              setState(() {
                                _recoverable = null;
                                _controller.readOnly = false;
                                _saved = 'Private draft · Saved to cloud';
                              });
                            },
                            child: Text(
                              _revision == 0
                                  ? 'Discard device copy'
                                  : 'Keep cloud version',
                            ),
                          ),
                        ],
                      ),
                    if (_conflict != null &&
                        _meta?.linkedResourceId != null &&
                        _conflict != 'target_deleted')
                      TextButton(
                        onPressed: () => context.push(
                          '/Resources/Article/${_meta!.linkedResourceId}',
                        ),
                        child: const Text('Review current article'),
                      ),
                    const SizedBox(height: 8),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 10),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (_published) const Text('Article published.'),
                    if (!_preview) ...[
                      TextField(
                        key: const Key('articleTitle'),
                        controller: _title,
                        enabled: !_busy && _recoverable == null,
                        maxLength: 200,
                        decoration: const InputDecoration(labelText: 'Title'),
                      ),
                      TextField(
                        controller: _summary,
                        enabled: !_busy && _recoverable == null,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          labelText: 'Short summary (optional)',
                        ),
                      ),
                      const Text(
                        'Paste brings in plain text. '
                        'Use the buttons to format it.',
                      ),
                      IgnorePointer(
                        ignoring: _busy || _recoverable != null,
                        child: Wrap(
                          children: [
                            for (final attr in <quill.Attribute<dynamic>>[
                              quill.Attribute.h2,
                              quill.Attribute.bold,
                              quill.Attribute.italic,
                              quill.Attribute.ul,
                              quill.Attribute.ol,
                              quill.Attribute.blockQuote,
                            ])
                              quill.QuillToolbarToggleStyleButton(
                                controller: _controller,
                                attribute: attr,
                                options:
                                    quill.QuillToolbarToggleStyleButtonOptions(
                                      tooltip: attr.key == 'header'
                                          ? 'Heading'
                                          : null,
                                      iconData: attr.key == 'header'
                                          ? Icons.title
                                          : null,
                                    ),
                              ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 340,
                        child: IgnorePointer(
                          ignoring: _busy || _recoverable != null,
                          child: quill.QuillEditor(
                            controller: _controller,
                            focusNode: _focus,
                            scrollController: _scroll,
                            config: quill.QuillEditorConfig(
                              onKeyPressed: (event, _) {
                                final keyboard = HardwareKeyboard.instance;
                                if (event.logicalKey ==
                                    LogicalKeyboardKey.tab) {
                                  if (event is KeyDownEvent) {
                                    if (keyboard.isShiftPressed) {
                                      _focus.previousFocus();
                                    } else {
                                      _focus.nextFocus();
                                    }
                                  }
                                  return KeyEventResult.handled;
                                }
                                final modifier =
                                    keyboard.isControlPressed ||
                                    keyboard.isMetaPressed;
                                final unsupported =
                                    const [
                                      LogicalKeyboardKey.keyG,
                                      LogicalKeyboardKey.keyU,
                                      LogicalKeyboardKey.keyK,
                                      LogicalKeyboardKey.keyM,
                                      LogicalKeyboardKey.backquote,
                                      LogicalKeyboardKey.tilde,
                                      LogicalKeyboardKey.digit1,
                                      LogicalKeyboardKey.digit3,
                                      LogicalKeyboardKey.digit4,
                                      LogicalKeyboardKey.digit5,
                                      LogicalKeyboardKey.digit6,
                                    ].contains(event.logicalKey) ||
                                    (keyboard.isShiftPressed &&
                                        const [
                                          LogicalKeyboardKey.keyS,
                                          LogicalKeyboardKey.keyC,
                                        ].contains(event.logicalKey));
                                return modifier && unsupported
                                    ? KeyEventResult.handled
                                    : null;
                              },
                              padding: const EdgeInsets.all(12),
                            ),
                          ),
                        ),
                      ),
                      ArticleMediaEditor(
                        draft: _snapshot(),
                        enabled: !_busy && _recoverable == null,
                        prepareDraft: _save,
                        onValidation: (error) =>
                            setState(() => _mediaValidationError = error),
                        onBusy: (busy) {
                          if (mounted) setState(() => _busy = busy);
                        },
                        onChanged: (draft) {
                          _meta = draft;
                          _changed();
                        },
                      ),
                      if (_skills != null)
                        BlocBuilder<
                          CreateResourceDialogCubit,
                          CreateResourceDialogState
                        >(
                          bloc: _skills,
                          builder: (context, state) => ResourceSkillSelector(
                            state: state,
                            enabled: !_busy && _recoverable == null,
                            onSearchChanged: _skills!.searchSkills,
                            onSubjectFilterChanged:
                                _skills!.skillSubjectFilterChanged,
                            onCategoryFilterChanged:
                                _skills!.categoryFilterChanged,
                            showCategoryFilter: true,
                            onToggleSkill: (id) {
                              _skills!.resourceSkillsChanged(id);
                              _changed();
                            },
                            onSelectSuggestedSkill: (id) {
                              _skills!.selectSuggestedSkill(id);
                              _changed();
                            },
                            onRetryLoadSkills: _skills!.retryLoadSkills,
                          ),
                        ),
                    ] else ...[
                      const Text('Preview — only you can see this draft.'),
                      Text(
                        _title.text.trim().isEmpty
                            ? 'Untitled article'
                            : _title.text,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      if (_controller.document.toPlainText().trim().isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('Add some article text to preview it.'),
                        )
                      else
                        ArticleBody(
                          content: _content,
                          coverImage: _meta?.coverImage,
                          articleImages: _meta?.articleImages ?? const [],
                          videoId: _meta?.videoId,
                          videoStartSeconds: _meta?.videoStartSeconds,
                        ),
                    ],
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed:
                              _busy ||
                                  _recoverable != null ||
                                  _mediaValidationError != null
                              ? null
                              : _save,
                          child: const Text('Save draft'),
                        ),
                        TextButton(
                          onPressed:
                              _busy ||
                                  _recoverable != null ||
                                  _mediaValidationError != null
                              ? null
                              : () async {
                                  if (_preview) {
                                    setState(() => _preview = false);
                                    return;
                                  }
                                  if ((!_dirty && _revision > 0) ||
                                      await _save()) {
                                    if (mounted) {
                                      setState(() => _preview = true);
                                    }
                                  }
                                },
                          child: Text(_preview ? 'Keep writing' : 'Preview'),
                        ),
                        FilledButton(
                          onPressed:
                              _busy ||
                                  _recoverable != null ||
                                  _mediaValidationError != null
                              ? null
                              : _publish,
                          child: Text(
                            _busy
                                ? 'Saving…'
                                : _meta?.linkedResourceId != null
                                ? 'Publish updates'
                                : 'Publish',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    ),
  );
}
