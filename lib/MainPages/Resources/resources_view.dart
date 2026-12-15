// ignore_for_file: cast_nullable_to_non_nullable

import 'package:flutter/material.dart';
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

class ResourcesView extends StatelessWidget {
  const ResourcesView({super.key});

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(
      context,
    );

    return Scaffold(
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: ResourcesSpotlightTour.isTourActive,
        builder: (context, tourActive, child) => KeyedSubtree(
          key: tourActive ? ResourcesSpotlightTour.contributeFabKey : null,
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
                onPressed: () => context.read<AppCubit>().backPressed(),
              ),
              centerTitle: true,
              title: const ResourcesSearchTitle(
                key: Key('resourcesSearchTitle'),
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
                  child: const AppBarSearchButton(
                    key: Key('appBarSearchButton'),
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
