import 'dart:typed_data';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_media_store.dart';
import 'package:photo_view/photo_view.dart';

class ArticlePhoto extends StatefulWidget {
  const ArticlePhoto({
    super.key,
    required this.image,
    this.privateStore,
    this.zoom = false,
  });
  final ArticleImage image;
  final ArticleMediaStore? privateStore;
  final bool zoom;
  @override
  State<ArticlePhoto> createState() => _ArticlePhotoState();
}

class _ArticlePhotoState extends State<ArticlePhoto> {
  Future<Uint8List>? bytes;
  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(ArticlePhoto old) {
    super.didUpdateWidget(old);
    if (old.image.storagePath != widget.image.storagePath ||
        old.image.generation != widget.image.generation ||
        old.privateStore != widget.privateStore) {
      _read();
    }
  }

  void _read() {
    if (widget.image.url == null) {
      bytes = (widget.privateStore ?? FirebaseArticleMediaStore()).read(
        widget.image,
      );
    }
  }

  Widget _photo(ImageProvider provider) => Semantics(
    image: true,
    label: widget.image.altText.isEmpty
        ? 'Article photo'
        : widget.image.altText,
    child: InkWell(
      onTap: widget.zoom
          ? () => showDialog<void>(
              context: context,
              builder: (context) => Dialog.fullscreen(
                child: Stack(
                  children: [
                    PhotoView(
                      imageProvider: provider,
                      semanticLabel: widget.image.altText,
                    ),
                    SafeArea(
                      child: IconButton.filled(
                        onPressed: () => Navigator.pop(context),
                        tooltip: 'Close photo',
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      child: SizedBox(
        height: 280,
        child: Image(
          image: provider,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => const Text('Photo unavailable.'),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.image.url != null)
          _photo(NetworkImage(widget.image.url!))
        else
          FutureBuilder<Uint8List>(
            future: bytes,
            builder: (context, snapshot) => snapshot.hasData
                ? _photo(MemoryImage(snapshot.data!))
                : Text(
                    snapshot.hasError
                        ? 'Private photo unavailable. Try reopening the draft.'
                        : 'Loading private photo…',
                  ),
          ),
        if (widget.image.caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              widget.image.caption,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    ),
  );
}
