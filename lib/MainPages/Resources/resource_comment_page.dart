// lib/MainPages/Resources/resource_comment_page.dart
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/CommonWidgets/gap.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/comment_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/comment_page_header.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/scroll_button.dart';
import 'package:horseandriderscompanion/MainPages/Resources/comment_sorting.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class ResourceCommentPage extends StatefulWidget {
  const ResourceCommentPage({
    super.key,
    required this.id,
    this.focusCommentId,
    this.focusComments = false,
  });

  static const pathParams = 'resourceId';
  static const name = 'ResourceCommentPage';
  static const path = 'Comments/:$pathParams';

  final String id;
  final String? focusCommentId;
  final bool focusComments;

  @override
  State<ResourceCommentPage> createState() => _ResourceCommentPageState();
}

class _ResourceCommentPageState extends State<ResourceCommentPage> {
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();

  final Object _backToken = Object();
  ShellTopBarController? _shellController;
  bool _usesTopNavigation = false;
  List<_ListItem> _listItems = [];
  List<int> _parentCommentIndexes = [];
  int _currentParentIndex = -1;
  bool _isInitialized = false;
  String? _loadFailure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NavigationShellScope.controllerOf(context);
    final usesTopNav = NavigationShellScope.usesTopNavigationOf(context);
    if (!identical(_shellController, controller) ||
        _usesTopNavigation != usesTopNav) {
      _shellController?.unregisterBackHandler(_backToken);
      _shellController = controller;
      _usesTopNavigation = usesTopNav;
    }
    if (_shellController != null && _usesTopNavigation) {
      _shellController!.registerBackHandler(_backToken, () {
        _goBackToResources();
        return true;
      });
    } else {
      _shellController?.unregisterBackHandler(_backToken);
    }
  }

  @override
  void initState() {
    super.initState();
    _itemPositionsListener.itemPositions.addListener(_updateCurrentParentIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadResource();
    });
  }

  @override
  void didUpdateWidget(covariant ResourceCommentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _isInitialized = false;
      _currentParentIndex = -1;
      _loadFailure = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadResource();
      });
    }
  }

  Resource? _findResource(AppState state) {
    if (state.resource?.id == widget.id) return state.resource;
    for (final resource in state.resources) {
      if (resource.id == widget.id) return resource;
    }
    return null;
  }

  Future<void> _loadResource() async {
    final cubit = context.read<AppCubit>();
    final id = widget.id;
    if (cubit.getResourceById(id) != null) return;
    try {
      final resource = await cubit.fetchResource(id);
      if (!mounted || widget.id != id) return;
      if (resource != null) {
        if (cubit.getResourceById(id) == null) cubit.selectResource(resource);
      } else {
        setState(() => _loadFailure = 'This resource could not be found.');
      }
    } catch (_) {
      if (mounted && widget.id == id) {
        setState(() => _loadFailure = 'Could not load this resource.');
      }
    }
  }

  @override
  void dispose() {
    _shellController?.unregisterBackHandler(_backToken);
    _itemPositionsListener.itemPositions.removeListener(
      _updateCurrentParentIndex,
    );
    super.dispose();
  }

  // ----- Back / URL handling -----
  void _goBackToResources() {
    // Pop the pushed comments route so the resource-summary Hero has the
    // original card as its destination. A directly opened URL has no route to
    // pop, so it falls back to the resources list.
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.read<AppCubit>().resetFromResource();
    context.goNamed(ResourcesPage.name);
  }

  // ----- Scroll logic -----
  void _updateCurrentParentIndex() {
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;

    final firstVisible = positions
        .where((p) => p.itemTrailingEdge > 0)
        .reduce((min, p) => p.index < min.index ? p : min);

    final idx = firstVisible.index;
    final parentIdx = _parentCommentIndexes.indexOf(idx);
    if (parentIdx != -1 && parentIdx != _currentParentIndex) {
      setState(() => _currentParentIndex = parentIdx);
    }
  }

  void _scrollToNextParent() {
    if (_parentCommentIndexes.isEmpty) return;
    if (_currentParentIndex < _parentCommentIndexes.length - 1) {
      _currentParentIndex++;
      _itemScrollController.scrollTo(
        index: _parentCommentIndexes[_currentParentIndex],
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  void _scrollToPreviousParent() {
    if (_parentCommentIndexes.isEmpty) return;
    if (_currentParentIndex > 0) {
      _currentParentIndex--;
      _itemScrollController.scrollTo(
        index: _parentCommentIndexes[_currentParentIndex],
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  void _buildListItems(List<Comment> baseComments, {bool isArticle = false}) {
    _listItems = [];
    _parentCommentIndexes = [];

    _listItems.add(_ListItem(type: _ListItemType.header));
    var currentIndex = 1;

    for (final comment in baseComments) {
      _parentCommentIndexes.add(currentIndex);
      _listItems.add(
        _ListItem(type: _ListItemType.parentComment, comment: comment),
      );
      currentIndex++;

      // CommentItem renders the full reply thread. Adding replies here too
      // would display the same comment more than once.
    }

    _listItems.add(_ListItem(type: _ListItemType.padding));

    if ((!isArticle || widget.focusComments || widget.focusCommentId != null) &&
        !_isInitialized &&
        _parentCommentIndexes.isNotEmpty &&
        _currentParentIndex == -1) {
      _isInitialized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _parentCommentIndexes.isEmpty) return;
        setState(() {
          var requestedId = widget.focusCommentId;
          final all = context.read<AppCubit>().state.resourceComments;
          final visited = <String>{};
          while (requestedId != null && visited.add(requestedId)) {
            Comment? reply;
            for (final candidate in all) {
              if (candidate.id == requestedId) {
                reply = candidate;
                break;
              }
            }
            if (reply?.parentId == null) break;
            requestedId = reply!.parentId;
          }
          final requested = baseComments.indexWhere((c) => c.id == requestedId);
          _currentParentIndex = requested < 0 ? 0 : requested;
        });
        if (_itemScrollController.isAttached) {
          _itemScrollController.scrollTo(
            index: _parentCommentIndexes[_currentParentIndex],
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AppCubit, AppState>(
      listenWhen: (previous, current) {
        if (current.resource?.id == widget.id) return false;
        if (previous.resources != current.resources) {
          return _findResource(previous) != null ||
              _findResource(current) != null;
        }
        // A link opened before the catalogue loaded can exist only as the
        // selected Resource. A normal Back clears the selection too.
        return previous.resource?.id == widget.id &&
            _findResource(current) == null;
      },
      buildWhen: (previous, current) =>
          previous.resource != current.resource ||
          previous.resources != current.resources ||
          previous.resourceComments != current.resourceComments ||
          previous.commentSortState != current.commentSortState ||
          previous.isGuest != current.isGuest ||
          previous.usersProfile != current.usersProfile,
      listener: (context, state) {
        if (_findResource(state) == null) {
          _loadFailure = 'This resource is no longer available.';
        } else if (state.resource == null) {
          context.read<AppCubit>().getResourceById(widget.id);
        }
      },
      builder: (context, state) {
        final cubit = context.read<AppCubit>();
        final resource = _findResource(state);
        final usesTopNavigation =
            NavigationShellScope.usesTopNavigationOf(context);

        Widget buildDesktopHeading(String label) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceMd,
                  AppTokens.spaceMd,
                  AppTokens.spaceMd,
                  AppTokens.spaceSm,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    header: true,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        if (resource == null) {
          return PopScope<void>(
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) {
                cubit.resetFromResource();
                return;
              }
              _goBackToResources();
            },
            child: _loadFailure == null
                ? Scaffold(
                    key: const Key('LoadingPage'),
                    appBar: usesTopNavigation
                        ? null
                        : ThemedAppBar(
                            title: const Text('Resource'),
                            leading: BackButton(onPressed: _goBackToResources),
                          ),
                    body: AppScaffoldBackdrop(
                      child: ShimmerSkeletonScope(
                        semanticsLabel: 'Loading resource',
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AppTokens.spaceMd),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 740),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (usesTopNavigation)
                                    buildDesktopHeading('Resource'),
                                  const ShimmerSkeletonBox(
                                    height: 200,
                                    radius: AppTokens.radiusMd,
                                    subtle: true,
                                  ),
                                  const SizedBox(height: 18),
                                  const ShimmerSkeletonBox(height: 26),
                                  const SizedBox(height: 8),
                                  const ShimmerSkeletonBox(
                                    height: 26,
                                    width: 220,
                                  ),
                                  const SizedBox(height: 16),
                                  const ShimmerSkeletonBox(height: 14),
                                  const SizedBox(height: 8),
                                  const ShimmerSkeletonBox(height: 14),
                                  const SizedBox(height: 8),
                                  const ShimmerSkeletonBox(
                                    height: 14,
                                    width: 260,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : Scaffold(
                    appBar: usesTopNavigation
                        ? null
                        : ThemedAppBar(
                            title: const Text('Resource'),
                            leading: BackButton(onPressed: _goBackToResources),
                          ),
                    body: AppScaffoldBackdrop(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (usesTopNavigation)
                              buildDesktopHeading('Resource'),
                            Text(_loadFailure!),
                            TextButton(
                              onPressed: () {
                                cubit.resetFromResource();
                                context.goNamed(ResourcesPage.name);
                              },
                              child: const Text('Back to Resources'),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() => _loadFailure = null);
                                _loadResource();
                              },
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          );
        }

        final baseComments = sortCommentsBy(
          cubit.getBaseComments(resource),
          state.commentSortState,
        );
        final isArticle = resource.type == ResourceType.article;
        final pageTitle = isArticle ? 'Article' : 'Resource Discussion';
        _buildListItems(
          baseComments,
          isArticle: isArticle,
        );

        final isAtFirstParent = _currentParentIndex <= 0;
        final isAtLastParent =
            _currentParentIndex >= _parentCommentIndexes.length - 1;

        return PopScope<void>(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) {
              cubit.resetFromResource();
              return;
            }
            _goBackToResources();
          },
          child: Stack(
            children: [
              Scaffold(
                appBar: usesTopNavigation
                    ? null
                    : ThemedAppBar(
                        title: Text(
                          isArticle ? 'Article' : 'Resource Comment Page',
                        ),
                        leading: IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: _goBackToResources,
                        ),
                      ),
                body: ClipRect(
                  key: const Key('resourceDetailViewportClip'),
                  child: AppScaffoldBackdrop(
                    child: _listItems.isEmpty
                        ? SingleChildScrollView(
                            padding: const EdgeInsets.only(bottom: 88),
                            child: Column(
                              children: [
                                if (usesTopNavigation)
                                  buildDesktopHeading(pageTitle),
                                ValueListenableBuilder<bool>(
                                  valueListenable:
                                      ResourcesSpotlightTour.isTourActive,
                                  builder: (context, tourActive, child) =>
                                      KeyedSubtree(
                                        key: tourActive
                                            ? ResourcesSpotlightTour
                                                  .detailHeaderKey
                                            : null,
                                        child: child!,
                                      ),
                                  child: CommentPageHeader(
                                    resource: resource,
                                    key: const Key('CommentPageHeader'),
                                  ),
                                ),
                                gap(),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable:
                                        ResourcesSpotlightTour.isTourActive,
                                    builder: (context, tourActive, child) =>
                                        KeyedSubtree(
                                          key: tourActive
                                              ? ResourcesSpotlightTour
                                                    .commentThreadKey
                                              : null,
                                          child: child!,
                                        ),
                                    child: const AppEmptyState(
                                      icon: Icons.chat_bubble_outline_rounded,
                                      title: 'No Comments Yet',
                                      description: 'Start the Conversation',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ScrollablePositionedList.builder(
                            itemScrollController: _itemScrollController,
                            itemPositionsListener: _itemPositionsListener,
                            shrinkWrap: true,
                            itemCount: _listItems.length,
                            itemBuilder: (context, index) {
                              final item = _listItems[index];
                              switch (item.type) {
                                case _ListItemType.header:
                                  return Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (usesTopNavigation)
                                        buildDesktopHeading(pageTitle),
                                      ValueListenableBuilder<bool>(
                                        valueListenable:
                                            ResourcesSpotlightTour.isTourActive,
                                        builder: (context, tourActive, child) =>
                                            KeyedSubtree(
                                              key: tourActive
                                                  ? ResourcesSpotlightTour
                                                        .detailHeaderKey
                                                  : null,
                                              child: child!,
                                            ),
                                        child: CommentPageHeader(
                                          resource: resource,
                                          key: const Key('CommentPageHeader'),
                                        ),
                                      ),
                                    ],
                                  );
                                case _ListItemType.parentComment:
                                  final activeIndex =
                                      _currentParentIndex >= 0 &&
                                          _currentParentIndex <
                                              _parentCommentIndexes.length
                                      ? _parentCommentIndexes[
                                            _currentParentIndex]
                                      : -1;
                                  final isCurrent = activeIndex == index;
                                  final isFirstComment =
                                      _parentCommentIndexes.isNotEmpty &&
                                      _parentCommentIndexes.first == index;
                                  final itemChild = ColoredBox(
                                    color: isCurrent
                                        ? AppTokens.coralAccent.withValues(
                                            alpha: 0.1,
                                          )
                                        : Colors.transparent,
                                    child: CommentItem(
                                      key: Key(item.comment!.id!),
                                      comment: item.comment!,
                                    ),
                                  );
                                  return isFirstComment
                                      ? ValueListenableBuilder<bool>(
                                          valueListenable:
                                              ResourcesSpotlightTour
                                                  .isTourActive,
                                          builder:
                                              (context, tourActive, child) =>
                                                  KeyedSubtree(
                                                    key: tourActive
                                                        ? ResourcesSpotlightTour
                                                              .commentThreadKey
                                                        : null,
                                                    child: child!,
                                                  ),
                                          child: itemChild,
                                        )
                                      : itemChild;
                                case _ListItemType.padding:
                                  return const SizedBox(height: 500);
                              }
                            },
                          ),
                  ),
                ),
              ),
              Positioned(
                bottom: 20,
                left: 0,
                right: 0,
                child: ScrollButton(
                  isAtFirstParent: isAtFirstParent,
                  isAtLastParent: isAtLastParent,
                  onScrollUp: _scrollToPreviousParent,
                  onScrollDown: _scrollToNextParent,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _ListItemType { header, parentComment, padding }

class _ListItem {
  _ListItem({required this.type, this.comment});
  final _ListItemType type;
  final Comment? comment;
}
