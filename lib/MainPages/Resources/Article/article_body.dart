import 'package:database_repository/database_repository.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_anchors.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_media_store.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_photo.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_video.dart';

/// One renderer for private previews and published articles. Matching happens
/// before styling, so a term can cross bold/italic runs and links only once.
class ArticleBody extends StatefulWidget {
  const ArticleBody({
    super.key,
    required this.content,
    this.contentFormat = 'quill_delta_v1',
    this.entriesOverride,
    this.coverImage,
    this.articleImages = const [],
    this.videoId,
    this.videoStartSeconds,
    this.privateMediaStore,
    this.published = false,
  });
  final ArticleImage? coverImage;
  final List<ArticleImage> articleImages;
  final String? videoId;
  final int? videoStartSeconds;
  final ArticleMediaStore? privateMediaStore;
  final bool published;
  final String content;
  final String? contentFormat;
  final List<DictionaryEntry>? entriesOverride;
  @override
  State<ArticleBody> createState() => _ArticleBodyState();
}

class _ArticleBodyState extends State<ArticleBody> {
  final _recognizers = <TapGestureRecognizer>[];
  late final _entries = DictionaryRepository.cachedEntries();
  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.entriesOverride != null) return _body(widget.entriesOverride!);
    return FutureBuilder<List<DictionaryEntry>>(
      future: _entries,
      builder: (context, snapshot) => _body(snapshot.data ?? const []),
    );
  }

  Widget _body(List<DictionaryEntry> entries) {
    _clear();
    ArticleDelta doc;
    try {
      if (widget.contentFormat != 'quill_delta_v1') {
        throw const FormatException();
      }
      doc = ArticleDelta.parse(widget.content);
    } on Object {
      return const Text('This article format cannot be displayed.');
    }
    final matches = matchDictionaryTerms(doc.text, entries, maxMatches: 12);
    final recognizers = <DictionaryMatch, TapGestureRecognizer>{};
    for (final m in matches) {
      final r = TapGestureRecognizer()
        ..onTap = () => showDictionaryDefinitionDialog(context, m.entry);
      _recognizers.add(r);
      recognizers[m] = r;
    }
    final lines = <Widget>[];
    final anchors = articleAnchors(widget.content).keys.toList();
    var paragraph = 0;
    final placed = <ArticleImage>{};
    Widget photo(ArticleImage image) => ArticlePhoto(
      image: image,
      privateStore: widget.privateMediaStore,
      zoom: widget.published,
    );
    if (widget.coverImage != null) lines.add(photo(widget.coverImage!));
    if (widget.videoId != null &&
        RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(widget.videoId!)) {
      lines.add(
        ArticleVideoBlock(
          video: ArticleVideo(widget.videoId!, widget.videoStartSeconds ?? 0),
        ),
      );
    }
    final spans = <InlineSpan>[];
    var offset = 0;
    var ordered = 0;
    void finish(Map<dynamic, dynamic> attrs) {
      final heading = attrs['header'] == 2;
      final quote = attrs['blockquote'] == true;
      final list = attrs['list'];
      if (list != 'ordered') ordered = 0;
      final prefix = list == 'bullet'
          ? '• '
          : list == 'ordered'
          ? '${++ordered}. '
          : '';
      lines.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: quote ? const EdgeInsets.only(left: 12) : null,
            decoration: quote
                ? BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                  )
                : null,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: prefix),
                  ...spans,
                ],
              ),
              style: heading
                  ? Theme.of(context).textTheme.titleLarge
                  : Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
          ),
        ),
      );
      for (final image in widget.articleImages.where(
        (i) => i.anchor == anchors[paragraph],
      )) {
        lines.add(photo(image));
        placed.add(image);
      }
      paragraph++;
      spans.clear();
    }

    for (final op in doc.ops) {
      final insert = op['insert'] as String;
      final attrs = op['attributes'] as Map<dynamic, dynamic>? ?? {};
      var local = 0;
      while (local < insert.length) {
        if (insert[local] == '\n') {
          finish(attrs);
          local++;
          offset++;
          continue;
        }
        final endLine = insert.indexOf('\n', local);
        final end = endLine < 0 ? insert.length : endLine;
        var cursor = offset;
        final stop = offset + end - local;
        while (cursor < stop) {
          final match = matches
              .where((m) => m.start <= cursor && m.end > cursor)
              .firstOrNull;
          final next = match != null
              ? (match.end < stop ? match.end : stop)
              : matches
                        .where((m) => m.start > cursor && m.start < stop)
                        .map((m) => m.start)
                        .firstOrNull ??
                    stop;
          spans.add(
            TextSpan(
              text: doc.text.substring(cursor, next),
              style: TextStyle(
                fontWeight: attrs['bold'] == true ? FontWeight.bold : null,
                fontStyle: attrs['italic'] == true ? FontStyle.italic : null,
                color: match != null
                    ? Theme.of(context).colorScheme.primary
                    : null,
                decoration: match != null ? TextDecoration.underline : null,
              ),
              recognizer: match != null ? recognizers[match] : null,
            ),
          );
          cursor = next;
        }
        offset = stop;
        local = end;
      }
    }
    for (final image in widget.articleImages.where(
      (i) => !placed.contains(i),
    )) {
      lines.add(photo(image));
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: lines,
      ),
    );
  }
}
