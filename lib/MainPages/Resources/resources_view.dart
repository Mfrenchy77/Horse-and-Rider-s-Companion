// ignore_for_file: cast_nullable_to_non_nullable

import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/resources_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_floating_action_button.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view_v2.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourcesView extends StatelessWidget {
  const ResourcesView({super.key});

  @override
  Widget build(BuildContext context) {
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
      body: const SizedBox.expand(
        child: AppScaffoldBackdrop(
          child: ResourcesListViewV2(key: Key('resourcesListViewV2')),
        ),
      ),
    );
  }
}
