import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_anchors.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_media_store.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_photo.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_video.dart';
import 'package:image_picker/image_picker.dart';

class ArticleMediaEditor extends StatefulWidget {
  const ArticleMediaEditor({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.prepareDraft,
    required this.onBusy,
    required this.onValidation,
    this.enabled = true,
    this.mediaStore,
  });
  final ResourceDraft draft;
  final ValueChanged<ResourceDraft> onChanged;
  final Future<bool> Function() prepareDraft;
  final ValueChanged<bool> onBusy;
  final ValueChanged<String?> onValidation;
  final bool enabled;
  final ArticleMediaStore? mediaStore;
  @override
  State<ArticleMediaEditor> createState() => _ArticleMediaEditorState();
}

class _ArticleMediaEditorState extends State<ArticleMediaEditor> {
  final video = TextEditingController();
  String? error;
  bool uploading = false;
  @override
  void initState() {
    super.initState();
    _syncVideoField();
  }

  bool _matchesCurrentText() {
    try {
      final parsed = ArticleVideo.parse(video.text);
      return parsed?.id == widget.draft.videoId &&
          parsed?.startSeconds == widget.draft.videoStartSeconds;
    } on FormatException {
      return false;
    }
  }

  @override
  void didUpdateWidget(covariant ArticleMediaEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.draft.videoId != widget.draft.videoId ||
            oldWidget.draft.videoStartSeconds !=
                widget.draft.videoStartSeconds) &&
        !_matchesCurrentText()) {
      _syncVideoField();
    }
  }

  void _syncVideoField() {
    final nextText = widget.draft.videoId == null
        ? ''
        : ArticleVideo(
            widget.draft.videoId!,
            widget.draft.videoStartSeconds ?? 0,
          ).watchUri.toString();
    if (video.text != nextText) {
      video.text = nextText;
    }
  }

  @override
  void dispose() {
    video.dispose();
    super.dispose();
  }

  Future<void> _pick(bool cover) async {
    if (!widget.enabled ||
        uploading ||
        !await widget.prepareDraft() ||
        !mounted) {
      return;
    }
    XFile? selected;
    try {
      selected = await ImagePicker().pickImage(source: ImageSource.gallery);
    } on Object {
      if (mounted) {
        setState(() => error = 'Could not open your photos. Try again.');
      }
      return;
    }
    if (selected == null || !mounted) return;
    setState(() {
      uploading = true;
      error = null;
    });
    widget.onBusy(true);
    try {
      final image = await (widget.mediaStore ?? FirebaseArticleMediaStore())
          .upload(
            widget.draft.draftOwnerUid,
            widget.draft.draftId,
            selected.name,
            await selected.readAsBytes(),
          );
      if (!mounted) return;
      widget.onChanged(
        cover
            ? widget.draft.copyWith(coverImage: image)
            : widget.draft.copyWith(
                articleImages: [...widget.draft.articleImages, image],
              ),
      );
    } on Object catch (e) {
      if (mounted) setState(() => error = 'Could not upload this photo. $e');
    } finally {
      if (mounted) {
        setState(() => uploading = false);
        widget.onBusy(false);
      }
    }
  }

  void _update(int index, ArticleImage image) {
    if (index < 0) {
      widget.onChanged(widget.draft.copyWith(coverImage: image));
      return;
    }
    final photos = List<ArticleImage>.of(widget.draft.articleImages)
      ..[index] = image;
    widget.onChanged(widget.draft.copyWith(articleImages: photos));
  }

  Widget _slot(ArticleImage image, int index) {
    final anchors = articleAnchors(widget.draft.content);
    final validAnchor =
        image.anchor == 'end' || anchors.containsKey(image.anchor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(index < 0 ? 'Cover photo' : 'Teaching photo ${index + 1}'),
        ArticlePhoto(image: image, privateStore: widget.mediaStore),
        TextFormField(
          key: ValueKey('${image.storagePath}:caption'),
          initialValue: image.caption,
          enabled: widget.enabled && !uploading,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Caption (optional)'),
          onChanged: (v) => _update(index, image.copyWith(caption: v)),
        ),
        TextFormField(
          key: ValueKey('${image.storagePath}:alt'),
          initialValue: image.altText,
          enabled: widget.enabled && !uploading,
          maxLength: 300,
          decoration: const InputDecoration(
            labelText: 'Photo description for screen readers (optional)',
          ),
          onChanged: (v) => _update(index, image.copyWith(altText: v)),
        ),
        if (index >= 0)
          DropdownButtonFormField<String>(
            key: ValueKey('${image.storagePath}:${image.anchor}'),
            initialValue: validAnchor ? image.anchor : 'end',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Place photo'),
            items: [
              const DropdownMenuItem(value: 'end', child: Text('At the end')),
              ...anchors.entries.map(
                (a) => DropdownMenuItem(
                  value: a.key,
                  child: Text(
                    'After: ${a.value}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: widget.enabled && !uploading
                ? (v) {
                    if (v != null) _update(index, image.copyWith(anchor: v));
                  }
                : null,
          ),
        if (!validAnchor && index >= 0)
          const Text(
            'The original paragraph changed. This photo will appear at the '
            'end; choose a new position if needed.',
          ),
        TextButton.icon(
          onPressed: !widget.enabled || uploading
              ? null
              : () => widget.onChanged(
                  index < 0
                      ? widget.draft.copyWith(coverImage: null)
                      : widget.draft.copyWith(
                          articleImages: List.of(widget.draft.articleImages)
                            ..removeAt(index),
                        ),
                ),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Remove photo'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('Photos and YouTube'),
    childrenPadding: const EdgeInsets.all(12),
    children: [
      const Text(
        'Add a cover and up to two teaching photos. A phone photo that has '
        'not finished uploading may need reselecting after an app restart. '
        'Photos are private until you publish. GIFs are saved as still photos.',
      ),
      if (widget.draft.coverImage != null) _slot(widget.draft.coverImage!, -1),
      for (var i = 0; i < widget.draft.articleImages.length; i++)
        _slot(widget.draft.articleImages[i], i),
      Wrap(
        spacing: 8,
        children: [
          if (widget.draft.coverImage == null)
            OutlinedButton(
              onPressed: !widget.enabled || uploading
                  ? null
                  : () => _pick(true),
              child: const Text('Add cover photo'),
            ),
          if (widget.draft.articleImages.length < 2)
            OutlinedButton(
              onPressed: !widget.enabled || uploading
                  ? null
                  : () => _pick(false),
              child: const Text('Add teaching photo'),
            ),
        ],
      ),
      if (uploading) const Text('Uploading private photo…'),
      TextField(
        controller: video,
        enabled: widget.enabled && !uploading,
        decoration: const InputDecoration(
          labelText: 'YouTube link (optional)',
          helperText:
              'Titles are not fetched; some videos cannot play inside other '
              'apps.',
        ),
        onChanged: (value) {
          try {
            final parsed = ArticleVideo.parse(value);
            widget.onValidation(null);
            setState(() => error = null);
            widget.onChanged(
              widget.draft.copyWith(
                videoId: parsed?.id,
                videoStartSeconds: parsed?.startSeconds,
              ),
            );
          } on FormatException catch (e) {
            widget.onValidation(e.message);
            setState(() => error = e.message);
          }
        },
      ),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}
