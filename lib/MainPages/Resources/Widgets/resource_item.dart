// ignore_for_file: lines_longer_than_80_chars

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/ratings_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_info_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_rating_buttons.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:super_banners/super_banners.dart';

class ResourcesItem extends StatelessWidget {
  const ResourcesItem({
    super.key,
    required this.resource,
    required this.isResourceList,
    this.fromSkillTree = false,
  });

  final Resource resource;

  /// If true, show list-only elements (ratings row/buttons).
  final bool isResourceList;
  final bool fromSkillTree;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AppCubit>();
    final isNew =
        resource.lastEditDate != null &&
        context.select((AppCubit c) => c.isNewResource(resource));

    // Avoid mutating the incoming model in a widget; ensure non-null list
    final resourceForUi = resource.usersWhoRated == null
        ? resource.copyWith(usersWhoRated: <BaseListItem>[])
        : resource;

    final isVideo =
        resource.type != ResourceType.article &&
        youtubeWatchUri(resource.url) != null;

    void openComments({bool focusComments = false}) {
      final id = resource.id ?? '';
      if (id.isEmpty) {
        cubit.createError('Missing resource id');
        return;
      }
      final routeName =
          resource.type == ResourceType.article && !focusComments
          ? ArticleReaderPage.name
          : ResourceCommentPage.name;
      final query = focusComments ? const {'focus': 'comments'} : const <String, String>{};
      if (fromSkillTree) {
        cubit.selectResource(resource);
        context.goNamed(
          routeName,
          pathParameters: {ResourceCommentPage.pathParams: id},
          queryParameters: query,
        );
        return;
      }
      context.pushNamed(
        routeName,
        pathParameters: {ResourceCommentPage.pathParams: id},
        queryParameters: query,
      );
    }

    return AppSurfaceCard(
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            hoverColor: AppTokens.hoverOverlay(context),
            highlightColor: AppTokens.pressOverlay(context),
            focusColor: AppTokens.focusOverlay(context),
            splashColor: AppTokens.pressOverlay(context),
            onTap: isVideo
                ? () => cubit.openResource(url: resource.url)
                : openComments,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResourceInfoBar(
                  key: const Key('ResourceInfoBar'),
                  resource: resourceForUi,
                ),
                if (isResourceList)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTokens.spaceMd,
                      0,
                      AppTokens.spaceMd,
                      AppTokens.spaceSm + 4,
                    ),
                    child: Column(
                      children: [
                        const Divider(height: AppTokens.spaceMd),
                        RatingsBar(isNew: isNew, resource: resourceForUi),
                        ResourceRatingButtons(
                          key: const Key('ResourceRatingButtons'),
                          resource: resourceForUi,
                        ),
                      ],
                    ),
                  ),
                if (isVideo && !isResourceList && resource.id != null)
                  Center(
                    child: TextButton(
                      onPressed: () => openComments(focusComments: true),
                      child: const Text('Comments'),
                    ),
                  ),
              ],
            ),
          ),
          if (isNew)
            const Positioned(
              top: 0,
              left: 0,
              child: IgnorePointer(
                child: CornerBanner(
                  bannerColor: Colors.blue,
                  elevation: 4,
                  child: Text('New'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
