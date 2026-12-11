// ignore_for_file: experimental_member_use
import 'dart:convert';
import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_body.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_selector.dart';

class ArticleEditorPage extends StatelessWidget {
  const ArticleEditorPage({super.key, this.draftId});
  final String? draftId;
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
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
        key: ValueKey('${user.uid}:$draftId'),
        uid: user.uid,
        draftId: draftId,
        store: FirebaseArticleStore(),
      );
    },
  );
}

class ArticleEditorView extends StatefulWidget {
  const ArticleEditorView({
    super.key,
    required this.uid,
    required this.store,
    this.draftId,
    this.skillSelector = true,
  });
  final String uid;
  final String? draftId;
  final ArticleStore store;
  final bool skillSelector;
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
  String? _error;
  String? _operation;
  String _saved = 'Private draft · Not saved';
  List<String> _skillIds = [];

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
    if (widget.draftId != null) {
      _loading = true;
      _load();
    }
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
      final draft = await widget.store.get(_id);
      if (!mounted) return;
      if (draft == null || draft.draftOwnerUid != widget.uid) {
        throw StateError('Draft not found.');
      }
      if (draft.status != 'editing') {
        throw StateError('This draft has already been published.');
      }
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
      _saved = 'Private draft · Saved to cloud';
    } on Object catch (e) {
      if (mounted) {
        _loadFailed = true;
        _error = '$e';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _changed() {
    if (!mounted || _loading) return;
    setState(() {
      _dirty = true;
      _saved = 'Private draft · Unsaved changes';
    });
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
    if (_busy) return false;
    _controller.readOnly = true;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      ArticleDelta.parse(_content, allowEmpty: true);
      _skillIds = _skills?.state.resource?.skillTreeIds ?? _skillIds;
      await widget.store.save(
        ResourceDraft(
          draftId: _id,
          draftOwnerUid: widget.uid,
          title: _title.text,
          summary: _summary.text,
          content: _content,
          draftRevision: _revision + 1,
          skillTreeIds: _skillIds,
        ),
        expectedRevision: _revision,
      );
      if (!mounted) return false;
      _revision++;
      _dirty = false;
      _operation = null;
      _saved = 'Private draft · Saved to cloud';
      return true;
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
    if (!mounted) return;
    _controller.readOnly = true;
    setState(() {
      _busy = true;
      _error = null;
    });
    // Reuse on timeout; a retry must not create a second article.
    _operation ??= widget.store.newId();
    try {
      final id = await widget.store.publish(_id, _revision, _operation!);
      if (!mounted) return;
      _dirty = false;
      _published = true;
      context.go('/Resources/Article/$id');
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Could not publish: $e');
    } finally {
      if (mounted) {
        _controller.readOnly = false;
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (_dirty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Save your draft?'),
          content: const Text(
            'Your latest changes have not been saved to the cloud.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'cancel'),
              child: const Text('Keep writing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Discard changes'),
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
        return;
      }
    }
    if (mounted) {
      setState(() => _dirty = false);
      context.go('/Resources');
    }
  }

  @override
  void dispose() {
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
        title: const Text('Write an article'),
        leading: IconButton(
          onPressed: _leave,
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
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
                          onPressed: () => context.go('/Resources/Drafts'),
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
                        enabled: !_busy,
                        maxLength: 200,
                        decoration: const InputDecoration(labelText: 'Title'),
                      ),
                      TextField(
                        controller: _summary,
                        enabled: !_busy,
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
                        ignoring: _busy,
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
                          ignoring: _busy,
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
                      if (_skills != null)
                        BlocBuilder<
                          CreateResourceDialogCubit,
                          CreateResourceDialogState
                        >(
                          bloc: _skills,
                          builder: (context, state) => ResourceSkillSelector(
                            state: state,
                            enabled: !_busy,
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
                        ArticleBody(content: _content),
                    ],
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _busy ? null : _save,
                          child: const Text('Save draft'),
                        ),
                        TextButton(
                          onPressed: _busy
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
                          onPressed: _busy ? null : _publish,
                          child: Text(_busy ? 'Saving…' : 'Publish'),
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
