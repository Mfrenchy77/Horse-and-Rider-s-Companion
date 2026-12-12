// ignore_for_file: cast_nullable_to_non_nullable

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/app_bar_search_button.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_floating_action_button.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view_v2.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_overflow_menu.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_search_title.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourcesView extends StatelessWidget {
  const ResourcesView({super.key});

  /// Local comparison toggle between Open Journal V2 (`false`, default) and
  /// the original Classic V1 (`true`) Resources list view.
  static final ValueNotifier<bool> useClassicV1 = ValueNotifier<bool>(false);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: useClassicV1,
      builder: (context, isClassicV1, _) {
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
          appBar: isClassicV1
              ? ThemedAppBar(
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
                )
              : null,
          body: SizedBox.expand(
            child: AppScaffoldBackdrop(
              child: isClassicV1
                  ? const ResourcesListView(key: Key('resourcesListView'))
                  : const ResourcesListViewV2(key: Key('resourcesListViewV2')),
            ),
          ),
        );
      },
    );
  }
}
