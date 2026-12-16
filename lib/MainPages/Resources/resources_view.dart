// ignore_for_file: cast_nullable_to_non_nullable

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/app_bar_search_button.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_floating_action_button.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_overflow_menu.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_search_title.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourcesView extends StatefulWidget {
  const ResourcesView({super.key});

  @override
  State<ResourcesView> createState() => _ResourcesViewState();
}

class _ResourcesViewState extends State<ResourcesView> {
  final FocusNode _narrowSearchFocusNode = FocusNode(
    debugLabel: 'narrowResourcesSearchOpener',
  );

  @override
  void dispose() {
    _narrowSearchFocusNode.dispose();
    super.dispose();
  }

  void _restoreNarrowSearchFocus() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && _narrowSearchFocusNode.canRequestFocus) {
        _narrowSearchFocusNode.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(
      context,
    );
    final showAdd = context.select(
      (AppCubit cubit) =>
          !cubit.state.isGuest && cubit.state.usersProfile != null,
    );

    return Scaffold(
      floatingActionButtonLocation:
          const _WorkspaceAlignedEndFloatFabLocation(),
      floatingActionButton: !showAdd
          ? null
          : ValueListenableBuilder<bool>(
              valueListenable: ResourcesSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: tourActive
                    ? ResourcesSpotlightTour.contributeFabKey
                    : null,
                child: child!,
              ),
              child: const ResourcesFloatingActionButton(
                key: Key('resourcesFloatingActionButton'),
              ),
            ),
      appBar: usesTopNavigation
          ? null
          : ThemedAppBar(
              leading: BackButton(
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  fixedSize: const Size(48, 48),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                onPressed: () => context.read<AppCubit>().backPressed(),
              ),
              centerTitle: true,
              title: ResourcesSearchTitle(
                key: const Key('resourcesSearchTitle'),
                onEscapeClosed: _restoreNarrowSearchFocus,
              ),
              actions: [
                ValueListenableBuilder<bool>(
                  valueListenable: ResourcesSpotlightTour.isTourActive,
                  builder: (context, tourActive, child) => KeyedSubtree(
                    key: tourActive
                        ? ResourcesSpotlightTour.searchButtonKey
                        : null,
                    child: child!,
                  ),
                  child: AppBarSearchButton(
                    key: const Key('appBarSearchButton'),
                    focusNode: _narrowSearchFocusNode,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: ResourcesSpotlightTour.isTourActive,
                  builder: (context, tourActive, child) => KeyedSubtree(
                    key: tourActive
                        ? ResourcesSpotlightTour.overflowMenuKey
                        : null,
                    child: child!,
                  ),
                  child: const ResourcesOverflowMenu(
                    key: Key('resourcesOverflowMenu'),
                  ),
                ),
              ],
            ),
      body: const SizedBox.expand(
        child: AppScaffoldBackdrop(
          child: ResourcesListView(key: Key('resourcesListView')),
        ),
      ),
    );
  }
}

/// Aligns the end-float FAB inside the centered desktop workspace (`1600px`
/// max) while matching [FloatingActionButtonLocation.endFloat] below insets.
class _WorkspaceAlignedEndFloatFabLocation
    extends StandardFabLocation
    with FabEndOffsetX, FabFloatOffsetY {
  const _WorkspaceAlignedEndFloatFabLocation();

  @override
  double getOffsetX(
    ScaffoldPrelayoutGeometry scaffoldGeometry,
    double adjustment,
  ) {
    final screenWidth = scaffoldGeometry.scaffoldSize.width;
    final leftSafe = math.max(
      scaffoldGeometry.minInsets.left,
      scaffoldGeometry.minViewPadding.left,
    );
    final rightSafe = math.max(
      scaffoldGeometry.minInsets.right,
      scaffoldGeometry.minViewPadding.right,
    );
    final safeWidth = (screenWidth - leftSafe - rightSafe).clamp(
      0.0,
      double.infinity,
    );
    final safeEndDx = super.getOffsetX(scaffoldGeometry, adjustment);
    final workspaceWidth = AppTokens.desktopWorkspaceWidth(safeWidth);
    if (workspaceWidth >= safeWidth) {
      return safeEndDx;
    }
    final fabWidth = scaffoldGeometry.floatingActionButtonSize.width;
    final inset = (safeWidth - workspaceWidth) / 2;
    if (scaffoldGeometry.textDirection == TextDirection.rtl) {
      final alignedLeftDx = math.max(leftSafe + inset + 24, 24) + adjustment;
      return math.max(alignedLeftDx, safeEndDx);
    }
    final contentRight = screenWidth - rightSafe - inset;
    final alignedRightDx = contentRight - fabWidth - 24 + adjustment;
    return math.min(alignedRightDx, safeEndDx);
  }
}
