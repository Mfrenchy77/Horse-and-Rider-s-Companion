import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/MainPages/Delete/delete_page.dart';
import 'package:horseandriderscompanion/MainPages/Privacy%20Policy/privacy_policy_page.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      SharedPrefs.PREF_SHOW_ONBOARDING: false,
      SharedPrefs.PREF_IS_FIRST_LAUNCH: false,
    });
    await SharedPrefs().init();
  });

  testWidgets(
    'top-level /PrivacyPolicy and /Delete render cleanly while signed out',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      final settingsController = SettingsController(SettingsService());
      await settingsController.loadSettings();
      addTearDown(settingsController.dispose);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: harness.cubit,
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: harness.cubit,
          child: MaterialApp.router(
            theme: HorseAndRidersTheme().getTheme(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();

      router.go(PrivacyPolicyPage.rootPath);
      await tester.pumpAndSettle();

      expect(find.byType(PrivacyPolicyPage), findsOneWidget);
      expect(
        find.textContaining('FrenchFriedTechnologies'),
        findsAtLeastNWidgets(1),
      );
      expect(find.textContaining('Resend'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Crashlytics'), findsNothing);

      router.go(DeletePage.path);
      await tester.pumpAndSettle();

      expect(find.byType(DeletePage), findsOneWidget);
      expect(
        find.textContaining('Sign in to a registered account'),
        findsOneWidget,
      );
      expect(
        find.textContaining('horseandriderscompanion@gmail.com'),
        findsOneWidget,
      );
    },
  );
}
