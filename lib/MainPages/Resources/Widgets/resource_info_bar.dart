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
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_image.dart';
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

class ResourceInfoBar extends StatelessWidget {
  const ResourceInfoBar({
    super.key,
    required this.resource,
    this.canOpenArticle = true,
    this.isDetailHeader = false,
  });

  final Resource resource;
  final bool canOpenArticle;
  final bool isDetailHeader;

  bool get _isArticle => resource.type == ResourceType.article;

  String _titleOrUntitled() {
    final t = resource.name?.trim();
    return (t == null || t.isEmpty) ? 'Untitled' : t;
  }

  /// Prefer coverImageUrl for articles; otherwise thumbnail.
  String? _primaryImageUrl() {
    if (_isArticle) {
      return (resource.coverImageUrl?.isNotEmpty ?? false)
          ? resource.coverImageUrl
          : (resource.thumbnail?.isNotEmpty ?? false)
          ? resource.thumbnail
          : null;
    }
    return (resource.thumbnail?.isNotEmpty ?? false)
        ? resource.thumbnail
        : null;
  }

  /// Bounded in-memory cache of extracted Quill plain-text article snippets so
  /// scrolling through large resource lists never re-parses JSON every frame.
  static final _articleSnippetCache = <String, String>{};
  static const _maxSnippetCacheEntries = 200;

  /// Plain-text snippet for articles (from stored Quill Delta).
  String _articleSnippet() {
    final jsonStr = resource.content;
    if (jsonStr == null || jsonStr.trim().isEmpty) return 'Article';
    final cacheKey =
        '${resource.id ?? ''}:${jsonStr.length}:${jsonStr.hashCode}';
    final cached = _articleSnippetCache.remove(cacheKey);
    if (cached != null) {
      _articleSnippetCache[cacheKey] = cached;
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
    _articleSnippetCache[cacheKey] = result;
    if (_articleSnippetCache.length > _maxSnippetCacheEntries) {
      _articleSnippetCache.remove(_articleSnippetCache.keys.first);
    }
    return result;
  }

  void _openLinkOrArticle(BuildContext context) {
    final cubit = context.read<AppCubit>();
    if (_isArticle) {
      final id = resource.id;
      if (id == null || id.isEmpty) {
        cubit.createError('Missing article id');
        return;
      }
      context.pushNamed(
        ResourceCommentPage.name,
        pathParameters: {ResourceCommentPage.pathParams: id},
      );
      return;
    }

    final link = resource.url;
    if (youtubeWatchUri(link) != null ||
        shouldOpenResourceExternally(
          link,
          blocksEmbedding: resource.blocksEmbedding,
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
          if (resource.id case final id? when id.isNotEmpty)
            ResourceWebPage.resourceIdQueryParam: id,
        },
      );
    } else {
      cubit.createError('No URL provided');
    }
  }

