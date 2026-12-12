import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/CommonWidgets/resource_item_placeholder.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/support_message_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/resource_authoring_actions.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/create_resource_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/quick_share_resource_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/resource_update_skills_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_label.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_web_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';
import 'package:horseandriderscompanion/Utilities/share_helper.dart';
import 'package:horseandriderscompanion/Utilities/util_methods.dart';

/// Open Journal V2 presentation for the Resources library.
///
/// Emphasizes uncluttered scanning (title, description, uncropped imagery),
/// responsive Search (inline on wide viewports, 1-tap auto-focusing icon on
/// phones), alternating teal-depth/parchment bands without card borders, a
/// single centered [AppOrnamentalDivider] between the opening story and
/// continuing rows, and per-item collapsible `Details` disclosure.
class ResourcesListViewV2 extends StatefulWidget {
  const ResourcesListViewV2({super.key});

  /// Bounded in-memory cache of extracted Quill plain-text article snippets.
  static final _snippetCache = <String, String>{};
  static const _maxSnippetCacheEntries = 200;

  /// Bounded session cache of failed thumbnail URLs so recycled rows never
  /// inflate and collapse during upward scrolling.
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
  static void clearCaches() {
    _snippetCache.clear();
    _failedImageUrls.clear();
  }

  @override
  State<ResourcesListViewV2> createState() => _ResourcesListViewV2State();
}

