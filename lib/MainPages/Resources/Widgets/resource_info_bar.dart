import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/support_message_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/delete_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_label.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_web_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Settings/resource_layout.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

/// A stable tag for the single shared resource-summary transition.
///
/// Both the resource list and comments header render [ResourceInfoBar], so a
/// single Hero around this entire widget keeps the complete summary together
/// during forward and reverse navigation.
String resourceInfoHeroTag(Resource resource) {
  final title = resource.name?.trim();
  return 'resource-info-${resource.id ?? resource.url ?? title ?? 'untitled'}';
}

class _HeroFlightScope extends InheritedWidget {
  const _HeroFlightScope({required super.child});

  static bool isInFlight(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HeroFlightScope>() != null;

  @override
  bool updateShouldNotify(_HeroFlightScope oldWidget) => false;
}

class ResourceInfoBar extends StatefulWidget {
  const ResourceInfoBar({
    super.key,
    required this.resource,
    this.canOpenArticle = true,
    this.isDetailHeader = false,
    this.fullBleed = false,
    this.isOpening = false,
    this.showSkillChips = true,
    this.isNew = false,
    this.footerAction,
    this.horizontalPadding,
  });

  final Resource resource;
  final bool canOpenArticle;
  final bool isDetailHeader;
  final bool fullBleed;
  final bool isOpening;
  final bool showSkillChips;
  final bool isNew;
  final Widget? footerAction;
  final double? horizontalPadding;

  /// Bounded in-memory cache of extracted Quill plain-text article snippets so
  /// scrolling through large resource lists never re-parses JSON every frame.
  static final _articleSnippetCache = <String, String>{};
  static const _maxSnippetCacheEntries = 200;

  /// Bounded session cache of thumbnail URLs that have already failed to load
  /// so recycled list cards stay compact on frame 1 instead of inflating and
  /// collapsing above the viewport while scrolling back up.
  static final _failedImageUrls = <String>{};
  static const _maxFailedImageEntries = 256;

  static void _rememberFailedImageUrl(String url) {
    _failedImageUrls
      ..remove(url)
      ..add(url);
    if (_failedImageUrls.length > _maxFailedImageEntries) {
      _failedImageUrls.remove(_failedImageUrls.first);
    }
  }

  @visibleForTesting
  static void clearFailedImageCache() => _failedImageUrls.clear();

  @override
  State<ResourceInfoBar> createState() => _ResourceInfoBarState();
}

class _ResourceInfoBarState extends State<ResourceInfoBar> {
  String? _failedImageUrl;

  bool get _isArticle => widget.resource.type == ResourceType.article;

  @override
  void didUpdateWidget(covariant ResourceInfoBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldUrl = _primaryImageUrlFor(oldWidget.resource);
    final nextUrl = _primaryImageUrl();
    if (oldUrl != nextUrl && _failedImageUrl != null) {
      _failedImageUrl = null;
    }
  }

  String _titleOrUntitled() {
    final t = widget.resource.name?.trim();
    return (t == null || t.isEmpty) ? 'Untitled' : t;
  }

  String? _primaryImageUrl() => _primaryImageUrlFor(widget.resource);

  static String? _primaryImageUrlFor(Resource resource) {
    final candidate = resource.type == ResourceType.article
        ? ((resource.coverImageUrl?.trim().isNotEmpty ?? false)
              ? resource.coverImageUrl!.trim()
              : (resource.thumbnail?.trim().isNotEmpty ?? false)
              ? resource.thumbnail!.trim()
              : null)
        : ((resource.thumbnail?.trim().isNotEmpty ?? false)
              ? resource.thumbnail!.trim()
              : null);
    if (candidate == null || imageSourceUrl(candidate) == null) return null;
    return candidate;
  }

