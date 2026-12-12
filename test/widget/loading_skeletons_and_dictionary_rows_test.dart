import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/resource_item_placeholder.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/visual_test_helpers.dart';

class _MockAuthRepo extends Mock implements auth.AuthenticationRepository {}

class _MockMessagesRepo extends Mock implements MessagesRepository {}

class _MockSkillRepo extends Mock implements SkillTreeRepository {}

class _MockResourcesRepo extends Mock implements ResourcesRepository {}

class _MockRiderRepo extends Mock implements RiderProfileRepository {}

class _MockHorseRepo extends Mock implements HorseProfileRepository {}

class _DelayedDictionaryStore extends InMemoryDictionaryStore {
  _DelayedDictionaryStore(this._completer);
  final Completer<List<DictionaryEntry>> _completer;

  @override
  Future<List<DictionaryEntry>> loadPublishedEntries() => _completer.future;
}

class _NullTotwRepo extends TermOfTheWeekRepository {
  const _NullTotwRepo();
  @override
  Future<TermOfTheWeekEdition?> fetchCurrent() async => null;
}

void main() {
  setUpAll(() async {
    await loadPortableTestFonts();
  });

  late _MockAuthRepo authRepo;
  late _MockMessagesRepo messagesRepo;
  late _MockSkillRepo skillRepo;
  late _MockResourcesRepo resourcesRepo;
  late _MockRiderRepo riderRepo;
  late _MockHorseRepo horseRepo;
  late AppCubit appCubit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();

    authRepo = _MockAuthRepo();
    messagesRepo = _MockMessagesRepo();
    skillRepo = _MockSkillRepo();
    resourcesRepo = _MockResourcesRepo();
    riderRepo = _MockRiderRepo();
    horseRepo = _MockHorseRepo();

    when(() => authRepo.currentUser).thenReturn(auth.User.empty);
    when(() => authRepo.user).thenAnswer((_) => Stream<auth.User?>.value(null));
    when(() => skillRepo.getSkills()).thenAnswer((_) => Stream.value(const []));
    when(
      () => resourcesRepo.getResources(),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => resourcesRepo.getResourceById(any()),
    ).thenAnswer((_) => Completer<Resource?>().future);

    appCubit = AppCubit(
      messagesRepository: messagesRepo,
      skillTreeRepository: skillRepo,
      resourcesRepository: resourcesRepo,
      horseProfileRepository: horseRepo,
      riderProfileRepository: riderRepo,
      authenticationRepository: authRepo,
    );
  });

  tearDown(() async {
    await appCubit.close();
  });

  testWidgets(
    'Resources list and detail loading states show shimmering skeletons '
    'instead of spinners and respect reduced motion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: appCubit,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: mainThemeLight,
            home: const RepaintBoundary(
              key: ValueKey('resSkelShot'),
              child: Scaffold(body: ResourcesListView()),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ShimmerSkeletonScope), findsOneWidget);
      expect(find.byType(ResourceItemPlaceholder), findsNWidgets(3));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resSkelShot')),
        'resources_skeleton_light_390x844.png',
      );

      // Resource detail loading shows shimmering skeleton (no spinner).
      await tester.pumpWidget(
        RepositoryProvider<ResourcesRepository>.value(
          value: resourcesRepo,
          child: BlocProvider<AppCubit>.value(
            value: appCubit,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: mainThemeDark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: const ResourceCommentPage(id: 'pending-res'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('LoadingPage')), findsOneWidget);
      expect(find.byType(ShimmerSkeletonScope), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'Dictionary shows shimmering skeleton while loading, then renders open '
    'words directly on the background without per-word cards',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final completer = Completer<List<DictionaryEntry>>();
      final repo = DictionaryRepository(
        store: _DelayedDictionaryStore(completer),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => DictionaryPage(
              repository: repo,
              termOfTheWeekRepository: const _NullTotwRepo(),
            ),
          ),
          GoRoute(
            path: '/Dictionary/:slug',
            builder: (_, state) =>
                Scaffold(body: Text('Slug:${state.pathParameters['slug']}')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: appCubit,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: mainThemeLight,
            routerConfig: router,
            builder: (context, child) => RepaintBoundary(
              key: const ValueKey('dictShot'),
              child: child,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // While loading: shimmering skeleton, zero spinner.
      expect(find.byType(ShimmerSkeletonScope), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('dictShot')),
        'dictionary_skeleton_light_390x844.png',
      );

      // Complete load with sample words.
      completer.complete([
        DictionaryEntry(const {
          'id': 'half-halt',
          'slug': 'half-halt',
          'term': 'Half-Halt',
          'definition': 'A brief rebalancing cue using seat, leg, and rein.',
          'categories': ['Riding'],
          'status': 'published',
        }),
        DictionaryEntry(const {
          'id': 'haunches-in',
          'slug': 'haunches-in',
          'term': 'Haunches-In',
          'definition': 'Hindquarters angled inward along the track.',
          'categories': ['Lateral Work'],
          'status': 'published',
        }),
        DictionaryEntry(const {
          'id': 'loose-rein',
          'slug': 'loose-rein',
          'term': 'Loose Rein',
          'definition': 'Reins held with gentle slack and no bit tension.',
          'categories': ['Handling'],
          'status': 'published',
        }),
      ]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(ShimmerSkeletonScope), findsNothing);
      expect(find.text('Half-Halt'), findsOneWidget);
      expect(find.text('Haunches-In'), findsOneWidget);
      expect(find.text('Loose Rein'), findsOneWidget);
      // Only the top search/header panel uses AppSurfaceCard; individual words
      // render cleanly on the background without per-word cards.
      expect(find.byType(AppSurfaceCard), findsOneWidget);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('dictShot')),
        'dictionary_words_on_bg_light_390x844.png',
      );

      // Tapping an open word row navigates to its definition.
      await tester.tap(find.text('Half-Halt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Slug:half-halt'), findsOneWidget);
    },
  );
}
