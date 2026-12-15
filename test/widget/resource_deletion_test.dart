import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart'
    show User;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resources_list_view.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';

const _owner = User(
  id: 'owner',
  name: 'Alex',
  email: 'owner@example.com',
  isGuest: false,
  emailVerified: true,
);
const _menu = ValueKey('resourceActions_guide');
const _confirm = Key('confirmResourceDelete');

void main() {
  late AppTestHarness harness;
  late AppCubit cubit;
  late Resource guide;
  late Resource other;

  setUpAll(() => registerFallbackValue(Resource()));
  setUp(() async {
    harness = await AppTestHarness.create();
    cubit = harness.cubit;
    guide = Resource(
      id: 'guide',
      name: 'Leading guide',
      authorUid: _owner.id,
      usersWhoRated: [],
      skillTreeIds: ['leading', 'walk', 'leading', ' '],
    );
    other = Resource(
      id: 'other',
      name: 'Another guide',
      skillTreeIds: ['walk'],
    );
    when(() => harness.auth.currentUser).thenReturn(_owner);
    cubit.emit(
      cubit.state.copyWith(
        isGuest: false,
        user: _owner,
        isEdit: true,
        usersProfile: RiderProfile(
          id: _owner.id,
          name: _owner.name,
          email: _owner.email,
          savedResourcesList: ['guide', 'other', 'old-deleted-id'],
        ),
        hasResourceCatalogue: true,
        resources: [guide, other],
        savedResources: [guide, other],
        resource: guide,
      ),
    );
  });
  tearDown(() => harness.close());

  Future<void> showLibrary(
    WidgetTester tester, {
    double scale = 1,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: theme ?? mainThemeDark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(body: ResourcesListView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.byKey(_menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete resource?'), findsOneWidget);
  }

  Future<GoRouter> showDetails(
    WidgetTester tester, {
    bool article = false,
  }) async {
    final router = GoRouter(
      initialLocation: '/Resources/Comments/guide',
      routes: [
        GoRoute(
          name: ResourcesPage.name,
          path: ResourcesPage.path,
          builder: (_, _) => const Scaffold(body: Text('Resource library')),
          routes: [
            GoRoute(
              path: ResourceCommentPage.path,
              builder: (_, state) {
                final id =
                    state.pathParameters[ResourceCommentPage.pathParams]!;
                return article
                    ? ArticleReaderPage(id: id)
                    : ResourceCommentPage(id: id);
              },
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp.router(theme: mainThemeDark, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets(
    'dialog names the item and counts links. Cancel and Back do nothing',
    (tester) async {
      await showLibrary(tester);
      await openDialog(tester);
      expect(find.textContaining('“Leading guide”'), findsOneWidget);
      expect(
        find.textContaining(
          '2 skill links. Skill progress and verifications will stay the same.',
        ),
        findsOneWidget,
      );
      expect(find.text('You can’t undo this.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await openDialog(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(_confirm), findsNothing);
      verifyNever(() => harness.resources.deleteResource(resource: guide));
      expect(cubit.state.resources, [guide, other]);
    },
  );

  testWidgets(
    '2x phone waits for acknowledgement and blocks duplicate taps and Back',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ack = Completer<void>();
      when(
        () => harness.resources.deleteResource(resource: guide),
      ).thenAnswer((_) => ack.future);
      cubit.emit(
        cubit.state.copyWith(
          resourceComments: [
            Comment.fromMap({'date': DateTime.utc(2026), 'id': 'c'}),
          ],
        ),
      );
      await showLibrary(tester, scale: 2);
      await openDialog(tester);
      await tester.tap(find.byKey(_confirm));
      await tester.tap(find.byKey(_confirm));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Deleting…'), findsOneWidget);
      expect(find.text('Resource deleted.'), findsNothing);
      expect(cubit.state.resources, contains(guide));
      await expectLater(cubit.deleteResource(guide), throwsStateError);
      ack.complete();
      await tester.pumpAndSettle();
      verify(() => harness.resources.deleteResource(resource: guide)).called(1);
      expect(find.text('Resource deleted.'), findsOneWidget);
      expect(find.byKey(_menu), findsNothing);
      expect(cubit.state.resource, isNull);
      expect(cubit.state.resourceComments, isEmpty);
      expect(cubit.state.resources, [other]);
      expect(cubit.state.savedResources, [other]);
      cubit.updateResourceSortStatus(ResourcesSortStatus.saved);
      expect(cubit.sortResources(cubit.state.resources), [other]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Saved ignores stale items and removes the last visible link', (
    tester,
  ) async {
    cubit.emit(
      cubit.state.copyWith(
        resourcesSortStatus: ResourcesSortStatus.saved,
        resources: [guide],
        savedResources: [guide, other],
      ),
    );
    when(
      () => harness.resources.deleteResource(resource: guide),
    ).thenAnswer((_) async {});
    await showLibrary(tester);
    expect(find.text('Another guide'), findsNothing);
    await openDialog(tester);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.text('No saved resources yet'), findsOneWidget);
    expect(find.text('Resource deleted.'), findsOneWidget);
  });

  test('a late rating explains a deletion without claiming success', () async {
    when(
      () => harness.resources.updateResource(resource: any(named: 'resource')),
    ).thenThrow(
      const RepositoryException(
        kind: RepositoryFailureKind.notFound,
        message: 'Missing document',
      ),
    );
    await cubit.reccomendResource(resource: guide);
    expect(cubit.state.isError, isTrue);
    expect(cubit.state.isMessage, isFalse);
    expect(cubit.state.errorMessage, 'This resource is no longer available.');
  });

  testWidgets(
    'a failed write shows a safe retry and preserves the other selection',
    (tester) async {
      var attempts = 0;
      when(() => harness.resources.deleteResource(resource: guide)).thenAnswer((
        _,
      ) async {
        if (++attempts == 1) {
          throw const RepositoryException(
            kind: RepositoryFailureKind.unavailable,
            message: 'internal details',
          );
        }
      });
      final comment = Comment.fromMap({
        'date': DateTime.utc(2026),
        'id': 'other-comment',
      });
      cubit.emit(
        cubit.state.copyWith(resource: other, resourceComments: [comment]),
      );
      await showLibrary(tester);
      await openDialog(tester);
      await tester.tap(find.byKey(_confirm));
      await tester.pumpAndSettle();
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(find.textContaining('internal details'), findsNothing);
      expect(find.text('Resource deleted.'), findsNothing);
      expect(cubit.state.resources, [guide, other]);
      await tester.tap(find.byKey(_confirm));
      await tester.pumpAndSettle();
      expect(find.text('Resource deleted.'), findsOneWidget);
      expect(cubit.state.resource, other);
      expect(cubit.state.resourceComments, [comment]);
    },
  );

  testWidgets(
    'switching accounts cannot confirm the previous account’s dialog',
    (tester) async {
      await showLibrary(tester);
      await openDialog(tester);
      cubit.emit(
        cubit.state.copyWith(
          user: _owner.copyWith(id: 'different', isAdmin: true),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(_confirm));
      await tester.pumpAndSettle();
      verifyNever(() => harness.resources.deleteResource(resource: guide));
      expect(find.text('Resource deleted.'), findsNothing);
    },
  );

  testWidgets('an unauthorized user cannot delete by menu or cubit', (
    tester,
  ) async {
    final outsider = _owner.copyWith(
      id: 'outsider',
      email: 'other@example.com',
      isModerator: true,
    );
    when(() => harness.auth.currentUser).thenReturn(outsider);
    cubit.emit(cubit.state.copyWith(user: outsider));
    await showLibrary(tester);
    await tester.tap(find.byKey(_menu));
    await tester.pumpAndSettle();
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Edit Resource'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    cubit.emit(cubit.state.copyWith(isGuest: true));
    await tester.pumpAndSettle();
    expect(find.byKey(_menu), findsNothing);
    cubit.emit(cubit.state.copyWith(isGuest: false));
    await expectLater(
      cubit.deleteResource(guide),
      throwsA(isA<RepositoryException>()),
    );
    verifyNever(() => harness.resources.deleteResource(resource: guide));
  });

  testWidgets(
    'expanded cards keep a single overflow menu and high-contrast Delete',
    (tester) async {
      await showLibrary(tester, theme: mainThemeDark);
      await tester.tap(find.byKey(const Key('resourceDetailsToggle_guide')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('resourceActions_guide')),
          matching: find.byIcon(Icons.more_vert),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.more_vert), findsNWidgets(2));
      await tester.tap(find.byKey(_menu));
      await tester.pumpAndSettle();
      expect(find.text('Edit Resource'), findsOneWidget);
      expect(find.text('Report'), findsOneWidget);
      final darkDelete = tester.widget<Text>(find.text('Delete'));
      expect(darkDelete.style?.color, AppTokens.destructiveTextDark);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await showLibrary(tester, theme: mainThemeLight);
      await tester.tap(find.byKey(_menu));
      await tester.pumpAndSettle();
      final lightDelete = tester.widget<Text>(find.text('Delete'));
      expect(lightDelete.style?.color, AppTokens.destructiveTextLight);
    },
  );

  test(
    'delete honors verified claims, owner UID and legacy email fallback',
    () {
      expect(cubit.canDeleteResource(guide), isTrue);
      expect(
        cubit.canDeleteResource(
          Resource(id: 'legacy', authorId: 'OWNER@example.com'),
        ),
        isTrue,
      );
      expect(
        cubit.canDeleteResource(
          Resource(id: 'legacy', lastEditBy: _owner.email),
        ),
        isTrue,
      );
      expect(
        cubit.canDeleteResource(
          Resource(id: 'taken', authorUid: 'someone', authorId: _owner.email),
        ),
        isFalse,
      );
      for (final account in [
        _owner.copyWith(id: 'editor', isEditor: true),
        _owner.copyWith(id: 'admin', isAdmin: true),
      ]) {
        cubit.emit(cubit.state.copyWith(user: account));
        expect(cubit.canDeleteResource(guide), isTrue);
        expect(cubit.canDeleteResource(Resource()), isFalse);
        cubit.emit(
          cubit.state.copyWith(user: account.copyWith(emailVerified: false)),
        );
        expect(cubit.canDeleteResource(guide), isFalse);
      }
      cubit.emit(cubit.state.copyWith(user: _owner, isGuest: true));
      expect(cubit.canDeleteResource(guide), isFalse);
    },
  );

  for (final article in [false, true]) {
    testWidgets(
      '${article ? "Article" : "Comments"} survives an early delete snapshot',
      (tester) async {
        if (article) {
          guide = Resource(
            id: 'guide',
            type: ResourceType.article,
            authorUid: _owner.id,
            content: r'[{"insert":"Hello\n"}]',
            name: 'Leading guide',
          );
          cubit.emit(
            cubit.state.copyWith(resource: guide, resources: [guide, other]),
          );
        }
        final stream = StreamController<List<Resource>>();
        addTearDown(stream.close);
        when(harness.resources.getResources).thenAnswer((_) => stream.stream);
        cubit.loadResourcesIfNeeded();
        final ack = Completer<void>();
        when(
          () => harness.resources.deleteResource(resource: guide),
        ).thenAnswer((_) => ack.future);
        final router = await showDetails(tester, article: article);
        await openDialog(tester);
        await tester.tap(find.byKey(_confirm));
        stream.add([other]);
        await tester.pumpAndSettle();
        expect(cubit.state.resource, isNull);
        expect(cubit.state.savedResources, [other]);
        expect(find.text('Resource deleted.'), findsNothing);
        ack.complete();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, ResourcesPage.path);
        expect(cubit.state.pageStatus, AppPageStatus.resourceList);
        expect(find.text('Resource library'), findsOneWidget);
        expect(find.text('Resource deleted.'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'a resource removed remotely has an exit instead of a loading loop',
    (tester) async {
      final stream = StreamController<List<Resource>>();
      addTearDown(stream.close);
      when(harness.resources.getResources).thenAnswer((_) => stream.stream);
      cubit.loadResourcesIfNeeded();
      await showDetails(tester);
      stream.add([]);
      await tester.pumpAndSettle();
      expect(
        find.text('This resource is no longer available.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('LoadingPage')), findsNothing);
      expect(cubit.state.resource, isNull);
      expect(cubit.state.savedResources, isEmpty);
      await tester.tap(find.text('Back to Resources'));
      await tester.pumpAndSettle();
      expect(find.text('Resource library'), findsOneWidget);
    },
  );
}
