// ignore_for_file: public_member_api_docs
/// Structured photo outside the article's text Delta. A null URL means private.
class ArticleImage {
  const ArticleImage({
    required this.storagePath,
    required this.generation,
    this.url,
    this.caption = '',
    this.altText = '',
    this.anchor = 'end',
  });

  factory ArticleImage.fromMap(Map<String, dynamic> map) => ArticleImage(
    storagePath: map['storagePath'] as String,
    generation: map['generation'] as String,
    url: map['url'] as String?,
    caption: map['caption'] as String? ?? '',
    altText: map['altText'] as String? ?? '',
    anchor: map['anchor'] as String? ?? 'end',
  );

  final String storagePath;
  final String generation;
  final String? url;
  final String caption;
  final String altText;

  /// SHA-256 of paragraph text + occurrence number, or `end`.
  final String anchor;
  ArticleImage copyWith({String? caption, String? altText, String? anchor}) =>
      ArticleImage(
        storagePath: storagePath,
        generation: generation,
        url: url,
        caption: caption ?? this.caption,
        altText: altText ?? this.altText,
        anchor: anchor ?? this.anchor,
      );
  Map<String, dynamic> toMap() => {
    'storagePath': storagePath,
    'generation': generation,
    if (url != null) 'url': url,
    'caption': caption,
    'altText': altText,
    'anchor': anchor,
  };
  static List<ArticleImage> parseList(dynamic value) => value is List
      ? value
            .whereType<Map<dynamic, dynamic>>()
            .map((m) => ArticleImage.fromMap(Map<String, dynamic>.from(m)))
            .toList()
      : [];
}
