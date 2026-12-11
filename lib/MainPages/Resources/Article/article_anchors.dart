import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';

/// Text fingerprints survive paragraph insertions. Changed/deleted anchors fall
/// back to the end; duplicate paragraphs use their occurrence within the body.
Map<String, String> articleAnchors(String content) {
  final counts = <String, int>{};
  final result = <String, String>{};
  for (final text in ArticleDelta.parse(
    content,
    allowEmpty: true,
  ).text.split('\n')..removeLast()) {
    final hash = sha256.convert(utf8.encode(text)).toString();
    final count = counts.update(hash, (v) => v + 1, ifAbsent: () => 0);
    result['$hash:$count'] = text.trim().isEmpty ? '(Empty paragraph)' : text;
  }
  return result;
}
