import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

  @override
  void dispose() {
    _searchOpenerFocusNode.dispose();
    super.dispose();
  }

  void _restoreSearchOpenerFocus() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchOpenerFocusNode.requestFocus();
      }
    });
  }

  String _sortLabel(ResourcesSortStatus status) => switch (status) {
    ResourcesSortStatus.oldest => 'Oldest',
    ResourcesSortStatus.mostRecommended => 'Most Recommended',
    ResourcesSortStatus.leastRecommended => 'Least Recommended',
    ResourcesSortStatus.recent => 'Most Recent',
    ResourcesSortStatus.saved => 'Saved',
  };

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(
      context,
    );
    return BlocBuilder<AppCubit, AppState>(
      buildWhen: (previous, current) =>
          previous.resourcesSortStatus != current.resourcesSortStatus ||
          previous.usersProfile?.savedResourcesList !=
              current.usersProfile?.savedResourcesList ||
          previous.resources != current.resources ||
          previous.hasResourceCatalogue != current.hasResourceCatalogue ||
          previous.isError != current.isError ||
          previous.isSearch != current.isSearch ||
          previous.resourceSearchQuery != current.resourceSearchQuery,
      builder: (context, state) {
        final cubit = context.read<AppCubit>();
        final isSavedView =
            state.resourcesSortStatus == ResourcesSortStatus.saved;
        // Saved is a filter on the current catalogue, never an old snapshot.
        final items = cubit.sortResources(state.resources);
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

            final sortControl = ValueListenableBuilder<bool>(
              valueListenable: ResourcesSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: tourActive ? ResourcesSpotlightTour.sortControlKey : null,
                child: child!,
              ),
              child: Semantics(
                button: true,
                label: 'Sort resources, currently '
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
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        border: Border.all(
                          color: isDark
                              ? AppTokens.midnightButtonBorder
                              : Theme.of(context).colorScheme.outlineVariant,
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
                                  style: Theme.of(context).textTheme.labelLarge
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
                                color: AppTokens.secondaryTextColor(context),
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

            final Widget desktopSearchControl = state.isSearch
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: ResourcesSearchTitle(
                        key: const Key('resourcesSearchTitle'),
                        showWordmarkWhenClosed: false,
                        onEscapeClosed: _restoreSearchOpenerFocus,
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Semantics(
                        label: 'Search Resources',
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            key: const Key('appBarSearchButton'),
                            focusNode: _searchOpenerFocusNode,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            onTap: cubit.search,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppTokens.midnightButtonFill
                                    : Theme.of(context).colorScheme.surface,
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
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: AppTokens.minTouchTarget,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  child: ExcludeSemantics(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ValueListenableBuilder<bool>(
                                          valueListenable:
                                              ResourcesSpotlightTour
                                                  .isTourActive,
                                          builder:
                                              (context, tourActive, child) =>
                                                  KeyedSubtree(
                                                    key: tourActive
                                                        ? ResourcesSpotlightTour
                                                              .searchButtonKey
                                                        : null,
                                                    child: child!,
                                                  ),
                                          child: SizedBox(
                                            width: 36,
                                            height: 36,
                                            child: Icon(
                                              Icons.search_rounded,
                                              size: 20,
                                              color: AppTokens.accentColor(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'Search resources…',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color: AppTokens
                                                      .secondaryTextColor(
                                                        context,
                                                      ),
                                                ),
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
                      ),
                    ),
                  );

            final overflowMenu = ValueListenableBuilder<bool>(
              valueListenable: ResourcesSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: tourActive ? ResourcesSpotlightTour.overflowMenuKey : null,
                child: child!,
              ),
              child: const ResourcesOverflowMenu(
                key: Key('resourcesOverflowMenu'),
              ),
            );

            final header = usesTopNavigation
                ? ShellPageToolbar(
                    semanticHeading: 'Resources',
                    horizontalPadding: hPad,
                    backgroundColor: isDark
                        ? const Color(0xFF0A1D23)
                        : const Color(0xFFF3EFE4),
                    middle: desktopSearchControl,
                    trailing: [sortControl, overflowMenu],
                    pinnedTrailing: overflowMenu,
                  )
                : ColoredBox(
                    color: isDark
                        ? const Color(0xFF0A1D23)
                        : const Color(0xFFF3EFE4),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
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
                                sortControl,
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
                    key: GuestSpotlightTour.resourcesHeaderKey,
                    child: header,
                  ),
                ),
            ];

            if (isSavedView && items.isEmpty) {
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
                slivers: slivers,
              ),
            );

            return Column(
              children: [
                if (usesTopNavigation)
                  KeyedSubtree(
                    key: GuestSpotlightTour.resourcesHeaderKey,
                    child: header,
                  )
                else
                  const SizedBox.shrink(),
                Expanded(child: scrollView),
              ],
            );
          },
        );
      },
    );
  }
}
