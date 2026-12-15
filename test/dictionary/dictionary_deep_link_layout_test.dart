import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_card.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

void main() {
  testWidgets(
    'Wide Dictionary links use one header and restore browse actions on Back',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final app = await AppTestHarness.create();
      addTearDown(app.close);
      final settings = SettingsController(SettingsService());
      addTearDown(settings.dispose);
      await settings.loadSettings();
      final previousStore = DictionaryRepository.defaultStore;
      DictionaryRepository.invalidateCache();
      DictionaryRepository.defaultStore = InMemoryDictionaryStore(
        publishedEntries: [
          DictionaryEntry({
            'id': 'half-halt',
            'slug': 'half-halt',
            'term': 'Half-Halt',
            'status': 'published',
            'definition': 'A brief request for better balance.',
          }),
        ],
      );
      addTearDown(() {
        DictionaryRepository.defaultStore = previousStore;
        DictionaryRepository.invalidateCache();
      });
      final router = Routes().router(
        settingsContoller: settings,
        appCubit: app.cubit,
      );
      addTearDown(router.dispose);
      router.go('/Dictionary/half-halt');
      await tester.pumpWidget(
        BlocProvider.value(
          value: app.cubit,
          child: MaterialApp.router(
            routerConfig: router,
            theme: mainThemeLight,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final actions = find.descendant(
        of: find.byType(DesktopTopNavigationBar),
        matching: find.byKey(const Key('dictionaryHeaderActions')),
      );
      expect(actions, findsOneWidget);
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(find.byKey(const Key('desktopTopNavBackButton')), findsOneWidget);
      expect(find.byTooltip('Share definition'), findsOneWidget);
      expect(find.byTooltip('My contributions'), findsNothing);
      expect(find.byTooltip('Moderate community'), findsNothing);
      final share = find.descendant(
        of: actions,
        matching: find.byIcon(Icons.share_outlined),
      );
      expect(IconTheme.of(tester.element(share)).color, Colors.white);

      app.cubit.emit(
        app.cubit.state.copyWith(
          isGuest: false,
          user: const auth.User(
            id: 'mod',
            name: 'Jess',
            email: 'mod@example.com',
            isGuest: false,
            emailVerified: true,
            isModerator: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('My contributions'), findsOneWidget);
      expect(find.byTooltip('Moderate community'), findsOneWidget);
      expect(find.byTooltip('Review Dictionary'), findsNothing);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(actions, findsNothing);
      expect(find.byType(ThemedAppBar), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byTooltip('Share definition'), findsOneWidget);
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        DictionaryPage.path,
      );
      expect(actions, findsOneWidget);
      expect(find.byTooltip('Share definition'), findsNothing);
      expect(find.byTooltip('Suggest a new term'), findsOneWidget);
      expect(find.byTooltip('Moderate community'), findsOneWidget);
      app.cubit.emit(
        app.cubit.state.copyWith(
          user: app.cubit.state.user.copyWith(isAdmin: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Review Dictionary'), findsOneWidget);
      router.go('/Dictionary/half-halt');
      await tester.pumpAndSettle();
      final more = find.descendant(
        of: actions,
        matching: find.byTooltip('More actions'),
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('Review Dictionary'), findsOneWidget);
      expect(find.text('Moderate community'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Review Dictionary'), findsNothing);
      expect(find.byTooltip('Share definition'), findsOneWidget);
    },
  );

  for (final slug in ['pace', 'half-halt']) {
    testWidgets('cold /Dictionary/$slug with a late weekly edition', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = await AppTestHarness.create();
      addTearDown(app.close);
      final weekly = Completer<TermOfTheWeekEdition?>();
      final repo = DictionaryRepository(
        store: InMemoryDictionaryStore(
          publishedEntries: [
            for (final (id, name) in const [
              ('pace-speed', 'Pace (Speed)'),
              ('pace-gait', 'Pace (Gait)'),
              ('half-halt', 'Half Halt'),
            ])
              DictionaryEntry({
                'id': id,
                'slug': id,
                'term': name,
                'status': 'published',
                'definition': 'Definition for $id.',
              }),
          ],
        ),
      );
      final router = GoRouter(
        initialLocation: '/Dictionary/$slug',
        routes: [
          GoRoute(
            path: DictionaryPage.path,
            builder: (_, _) => DictionaryPage(
              repository: repo,
              termOfTheWeekRepository: TermOfTheWeekRepository(
                loader: () => weekly.future,
              ),
            ),
            routes: [
              GoRoute(
                path: ':termSlug',
                builder: (_, state) => DictionaryPage(
                  repository: repo,
                  slug: state.pathParameters['termSlug'],
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        BlocProvider.value(
          value: app.cubit,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryHeroHeader')), findsOneWidget);
      expect(
        find.byType(DictionaryPage, skipOffstage: false),
        findsNWidgets(2),
      );

      // The hidden browse page receives a valid edition after the detail opens.
      weekly.complete(
        const TermOfTheWeekEdition(
          editionId: 'weekly',
          slug: 'rhythm',
          term: 'Rhythm',
          definition: 'The pattern of footfalls.',
          noticeThis: 'Do the steps stay even?',
          canonicalPath: '/Dictionary/rhythm',
          shareCaption: 'Rhythm',
          altText: 'Rhythm',
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TermOfTheWeekCard, skipOffstage: false), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(TermOfTheWeekCard),
          matching: find.byType(SelectionArea),
        ),
        findsOneWidget,
      );
      expect(find.text('Rhythm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
