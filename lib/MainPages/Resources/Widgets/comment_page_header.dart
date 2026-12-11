import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/CommonWidgets/gap.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_body.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/reource_comment_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_info_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_rating_buttons.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class CommentPageHeader extends StatelessWidget {
  const CommentPageHeader({super.key, required this.resource});
  final Resource resource;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: AppSurfaceCard(
            padding: EdgeInsets.zero,
            child: ResourceInfoBar(
              resource: resource,
              canOpenArticle: false,
              isDetailHeader: true,
              key: const Key('ResourceInfoBar'),
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ResourcesSpotlightTour.isTourActive,
          builder: (context, tourActive, child) => KeyedSubtree(
            key: tourActive ? ResourcesSpotlightTour.ratingButtonsKey : null,
            child: child!,
          ),
          child: ResourceRatingButtons(
            resource: resource,
            canOpenComments: false,
          ),
        ),
        if (resource.type == ResourceType.article)
          Padding(
            padding: const EdgeInsets.all(16),
            child: ArticleBody(
              coverImage: resource.coverImage,
              articleImages: resource.articleImages,
              videoId: resource.videoId,
              videoStartSeconds: resource.videoStartSeconds,
              published: true,
              content: resource.content ?? '',
              contentFormat: resource.contentFormat,
            ),
          ),
        smallGap(),
        Divider(color: Theme.of(context).primaryColor, endIndent: 5, indent: 5),
        ValueListenableBuilder<bool>(
          valueListenable: ResourcesSpotlightTour.isTourActive,
          builder: (context, tourActive, child) => KeyedSubtree(
            key: tourActive ? ResourcesSpotlightTour.commentsAreaKey : null,
            child: child!,
          ),
          child: ResourceCommentBar(
            resource: resource,
            key: const Key('ResourceCommentBar'),
          ),
        ),
        Divider(color: Theme.of(context).primaryColor, endIndent: 5, indent: 5),
      ],
    );
  }
}
