import 'dart:ui' as ui;

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/profile_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/viewing_profile_page.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

void main() {
  testWidgets('Only the active profile contributes its actions and drawer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final harness = await AppTestHarness.create();
    addTearDown(harness.close);
    final settings = SettingsController(SettingsService());
    await settings.loadSettings();
    addTearDown(settings.dispose);
    final rider = RiderProfile(
      id: 'rider',
      name: 'Morgan',
      email: 'morgan@example.com',
    );
    final app = harness.cubit;
    app.emit(
      app.state.copyWith(
        isGuest: false,
        status: AppStatus.authenticated,
        hasResourceCatalogue: true,
        pageStatus: AppPageStatus.loaded,
        user: auth.User(
          id: 'rider',
          email: rider.email,
          name: rider.name,
          isGuest: false,
          emailVerified: true,
        ),
        usersProfile: rider,
      ),
    );
    final router = Routes().router(settingsContoller: settings, appCubit: app);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      SettingsControllerScope(
        controller: settings,
        child: BlocProvider.value(
          value: app,
          child: MaterialApp.router(theme: mainThemeDark, routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final top = find.byType(DesktopTopNavigationBar);
    final drawer = find.byKey(const Key('desktopTopNavDrawerButton'));
    final back = find.byKey(const Key('desktopTopNavBackButton'));
    final search = find.byKey(const Key('RiderSearchButton'));
    final menu = find.byKey(const Key('RiderProfileOverFlowMenu'));
    expect(find.byType(ThemedAppBar), findsNothing);
    expect(find.descendant(of: top, matching: search), findsOneWidget);
    final searchAction = tester.getSemantics(
      find.bySemanticsLabel('Search profiles'),
    );
    expect(
      searchAction.getSemanticsData().hasAction(ui.SemanticsAction.tap),
      isTrue,
    );
    expect(find.descendant(of: top, matching: menu), findsOneWidget);
    expect(back, findsNothing);
    await tester.tap(drawer);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.tap(find.byTooltip('Close drawer'));
    await tester.pumpAndSettle();
    // Switching destinations should dismiss transient UI while preserving
    // the Rider page itself.
    await tester.tap(drawer);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('desktopNavDestination_2')));
    await tester.pumpAndSettle();
    expect(drawer, findsNothing);
    await tester.tap(find.byKey(const Key('desktopNavDestination_0')));
    await tester.pumpAndSettle();
    expect(drawer, findsOneWidget);
    expect(find.byType(Drawer), findsNothing);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.byKey(const Key('overflowAdministrationItem')), findsNothing);
    ProfileSpotlightTour.riderHooks!.closeOverflowMenu();
    await tester.pumpAndSettle();
    expect(find.text('Edit Profile'), findsNothing);

    final other = RiderProfile(
      id: 'another',
      name: 'Another rider',
      email: 'another@example.com',
    );
    app.emit(app.state.copyWith(viewingProfile: other));
    router.goNamed(
      ViewingProfilePage.name,
      pathParameters: {ViewingProfilePage.pathParams: other.email},
    );
    await tester.pumpAndSettle();
    expect(find.byType(ThemedAppBar), findsNothing);
    expect(find.descendant(of: top, matching: search), findsOneWidget);
    expect(menu, findsNothing);
    expect(drawer, findsNothing);
    ProfileSpotlightTour.riderHooks!.openOverflowMenu();
    await tester.pumpAndSettle();
    expect(find.text('Edit Profile'), findsNothing);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(drawer, findsOneWidget);
    expect(menu, findsOneWidget);

    final horse = HorseProfile(
      id: 'atlas',
      name: 'Atlas',
      currentOwnerId: rider.email,
      currentOwnerName: rider.name,
    );
    app.emit(app.state.copyWith(horseProfile: horse));
    router.go('/Horse_Profile/atlas');
    await tester.pumpAndSettle();
    expect(find.byType(ThemedAppBar), findsNothing);
    expect(find.byKey(const Key('HorseSearchButton')), findsOneWidget);
    expect(find.byKey(const Key('HorseProfileOverFlowMenu')), findsOneWidget);
    expect(menu, findsNothing);
    expect(drawer, findsNothing);
    await tester.tap(back);
    await tester.pumpAndSettle();

    ProfileSpotlightTour.isTourActive.value = true;
    addTearDown(() => ProfileSpotlightTour.isTourActive.value = false);
    await tester.pumpAndSettle();
    final anchor = find.byKey(ProfileSpotlightTour.riderSearchButtonKey);
    expect(find.descendant(of: top, matching: anchor), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(top, findsNothing);
    expect(anchor, findsOneWidget);
    expect(find.byKey(const Key('HamburgerIcon')), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ThemedAppBar), matching: menu),
      findsOneWidget,
    );
    tester.view.physicalSize = const Size(900, 844);
    await tester.pumpAndSettle();
    expect(drawer, findsOneWidget);
    expect(find.descendant(of: top, matching: menu), findsOneWidget);
    expect(find.descendant(of: top, matching: anchor), findsOneWidget);
    ProfileSpotlightTour.riderHooks!.openOverflowMenu();
    await tester.pumpAndSettle();
    expect(
      find.byKey(ProfileSpotlightTour.editProfileMenuItemKey),
      findsOneWidget,
    );
    ProfileSpotlightTour.riderHooks!.closeOverflowMenu();
    await tester.pumpAndSettle();
    ProfileSpotlightTour.isTourActive.value = false;
    app.emit(app.state.copyWith(isGuest: true, user: auth.User.empty));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(drawer, findsNothing);
    expect(find.byKey(const Key('GuestTutorialButton')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
