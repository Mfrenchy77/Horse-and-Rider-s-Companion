// lib/MainPages/Resources/Widgets/create_comment_dialog.dart
import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/AddCommentDialog/cubit/comment_cubit.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class CreateCommentDialog extends StatelessWidget {
  const CreateCommentDialog({
    super.key,
    this.comment,
    required this.isEdit,
    required this.resource,
    required this.usersProfile,
  });

  final bool isEdit;
  final Comment? comment;
  final Resource resource;
  final RiderProfile usersProfile;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CommentCubit(
        comment: comment,
        resource: resource,
        usersProfile: usersProfile,
        resourcesRepository:
            context.read<ResourcesStore?>() ??
            context.read<ResourcesRepository?>(),
      )..setEdit(isEdit: isEdit),
      child: _CreateCommentDialogBody(
        isEdit: isEdit,
        comment: comment,
        resource: resource,
        usersProfile: usersProfile,
      ),
    );
  }
}

class _CreateCommentDialogBody extends StatefulWidget {
  const _CreateCommentDialogBody({
    required this.isEdit,
    required this.comment,
    required this.resource,
    required this.usersProfile,
  });

  final bool isEdit;
  final Comment? comment;
  final Resource resource;
  final RiderProfile usersProfile;

  @override
  State<_CreateCommentDialogBody> createState() =>
      _CreateCommentDialogBodyState();
}

class _CreateCommentDialogBodyState extends State<_CreateCommentDialogBody> {
  late final quill.QuillController _controller;
  final _editorFocus = FocusNode();
  bool _canSend = false;
  String? _replyPreview;

  // Older comments may contain plain text instead of a Quill Delta.
  quill.Document _documentFrom(String? value) {
    if (value == null || value.isEmpty) return quill.Document();
    try {
      return quill.Document.fromJson(jsonDecode(value) as List<dynamic>);
    } on Object {
      return quill.Document()..insert(0, value);
    }
  }

  @override
  void initState() {
    super.initState();

    final original = widget.comment?.comment;
    if (!widget.isEdit && original != null) {
      _replyPreview = _documentFrom(original).toPlainText().trim();
    }
    _controller = quill.QuillController(
      document: widget.isEdit ? _documentFrom(original) : quill.Document(),
      selection: const TextSelection.collapsed(offset: 0),
    );

    // Seed the cubit with the initial JSON *after* first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final jsonStr = jsonEncode(_controller.document.toDelta().toJson());
      context.read<CommentCubit>().updateCommentMessage(jsonStr);
    });

    _recomputeCanSend();
    _controller.addListener(_onDocChanged);
  }

  void _onDocChanged() {
    if (!mounted) return;

    // Update local "can send" based on visible plain text
    _recomputeCanSend();

    // Push JSON to cubit (recommended storage for Quill)
    final jsonStr = jsonEncode(_controller.document.toDelta().toJson());
    context.read<CommentCubit>().updateCommentMessage(jsonStr);
  }

  void _recomputeCanSend() {
    final plain = _controller.document.toPlainText().trim();
    final next = plain.length >= 3;
    if (next != _canSend) {
      setState(() => _canSend = next);
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onDocChanged)
      ..dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final cubit = context.read<CommentCubit>();
    if (!_canSend || _controller.readOnly) return;
    _editorFocus.unfocus();
    _controller.readOnly = true;
    await cubit.sendComment();
    if (!mounted) return;
    if (cubit.state.status != CommentStatus.success) {
      _controller.readOnly = false;
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(widget.isEdit ? 'Comment updated.' : 'Comment posted.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final status = context.select((CommentCubit c) => c.state.status);
    final sending = status == CommentStatus.loading;
    return PopScope<void>(canPop: !sending, child: _dialog(context, status));
  }

  Widget _dialog(BuildContext context, CommentStatus status) {
    final theme = Theme.of(context);
    final sending = status == CommentStatus.loading;
    final deleted =
        status == CommentStatus.resourceDeleted ||
        status == CommentStatus.commentDeleted;
    final error = switch (status) {
      CommentStatus.resourceDeleted =>
        'This resource was deleted. You can still copy your comment.',
      CommentStatus.commentDeleted =>
        'That comment was deleted. You can still copy your text.',
      CommentStatus.failure =>
        'We couldn’t save your comment. Please try again.',
      _ => null,
    };

    final titleText = widget.comment == null && !widget.isEdit
        ? 'Commenting on ${widget.resource.name ?? 'Resource'}'
        : widget.comment != null && !widget.isEdit
        ? 'Replying to ${widget.comment!.user?.name ?? 'User'}'
        : 'Edit comment';

    final screen = MediaQuery.of(context).size;
    final maxW = screen.width.clamp(320.0, 720.0);
    final editorHeight = (screen.height.clamp(360.0, 640.0) - 200).clamp(
      180.0,
      440.0,
    );

    return AppGlassDialog(
      maxWidth: 720,
      density: AppGlassDensity.frosted,
      scrollable: false,
      title: Text(titleText, textAlign: TextAlign.center),
      content: SizedBox(
        width: maxW,
        height: editorHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_replyPreview != null) ...[
              Divider(
                thickness: 2,
                indent: 20,
                endIndent: 20,
                color: theme.primaryColor,
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SelectableText(
                    _replyPreview!,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              Divider(
                thickness: 2,
                indent: 20,
                endIndent: 20,
                color: theme.primaryColor,
              ),
            ],

            const SizedBox(height: 8),

            // Comments only need basic inline formatting.
            IgnorePointer(
              ignoring: sending,
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final attribute in [
                      quill.Attribute.bold,
                      quill.Attribute.italic,
                      quill.Attribute.underline,
                      quill.Attribute.strikeThrough,
                    ])
                      quill.QuillToolbarToggleStyleButton(
                        controller: _controller,
                        attribute: attribute,
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Editor
            Expanded(
              child: ListenableBuilder(
                listenable: _editorFocus,
                builder: (context, child) {
                  final theme = Theme.of(context);
                  final radius = BorderRadius.circular(AppTokens.radiusSm);
                  final selected =
                      _editorFocus.hasFocus &&
                      theme.brightness == Brightness.dark;
                  return DecoratedBox(
                    decoration: selected
                        ? AppTokens.selectedSurfaceDecoration(radius)
                        : BoxDecoration(
                            border: Border.all(color: theme.dividerColor),
                            borderRadius: radius,
                          ),
                    child: child,
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: quill.QuillEditor.basic(
                    controller: _controller,
                    focusNode: _editorFocus,
                    config: quill.QuillEditorConfig(
                      placeholder: widget.isEdit
                          ? 'Edit your comment...'
                          : 'Enter your comment...',
                      autoFocus: true,
                      expands: true,
                      keyboardAppearance: Theme.of(context).brightness,
                    ),
                  ),
                ),
              ),
            ),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: sending ? null : () => Navigator.of(context).pop(),
          child: Text(deleted ? 'Close' : 'Cancel'),
        ),
        if (!deleted)
          FilledButton.tonalIcon(
            icon: const Icon(Icons.send),
            onPressed: _canSend && !sending ? _send : null,
            label: Text(sending ? 'Sending…' : 'Send Comment'),
          ),
      ],
    );
  }
}
