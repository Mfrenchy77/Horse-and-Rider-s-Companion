// ignore_for_file: prefer_constructors_over_static_methods
import 'dart:convert';

/// The storage contract is intentionally smaller than Quill's editing model.
class ArticleDelta {
  const ArticleDelta(this.ops, this.text);
  final List<Map<String, dynamic>> ops;
  final String text;
  static const maxBytes = 100 * 1024;
  static const maxOps = 2048;

  static ArticleDelta parse(String content, {bool allowEmpty = false}) {
    if (utf8.encode(content).length > maxBytes) {
      throw const FormatException('Article body must be at most 100 KiB.');
    }
    final data = jsonDecode(content);
    if (data is! List || data.isEmpty || data.length > maxOps) {
      throw const FormatException('Invalid article operations.');
    }
    final ops = <Map<String, dynamic>>[];
    final text = StringBuffer();
    for (final raw in data) {
      if (raw is! Map ||
          raw.keys.any((k) => k != 'insert' && k != 'attributes') ||
          raw['insert'] is! String ||
          (raw['insert'] as String).isEmpty) {
        throw const FormatException('Only text inserts are supported.');
      }
      final insert = raw['insert'] as String;
      if (RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]').hasMatch(insert) ||
          RegExp('</?[a-z][^>]*>', caseSensitive: false).hasMatch(insert)) {
        throw const FormatException(
          'HTML and control characters are not supported.',
        );
      }
      final attrs = raw['attributes'] ?? <String, dynamic>{};
      if (attrs is! Map) throw const FormatException('Invalid attributes.');
      var blocks = 0;
      for (final key in attrs.keys) {
        final value = attrs[key];
        if (key == 'bold' || key == 'italic') {
          if (value != true) {
            throw const FormatException('Invalid inline style.');
          }
        } else if (key == 'header' || key == 'list' || key == 'blockquote') {
          blocks++;
          if (!RegExp(r'^\n+$').hasMatch(insert) ||
              (key == 'header' && value != 2) ||
              (key == 'list' && value != 'bullet' && value != 'ordered') ||
              (key == 'blockquote' && value != true)) {
            throw const FormatException('Invalid block style.');
          }
        } else {
          throw const FormatException('Unsupported style.');
        }
      }
      if (blocks > 1) throw const FormatException('Choose one block style.');
      ops.add(Map<String, dynamic>.from(raw));
      text.write(insert);
    }
    final plain = text.toString();
    if ('\n'.allMatches(plain).length > 1024) {
      throw const FormatException('Article has too many paragraphs.');
    }
    if (!plain.endsWith('\n') || (!allowEmpty && plain.trim().isEmpty)) {
      throw const FormatException('Article needs text and a final newline.');
    }
    return ArticleDelta(ops, plain);
  }
}

/// Deliberate plain clipboard contract, also used by keyboard/context paste.
String articlePlainPaste(String value) => value
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), '');