  @override
  Widget build(BuildContext context) {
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
            final isEditMode = context.select((AppCubit c) => c.state.isEdit);
            final canEdit = context.select(
              (AppCubit c) => c.canEditResource(resource) && c.state.isEdit,
            );
            final imageUrl = _primaryImageUrl();
            final title = _titleOrUntitled();
            final isVideo =
                !_isArticle && youtubeWatchUri(resource.url) != null;

            final description = _isArticle
                ? _articleSnippet()
                : resource.description?.trim() ?? '';
            final source = _isArticle
                ? resource.authorName?.trim() ?? ''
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
            final legacyMatches = skillIds.isEmpty
                ? const <Skill>[]
                : allSkills
                      .whereType<Skill>()
                      .where((skill) => skillIds.contains(skill.id))
                      .toList();
            final needsV2Lookup =
                skillIds.isNotEmpty && legacyMatches.length < skillIds.length;
            final v2Future = needsV2Lookup
                ? ResourceSkillCatalog.loadActiveSkills(repository: v2Repo)
                : null;

            final canOpenImage = !_isArticle || canOpenArticle;
            final image = InkWell(
              key: const Key('ResourceImage'),
              hoverColor: AppTokens.hoverOverlay(context),
              highlightColor: AppTokens.pressOverlay(context),
              focusColor: AppTokens.focusOverlay(context),
              splashColor: AppTokens.pressOverlay(context),
              onLongPress: () => cubit.openResource(url: resource.url),
              onTap: canOpenImage ? () => _openLinkOrArticle(context) : null,
              child: Tooltip(
                message: _isArticle
                    ? (canOpenArticle ? 'Read article' : '')
                    : isVideo
                    ? 'Watch on YouTube'
                    : (resource.url?.isNotEmpty ?? false)
                    ? 'Open link'
                    : 'No link',
                child: LayoutBuilder(
                  builder: (context, constraints) => SizedBox(
                    height: (constraints.maxWidth * 9 / 16).clamp(120.0, 240.0),
                    child: Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.center,
                      children: [
                        ResourceImage(
                          url: imageUrl ?? '',
                          resourceUrl: resource.url,
                          borderRadius: BorderRadius.zero,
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
            );
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final canAttachTourSkillKey =
                isDetailHeader && !_HeroFlightScope.isInFlight(context);
            final detailsContent = Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                AppTokens.spaceMd,
                AppTokens.spaceMd,
                AppTokens.spaceSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTokens.sectionTitleStyle(
                            context,
                          ).copyWith(fontSize: 18, height: 1.25),
                        ),
                      ),
                      Visibility(
                        visible: isEditMode && canEdit,
                        child: PopupMenuButton<String>(
                          itemBuilder: (BuildContext menuContext) => const [
                            PopupMenuItem<String>(
                              value: 'Edit',
                              child: Text('Edit'),
                            ),
                            PopupMenuItem<String>(
                              value: 'Delete',
                              child: Text('Delete'),
                            ),
                          ],
                          onSelected: (String value) {
                            final appState = cubit.state;
                            switch (value) {
                              case 'Edit':
                                if (appState.usersProfile != null) {
                                  showAppGlassModalBottomSheet<
                                    CreateResourceDialogCubit
                                  >(
                                    isScrollControlled: true,
                                    useSafeArea: true,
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
                              case 'Delete':
                                cubit.deleteResource(resource);
                                break;
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  if (source.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          _isArticle
                              ? Icons.article_outlined
                              : Icons.language_rounded,
                          size: 13,
                          color: AppTokens.secondaryTextColor(context),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            source,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: AppTokens.secondaryTextColor(context),
                                ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: AppTokens.spaceSm),
                    if (isDetailHeader && !_HeroFlightScope.isInFlight(context))
                      ContextualDictionaryText(
                        text: description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppTokens.secondaryTextColor(context),
                          height: 1.4,
                        ),
                      )
                    else
                      Text(
                        description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppTokens.secondaryTextColor(context),
                          height: 1.4,
                        ),
                      ),
                  ],
                  if (skillIds.isNotEmpty)
                    FutureBuilder<List<CurriculumSkill>>(
                      future: v2Future,
                      initialData: const <CurriculumSkill>[],
                      builder: (context, snapshot) {
                        final v2Skills =
                            snapshot.data ?? const <CurriculumSkill>[];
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
                                  level: skill.difficulty == DifficultyState.All
                                      ? null
                                      : skill.difficulty,
                                ),
                                label: Text(
                                  skill.skillName,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: AppTokens.primaryTextColor(
                                          context,
                                        ),
                                      ),
                                ),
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
                          valueListenable: ResourcesSpotlightTour.isTourActive,
                          builder: (context, tourActive, child) => KeyedSubtree(
                            key:
                                tourActive &&
                                    resource.id ==
                                        ResourcesSpotlightTour
                                            .activeDetailResourceId
                                ? ResourcesSpotlightTour.associatedSkillsKey
                                : null,
                            child: child!,
                          ),
                          child: wrappedChips,
                        );
                      },
                    ),
                ],
              ),
            );

            final details = detailsContent;

            final layout = ResourceLayoutScope.of(context);
            return LayoutBuilder(
              builder: (context, constraints) {
                if (layout == ResourceLayout.horizontal &&
                    constraints.maxWidth >= 480) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: constraints.maxWidth * .4, child: image),
                      Expanded(child: details),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [image, details],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