class _ResourcesListViewV2State extends State<ResourcesListViewV2> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final Set<String> _expandedIds = <String>{};

  String _searchQuery = '';
  bool _mobileSearchOpen = false;
  ResourcesSortStatus _lastBrowseSort = ResourcesSortStatus.recent;

  static const double _wideBreakpoint = 900;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  String _sortLabel(ResourcesSortStatus status) => switch (status) {
    ResourcesSortStatus.recent => 'Most Recent',
    ResourcesSortStatus.mostRecommended => 'Most Recommended',
    ResourcesSortStatus.oldest => 'Oldest',
    ResourcesSortStatus.leastRecommended => 'Least Recommended',
    ResourcesSortStatus.saved => 'Saved',
  };

  String? _primaryImageUrl(Resource resource) {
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
    if (ResourcesListViewV2._failedImageUrls.contains(candidate)) return null;
    return candidate;
  }

  String _descriptionFor(Resource resource) {
    final explicit = resource.description?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (resource.type != ResourceType.article) return '';
    if (resource.contentFormat == 'quill_delta_v1') {
      try {
        return ArticleDelta.parse(resource.content ?? '').text.trim();
      } on Object {
        return '';
      }
    }
    final raw = resource.content;
    if (raw == null || raw.trim().isEmpty) return '';
    final key = '${resource.id ?? ''}:${raw.length}:${raw.hashCode}';
    final cached = ResourcesListViewV2._snippetCache.remove(key);
    if (cached != null) {
      ResourcesListViewV2._snippetCache[key] = cached;
      return cached;
    }
    String result;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        result = '';
      } else {
        result = Document.fromJson(decoded).toPlainText().trim();
      }
    } catch (_) {
      result = '';
    }
    ResourcesListViewV2._snippetCache[key] = result;
    if (ResourcesListViewV2._snippetCache.length >
        ResourcesListViewV2._maxSnippetCacheEntries) {
      ResourcesListViewV2._snippetCache.remove(
        ResourcesListViewV2._snippetCache.keys.first,
      );
    }
    return result;
  }

  String _shortTypeCue(Resource resource) {
    final isVideo =
        resource.type != ResourceType.article &&
        youtubeWatchUri(resource.url) != null;
    if (resource.type == ResourceType.pdf) return 'PDF';
    if (isVideo) return 'Video';
    if (resource.type == ResourceType.article) return 'Article';
    return 'Link';
  }

  String _fullTypeLabel(Resource resource) {
    final isVideo =
        resource.type != ResourceType.article &&
        youtubeWatchUri(resource.url) != null;
    if (resource.type == ResourceType.article) {
      return (resource.videoId?.trim().isNotEmpty ?? false)
          ? 'Article + Video'
          : 'Article';
    }
    if (resource.type == ResourceType.pdf) return 'PDF Handout';
    if (isVideo) return 'YouTube Video';
    return 'Web Link';
  }

  String _sourceLabel(Resource resource) {
    if (resource.type == ResourceType.article) {
      return 'Original article';
    }
    if (resource.sourceName?.trim().isNotEmpty ?? false) {
      return resource.sourceName!.trim();
    }
    return cleanResourceHost(resource.url);
  }

  bool _matchesQuery(
    Resource resource,
    String query, {
    required List<Skill?> legacySkills,
    required List<CurriculumSkill> v2Skills,
  }) {
    if (query.isEmpty) return true;
    final haystack = StringBuffer()
      ..write(resource.name ?? '')
      ..write(' ')
      ..write(_descriptionFor(resource))
      ..write(' ')
      ..write(resource.publicContributorLabel)
      ..write(' ')
      ..write(_sourceLabel(resource))
      ..write(' ')
      ..write(_fullTypeLabel(resource));

    if (resource.skillTreeIds.isNotEmpty) {
      final resolved = ResourceSkillCatalog.resolveSkillsForResource(
        skillTreeIds: resource.skillTreeIds,
        v2Skills: v2Skills,
        legacySkills: legacySkills,
      );
      for (final skill in resolved) {
        haystack
          ..write(' ')
          ..write(skill.skillName);
      }
    }
    return haystack.toString().toLowerCase().contains(query);
  }

  void _openResource(BuildContext context, Resource resource) {
    final cubit = context.read<AppCubit>();
    final isArticle = resource.type == ResourceType.article;
    final id = resource.id ?? '';
    if (isArticle) {
      if (id.isEmpty) {
        cubit.createError('Missing article id');
        return;
      }
      context.pushNamed(
        ArticleReaderPage.name,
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
      return;
    }
    if (link != null && link.isNotEmpty) {
      context.goNamed(
        ResourceWebPage.name,
        pathParameters: {
          ResourceWebPage.urlPathParams: link,
          ResourceWebPage.titlePathParams:
              (resource.name?.trim().isNotEmpty ?? false)
              ? resource.name!.trim()
              : 'Untitled',
        },
        queryParameters: {
          if (id.isNotEmpty) ResourceWebPage.resourceIdQueryParam: id,
        },
      );
      return;
    }
    if (id.isNotEmpty) {
      context.pushNamed(
        ResourceCommentPage.name,
        pathParameters: {ResourceCommentPage.pathParams: id},
      );
    } else {
      cubit.createError('No URL provided');
    }
  }

  void _openComments(BuildContext context, Resource resource) {
    final id = resource.id ?? '';
    if (id.isEmpty) {
      context.read<AppCubit>().createError('Missing resource id');
      return;
    }
    context.pushNamed(
      ResourceCommentPage.name,
      pathParameters: {ResourceCommentPage.pathParams: id},
      queryParameters: const {'focus': 'comments'},
    );
  }

  String _shareUrlFor(Resource resource) {
    final origin = resolveShareOrigin();
    final id = resource.id?.trim() ?? '';
    if (id.isNotEmpty) {
      if (resource.type == ResourceType.article) {
        return '$origin/Resources/Article/${Uri.encodeComponent(id)}';
      }
      return '$origin/Resources/Comments/${Uri.encodeComponent(id)}';
    }
    return resource.url?.trim().isNotEmpty ?? false
        ? resource.url!.trim()
        : '$origin/Resources';
  }

  Future<void> _openLibraryOptionsDialog(
    BuildContext context,
    AppState state,
  ) async {
    final cubit = context.read<AppCubit>();
    final activeSort = state.resourcesSortStatus == ResourcesSortStatus.saved
        ? _lastBrowseSort
        : state.resourcesSortStatus;
    const sortOptions = <ResourcesSortStatus>[
      ResourcesSortStatus.recent,
      ResourcesSortStatus.mostRecommended,
      ResourcesSortStatus.oldest,
      ResourcesSortStatus.leastRecommended,
    ];

    await showAppGlassDialog<void>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        key: const Key('resourcesOptionsDialogV2'),
        title: const Text('Resources options'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _DialogGroupLabel(label: 'Sort order'),
                for (final option in sortOptions)
                  ListTile(
                    key: Key('v2SortOption_${option.name}'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      _sortLabel(option),
                      style: TextStyle(
                        fontWeight: option == activeSort
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: option == activeSort
                            ? AppTokens.accentColor(dialogContext)
                            : null,
                      ),
                    ),
                    trailing: option == activeSort
                        ? Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: AppTokens.accentColor(dialogContext),
                          )
                        : null,
                    onTap: () {
                      setState(() => _lastBrowseSort = option);
                      cubit.updateResourceSortStatus(option);
                      Navigator.of(dialogContext).pop();
                    },
                  ),
                const Divider(height: 20),
                _DialogGroupLabel(
                  label: state.isGuest ? 'Contribute' : 'Writing & drafts',
                ),
                if (!state.isGuest && state.usersProfile != null) ...[
                  ListTile(
                    key: const Key('v2MenuMyDrafts'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.edit_note_rounded),
                    title: const Text('My Drafts · Private'),
                    subtitle: const Text('Cloud drafts & device recovery'),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      context.push('/Resources/Drafts');
                    },
                  ),
                  ListTile(
                    key: const Key('v2MenuAddResource'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.add_rounded),
                    title: const Text('Add resource'),
                    onTap: () async {
                      Navigator.of(dialogContext).pop();
                      await _triggerAddResource(context, state);
                    },
                  ),
                ] else
                  ListTile(
                    key: const Key('v2MenuSignInToShare'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.login_rounded),
                    title: const Text('Sign in to share'),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      context.goNamed(
                        AuthPage.name,
                        queryParameters: {'mode': 'login'},
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _triggerAddResource(BuildContext context, AppState state) async {
    final user = state.usersProfile;
    if (state.isGuest || user == null) {
      context.goNamed(AuthPage.name, queryParameters: {'mode': 'login'});
      return;
    }
    final action = await chooseResourceAction(context);
    if (!context.mounted || action == null) return;
    if (action == 'write') {
      await context.push('/Resources/Write');
      return;
    }
    if (action == 'drafts') {
      await context.push('/Resources/Drafts');
      return;
    }
    SkillTreeV2Repository? v2Repo;
    try {
      v2Repo = context.read<SkillTreeV2Repository?>();
    } on ProviderNotFoundException {
      v2Repo = null;
    }
    await QuickShareResourcePage.open(
      context,
      skills: state.allSkills,
      profile: user,
      skillTreeV2Repository: v2Repo,
    );
  }

  Future<void> _openResourceActionsDialog(
    BuildContext context,
    Resource resource,
    AppState state,
  ) async {
    final cubit = context.read<AppCubit>();
    final isGuest = state.isGuest;
    final profile = state.usersProfile;
    final canEdit =
        !isGuest && profile != null && cubit.canEditResource(resource);
    final isSaved =
        resource.id != null &&
        (profile?.savedResourcesList?.contains(resource.id) ?? false);
    final title = (resource.name?.trim().isNotEmpty ?? false)
        ? resource.name!.trim()
        : 'Untitled';
    final shareUrl = _shareUrlFor(resource);

    await showAppGlassDialog<void>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        key: Key('v2ResourceActionsDialog_${resource.id ?? 'unknown'}'),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _DialogGroupLabel(label: 'Save & share'),
                if (!isGuest)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: Icon(
                      isSaved
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                    ),
                    title: Text(
                      isSaved ? 'Remove from Saved' : 'Save resource',
                    ),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      cubit.saveResource(resource: resource);
                    },
                  ),
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Share resource'),
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    shareAppLink(
                      context,
                      title: title,
                      dialogTitle: 'Share resource',
                      url: shareUrl,
                    );
                  },
                ),
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Copy link'),
                  onTap: () async {
                    Navigator.of(dialogContext).pop();
                    await Clipboard.setData(ClipboardData(text: shareUrl));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link copied to clipboard')),
                    );
                  },
                ),
                const Divider(height: 16),
                const _DialogGroupLabel(label: 'Skills & editing'),
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: const Icon(Icons.account_tree_outlined),
                  title: Text(
                    resource.skillTreeIds.isEmpty
                        ? 'Associated skills'
                        : 'Associated skills (${resource.skillTreeIds.length})',
                  ),
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    showAppGlassDialog<void>(
                      context: context,
                      builder: (_) => UpdateResourceSkills(resource: resource),
                    );
                  },
                ),
                if (canEdit &&
                    resource.type == ResourceType.article &&
                    (resource.id?.isNotEmpty ?? false))
                  ListTile(
                    key: Key('v2EditArticle_${resource.id}'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Edit article'),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      context.push(
                        '/Resources/Write?resourceId=${Uri.encodeQueryComponent(resource.id!)}',
                      );
                    },
                  ),
                if (canEdit && resource.type != ResourceType.article)
                  ListTile(
                    key: Key('v2EditResource_${resource.id ?? 'unknown'}'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Edit resource'),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      showAppGlassDialog<void>(
                        context: context,
                        builder: (_) => CreateResourcDialog(
                          skills: state.allSkills,
                          userProfile: profile,
                          resource: resource,
                        ),
                      );
                    },
                  ),
                const Divider(height: 16),
                const _DialogGroupLabel(label: 'Feedback'),
                ListTile(
                  key: Key('v2ReportResource_${resource.id ?? 'unknown'}'),
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Report resource'),
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    showAppGlassDialog<void>(
                      context: context,
                      builder: (_) => const SupportMessageDialog(),
                    );
                  },
                ),
                if (canEdit) ...[
                  const Divider(height: 16),
                  const _DialogGroupLabel(label: 'Destructive'),
                  ListTile(
                    key: Key('v2DeleteResource_${resource.id ?? 'unknown'}'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: Theme.of(dialogContext).colorScheme.error,
                    ),
                    title: Text(
                      'Delete resource…',
                      style: TextStyle(
                        color: Theme.of(dialogContext).colorScheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () async {
                      Navigator.of(dialogContext).pop();
                      await _confirmDelete(context, resource);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Resource resource) async {
    final cubit = context.read<AppCubit>();
    final title = (resource.name?.trim().isNotEmpty ?? false)
        ? resource.name!.trim()
        : 'this resource';
    await showAppGlassDialog<void>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        title: const Text('Delete resource?'),
        content: Text(
          'Delete "$title"? This cannot be undone.',
          style: Theme.of(dialogContext).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              cubit.deleteResource(resource);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _openMobileSearch() {
    setState(() => _mobileSearchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _clearAndCloseSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _mobileSearchOpen = false;
    });
  }

  void _toggleSaved(AppCubit cubit, AppState state) {
    if (state.isGuest) {
      cubit.createError('Sign in to view your Saved resources.');
      return;
    }
    if (state.resourcesSortStatus == ResourcesSortStatus.saved) {
      cubit.updateResourceSortStatus(_lastBrowseSort);
    } else {
      _lastBrowseSort = state.resourcesSortStatus;
      cubit.updateResourceSortStatus(ResourcesSortStatus.saved);
    }
  }

  void _toggleDetails(String keyId) {
    setState(() {
      if (!_expandedIds.remove(keyId)) {
        _expandedIds.add(keyId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      buildWhen: (previous, current) =>
          previous.resourcesSortStatus != current.resourcesSortStatus ||
          previous.savedResources != current.savedResources ||
          previous.resources != current.resources ||
          previous.hasResourceCatalogue != current.hasResourceCatalogue ||
          previous.isError != current.isError ||
          previous.isGuest != current.isGuest ||
          previous.usersProfile != current.usersProfile ||
          previous.allSkills != current.allSkills,
      builder: (context, state) {
        final cubit = context.read<AppCubit>();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final isSavedView =
            state.resourcesSortStatus == ResourcesSortStatus.saved;
        final rawItems = isSavedView
            ? cubit.sortResources(state.savedResources)
            : cubit.sortResources(state.resources);

        SkillTreeV2Repository? v2Repo;
        try {
          v2Repo = context.read<SkillTreeV2Repository?>();
        } on ProviderNotFoundException {
          v2Repo = null;
        }
        final cachedV2Skills =
            ResourceSkillCatalog.peekActiveSkills(repository: v2Repo) ??
            const <CurriculumSkill>[];

        final normalizedQuery = _searchQuery.trim().toLowerCase();
        final items = normalizedQuery.isEmpty
            ? rawItems
            : rawItems
                  .where(
                    (r) => _matchesQuery(
                      r,
                      normalizedQuery,
                      legacySkills: state.allSkills,
                      v2Skills: cachedV2Skills,
                    ),
                  )
                  .toList();

        final isLoading =
            !state.hasResourceCatalogue && rawItems.isEmpty && !state.isError;
        final isFailed = state.isError && rawItems.isEmpty;
        final isFilteredMode = normalizedQuery.isNotEmpty || isSavedView;

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isWide = width >= _wideBreakpoint;
            final hPad = isWide
                ? (width * 0.028).clamp(20.0, 44.0)
                : 16.0;

            final header = _buildHeader(
              context,
              state: state,
              cubit: cubit,
              isWide: isWide,
              isDark: isDark,
              isSavedView: isSavedView,
              hPad: hPad,
            );

            final slivers = <Widget>[
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: GuestSpotlightTour.resourcesHeaderKey,
                  child: header,
                ),
              ),
            ];

            if (isFailed) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 32, hPad, 96),
                    child: Column(
                      spacing: AppTokens.spaceMd,
                      children: [
                        const AppEmptyState(
                          icon: Icons.cloud_off_rounded,
                          title: 'Unable to load resources',
                          description:
                              'Check your connection and try loading resources '
                              'again.',
                        ),
                        FilledButton.icon(
                          key: const Key('resourcesRetryButton'),
                          onPressed: cubit.loadResourcesIfNeeded,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            } else if (isLoading) {
              slivers.add(
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 96),
                  sliver: SliverList.separated(
                    itemCount: 3,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, __) => const ResourceItemPlaceholder(),
                  ),
                ),
              );
            } else if (items.isEmpty) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 32, hPad, 96),
                    child: Column(
                      spacing: AppTokens.spaceMd,
                      children: [
                        AppEmptyState(
                          icon: isSavedView
                              ? Icons.bookmark_border_rounded
                              : Icons.menu_book_outlined,
                          title: normalizedQuery.isNotEmpty
                              ? 'No matching resources'
                              : isSavedView
                              ? 'No saved resources yet'
                              : 'No resources yet',
                          description: normalizedQuery.isNotEmpty
                              ? 'Try another search or show all resources.'
                              : isSavedView
                              ? 'Open Details on any resource and tap Save to '
                                    'keep it here for quick access.'
                              : 'Educational articles, videos, and links added '
                                    'by the community will appear here.',
                        ),
                        if (normalizedQuery.isNotEmpty || isSavedView)
                          OutlinedButton(
                            key: const Key('v2ShowAllResourcesButton'),
                            onPressed: () {
                              _clearAndCloseSearch();
                              if (isSavedView) {
                                cubit.updateResourceSortStatus(_lastBrowseSort);
                              }
                            },
                            child: const Text('Show all resources'),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            } else if (isFilteredMode) {
              slivers.add(
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) => _buildContinuingRow(
                    context,
                    resource: items[index],
                    rowIndex: index,
                    state: state,
                    isWide: isWide,
                    isDark: isDark,
                    hPad: hPad,
                    v2Repo: v2Repo,
                  ),
                ),
              );
            } else {
              final lead = items.first;
              final continuing = items.skip(1).toList();
              slivers.add(
                SliverToBoxAdapter(
                  child: _buildOpeningResource(
                    context,
                    resource: lead,
                    state: state,
                    isWide: isWide,
                    isDark: isDark,
                    hPad: hPad,
                    v2Repo: v2Repo,
                  ),
                ),
              );
              if (continuing.isNotEmpty) {
                slivers
                  ..add(
                    SliverToBoxAdapter(
                      child: ColoredBox(
                        color: isDark
                            ? const Color(0xFF08181C)
                            : const Color(0xFFF5F1E7),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: hPad,
                            vertical: 14,
                          ),
                          child: const AppOrnamentalDivider(
                            key: Key('v2OpeningFiligreeDivider'),
                          ),
                        ),
                      ),
                    ),
                  )
                  ..add(
                    SliverList.builder(
                      itemCount: continuing.length,
                      itemBuilder: (context, index) => _buildContinuingRow(
                        context,
                        resource: continuing[index],
                        rowIndex: index,
                        state: state,
                        isWide: isWide,
                        isDark: isDark,
                        hPad: hPad,
                        v2Repo: v2Repo,
                      ),
                    ),
                  );
              }
            }

            // Generous bottom clearance for responsive FAB + mobile nav.
            slivers.add(
              SliverToBoxAdapter(
                child: ColoredBox(
                  color: isDark
                      ? const Color(0xFF08181C)
                      : const Color(0xFFF5F1E7),
                  child: const SizedBox(height: 112),
                ),
              ),
            );

            return ValueListenableBuilder<bool>(
              valueListenable: ResourcesSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: tourActive ? ResourcesSpotlightTour.libraryListKey : null,
                child: child!,
              ),
              child: CustomScrollView(
                key: const Key('resourcesListViewV2Scroll'),
                slivers: slivers,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required AppState state,
    required AppCubit cubit,
    required bool isWide,
    required bool isDark,
    required bool isSavedView,
    required double hPad,
  }) {
    final accent = AppTokens.accentColor(context);
    final ink = AppTokens.primaryTextColor(context);
    final muted = AppTokens.secondaryTextColor(context);
    final borderColor = isDark
        ? const Color(0x33A2C6CA)
        : const Color(0x2617373C);
    final showSortChip =
        !isSavedView && state.resourcesSortStatus != ResourcesSortStatus.recent;

    final searchField = TextField(
      key: const Key('v2ResourcesSearchInput'),
      controller: _searchController,
      focusNode: _searchFocusNode,
      textInputAction: TextInputAction.search,
      onChanged: (value) => setState(() => _searchQuery = value),
      decoration: InputDecoration(
        hintText: 'Search title, author, or skill…',
        isDense: true,
        filled: true,
        fillColor: isDark ? const Color(0xFF08191E) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                key: const Key('v2SearchClearInlineButton'),
                tooltip: 'Clear search',
                onPressed: _clearAndCloseSearch,
                icon: const Icon(Icons.close_rounded, size: 18),
              )
            : null,
      ),
    );

    final optionsButton = ValueListenableBuilder<bool>(
      valueListenable: ResourcesSpotlightTour.isTourActive,
      builder: (context, tourActive, child) => KeyedSubtree(
        key: tourActive ? ResourcesSpotlightTour.sortControlKey : null,
        child: child!,
      ),
      child: IconButton(
        key: const Key('v2ResourcesOptionsButton'),
        tooltip: 'Sort and private drafts',
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: () => _openLibraryOptionsDialog(context, state),
        icon: Icon(Icons.more_horiz_rounded, color: ink),
      ),
    );

    final savedButton = DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isSavedView ? accent : Colors.transparent,
            width: 2.5,
          ),
        ),
      ),
      child: TextButton(
        key: const Key('v2SavedToggleButton'),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: isSavedView ? accent : muted,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        onPressed: () => _toggleSaved(cubit, state),
        child: Text(
          'Saved',
          style: TextStyle(
            fontWeight: isSavedView ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );

    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16.0;
    final useSingleRowWide = isWide && textScale <= 1.35;

    final Widget sortChipWidget = InputChip(
      key: const Key('v2ActiveSortChip'),
      label: Text(_sortLabel(state.resourcesSortStatus)),
      onDeleted: () {
        setState(() => _lastBrowseSort = ResourcesSortStatus.recent);
        cubit.updateResourceSortStatus(ResourcesSortStatus.recent);
      },
      visualDensity: VisualDensity.compact,
    );

    final Widget searchIconButton = ValueListenableBuilder<bool>(
      valueListenable: ResourcesSpotlightTour.isTourActive,
      builder: (context, tourActive, child) => KeyedSubtree(
        key: tourActive ? ResourcesSpotlightTour.searchButtonKey : null,
        child: child!,
      ),
      child: IconButton(
        key: const Key('v2MobileSearchIconButton'),
        tooltip: 'Search resources',
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: _openMobileSearch,
        icon: Icon(Icons.search_rounded, color: ink),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF0F2930), Color(0xFF0B2127)]
              : const [Color(0xFFEFEAE0), Color(0xFFF5F1E7)],
        ),
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: hPad,
          vertical: isWide ? 10 : 6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (useSingleRowWide)
              Row(
                children: [
                  Text(
                    'Resources',
                    style: AppTokens.sectionTitleStyle(
                      context,
                    ).copyWith(fontSize: 24),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: ValueListenableBuilder<bool>(
                          valueListenable: ResourcesSpotlightTour.isTourActive,
                          builder: (context, tourActive, child) =>
                              KeyedSubtree(
                                key: tourActive
                                    ? ResourcesSpotlightTour.searchButtonKey
                                    : null,
                                child: child!,
                              ),
                          child: searchField,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (showSortChip)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: sortChipWidget,
                    ),
                  savedButton,
                  optionsButton,
                ],
              )
            else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Resources',
                    style: AppTokens.sectionTitleStyle(
                      context,
                    ).copyWith(fontSize: 22),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 2,
                    runSpacing: 4,
                    children: [
                      savedButton,
                      if (!_mobileSearchOpen) searchIconButton,
                      optionsButton,
                    ],
                  ),
                ],
              ),
            if (!useSingleRowWide && showSortChip)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: sortChipWidget,
                ),
              ),
            if (!useSingleRowWide)
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _mobileSearchOpen
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: Row(
                          children: [
                            Expanded(child: searchField),
                            const SizedBox(width: 8),
                            TextButton(
                              key: const Key('v2MobileSearchCloseButton'),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: _clearAndCloseSearch,
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOpeningResource(
    BuildContext context, {
    required Resource resource,
    required AppState state,
    required bool isWide,
    required bool isDark,
    required double hPad,
    required SkillTreeV2Repository? v2Repo,
  }) {
    final imageUrl = _primaryImageUrl(resource);
    final hasImage = imageUrl != null;
    final title = (resource.name?.trim().isNotEmpty ?? false)
        ? resource.name!.trim()
        : 'Untitled';
    final description = _descriptionFor(resource);
    final keyId = resource.id ?? title;

    final Widget? photoWidget = hasImage
        ? InkWell(
            key: Key('v2OpeningPhoto_$keyId'),
            onTap: () => _openResource(context, resource),
            child: ColoredBox(
              color: const Color(0xFF081C22),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: isWide ? 420 : 250,
                  minHeight: isWide ? 280 : 180,
                ),
                child: Center(
                  child: SmartImage(
                    imageUrl,
                    resourceUrl: resource.url,
                    fit: BoxFit.contain,
                    maxLogicalWidth: isWide ? 960 : 720,
                    config: const SmartImageConfig(forceWebP: true),
                    onLoadFailed: () {
                      ResourcesListViewV2._rememberFailedImageUrl(imageUrl);
                      if (mounted) setState(() {});
                    },
                  ),
                ),
              ),
            ),
          )
        : null;

    final textBlock = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: hPad,
        vertical: isWide ? 28 : 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: hasImage ? 540 : 860),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              key: Key('v2OpeningTitle_$keyId'),
              onTap: () => _openResource(context, resource),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: AppTokens.serifFont,
                    fontFamilyFallback: AppTokens.serifFallback,
                    fontSize: isWide ? 36 : 28,
                    height: 1.14,
                    letterSpacing: -0.3,
                    color: const Color(0xFFF3F5EF),
                  ),
                ),
              ),
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: const Color(0xFFE4EEEC),
                  height: 1.5,
                ),
              ),
            ],
            const SizedBox(height: 6),
            _buildCollapsibleDetails(
              context,
              resource: resource,
              keyId: keyId,
              state: state,
              onDarkSurface: true,
              showTypeCue: !hasImage,
              v2Repo: v2Repo,
            ),
          ],
        ),
      ),
    );

    return DecoratedBox(
      key: const Key('v2OpeningResource'),
      decoration: BoxDecoration(
        gradient: const RadialGradient(
          center: Alignment(0.55, -0.7),
          radius: 1.35,
          colors: [Color(0xFF22545E), Color(0xFF11343D), Color(0xFF091F25)],
          stops: [0.0, 0.5, 1.0],
        ),
        border: !hasImage
            ? const Border(
                left: BorderSide(color: AppTokens.coralAccent, width: 5),
              )
            : null,
      ),
      child: hasImage && isWide
          ? Row(
              children: [
                Expanded(flex: 13, child: photoWidget!),
                Expanded(flex: 10, child: textBlock),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (photoWidget != null) photoWidget,
                textBlock,
              ],
            ),
    );
  }

  Widget _buildContinuingRow(
    BuildContext context, {
    required Resource resource,
    required int rowIndex,
    required AppState state,
    required bool isWide,
    required bool isDark,
    required double hPad,
    required SkillTreeV2Repository? v2Repo,
  }) {
    final imageUrl = _primaryImageUrl(resource);
    final hasImage = imageUrl != null;
    final title = (resource.name?.trim().isNotEmpty ?? false)
        ? resource.name!.trim()
        : 'Untitled';
    final description = _descriptionFor(resource);
    final keyId = resource.id ?? 'row-$rowIndex';
    final isLifted = rowIndex.isEven;

    final BoxDecoration bandDecoration;
    if (isDark) {
      bandDecoration = BoxDecoration(
        gradient: LinearGradient(
          colors: isLifted
              ? const [Color(0xFF14363F), Color(0xFF102D35), Color(0xFF0E282F)]
              : const [Color(0xFF0B2026), Color(0xFF0D252C), Color(0xFF0A1E24)],
        ),
        border: Border(
          top: isLifted
              ? const BorderSide(color: Color(0x1FB0D6DA))
              : BorderSide.none,
          bottom: const BorderSide(color: Color(0x2EA2C6CA)),
        ),
      );
    } else {
      bandDecoration = BoxDecoration(
        color: isLifted ? const Color(0xFFEEE8DA) : const Color(0xFFF5F1E7),
        border: const Border(bottom: BorderSide(color: Color(0x2617373C))),
      );
    }

    final ink = isDark ? const Color(0xFFF3F5EF) : const Color(0xFF132E33);
    final bodyInk = isDark ? const Color(0xFFD4E2E1) : const Color(0xFF274449);

    final Widget? photoWidget = hasImage
        ? InkWell(
            key: Key('v2RowPhoto_$keyId'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openResource(context, resource),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: SmartImage(
                  imageUrl,
                  resourceUrl: resource.url,
                  maxLogicalWidth: isWide ? 480 : 720,
                  config: const SmartImageConfig(forceWebP: true),
                  onLoadFailed: () {
                    ResourcesListViewV2._rememberFailedImageUrl(imageUrl);
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
          )
        : null;

    final mainColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: Key('v2RowTitle_$keyId'),
          onTap: () => _openResource(context, resource),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              title,
              style: TextStyle(
                fontFamily: AppTokens.serifFont,
                fontFamilyFallback: AppTokens.serifFallback,
                fontSize: isWide ? 24 : 21,
                height: 1.2,
                color: ink,
              ),
            ),
          ),
        ),
        if (description.isNotEmpty) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Text(
              description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: bodyInk, height: 1.5),
            ),
          ),
        ],
        const SizedBox(height: 4),
        _buildCollapsibleDetails(
          context,
          resource: resource,
          keyId: keyId,
          state: state,
          onDarkSurface: isDark,
          showTypeCue: !hasImage,
          v2Repo: v2Repo,
        ),
      ],
    );

    return DecoratedBox(
      key: Key('v2ResourceRow_$keyId'),
      decoration: bandDecoration,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: hPad,
          vertical: isWide ? 24 : 18,
        ),
        child: hasImage && isWide
            ? Row(
                children: [
                  Expanded(child: mainColumn),
                  const SizedBox(width: 32),
                  SizedBox(width: 260, child: photoWidget),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (photoWidget != null) ...[
                    photoWidget,
                    const SizedBox(height: 12),
                  ],
                  mainColumn,
                ],
              ),
      ),
    );
  }

  Widget _buildCollapsibleDetails(
    BuildContext context, {
    required Resource resource,
    required String keyId,
    required AppState state,
    required bool onDarkSurface,
    required bool showTypeCue,
    required SkillTreeV2Repository? v2Repo,
  }) {
    final cubit = context.read<AppCubit>();
    final isExpanded = _expandedIds.contains(keyId);
    final accent = onDarkSurface
        ? const Color(0xFFF7B49A)
        : const Color(0xFF0F4C55);
    final muted = onDarkSurface
        ? const Color(0xFFAFC7C8)
        : const Color(0xFF455F63);
    final bodyInk = onDarkSurface
        ? const Color(0xFFD4E2E1)
        : const Color(0xFF274449);
    final ornament = AppOrnaments.colorOf(context, opacity: 0.85);
    final detailsBg = onDarkSurface
        ? const Color(0x8A071418)
        : const Color(0x0E13343B);

    final isGuest = state.isGuest;
    final isPositive = cubit.isRatingPositive(resource);
    final isSaved =
        resource.id != null &&
        (state.usersProfile?.savedResourcesList?.contains(resource.id) ??
            false);
    final age = calculateTimeDifferenceBetween(
      referenceDate:
          resource.lastEditDate ?? resource.createdAt ?? DateTime.now(),
    );
    final source = _sourceLabel(resource);
    final metaParts = <String>[
      _fullTypeLabel(resource),
      if (source.isNotEmpty) source,
      resource.publicContributorLabel,
      if (age.isNotEmpty) age,
    ];

    final skillIds = resource.skillTreeIds.toSet();
    final cachedV2Skills = skillIds.isNotEmpty
        ? ResourceSkillCatalog.peekActiveSkills(repository: v2Repo)
        : null;
    final v2Future = skillIds.isNotEmpty && cachedV2Skills == null
        ? ResourceSkillCatalog.loadActiveSkills(repository: v2Repo)
        : null;

    Widget buildSkillsSection(List<CurriculumSkill> v2Skills) {
      final skills = ResourceSkillCatalog.resolveSkillsForResource(
        skillTreeIds: resource.skillTreeIds,
        v2Skills: v2Skills,
        legacySkills: state.allSkills,
      );
      if (skills.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final skill in skills)
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => SkillTreePage.openSkill(
                  GoRouter.of(context),
                  skill.id,
                  level: skill.difficulty == DifficultyState.All
                      ? null
                      : skill.difficulty,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: accent.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: bodyInk,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ResourceSkillLabel(skill: skill),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.north_east_rounded,
                            size: 13,
                            color: accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (showTypeCue)
              Text(
                _shortTypeCue(resource).toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: accent,
                ),
              ),
            InkWell(
              key: Key('v2DetailsToggle_$keyId'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _toggleDetails(keyId),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isExpanded ? 'Hide details' : 'Details',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isExpanded ? accent : muted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: isExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: isExpanded ? accent : muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: isExpanded
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: DecoratedBox(
                    key: Key('v2DetailsPanel_$keyId'),
                    decoration: BoxDecoration(
                      color: detailsBg,
                      border: Border(
                        left: BorderSide(color: ornament, width: 2.5),
                      ),
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(8),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            metaParts.join(' · '),
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                          if (skillIds.isNotEmpty && cachedV2Skills != null)
                            buildSkillsSection(cachedV2Skills)
                          else if (skillIds.isNotEmpty)
                            FutureBuilder<List<CurriculumSkill>>(
                              future: v2Future,
                              initialData: const <CurriculumSkill>[],
                              builder: (context, snapshot) =>
                                  buildSkillsSection(
                                    snapshot.data ?? const <CurriculumSkill>[],
                                  ),
                            ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              TextButton.icon(
                                key: Key('v2RecommendButton_$keyId'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: isPositive ? accent : muted,
                                ),
                                onPressed: isGuest
                                    ? null
                                    : () => cubit.reccomendResource(
                                        resource: resource,
                                      ),
                                icon: Icon(
                                  isPositive
                                      ? Icons.thumb_up_rounded
                                      : Icons.thumb_up_outlined,
                                  size: 17,
                                ),
                                label: Text('${resource.rating ?? 0}'),
                              ),
                              TextButton.icon(
                                key: Key('v2CommentsButton_$keyId'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: muted,
                                ),
                                onPressed: () =>
                                    _openComments(context, resource),
                                icon: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  'Comments ${resource.comments?.length ?? 0}',
                                ),
                              ),
                              TextButton.icon(
                                key: Key('v2SaveButton_$keyId'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: isSaved ? accent : muted,
                                ),
                                onPressed: isGuest
                                    ? null
                                    : () => cubit.saveResource(
                                        resource: resource,
                                      ),
                                icon: Icon(
                                  isSaved
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  size: 17,
                                ),
                                label: Text(isSaved ? 'Saved' : 'Save'),
                              ),
                              TextButton.icon(
                                key: Key('v2MoreButton_$keyId'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: muted,
                                ),
                                onPressed: () => _openResourceActionsDialog(
                                  context,
                                  resource,
                                  state,
                                ),
                                icon: const Icon(
                                  Icons.more_horiz_rounded,
                                  size: 18,
                                ),
                                label: const Text('More'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _DialogGroupLabel extends StatelessWidget {
  const _DialogGroupLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          letterSpacing: 0.9,
          fontWeight: FontWeight.w800,
          color: AppTokens.secondaryTextColor(context),
        ),
      ),
    );
  }
}
