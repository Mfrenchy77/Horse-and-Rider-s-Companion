import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';

/// Keeps the existing comment/rating/skill actions and pre-catalogue loader.
class ArticleReaderPage extends StatelessWidget {
  const ArticleReaderPage({super.key, required this.id});
  final String id;
  static const name = 'ResourceArticle';
  @override
  Widget build(BuildContext context) => ResourceCommentPage(id: id);
}
