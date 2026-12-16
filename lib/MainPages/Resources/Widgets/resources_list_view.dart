import 'dart:math' as math;

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/CommonWidgets/app_bar_search_button.dart';
import 'package:horseandriderscompanion/CommonWidgets/resource_item_placeholder.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/resources_sort_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_details_pane.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_magazine_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_overflow_menu.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_search_title.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourcesListView extends StatefulWidget {
  const ResourcesListView({super.key});

  @override
  State<ResourcesListView> createState() => _ResourcesListViewState();
}

class _ResourcesListViewState extends State<ResourcesListView> {
  final FocusNode _searchOpenerFocusNode = FocusNode(
    debugLabel: 'resourcesSearchOpener',
  );
  final FocusNode _detailsPaneCloseFocusNode = FocusNode(
    debugLabel: 'resourceDetailsClose',
  );
  final ScrollController _scrollController = ScrollController();
  double? _preSearchScrollOffset;
  String? _selectedResourceId;
  final Map<String, FocusNode> _detailsFocusNodes = <String, FocusNode>{};
  final Map<String, GlobalKey> _itemAnchorKeys = <String, GlobalKey>{};
  final GlobalKey _inlineDetailsKey = GlobalKey();
  final Object _headerSlotToken = Object();
  ShellTopBarController? _shellController;
  final Set<GlobalKey> _desktopClaimedTourKeys = <GlobalKey>{};
  bool _tourRetryScheduled = false;
  bool _selectionCleanupScheduled = false;
  String? _pendingReanchorId;
  bool _pendingRevealInline = false;
  bool _pendingFocusCloseButton = false;
  bool _reanchorScheduled = false;
  int _reanchorRetryCount = 0;
  List<String> _currentItemIds = const <String>[];
  double _lastLayoutSafeWidth = -1;
  bool _lastLayoutWasMagazine = false;
  bool _lastLayoutShowSidePane = false;
  int _lastLayoutSupportingCols = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = NavigationShellScope.controllerOf(context);
    if (!identical(_shellController, nextController)) {
      _shellController?.unregisterHeaderSlot(_headerSlotToken);
      _shellController = nextController;
    }
  }

  @override
  void dispose() {
    _shellController?.unregisterHeaderSlot(_headerSlotToken);
    _searchOpenerFocusNode.dispose();
    _detailsPaneCloseFocusNode.dispose();
    _scrollController.dispose();
    for (final node in _detailsFocusNodes.values) {
      node.dispose();
    }
    _detailsFocusNodes.clear();
    _itemAnchorKeys.clear();
    super.dispose();
  }

  FocusNode _detailsFocusNodeFor(String rowId) =>
      _detailsFocusNodes.putIfAbsent(
        rowId,
        () => FocusNode(debugLabel: 'resourceDetailsToggle_$rowId'),
      );

  GlobalKey _anchorKeyFor(String rowId) => _itemAnchorKeys.putIfAbsent(
    rowId,
    () => GlobalKey(debugLabel: 'resourceAnchor_$rowId'),
  );

  void _scheduleReanchor(String targetId) {
    _pendingReanchorId = targetId;
    if (_reanchorScheduled) return;
    _reanchorScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _reanchorScheduled = false;
      if (!mounted) return;
      final id = _pendingReanchorId;
      if (id == null) return;
      _performReanchor(id);
    });
  }

  void _performReanchor(String targetId) {
    if (!_scrollController.hasClients) {
      _pendingReanchorId = null;
      _pendingFocusCloseButton = false;
      _pendingRevealInline = false;
      return;
    }
    final position = _scrollController.position;
    final anchorCtx = _itemAnchorKeys[targetId]?.currentContext;
    if (anchorCtx == null) {
      final index = _currentItemIds.indexOf(targetId);
      if (index >= 0 &&
          _reanchorRetryCount < 2 &&
          _currentItemIds.length > 1) {
        _reanchorRetryCount++;
        final fraction = index / (_currentItemIds.length - 1);
        final estimated = (fraction * position.maxScrollExtent).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if ((estimated - position.pixels).abs() > 1) {
          _scrollController.jumpTo(estimated);
        }
        _scheduleReanchor(targetId);
        return;
      }
      _pendingReanchorId = null;
      _pendingFocusCloseButton = false;
      _pendingRevealInline = false;
      return;
    }

    final renderObject = anchorCtx.findRenderObject();
    final viewport = renderObject == null
        ? null
        : RenderAbstractViewport.maybeOf(renderObject);
    if (renderObject is RenderBox && viewport != null && renderObject.hasSize) {
      final viewportHeight = position.viewportDimension;
      final topReveal = viewport.getOffsetToReveal(renderObject, 0).offset;
      final cardHeight = renderObject.size.height;
      final boxTopInViewport = topReveal - position.pixels;
      final boxBottomInViewport = boxTopInViewport + cardHeight;
      var desiredOffset = position.pixels;

      if (_pendingRevealInline && _inlineDetailsKey.currentContext != null) {
        final inlineRo = _inlineDetailsKey.currentContext!.findRenderObject();
        final inlineVp = inlineRo == null
            ? null
            : RenderAbstractViewport.maybeOf(inlineRo);
        if (inlineRo is RenderBox && inlineVp != null && inlineRo.hasSize) {
          final inlineTopReveal =
              inlineVp.getOffsetToReveal(inlineRo, 0).offset;
          final inlineTopInView = inlineTopReveal - position.pixels;
          final minInlineHeaderVisible = math.min(inlineRo.size.height, 140);
          if (inlineTopInView + minInlineHeaderVisible >
              viewportHeight - 16) {
            desiredOffset =
                inlineTopReveal -
                viewportHeight +
                minInlineHeaderVisible +
                24;
          }
          final maxKeepCardTop = topReveal - 16;
          if (desiredOffset > maxKeepCardTop &&
              cardHeight + minInlineHeaderVisible + 40 <= viewportHeight) {
            desiredOffset = topReveal - 16;
          }
        }
      } else if (boxBottomInViewport < 56) {
        desiredOffset = topReveal - 16;
      } else if (boxBottomInViewport > viewportHeight - 16) {
        if (cardHeight + 32 <= viewportHeight) {
          desiredOffset = topReveal - (viewportHeight - cardHeight - 24);
        } else if (boxTopInViewport > viewportHeight - 56) {
          desiredOffset = topReveal - 16;
        }
      }

      desiredOffset = desiredOffset.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((desiredOffset - position.pixels).abs() > 1) {
        _scrollController.jumpTo(desiredOffset);
      }
    }

    if (_pendingFocusCloseButton &&
        _detailsPaneCloseFocusNode.canRequestFocus) {
      _detailsPaneCloseFocusNode.requestFocus();
    }
    _pendingReanchorId = null;
    _pendingFocusCloseButton = false;
    _pendingRevealInline = false;
    _reanchorRetryCount = 0;
  }

  void _toggleSelectedDetails(String rowId, {required bool willShowSidePane}) {
    if (rowId.isEmpty) return;
    final wasSelected = _selectedResourceId == rowId;
    final toggledViaKeyboard =
        !wasSelected && (_detailsFocusNodes[rowId]?.hasFocus ?? false);
    setState(() {
      _selectedResourceId = wasSelected ? null : rowId;
    });
    _pendingFocusCloseButton = toggledViaKeyboard;
    _pendingRevealInline = !wasSelected && !willShowSidePane;
    _reanchorRetryCount = 0;
    _scheduleReanchor(rowId);
  }

  void _closeSelectedDetails(String rowId, {bool restoreFocus = true}) {
    setState(() {
      if (_selectedResourceId == rowId) {
        _selectedResourceId = null;
      }
    });
    _pendingFocusCloseButton = false;
    _pendingRevealInline = false;
    _reanchorRetryCount = 0;
    if (rowId.isNotEmpty) {
      _scheduleReanchor(rowId);
    }
    if (!restoreFocus || rowId.isEmpty) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = _detailsFocusNodes[rowId];
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
      }
    });
  }

  void _scheduleClearMissingSelection(String staleId) {
    if (_selectionCleanupScheduled) return;
    _selectionCleanupScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _selectionCleanupScheduled = false;
      if (!mounted) return;
      if (_selectedResourceId == staleId) {
        setState(() => _selectedResourceId = null);
      }
    });
  }

  void _restoreSearchOpenerFocus() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchOpenerFocusNode.requestFocus();
      }
    });
  }

  GlobalKey? _claimDesktopTourKey(GlobalKey key, {required bool active}) {
    if (!active) {
      _desktopClaimedTourKeys.remove(key);
      return null;
    }
    if (_desktopClaimedTourKeys.contains(key)) {
      return key;
    }
    final existing = key.currentContext;
    if (existing != null) {
      if (!_tourRetryScheduled) {
        _tourRetryScheduled = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _tourRetryScheduled = false;
          if (mounted) {
            _shellController?.refreshHeaderSlot();
          }
        });
      }
      return null;
    }
    _desktopClaimedTourKeys.add(key);
    return key;
  }

  GlobalKey? _claimMobileTourKey(GlobalKey key, {required bool active}) {
    _desktopClaimedTourKeys.remove(key);
    if (!active) return null;
    return key;
  }

  void _syncDesktopHeaderSlot(AppState state) {
    _shellController?.registerHeaderSlot(
      _headerSlotToken,
      ShellHeaderSlotConfig(
        preferredWidth: 96,
        compactWidth: 96,
        semanticHeading: 'Resources',
        revisionKey: (state.isSearch, state.isGuest, state.usersProfile?.id),
        searchBuilder: state.isSearch
            ? (_, colors) => ResourcesSearchTitle(
                key: const Key('resourcesSearchTitle'),
                showWordmarkWhenClosed: false,
                onEscapeClosed: _restoreSearchOpenerFocus,
                chromeColors: colors,
              )
            : null,
        builder: (_, _, colors) => ValueListenableBuilder<bool>(
          valueListenable: ResourcesSpotlightTour.isTourActive,
          builder: (context, tourActive, _) => KeyedSubtree(
            key: _claimDesktopTourKey(
              GuestSpotlightTour.resourcesHeaderKey,
              active: true,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeyedSubtree(
                  key: _claimDesktopTourKey(
                    ResourcesSpotlightTour.searchButtonKey,
                    active: tourActive,
                  ),
                  child: IconButtonTheme(
                    data: IconButtonThemeData(
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(48),
                        visualDensity: VisualDensity.standard,
                        foregroundColor: colors.foreground,
                        hoverColor: colors.hoverFill,
                        focusColor: colors.hoverFill,
                      ),
                    ),
                    child: AppBarSearchButton(
                      key: const Key('appBarSearchButton'),
                      focusNode: _searchOpenerFocusNode,
                    ),
                  ),
                ),
                // Desktop library choices and sharing live in one menu.
                KeyedSubtree(
                  key: _claimDesktopTourKey(
                    ResourcesSpotlightTour.sortControlKey,
                    active: tourActive,
                  ),
                  child: KeyedSubtree(
                    key: _claimDesktopTourKey(
                      ResourcesSpotlightTour.overflowMenuKey,
                      active: tourActive,
                    ),
                    child: ResourcesOverflowMenu(
                      key: const Key('resourcesOverflowMenu'),
                      iconColor: colors.foreground,
                      includeSort: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(
      context,
    );
    return MultiBlocListener(
      listeners: [
        BlocListener<AppCubit, AppState>(
          listenWhen: (previous, current) =>
              previous.resourceSearchQuery.trim() !=
              current.resourceSearchQuery.trim(),
          listener: (context, state) {
            final hasQuery = state.resourceSearchQuery.trim().isNotEmpty;
            if (hasQuery) {
              if (_scrollController.hasClients) {
                _preSearchScrollOffset ??= _scrollController.position.pixels;
                if (_scrollController.position.pixels != 0) {
                  _scrollController.jumpTo(0);
                }
              }
            } else if (_preSearchScrollOffset != null) {
              final restoreOffset = _preSearchScrollOffset!;
              _preSearchScrollOffset = null;
              SchedulerBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_scrollController.hasClients) return;
                final pos = _scrollController.position;
                _scrollController.jumpTo(
                  restoreOffset.clamp(pos.minScrollExtent, pos.maxScrollExtent),
                );
              });
            }
          },
        ),
        BlocListener<AppCubit, AppState>(
          listenWhen: (previous, current) =>
              previous.isGuest != current.isGuest ||
              previous.usersProfile?.id != current.usersProfile?.id,
          listener: (context, state) {
            if (_selectedResourceId != null) {
              setState(() => _selectedResourceId = null);
            }
          },
        ),
      ],
      child: BlocBuilder<AppCubit, AppState>(
        buildWhen: (previous, current) =>
            previous.resourcesSortStatus != current.resourcesSortStatus ||
            previous.usersProfile?.savedResourcesList !=
                current.usersProfile?.savedResourcesList ||
            previous.resources != current.resources ||
            previous.hasResourceCatalogue != current.hasResourceCatalogue ||
            previous.isError != current.isError ||
            previous.isSearch != current.isSearch ||
            previous.resourceSearchQuery != current.resourceSearchQuery ||
            previous.isGuest != current.isGuest ||
            previous.usersProfile?.id != current.usersProfile?.id,
        builder: (context, state) {
          final cubit = context.read<AppCubit>();
          final controller = _shellController;
          if (!usesTopNavigation) {
            _desktopClaimedTourKeys.clear();
          }
          if (controller != null) {
            _syncDesktopHeaderSlot(state);
          }

          final isSavedView =
              state.resourcesSortStatus == ResourcesSortStatus.saved;
          // Saved and search filter the live catalogue directly.
          final sortedItems = cubit.sortResources(state.resources);
          final activeQuery = state.resourceSearchQuery.trim();
          final hasActiveQuery = activeQuery.isNotEmpty;
          final items = cubit.filterResourcesByQuery(sortedItems, activeQuery);
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final selectedResource = _selectedResourceId == null
              ? null
              : items
                    .where((r) => (r.id ?? '') == _selectedResourceId)
                    .firstOrNull;
          if (_selectedResourceId != null && selectedResource == null) {
            _scheduleClearMissingSelection(_selectedResourceId!);
          }
          final selectedId = selectedResource?.id ?? '';

        return LayoutBuilder(
          builder: (context, constraints) {
            final mediaPadding = MediaQuery.paddingOf(context);
            final fallbackSafeWidth =
                (constraints.maxWidth - mediaPadding.horizontal).clamp(
                  0.0,
                  double.infinity,
                );
            final safeWidth =
                NavigationShellScope.availableWidthOf(context) ??
                fallbackSafeWidth;
            final inShell = _shellController != null;
            final isMagazineLayout = inShell
                ? usesTopNavigation
                : safeWidth >= NavigationView.desktopTopNavBreakpoint;
            final workspaceWidth = isMagazineLayout
                ? AppTokens.desktopWorkspaceWidth(safeWidth)
                : safeWidth;
            final textScale =
                MediaQuery.textScalerOf(context).scale(14) / 14;
            final canShowSidePane =
                isMagazineLayout && safeWidth >= 1440 && textScale <= 1.35;
            final showSidePane = canShowSidePane && selectedResource != null;
            final sidePaneWidth = showSidePane
                ? (workspaceWidth * 0.30).clamp(360.0, 440.0)
                : 0.0;
            final feedWidth = showSidePane
                ? (workspaceWidth - sidePaneWidth - 20)
                : workspaceWidth;
            final width = feedWidth;
            final isWide = width >= 840;
            final hPad = isMagazineLayout
                ? (feedWidth >= 1180 ? 20.0 : 16.0)
                : (isWide ? (width * 0.035).clamp(24.0, 56.0) : 16.0);

            final bandA = isDark
                ? const Color(0xFF0C2229)
                : const Color(0xFFF5F1E7);
            final bandB = isDark
                ? const Color(0xFF08181C)
                : const Color(0xFFEEE8DA);
            final openingGradient = isDark
                ? const RadialGradient(
                    center: Alignment(0.7, -0.5),
                    radius: 1.35,
                    colors: [Color(0xFF14343D), Color(0xFF0A1D23)],
                  )
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFF7F3EA), Color(0xFFEFE9DB)],
                  );

            final mobileSortControl = usesTopNavigation
                ? const SizedBox.shrink()
                : ValueListenableBuilder<bool>(
                    valueListenable: ResourcesSpotlightTour.isTourActive,
                    builder: (context, tourActive, child) => KeyedSubtree(
                      key: _claimMobileTourKey(
                        ResourcesSpotlightTour.sortControlKey,
                        active: tourActive,
                      ),
                      child: child!,
                    ),
                    child: Semantics(
                      button: true,
                      label:
                          'Sort resources, currently '
                          '${state.resourcesSortStatus.menuLabel}',
                      child: InkWell(
                        key: const Key('resourcesSortControl'),
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        onTap: () => showAppGlassDialog<void>(
                          context: context,
                          builder: (context) => const ResourcesSortDialog(
                            key: Key('resources_sort_dialog'),
                          ),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: AppTokens.minTouchTarget,
                            minHeight: AppTokens.minTouchTarget,
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppTokens.midnightButtonFill
                                  : Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusMd,
                              ),
                              border: Border.all(
                                color: isDark
                                    ? AppTokens.midnightButtonBorder
                                    : Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              child: ExcludeSemantics(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.sort_rounded,
                                      size: 18,
                                      color: AppTokens.accentColor(context),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        state.resourcesSortStatus.menuLabel,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              color: AppTokens.primaryTextColor(
                                                context,
                                              ),
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: AppTokens.secondaryTextColor(
                                        context,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );

            final mobileHeader = usesTopNavigation
                ? const SizedBox.shrink()
                : ColoredBox(
                    color: isDark
                        ? const Color(0xFF0A1D23)
                        : const Color(0xFFF3EFE4),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 14),
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 8,
                              children: [
                                Text(
                                  'Resources',
                                  style: AppTokens.sectionTitleStyle(
                                    context,
                                  ).copyWith(fontSize: 26),
                                ),
                                mobileSortControl,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );

            final isLoading =
                !state.hasResourceCatalogue &&
                items.isEmpty &&
                !state.isError;
            final isFailed = state.isError && items.isEmpty;

            final slivers = <Widget>[
              if (!usesTopNavigation)
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _claimMobileTourKey(
                      GuestSpotlightTour.resourcesHeaderKey,
                      active: true,
                    ),
                    child: mobileHeader,
                  ),
                ),
              if (hasActiveQuery && !isLoading && !isFailed)
                SliverToBoxAdapter(
                  child: _ResourcesSearchResultsBanner(
                    key: const Key('resourcesSearchResultsBanner'),
                    query: activeQuery,
                    matchCount: items.length,
                    isSavedOnly: isSavedView,
                    horizontalPadding: hPad,
                    bandColor: bandA,
                    onClear: cubit.clearResourceSearch,
                  ),
                ),
            ];

            if (hasActiveQuery && items.isEmpty && !isLoading && !isFailed) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 28, hPad, 88),
                        child: Column(
                          key: const Key('resourcesSearchEmptyState'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppEmptyState(
                              icon: Icons.search_off_rounded,
                              title: isSavedView
                                  ? 'No saved resources match “$activeQuery”'
                                  : 'No resources match “$activeQuery”',
                              description:
                                  'Try another word or clear your search.',
                            ),
                            const SizedBox(height: AppTokens.spaceMd),
                            FilledButton.icon(
                              onPressed: cubit.clearResourceSearch,
                              icon: const Icon(Icons.clear, size: 18),
                              label: const Text('Clear search'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            } else if (isSavedView && items.isEmpty) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 88),
                    child: const AppEmptyState(
                      icon: Icons.bookmark_border_rounded,
                      title: 'No saved resources yet',
                      description:
                          'Open Details on any resource and tap the heart to '
                          'save it here for quick access.',
                    ),
                  ),
                ),
              );
            } else if (isFailed) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 88),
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
                SliverToBoxAdapter(
                  child: ShimmerSkeletonScope(
                    semanticsLabel: 'Loading resources',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < 3; i++)
                          ResourceItemPlaceholder(
                            fullBleed: true,
                            bandColor: i.isEven ? bandA : bandB,
                            horizontalPadding: hPad,
                            showMedia: i != 1,
                          ),
                        const SizedBox(height: 88),
                      ],
                    ),
                  ),
                ),
              );
            } else if (items.isEmpty) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 88),
                    child: const AppEmptyState(
                      icon: Icons.menu_book_outlined,
                      title: 'No resources yet',
                      description:
                          'Educational articles, videos, and links added by '
                          'the community will appear here.',
                    ),
                  ),
                ),
              );
            } else if (isMagazineLayout) {
              final innerWidth = (feedWidth - hPad * 2).clamp(260.0, 1600.0);
              final leadCols =
                  (items.length >= 2 &&
                      innerWidth >= (textScale > 1.5 ? 900 : 700))
                  ? 2
                  : 1;
              final leadItems = items.take(leadCols).toList();
              final continuing = items.skip(leadCols).toList();
              final supportingCols =
                  (innerWidth >= 1100 && textScale <= 1.25)
                  ? 3
                  : innerWidth >= (textScale > 1.5 ? 880 : 660)
                  ? 2
                  : 1;
              final supportingRows = <List<Resource>>[];
              for (var i = 0; i < continuing.length; i += supportingCols) {
                supportingRows.add(
                  continuing.sublist(
                    i,
                    (i + supportingCols).clamp(0, continuing.length),
                  ),
                );
              }
              _currentItemIds = items
                  .map((r) => r.id ?? '')
                  .toList(growable: false);
              if (selectedId.isNotEmpty &&
                  _lastLayoutSafeWidth >= 0 &&
                  (_lastLayoutWasMagazine != isMagazineLayout ||
                      _lastLayoutShowSidePane != showSidePane ||
                      _lastLayoutSupportingCols != supportingCols ||
                      (safeWidth - _lastLayoutSafeWidth).abs() > 24)) {
                _reanchorRetryCount = 0;
                _scheduleReanchor(selectedId);
              }
              _lastLayoutSafeWidth = safeWidth;
              _lastLayoutWasMagazine = isMagazineLayout;
              _lastLayoutShowSidePane = showSidePane;
              _lastLayoutSupportingCols = supportingCols;

              Widget buildMagazineBand({
                required List<Resource> bandItems,
                required ResourceMagazineCardVariant variant,
                required int cols,
                Color? bandColor,
                Gradient? bandGradient,
              }) {
                final cardBg = bandColor == bandA
                    ? (isDark
                          ? const Color(0xFF102C33)
                          : const Color(0xFFFBF8F1))
                    : (isDark
                          ? const Color(0xFF0C2228)
                          : const Color(0xFFF3EFE4));
                final rowHasSelected =
                    !showSidePane &&
                    selectedResource != null &&
                    bandItems.any((r) => (r.id ?? '') == selectedId);

                final cardsRow = Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var col = 0; col < cols; col++) ...[
                      if (col > 0) const SizedBox(width: 16),
                      if (col < bandItems.length)
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final res = bandItems[col];
                              final rowId = res.id ?? '';
                              final isSelected =
                                  rowId.isNotEmpty && rowId == selectedId;
                              return ResourceMagazineCard(
                                key: ValueKey(
                                  'mag_${res.id ?? res.name ?? col}',
                                ),
                                anchorKey: rowId.isEmpty
                                    ? null
                                    : _anchorKeyFor(rowId),
                                resource: res,
                                variant: variant,
                                selected: isSelected,
                                detailsFocusNode: _detailsFocusNodeFor(rowId),
                                surfaceColor: variant ==
                                        ResourceMagazineCardVariant.lead
                                    ? null
                                    : cardBg,
                                surfaceGradient:
                                    variant == ResourceMagazineCardVariant.lead
                                    ? (isDark
                                          ? AppTokens.cardSurfaceGradient
                                          : null)
                                    : null,
                                onToggleDetails: () => _toggleSelectedDetails(
                                  rowId,
                                  willShowSidePane: canShowSidePane,
                                ),
                              );
                            },
                          ),
                        )
                      else
                        const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                );

                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: bandGradient == null ? bandColor : null,
                    gradient: bandGradient,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      variant == ResourceMagazineCardVariant.lead ? 18 : 14,
                      hPad,
                      variant == ResourceMagazineCardVariant.lead ? 18 : 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cardsRow,
                        if (rowHasSelected) ...[
                          const SizedBox(height: 14),
                          KeyedSubtree(
                            key: _inlineDetailsKey,
                            child: ResourceDetailsPane(
                              key: ValueKey('inlineDetails_$selectedId'),
                              resource: selectedResource,
                              isSidePane: false,
                              closeFocusNode: _detailsPaneCloseFocusNode,
                              onClose: () => _closeSelectedDetails(selectedId),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }

              slivers.add(
                SliverToBoxAdapter(
                  child: buildMagazineBand(
                    bandItems: leadItems,
                    variant: ResourceMagazineCardVariant.lead,
                    cols: leadCols,
                    bandGradient: openingGradient,
                  ),
                ),
              );
              if (supportingRows.isNotEmpty) {
                slivers.add(
                  SliverList.builder(
                    itemCount: supportingRows.length,
                    itemBuilder: (_, rowIndex) => buildMagazineBand(
                      bandItems: supportingRows[rowIndex],
                      variant: ResourceMagazineCardVariant.supporting,
                      cols: supportingCols,
                      bandColor: rowIndex.isEven ? bandA : bandB,
                    ),
                  ),
                );
              }
            } else if (isSavedView) {
              _currentItemIds = items
                  .map((r) => r.id ?? '')
                  .toList(growable: false);
              if (selectedId.isNotEmpty &&
                  _lastLayoutSafeWidth >= 0 &&
                  (_lastLayoutWasMagazine != isMagazineLayout ||
                      (safeWidth - _lastLayoutSafeWidth).abs() > 24)) {
                _reanchorRetryCount = 0;
                _scheduleReanchor(selectedId);
              }
              _lastLayoutSafeWidth = safeWidth;
              _lastLayoutWasMagazine = isMagazineLayout;
              _lastLayoutShowSidePane = showSidePane;
              _lastLayoutSupportingCols = 0;
              slivers.add(
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, index) {
                    final item = items[index];
                    final rowId = item.id ?? '';
                    return ResourcesItem(
                      key: ValueKey(item.id ?? index),
                      anchorKey: rowId.isEmpty ? null : _anchorKeyFor(rowId),
                      resource: item,
                      isResourceList: true,
                      fullBleed: true,
                      bandColor: index.isEven ? bandA : bandB,
                      horizontalPadding: hPad,
                      selectedDetailsExpanded:
                          rowId.isNotEmpty && rowId == selectedId,
                      onDetailsChanged: (expanded) => setState(() {
                        if (rowId.isEmpty) return;
                        _selectedResourceId = expanded
                            ? rowId
                            : (_selectedResourceId == rowId
                                  ? null
                                  : _selectedResourceId);
                      }),
                    );
                  },
                ),
              );
            } else {
              _currentItemIds = items
                  .map((r) => r.id ?? '')
                  .toList(growable: false);
              if (selectedId.isNotEmpty &&
                  _lastLayoutSafeWidth >= 0 &&
                  (_lastLayoutWasMagazine != isMagazineLayout ||
                      (safeWidth - _lastLayoutSafeWidth).abs() > 24)) {
                _reanchorRetryCount = 0;
                _scheduleReanchor(selectedId);
              }
              _lastLayoutSafeWidth = safeWidth;
              _lastLayoutWasMagazine = isMagazineLayout;
              _lastLayoutShowSidePane = showSidePane;
              _lastLayoutSupportingCols = 0;
              final lead = items.first;
              final leadId = lead.id ?? '';
              final continuing = items.skip(1).toList();
              slivers.add(
                SliverToBoxAdapter(
                  child: ResourcesItem(
                    key: ValueKey(lead.id ?? 0),
                    anchorKey: leadId.isEmpty ? null : _anchorKeyFor(leadId),
                    resource: lead,
                    isResourceList: true,
                    fullBleed: true,
                    isOpening: true,
                    bandGradient: openingGradient,
                    horizontalPadding: hPad,
                    selectedDetailsExpanded:
                        leadId.isNotEmpty && leadId == selectedId,
                    onDetailsChanged: (expanded) => setState(() {
                      if (leadId.isEmpty) return;
                      _selectedResourceId = expanded
                          ? leadId
                          : (_selectedResourceId == leadId
                                ? null
                                : _selectedResourceId);
                    }),
                  ),
                ),
              );
              if (continuing.isNotEmpty) {
                slivers.add(
                  SliverList.builder(
                    itemCount: continuing.length,
                    itemBuilder: (_, index) {
                      final item = continuing[index];
                      final rowId = item.id ?? '';
                      return ResourcesItem(
                        key: ValueKey(item.id ?? (index + 1)),
                        anchorKey: rowId.isEmpty ? null : _anchorKeyFor(rowId),
                        resource: item,
                        isResourceList: true,
                        fullBleed: true,
                        bandColor: index.isEven ? bandA : bandB,
                        horizontalPadding: hPad,
                        selectedDetailsExpanded:
                            rowId.isNotEmpty && rowId == selectedId,
                        onDetailsChanged: (expanded) => setState(() {
                          if (rowId.isEmpty) return;
                          _selectedResourceId = expanded
                              ? rowId
                              : (_selectedResourceId == rowId
                                    ? null
                                    : _selectedResourceId);
                        }),
                      );
                    },
                  ),
                );
              }
            }

            if (items.isNotEmpty) {
              slivers.add(
                SliverToBoxAdapter(
                  child: ColoredBox(
                    color: bandB,
                    child: const SizedBox(height: 96),
                  ),
                ),
              );
            }

            final scrollView = ValueListenableBuilder<bool>(
              valueListenable: ResourcesSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: tourActive ? ResourcesSpotlightTour.libraryListKey : null,
                child: child!,
              ),
              child: CustomScrollView(
                key: const Key('resourcesListScrollView'),
                controller: _scrollController,
                slivers: slivers,
              ),
            );

            // Keep Expanded(scrollView) at the invariant Row slot 0 across all
            // breakpoints and side-pane toggles so ScrollableState stays alive.
            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  if (selectedId.isEmpty || state.isSearch) return;
                  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
                  if (FocusManager.instance.primaryFocus?.context?.widget
                      is EditableText) {
                    return;
                  }
                  _closeSelectedDetails(selectedId);
                },
              },
              child: SafeArea(
                top: false,
                bottom: false,
                child: Center(
                  child: SizedBox(
                    width: workspaceWidth,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: scrollView),
                        if (showSidePane) ...[
                          const SizedBox(width: 20),
                          SizedBox(
                            width: sidePaneWidth,
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: SingleChildScrollView(
                                key: ValueKey('sideDetailsScroll_$selectedId'),
                                padding: const EdgeInsets.fromLTRB(
                                  0,
                                  16,
                                  16,
                                  96,
                                ),
                                child: ResourceDetailsPane(
                                  key: ValueKey('sideDetails_$selectedId'),
                                  resource: selectedResource,
                                  isSidePane: true,
                                  closeFocusNode: _detailsPaneCloseFocusNode,
                                  onClose: () =>
                                      _closeSelectedDetails(selectedId),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
        },
      ),
    );
  }
}

class _ResourcesSearchResultsBanner extends StatelessWidget {
  const _ResourcesSearchResultsBanner({
    super.key,
    required this.query,
    required this.matchCount,
    required this.isSavedOnly,
    required this.horizontalPadding,
    required this.bandColor,
    required this.onClear,
  });

  final String query;
  final int matchCount;
  final bool isSavedOnly;
  final double horizontalPadding;
  final Color bandColor;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = isDark ? const Color(0x22A2C6CA) : const Color(0x1F17373C);
    final countText = matchCount == 1
        ? '1 match for “$query”'
        : '$matchCount matches for “$query”';
    final label = isSavedOnly ? '$countText in Saved' : countText;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bandColor,
        border: Border(bottom: BorderSide(color: hairline)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 6,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.filter_list_rounded,
                  size: 18,
                  color: AppTokens.accentColor(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTokens.primaryTextColor(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('resourcesClearSearchButton'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    foregroundColor: AppTokens.accentColor(context),
                  ),
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
