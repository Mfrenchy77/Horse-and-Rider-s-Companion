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
import 'package:horseandriderscompanion/MainPages/Resources/resource_web_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:super_banners/super_banners.dart';

/// Whether [resource] has a valid article ID or HTTP(S) web destination.
bool canOpenResourceDirect(Resource resource) {
  if (resource.type == ResourceType.article) {
    return resource.id?.trim().isNotEmpty ?? false;
  }
  return resourceWebUri(resource.url) != null;
}

/// Opens [resource] directly according to its content type:
/// - Articles push [ArticleReaderPage].
/// - YouTube/video, PDF, or external-only links launch via [AppCubit.openResource].
/// - Other valid web links push [ResourceWebPage] so Back returns cleanly.
Future<void> openResourceDirect(
  BuildContext context,
  Resource resource,
) async {
  final cubit = context.read<AppCubit>();
  if (resource.type == ResourceType.article) {
    final id = resource.id?.trim() ?? '';
    if (id.isEmpty) {
      cubit.createError('Missing resource id');
      return;
    }
    await context.pushNamed(
      ArticleReaderPage.name,
      pathParameters: {ResourceCommentPage.pathParams: id},
    );
    return;
  }

  final uri = resourceWebUri(resource.url);
  if (uri == null) {
    cubit.createError('This resource does not have a valid link.');
    return;
  }
  final link = uri.toString();
  final isPdf = resource.type == ResourceType.pdf;
  if (resourceIsVideo(resource) ||
      isPdf ||
      shouldOpenResourceExternally(
        link,
        blocksEmbedding: resource.blocksEmbedding,
      )) {
    await cubit.openResource(url: link);
    return;
  }

  final rawTitle = resource.name?.trim();
  final title = (rawTitle == null || rawTitle.isEmpty)
      ? 'Untitled'
      : rawTitle;
  await context.pushNamed(
    ResourceWebPage.name,
    pathParameters: {
      ResourceWebPage.urlPathParams: link,
      ResourceWebPage.titlePathParams: title,
    },
    queryParameters: {
      if (resource.id case final id? when id.isNotEmpty)
        ResourceWebPage.resourceIdQueryParam: id,
    },
  );
}

/// Opens a [Resource] using the legacy row routing/launch behavior (YouTube
/// in the Resources feed (YouTube external launch, full article reader, or
/// comments/details page).
Future<void> openResourceFromFeed(
  BuildContext context,
  Resource resource, {
  bool fromSkillTree = false,
  bool focusComments = false,
}) async {
  final cubit = context.read<AppCubit>();
  final isVideo =
      resource.type != ResourceType.article &&
      youtubeWatchUri(resource.url) != null;
  if (isVideo && !focusComments) {
    await cubit.openResource(url: resource.url);
    return;
  }

  final id = resource.id ?? '';
  if (id.isEmpty) {
    cubit.createError('Missing resource id');
    return;
  }
  final routeName = resource.type == ResourceType.article && !focusComments
      ? ArticleReaderPage.name
      : ResourceCommentPage.name;
  final query = focusComments
      ? const {'focus': 'comments'}
      : const <String, String>{};
  if (fromSkillTree) {
    cubit.selectResource(resource);
    context.goNamed(
      routeName,
      pathParameters: {ResourceCommentPage.pathParams: id},
      queryParameters: query,
    );
    return;
  }
  await context.pushNamed(
    routeName,
    pathParameters: {ResourceCommentPage.pathParams: id},
    queryParameters: query,
  );
}

class ResourcesItem extends StatefulWidget {
  const ResourcesItem({
    super.key,
    required this.resource,
    required this.isResourceList,
    this.fromSkillTree = false,
    this.fullBleed = false,
    this.isOpening = false,
    this.bandColor,
    this.bandGradient,
    this.horizontalPadding = AppTokens.spaceMd,
    this.selectedDetailsExpanded,
    this.onDetailsChanged,
    this.anchorKey,
  });

  final Resource resource;

  /// If true, show list-only elements (ratings row/buttons).
  final bool isResourceList;
  final bool fromSkillTree;

  /// Renders as a full-bleed alternating-shade band with collapsible details
  /// instead of a boxed [AppSurfaceCard].
  final bool fullBleed;
  final bool isOpening;
  final Color? bandColor;
  final Gradient? bandGradient;
  final double horizontalPadding;
  final bool? selectedDetailsExpanded;
  final ValueChanged<bool>? onDetailsChanged;
  final GlobalKey? anchorKey;

