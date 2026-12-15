import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/View/app.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('AppView builds with router and shows home', (tester) async {
    // Prepare shared preferences for SettingsService
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();

    final controller = SettingsController(SettingsService());
    addTearDown(controller.dispose);
    await controller.loadSettings();

    final router = GoRouter(
      routes: <RouteBase>[
        GoRoute(path: '/', builder: (context, state) => const Text('Home!')),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      AppView(settingsController: controller, router: router),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home!'), findsOneWidget);

    for (final (device, expected) in [(1.2, 1.2), (1.5, 1.5), (2.0, 1.5)]) {
      tester.platformDispatcher.textScaleFactorTestValue = device;
      await tester.pumpAndSettle();
      final home = tester.element(find.text('Home!'));
      expect(
        MediaQuery.textScalerOf(home).scale(16),
        closeTo(16 * expected, 0.01),
      );
    }
  });
}
