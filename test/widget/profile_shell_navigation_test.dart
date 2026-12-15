import 'dart:async';
import 'dart:ui' as ui;

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/profile_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Logbook/rider_logbook_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/viewing_profile_page.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Settings/settings_view.dart';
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

  testWidgets(
    'Phase 1 closure: desktop Back exposes single label and dismisses '
    'stationary tooltip, Drawer closes across Settings and Log Book returns '
    'to Hamburger, and Settings omits duplicate desktop AppBar',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final semanticsHandle = tester.ensureSemantics();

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
      final horse = HorseProfile(
        id: 'atlas',
        name: 'Atlas',
        currentOwnerId: rider.email,
        currentOwnerName: rider.name,
      );
      final other = RiderProfile(
        id: 'another',
        name: 'Another rider',
        email: 'another@example.com',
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
      final router = Routes().router(
        settingsContoller: settings,
        appCubit: app,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        SettingsControllerScope(
          controller: settings,
          child: BlocProvider.value(
            value: app,
            child: MaterialApp.router(
              theme: mainThemeDark,
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final drawerBtn = find.byKey(const Key('desktopTopNavDrawerButton'));
      final backBtn = find.byKey(const Key('desktopTopNavBackButton'));

      // 1. Drawer -> Settings -> Back closes drawer, removes duplicate AppBar,
      // exposes single 'Back' semantics, and dismisses stationary tooltip.
      await tester.tap(drawerBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/Settings');
      expect(find.byType(ThemedAppBar), findsNothing);
      final settingsHeading = tester.getSemantics(find.text('Settings'));
      expect(settingsHeading.flagsCollection.isHeader, isTrue);

      final backSemantics = tester.getSemantics(backBtn).getSemanticsData();
      expect(backSemantics.label, 'Back');
      expect(backSemantics.tooltip, isEmpty);
      expect(backSemantics.hasAction(ui.SemanticsAction.tap), isTrue);

      // Hover over Back until tooltip appears, then click without moving mouse.
      final backCenter = tester.getCenter(backBtn);
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: backCenter);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Back'), findsOneWidget);
      await mouse.down(backCenter);
      await mouse.up();
      await tester.pump();
      expect(find.text('Back'), findsNothing);
      await mouse.removePointer();
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
      expect(find.byType(Drawer), findsNothing);
      expect(drawerBtn, findsOneWidget);
      expect(backBtn, findsNothing);

      // 2. Drawer -> Top overflow -> Settings -> Back restores Hamburger
      // cleanly.
      await tester.tap(drawerBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      ProfileSpotlightTour.riderHooks!.openOverflowMenu();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/Settings');
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
      expect(find.byType(Drawer), findsNothing);
      expect(drawerBtn, findsOneWidget);
      expect(backBtn, findsNothing);

      // 3. Drawer -> Top overflow -> Log Book (root MaterialPageRoute) -> Back
      // closes drawer and keeps Hamburger rather than Back.
      await tester.tap(drawerBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      ProfileSpotlightTour.riderHooks!.openOverflowMenu();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Book').last);
      await tester.pumpAndSettle();
      expect(find.byType(RiderLogbookPage), findsOneWidget);
      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();

      expect(find.byType(RiderLogbookPage), findsNothing);
      expect(find.byType(Drawer), findsNothing);
      expect(drawerBtn, findsOneWidget);
      expect(backBtn, findsNothing);

      // 4. Drawer -> Viewed Rider & Horse profiles -> Back closes drawer.
      await tester.tap(drawerBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      app.emit(app.state.copyWith(viewingProfile: other));
      router.goNamed(
        ViewingProfilePage.name,
        pathParameters: {ViewingProfilePage.pathParams: other.email},
      );
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(drawerBtn, findsOneWidget);
      expect(backBtn, findsNothing);

      await tester.tap(drawerBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      app.emit(app.state.copyWith(horseProfile: horse));
      router.go('/Horse_Profile/atlas');
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(drawerBtn, findsOneWidget);
      expect(backBtn, findsNothing);

      // 5. Spotlight tour openDrawer and PopupRoute/dialog preservation stay intact.
      ProfileSpotlightTour.riderHooks!.openDrawer();
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(DesktopTopNavigationBar)),
          builder: (_) => const AlertDialog(
            title: Text('Dialog preserves drawer'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(Drawer), findsOneWidget);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(Drawer), findsOneWidget);
      await tester.tap(find.byTooltip('Close drawer'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);

      // 6. Phone viewport preserves Hamburger drawer & Settings ThemedAppBar.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('HamburgerIcon')));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ThemedAppBar),
          matching: find.text('Settings'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(BackButton).first);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.byKey(const Key('HamburgerIcon')), findsOneWidget);

      // 7. Standalone SettingsView outside NavigationView retains ThemedAppBar.
      await tester.pumpWidget(
        SettingsControllerScope(
          controller: settings,
          child: BlocProvider.value(
            value: app,
            child: MaterialApp(
              theme: mainThemeDark,
              home: SettingsView(controller: settings),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ThemedAppBar),
          matching: find.text('Settings'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      semanticsHandle.dispose();
    },
  );
}
