import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/CommonWidgets/resource_item_placeholder.dart';
import 'package:horseandriderscompanion/CommonWidgets/shell_page_toolbar.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/resources_sort_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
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
  final ScrollController _scrollController = ScrollController();
  double? _preSearchScrollOffset;
  final Object _headerSlotToken = Object();
  ShellTopBarController? _shellController;
  final Set<GlobalKey> _desktopClaimedTourKeys = <GlobalKey>{};
  bool _tourRetryScheduled = false;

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
    _scrollController.dispose();
    super.dispose();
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

  String _sortLabel(ResourcesSortStatus status) => switch (status) {
    ResourcesSortStatus.oldest => 'Oldest',
    ResourcesSortStatus.mostRecommended => 'Most Recommended',
    ResourcesSortStatus.leastRecommended => 'Least Recommended',
    ResourcesSortStatus.recent => 'Most Recent',
    ResourcesSortStatus.saved => 'Saved',
  };

  double _measureTextWidth(
    BuildContext context,
    String text,
    TextStyle? style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  void _syncDesktopHeaderSlot(
    BuildContext context, {
    required AppState state,
    required AppCubit cubit,
  }) {
    final controller = _shellController;
    if (controller == null) return;

    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final bodyStyle = theme.textTheme.bodyMedium;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final sortText = _sortLabel(state.resourcesSortStatus);
    final sortTextWidth = _measureTextWidth(context, sortText, labelStyle);
    final sortPillWidth = sortTextWidth + 59;

    final searchPromptWidth =
        _measureTextWidth(context, 'Search resources…', bodyStyle) + 52;
    final searchPillWidth = searchPromptWidth.clamp(168.0, 224.0);

    final preferredWidth = searchPillWidth + 6 + sortPillWidth + 6 + 48;
    const compactWidth = 48.0 + 6.0 + 48.0 + 6.0 + 48.0;

    controller.registerHeaderSlot(
      _headerSlotToken,
      ShellHeaderSlotConfig(
        preferredWidth: preferredWidth,
        compactWidth: compactWidth,
        expandedSearchActive: state.isSearch,
        semanticHeading: 'Resources',
        revisionKey: (
          state.isSearch,
          state.resourcesSortStatus,
          state.isGuest,
          state.usersProfile?.id,
          textScale,
        ),
        builder: (headerContext, mode, colors) =>
            _buildDesktopHeaderControls(
              headerContext,
              state: state,
              cubit: cubit,
              mode: mode,
              colors: colors,
              sortPillWidth: sortPillWidth,
              searchPillWidth: searchPillWidth,
            ),
        expandedStripBuilder: (headerContext, colors) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ResourcesSearchTitle(
              key: const Key('resourcesSearchTitle'),
              showWordmarkWhenClosed: false,
              onEscapeClosed: _restoreSearchOpenerFocus,
              chromeColors: colors,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopHeaderControls(
    BuildContext context, {
    required AppState state,
    required AppCubit cubit,
    required ShellHeaderLayoutMode mode,
    required ShellHeaderChromeColors colors,
    required double sortPillWidth,
    required double searchPillWidth,
  }) {
    Widget buildSortControl({required bool compact}) {
      final sortLabel = _sortLabel(state.resourcesSortStatus);
      final isNonDefault =
          state.resourcesSortStatus != ResourcesSortStatus.recent;

      return ValueListenableBuilder<bool>(
        valueListenable: ResourcesSpotlightTour.isTourActive,
        builder: (context, tourActive, child) => KeyedSubtree(
          key: _claimDesktopTourKey(
            ResourcesSpotlightTour.sortControlKey,
            active: tourActive,
          ),
          child: child!,
        ),
        child: ShellChromePillButton(
          key: const Key('resourcesSortControl'),
          colors: colors,
          semanticLabel: 'Sort resources, currently $sortLabel',
          tooltip: 'Sort resources ($sortLabel)',
          horizontalPadding: compact ? 10 : 8,
          onPressed: () => showAppGlassDialog<void>(
            context: context,
            builder: (context) =>
                const ResourcesSortDialog(key: Key('resources_sort_dialog')),
          ),
          child: compact
              ? Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(Icons.sort_rounded, size: 20, color: colors.accent),
                    if (isNonDefault)
                      Positioned(
                        top: -2,
                        right: -3,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sort_rounded, size: 18, color: colors.accent),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        sortLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: colors.foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                  ],
                ),
        ),
      );
    }

    Widget buildOverflowControl() {
      return ValueListenableBuilder<bool>(
        valueListenable: ResourcesSpotlightTour.isTourActive,
        builder: (context, tourActive, child) => KeyedSubtree(
          key: _claimDesktopTourKey(
            ResourcesSpotlightTour.overflowMenuKey,
            active: tourActive,
          ),
          child: child!,
        ),
        child: ResourcesOverflowMenu(
          key: const Key('resourcesOverflowMenu'),
          iconColor: colors.foreground,
        ),
      );
    }

    Widget buildSearchOpener({required bool compact}) {
      final searchIcon = ValueListenableBuilder<bool>(
        valueListenable: ResourcesSpotlightTour.isTourActive,
        builder: (context, tourActive, child) => KeyedSubtree(
          key: _claimDesktopTourKey(
            ResourcesSpotlightTour.searchButtonKey,
            active: tourActive,
          ),
          child: child!,
        ),
        child: Icon(Icons.search_rounded, size: 20, color: colors.accent),
      );

      return ShellChromePillButton(
        key: const Key('appBarSearchButton'),
        focusNode: _searchOpenerFocusNode,
        colors: colors,
        semanticLabel: 'Search Resources',
        tooltip: 'Search Resources',
        horizontalPadding: 10,
        onPressed: cubit.search,
        child: compact
            ? searchIcon
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  searchIcon,
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Search resources…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ),
                ],
              ),
      );
    }

    final controls = LayoutBuilder(
      builder: (layoutContext, constraints) {
        final maxW = constraints.maxWidth;
        final liveTheme = Theme.of(layoutContext);
        final liveLabelStyle = liveTheme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        );
        final liveSortText = _sortLabel(state.resourcesSortStatus);
        final liveSortPillWidth =
            _measureTextWidth(layoutContext, liveSortText, liveLabelStyle) + 59;
        final liveSearchPillWidth =
            (_measureTextWidth(
                      layoutContext,
                      'Search resources…',
                      liveTheme.textTheme.bodyMedium,
                    ) +
                    52)
                .clamp(168.0, 224.0);
        final isInlineSearch =
            state.isSearch && mode != ShellHeaderLayoutMode.compactWithStrip;
        final isCompactRow = mode != ShellHeaderLayoutMode.preferred;

        if (isInlineSearch) {
          final showFullSortInSearch =
              maxW >= 240 + 8 + liveSortPillWidth + 8 + 48;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: (maxW - 108.0).clamp(100.0, 220.0),
                    maxWidth: 420,
                  ),
                  child: ResourcesSearchTitle(
                    key: const Key('resourcesSearchTitle'),
                    showWordmarkWhenClosed: false,
                    onEscapeClosed: _restoreSearchOpenerFocus,
                    chromeColors: colors,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              buildSortControl(compact: !showFullSortInSearch),
              const SizedBox(width: 4),
              buildOverflowControl(),
            ],
          );
        }

        // Closed search OR continuation-strip mode (where the strip below
        // holds ResourcesSearchTitle): keep Row 1 balanced and overflow-free.
        final useCompactSearch =
            isCompactRow || maxW < (liveSearchPillWidth + 6 + 48 + 6 + 48);
        final useCompactSort =
            isCompactRow ||
            maxW <
                ((useCompactSearch ? 48 : liveSearchPillWidth) +
                    6 +
                    liveSortPillWidth +
                    6 +
                    48);

        return ShellHeaderActionGroup(
          spacing: 6,
          children: [
            if (!state.isSearch)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: useCompactSearch ? 48 : liveSearchPillWidth,
                ),
                child: buildSearchOpener(compact: useCompactSearch),
              ),
            buildSortControl(compact: useCompactSort),
            buildOverflowControl(),
          ],
        );
      },
    );

    return KeyedSubtree(
      key: _claimDesktopTourKey(
        GuestSpotlightTour.resourcesHeaderKey,
        active: true,
      ),
      child: controls,
    );
  }

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(
      context,
    );
    return BlocListener<AppCubit, AppState>(
      listenWhen: (previous, current) =>
          previous.resourceSearchQuery != current.resourceSearchQuery,
      listener: (context, state) {
        final hasQuery = state.resourceSearchQuery.trim().isNotEmpty;
        if (hasQuery && _preSearchScrollOffset == null) {
          if (_scrollController.hasClients) {
            _preSearchScrollOffset = _scrollController.position.pixels;
            if (_preSearchScrollOffset! > 0) {
              _scrollController.jumpTo(0);
            }
          }
        } else if (!hasQuery && _preSearchScrollOffset != null) {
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
            _syncDesktopHeaderSlot(context, state: state, cubit: cubit);
          }

          final isSavedView =
              state.resourcesSortStatus == ResourcesSortStatus.saved;
          // Saved and search filter the live catalogue directly.
          final sortedItems = cubit.sortResources(state.resources);
          final activeQuery = state.resourceSearchQuery.trim();
          final hasActiveQuery = activeQuery.isNotEmpty;
          final items = cubit.filterResourcesByQuery(sortedItems, activeQuery);
          final isDark = Theme.of(context).brightness == Brightness.dark;

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isWide = width >= 840;
            final hPad = isWide
                ? (width * 0.035).clamp(24.0, 56.0)
                : 16.0;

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
                          '${_sortLabel(state.resourcesSortStatus)}',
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
                                        _sortLabel(state.resourcesSortStatus),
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
                                  'Try a different keyword, clear your search, '
                                  'or look up “$activeQuery” in the '
                                  'Dictionary.',
                            ),
                            const SizedBox(height: AppTokens.spaceMd),
                            Wrap(
                              spacing: AppTokens.spaceSm,
                              runSpacing: AppTokens.spaceSm,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () {
                                    final encoded = Uri.encodeQueryComponent(
                                      activeQuery,
                                    );
                                    context.push('/Dictionary?q=$encoded');
                                  },
                                  icon: const Icon(
                                    Icons.menu_book_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Search Dictionary'),
                                ),
                                FilledButton.icon(
                                  onPressed: cubit.clearResourceSearch,
                                  icon: const Icon(Icons.clear, size: 18),
                                  label: const Text('Clear search'),
                                ),
                              ],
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
            } else if (isSavedView) {
              slivers.add(
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, index) => ResourcesItem(
                    key: ValueKey(items[index].id ?? index),
                    resource: items[index],
                    isResourceList: true,
                    fullBleed: true,
                    bandColor: index.isEven ? bandA : bandB,
                    horizontalPadding: hPad,
                  ),
                ),
              );
            } else {
              final lead = items.first;
              final continuing = items.skip(1).toList();
              slivers.add(
                SliverToBoxAdapter(
                  child: ResourcesItem(
                    key: ValueKey(lead.id ?? 0),
                    resource: lead,
                    isResourceList: true,
                    fullBleed: true,
                    isOpening: true,
                    bandGradient: openingGradient,
                    horizontalPadding: hPad,
                  ),
                ),
              );
              if (continuing.isNotEmpty) {
                slivers.add(
                  SliverList.builder(
                    itemCount: continuing.length,
                    itemBuilder: (_, index) => ResourcesItem(
                      key: ValueKey(continuing[index].id ?? (index + 1)),
                      resource: continuing[index],
                      isResourceList: true,
                      fullBleed: true,
                      bandColor: index.isEven ? bandA : bandB,
                      horizontalPadding: hPad,
                    ),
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

            // Keep Expanded(scrollView) at the invariant Column slot 1 across
            // < 900px <-> >= 900px resizes so ScrollableState and scroll
            // offset are never reset.
            return Column(
              children: [
                const SizedBox.shrink(),
                Expanded(child: scrollView),
              ],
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