  /// Plain-text snippet for articles (from stored Quill Delta).
  String _articleSnippet() {
    if (widget.resource.contentFormat == 'quill_delta_v1') {
      try {
        return ArticleDelta.parse(widget.resource.content ?? '').text.trim();
      } on Object {
        return 'Article';
      }
    }
    final jsonStr = widget.resource.content;
    if (jsonStr == null || jsonStr.trim().isEmpty) return 'Article';
    final cacheKey =
        '${widget.resource.id ?? ''}:${jsonStr.length}:${jsonStr.hashCode}';
    final cached = ResourceInfoBar._articleSnippetCache.remove(cacheKey);
    if (cached != null) {
      ResourceInfoBar._articleSnippetCache[cacheKey] = cached;
      return cached;
    }
    String result;
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! List) {
        result = 'Article';
      } else {
        final doc = Document.fromJson(decoded);
        final plain = doc.toPlainText().trim();
        result = plain.isEmpty ? 'Article' : plain;
      }
    } catch (_) {
      result = 'Article';
    }
    ResourceInfoBar._articleSnippetCache[cacheKey] = result;
    if (ResourceInfoBar._articleSnippetCache.length >
        ResourceInfoBar._maxSnippetCacheEntries) {
      ResourceInfoBar._articleSnippetCache.remove(
        ResourceInfoBar._articleSnippetCache.keys.first,
      );
    }
    return result;
  }

  void _openLinkOrArticle(BuildContext context) {
    final cubit = context.read<AppCubit>();
    if (_isArticle) {
      final id = widget.resource.id;
      if (id == null || id.isEmpty) {
        cubit.createError('Missing article id');
        return;
      }
      context.pushNamed(
        ArticleReaderPage.name,
        pathParameters: {ResourceCommentPage.pathParams: id},
      );
      return;
    }

    final link = widget.resource.url;
    if (youtubeWatchUri(link) != null ||
        shouldOpenResourceExternally(
          link,
          blocksEmbedding: widget.resource.blocksEmbedding,
        )) {
      cubit.openResource(url: link);
    } else if (link != null && link.isNotEmpty) {
      context.goNamed(
        ResourceWebPage.name,
        pathParameters: {
          ResourceWebPage.urlPathParams: link,
          ResourceWebPage.titlePathParams: _titleOrUntitled(),
        },
        queryParameters: {
          if (widget.resource.id case final id? when id.isNotEmpty)
            ResourceWebPage.resourceIdQueryParam: id,
        },
      );
    } else {
      cubit.createError('No URL provided');
    }
  }

  IconData _iconForType({required bool isVideo}) {
    if (_isArticle || widget.resource.type == ResourceType.externalArticle) {
      return Icons.article_outlined;
    }
    if (widget.resource.type == ResourceType.pdf) {
      return Icons.picture_as_pdf_outlined;
    }
    if (isVideo) {
      return Icons.ondemand_video_outlined;
    }
    return Icons.language_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final resource = widget.resource;
    return Hero(
      tag: resourceInfoHeroTag(resource),
      // A linear rectangle tween prevents the Hero from arcing away from the
      // card when it returns from the comments page.
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      flightShuttleBuilder:
          (
            flightContext,
            animation,
            flightDirection,
            fromHeroContext,
            toHeroContext,
          ) => _HeroFlightScope(
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: (toHeroContext.widget as Hero).child,
              ),
            ),
          ),
      child: Material(
        type: MaterialType.transparency,
        child: Builder(
          builder: (context) {
            final cubit = context.read<AppCubit>();
            final allSkills = context.select((AppCubit c) => c.state.allSkills);
            final canEdit = context.select(
              (AppCubit c) => c.state.isEdit && c.canEditResource(resource),
            );
            final canDelete = context.select(
              (AppCubit c) => c.state.isEdit && c.canDeleteResource(resource),
            );
            final canReport = context.select((AppCubit c) => !c.state.isGuest);
            final imageUrl =
                _isArticle &&
                    widget.isDetailHeader &&
                    resource.coverImage != null
                ? null
                : _primaryImageUrl();
            final hasImage =
                imageUrl != null &&
                _failedImageUrl != imageUrl &&
                !ResourceInfoBar._failedImageUrls.contains(imageUrl);
            final title = _titleOrUntitled();
            final isVideo =
                !_isArticle && youtubeWatchUri(resource.url) != null;

            final description = _isArticle
                ? (widget.isDetailHeader
                      ? ''
                      : (resource.description ?? _articleSnippet()))
                : resource.description?.trim() ?? '';
            final source = _isArticle
                ? (Resource.sanitizePublicContributorName(
                        resource.authorName,
                      ) ??
                      '')
                : ((resource.sourceName?.trim().isNotEmpty ?? false)
                      ? resource.sourceName!.trim()
                      : cleanResourceHost(resource.url));
            final skillIds = resource.skillTreeIds.toSet();
            SkillTreeV2Repository? v2Repo;
            try {
              v2Repo = context.read<SkillTreeV2Repository?>();
            } on ProviderNotFoundException {
              v2Repo = null;
            }
            final cachedV2Skills = skillIds.isNotEmpty
                ? ResourceSkillCatalog.peekActiveSkills(repository: v2Repo)
                : null;
            final v2Future = skillIds.isNotEmpty && cachedV2Skills == null
                ? ResourceSkillCatalog.loadActiveSkills(repository: v2Repo)
                : null;

            final typeIcon = _iconForType(isVideo: isVideo);
            final canOpenLink =
                (!_isArticle || widget.canOpenArticle) &&
                (_isArticle || (resource.url?.trim().isNotEmpty ?? false));
            final openTooltip = _isArticle
                ? (widget.canOpenArticle ? 'Read article' : '')
                : isVideo
                ? 'Watch on YouTube'
                : widget.resource.type == ResourceType.pdf
                ? 'Open PDF'
                : (resource.url?.isNotEmpty ?? false)
                ? 'Open link'
                : 'No link';

            final isDark = Theme.of(context).brightness == Brightness.dark;
            final colors = Theme.of(context).colorScheme;
            final secondary = AppTokens.secondaryTextColor(context);

            final Widget? imageBanner = hasImage
                ? InkWell(
                    key: const Key('ResourceImage'),
                    borderRadius: widget.fullBleed
                        ? BorderRadius.circular(10)
                        : BorderRadius.zero,
                    hoverColor: AppTokens.hoverOverlay(context),
                    highlightColor: AppTokens.pressOverlay(context),
                    focusColor: AppTokens.focusOverlay(context),
                    splashColor: AppTokens.pressOverlay(context),
                    onLongPress: () => cubit.openResource(url: resource.url),
                    onTap: canOpenLink
                        ? () => _openLinkOrArticle(context)
                        : null,
                    child: Tooltip(
                      message: openTooltip,
                      child: LayoutBuilder(
                        builder: (context, constraints) => SizedBox(
                          height: (constraints.maxWidth * 9 / 16).clamp(
                            widget.fullBleed ? 150.0 : 120.0,
                            widget.fullBleed && widget.isOpening
                                ? 250.0
                                : 220.0,
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            alignment: Alignment.center,
                            children: [
                              ResourceImage(
                                url: imageUrl,
                                resourceUrl: resource.url,
                                borderRadius: widget.fullBleed
                                    ? BorderRadius.circular(10)
                                    : BorderRadius.zero,
                                fallbackIcon: typeIcon,
                                onLoadFailed: () {
                                  ResourceInfoBar._rememberFailedImageUrl(
                                    imageUrl,
                                  );
                                  if (mounted && _failedImageUrl != imageUrl) {
                                    setState(() => _failedImageUrl = imageUrl);
                                  }
                                },
                              ),
                              if (isVideo)
                                const Center(
                                  child: CircleAvatar(
                                    backgroundColor: Colors.black54,
                                    foregroundColor: Colors.white,
                                    child: Icon(Icons.play_arrow),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : null;

            final canAttachTourSkillKey =
                widget.isDetailHeader && !_HeroFlightScope.isInFlight(context);
            final hPad = widget.horizontalPadding ?? AppTokens.spaceMd;
            final titleFontSize = widget.fullBleed
                ? (widget.isOpening ? 22.0 : 19.0)
                : 18.0;
            final detailsContent = Padding(
              padding: widget.fullBleed
                  ? EdgeInsets.zero
                  : EdgeInsets.fromLTRB(
                      hPad,
                      AppTokens.spaceMd,
                      hPad,
                      AppTokens.spaceSm,
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!hasImage) ...[
                        Material(
                          color: isDark
                              ? AppTokens.midnightButtonFill
                              : colors.surfaceContainerHighest.withValues(
                                  alpha: 0.85,
                                ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            side: BorderSide(
                              color: isDark
                                  ? AppTokens.midnightButtonBorder
                                  : colors.outlineVariant,
                            ),
                          ),
                          child: InkWell(
                            key: const Key('ResourceTypeBadge'),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            onLongPress: () =>
                                cubit.openResource(url: resource.url),
                            onTap: canOpenLink
                                ? () => _openLinkOrArticle(context)
                                : null,
                            child: Tooltip(
                              message: openTooltip,
                              child: SizedBox.square(
                                dimension: 42,
                                child: Icon(
                                  typeIcon,
                                  size: 21,
                                  color: AppTokens.accentColor(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTokens.spaceSm + 4),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  title,
                                  maxLines: widget.fullBleed ? 3 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTokens.sectionTitleStyle(context)
                                      .copyWith(
                                        fontSize: titleFontSize,
                                        height: 1.25,
                                      ),
                                ),
                                if (widget.fullBleed && widget.isNew)
                                  DecoratedBox(
                                    key: Key(
                                      'resourceNewBadge_${resource.id ?? ''}',
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? AppTokens.coralAccent.withValues(
                                              alpha: 0.18,
                                            )
                                          : Theme.of(
                                              context,
                                            ).colorScheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: isDark
                                            ? AppTokens.coralAccent.withValues(
                                                alpha: 0.45,
                                              )
                                            : Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                                  .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        'New',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: isDark
                                                  ? AppTokens.coralAccent
                                                  : Theme.of(context)
                                                        .colorScheme
                                                        .onPrimaryContainer,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (source.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  if (hasImage) ...[
                                    Icon(typeIcon, size: 13, color: secondary),
                                    const SizedBox(width: 5),
                                  ],
                                  Expanded(
                                    child: Text(
                                      source,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(color: secondary),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!hasImage && canOpenLink)
                        IconButton(
                          key: const Key('ResourceOpenLink'),
                          tooltip: openTooltip,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _openLinkOrArticle(context),
                          icon: Icon(
                            Icons.open_in_new_rounded,
                            size: 18,
                            color: AppTokens.accentColor(context),
                          ),
                        ),
                      Visibility(
                        visible: canEdit || canDelete || canReport,
                        child: PopupMenuButton<String>(
                          key: ValueKey('resourceActions_${resource.id}'),
                          useRootNavigator: true,
                          itemBuilder: (BuildContext menuContext) => [
                            if (canEdit &&
                                resource.type == ResourceType.article)
                              const PopupMenuItem<String>(
                                value: 'EditArticle',
                                child: Text('Edit article'),
                              ),
                            if (canEdit &&
                                resource.type != ResourceType.article)
                              const PopupMenuItem<String>(
                                value: 'Edit',
                                child: Text('Edit Resource'),
                              ),
                            if (canReport)
                              const PopupMenuItem<String>(
                                value: 'Report',
                                child: Text('Report'),
                              ),
                            if (canDelete) ...[
                              if (canEdit || canReport)
                                const PopupMenuDivider(),
                              PopupMenuItem<String>(
                                value: 'Delete',
                                child: Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: AppTokens.destructiveTextColor(
                                      menuContext,
                                    ),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                          onSelected: (String value) async {
                            final appState = cubit.state;
                            switch (value) {
                              case 'EditArticle':
                                await context.push<void>(
                                  '/Resources/Write?resourceId=${Uri.encodeQueryComponent(resource.id!)}',
                                );
                                break;
                              case 'Edit':
                                if (resource.type == ResourceType.article) {
                                  cubit.createError(
                                    'Published article editing is coming '
                                    'in the next update.',
                                  );
                                  break;
                                }
                                if (appState.usersProfile != null) {
                                  await showAppGlassDialog<void>(
                                    context: context,
                                    builder: (context) => CreateResourcDialog(
                                      skills: appState.allSkills,
                                      userProfile: appState.usersProfile!,
                                      resource: resource,
                                    ),
                                  );
                                } else {
                                  cubit.createError(
                                    'You are not authorized'
                                    ' to edit until logged in.',
                                  );
                                }
                                break;
                              case 'Report':
                                await showAppGlassDialog<void>(
                                  context: context,
                                  builder: (context) =>
                                      const SupportMessageDialog(),
                                );
                                break;
                              case 'Delete':
                                await confirmResourceDeletion(
                                  context,
                                  resource: resource,
                                  fromDetails: widget.isDetailHeader,
                                );
                                break;
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: AppTokens.spaceSm),
                    if (widget.isDetailHeader &&
                        !_HeroFlightScope.isInFlight(context))
                      ContextualDictionaryText(
                        text: description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: secondary,
                          height: 1.4,
                        ),
                      )
                    else
                      Text(
                        description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: secondary,
                          height: 1.4,
                        ),
                      ),
                  ],
                  if (widget.footerAction != null) ...[
                    const SizedBox(height: 6),
                    widget.footerAction!,
                  ],
                  if (skillIds.isNotEmpty && widget.showSkillChips)
                    Builder(
                      builder: (context) {
                        Widget buildSkillChips(List<CurriculumSkill> v2Skills) {
                          final skills =
                              ResourceSkillCatalog.resolveSkillsForResource(
                                skillTreeIds: resource.skillTreeIds,
                                v2Skills: v2Skills,
                                legacySkills: allSkills,
                              );
                          if (skills.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          final chips = Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final skill in skills)
                                ActionChip(
                                  avatar: Icon(
                                    Icons.link,
                                    size: 15,
                                    color: AppTokens.accentColor(context),
                                  ),
                                  tooltip:
                                      'Open ${skill.skillName} in Skill Tree',
                                  backgroundColor: isDark
                                      ? AppTokens.midnightButtonFill
                                      : null,
                                  side: isDark
                                      ? const BorderSide(
                                          color: AppTokens.midnightButtonBorder,
                                        )
                                      : null,
                                  onPressed: () => SkillTreePage.openSkill(
                                    GoRouter.of(context),
                                    skill.id,
                                    level: skill.difficulty ==
                                            DifficultyState.All
                                        ? null
                                        : skill.difficulty,
                                  ),
                                  label: ResourceSkillLabel(skill: skill),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          );
                          final wrappedChips = Padding(
                            padding: const EdgeInsets.only(
                              top: AppTokens.spaceSm,
                            ),
                            child: chips,
                          );
                          if (!canAttachTourSkillKey) return wrappedChips;
                          return ValueListenableBuilder<bool>(
                            valueListenable:
                                ResourcesSpotlightTour.isTourActive,
                            builder: (context, tourActive, child) =>
                                KeyedSubtree(
                                  key:
                                      tourActive &&
                                          resource.id ==
                                              ResourcesSpotlightTour
                                                  .activeDetailResourceId
                                      ? ResourcesSpotlightTour
                                            .associatedSkillsKey
                                      : null,
                                  child: child!,
                                ),
                            child: wrappedChips,
                          );
                        }

                        if (cachedV2Skills != null) {
                          return buildSkillChips(cachedV2Skills);
                        }
                        return FutureBuilder<List<CurriculumSkill>>(
                          future: v2Future,
                          initialData: const <CurriculumSkill>[],
                          builder: (context, snapshot) => buildSkillChips(
                            snapshot.data ?? const <CurriculumSkill>[],
                          ),
                        );
                      },
                    ),
                ],
              ),
            );

            final details = widget.fullBleed && !hasImage
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 780),
                      child: detailsContent,
                    ),
                  )
                : detailsContent;

            final layout = ResourceLayoutScope.of(context);
            return LayoutBuilder(
              builder: (context, constraints) {
                if (widget.fullBleed) {
                  final wideRow =
                      imageBanner != null && constraints.maxWidth >= 760;
                  final pad = EdgeInsets.fromLTRB(
                    hPad,
                    widget.isOpening ? 18 : 16,
                    hPad,
                    6,
                  );
                  if (wideRow) {
                    return Padding(
                      padding: pad,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: details),
                          const SizedBox(width: 24),
                          SizedBox(
                            width: widget.isOpening ? 340 : 260,
                            child: imageBanner,
                          ),
                        ],
                      ),
                    );
                  }
                  return Padding(
                    padding: pad,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (imageBanner != null) ...[
                          imageBanner,
                          const SizedBox(height: 14),
                        ],
                        details,
                      ],
                    ),
                  );
                }

                if (imageBanner != null &&
                    layout == ResourceLayout.horizontal &&
                    constraints.maxWidth >= 480) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: constraints.maxWidth * .4,
                        child: imageBanner,
                      ),
                      Expanded(child: details),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [?imageBanner, details],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