  @override
  State<ResourcesItem> createState() => _ResourcesItemState();
}

class _ResourcesItemState extends State<ResourcesItem> {
  bool _detailsExpanded = false;

  @override
  void initState() {
    super.initState();
    _detailsExpanded = widget.selectedDetailsExpanded ?? false;
  }

  @override
  void didUpdateWidget(covariant ResourcesItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedDetailsExpanded != oldWidget.selectedDetailsExpanded &&
        widget.selectedDetailsExpanded != null) {
      _detailsExpanded = widget.selectedDetailsExpanded!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final resource = widget.resource;
    final cubit = context.read<AppCubit>();
    final isNew =
        resource.lastEditDate != null &&
        context.select((AppCubit c) => c.isNewResource(resource));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    // Avoid mutating the incoming model in a widget; ensure non-null list
    final resourceForUi = resource.usersWhoRated == null
        ? resource.copyWith(usersWhoRated: <BaseListItem>[])
        : resource;

    final isVideo =
        resource.type != ResourceType.article &&
        youtubeWatchUri(resource.url) != null;

    void openComments({bool focusComments = false}) => openResourceFromFeed(
      context,
      resource,
      fromSkillTree: widget.fromSkillTree,
      focusComments: focusComments,
    );

    if (widget.fullBleed) {
      final rowId = resource.id ?? '';
      final hairline = isDark
          ? const Color(0x22A2C6CA)
          : const Color(0x1F17373C);
      final muted = AppTokens.secondaryTextColor(context);

      final expandedPanel = _detailsExpanded
          ? Padding(
              key: Key('resourceDetailsPanel_$rowId'),
              padding: EdgeInsets.fromLTRB(
                widget.horizontalPadding,
                4,
                widget.horizontalPadding,
                14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(height: AppTokens.spaceMd, color: hairline),
                  RatingsBar(isNew: isNew, resource: resourceForUi),
                  ResourceRatingButtons(
                    key: const Key('ResourceRatingButtons'),
                    resource: resourceForUi,
                  ),
                ],
              ),
            )
          : const SizedBox.shrink();

      final Widget? detailsToggleButton = widget.isResourceList
          ? Transform.translate(
              offset: const Offset(-8, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  expanded: _detailsExpanded,
                  label: _detailsExpanded
                      ? 'Hide details for ${resource.name ?? 'resource'}'
                      : 'Show details for ${resource.name ?? 'resource'}',
                  child: TextButton(
                    key: Key('resourceDetailsToggle_$rowId'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      foregroundColor: muted,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () {
                      final next = !_detailsExpanded;
                      setState(() => _detailsExpanded = next);
                      widget.onDetailsChanged?.call(next);
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _detailsExpanded ? 'Hide details' : 'Details',
                          style: Theme.of(
                            context,
                          ).textTheme.labelLarge?.copyWith(color: muted),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _detailsExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null;

      return DecoratedBox(
        decoration: BoxDecoration(
          color: widget.bandGradient == null ? widget.bandColor : null,
          gradient: widget.bandGradient,
          border: widget.isOpening
              ? null
              : Border(top: BorderSide(color: hairline)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            hoverColor: AppTokens.hoverOverlay(context),
            highlightColor: AppTokens.pressOverlay(context),
            focusColor: AppTokens.focusOverlay(context),
            splashColor: AppTokens.pressOverlay(context),
            onTap: () => openResourceDirect(context, resource),
            child: Center(
              key: widget.anchorKey,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ResourceInfoBar(
                      key: const Key('ResourceInfoBar'),
                      resource: resourceForUi,
                      fullBleed: true,
                      isOpening: widget.isOpening,
                      isNew: isNew,
                      showSkillChips: _detailsExpanded,
                      footerAction: detailsToggleButton,
                      horizontalPadding: widget.horizontalPadding,
                    ),
                    if (widget.isResourceList) ...[
                      if (!_detailsExpanded) const SizedBox(height: 8),
                      if (reducedMotion)
                        expandedPanel
                      else
                        AnimatedSize(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: expandedPanel,
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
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
                if (widget.isResourceList)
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
                if (isVideo && !widget.isResourceList && resource.id != null)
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
