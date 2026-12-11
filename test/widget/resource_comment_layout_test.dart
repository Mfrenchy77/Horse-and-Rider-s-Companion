import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_photo.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/comment_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_comment_llist.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/scroll_button.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../support/app_test_harness.dart';

void main() {
  late AppTestHarness harness;
  final rider = RiderProfile(id: 'r', name: 'Rider', email: 'r@example.com');

  Comment comment(String id, {String? parent}) => Comment(
    id: id,
    user: BaseListItem(id: 'author@example.com', name: 'Author'),
    date: DateTime.utc(2025),
    rating: 0,
    comment: 'Comment $id',
    parentId: parent,
    editedDate: null,
    resourceId: 'resource',
    usersWhoRated: const [],
  );

  setUpAll(() => registerFallbackValue(Resource(id: 'fallback')));

  setUp(() async {
    harness = await AppTestHarness.create();
  });
  tearDown(() => harness.close());

  Resource resource(List<Comment> comments) => Resource(
    id: 'resource',
    name: 'Comment layout test',
    rating: 0,
    comments: comments,
  );

  Future<void> pumpPage(
    WidgetTester tester,
    Resource value, {
    bool focusComments = false,
  }) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        resource: value,
        resources: [value],
        resourceComments: value.comments,
        usersProfile: rider,
      ),
    );
    await tester.pumpWidget(
      RepositoryProvider<ResourcesRepository>.value(
        value: harness.resources,
        child: BlocProvider.value(
          value: harness.cubit,
          child: MaterialApp(
            home: ResourceCommentPage(
              id: 'resource',
              focusComments: focusComments,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder row(String id) => find.byWidgetPredicate(
    (widget) => widget is CommentItem && widget.comment.id == id,
  );

  for (final focus in [false, true]) {
    testWidgets('article top versus discussion focus: $focus', (tester) async {
      final value = Resource(
        id: 'resource',
        name: 'A lesson',
        type: ResourceType.article,
        contentFormat: 'quill_delta_v1',
        content: jsonEncode([
          {'insert': 'Teaching paragraph.\n' * 90},
        ]),
        comments: [comment('c1')],
      );
      await pumpPage(tester, value, focusComments: focus);
      final list = tester.widget<ScrollablePositionedList>(
        find.byType(ScrollablePositionedList),
      );
      final visible = list.itemPositionsNotifier!.itemPositions.value.where(
        (p) => p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1,
      );
      if (focus) {
        expect(visible.any((p) => p.index == 1), isTrue);
      } else {
        expect(
          visible.any((p) => p.index == 0 && p.itemLeadingEdge >= -0.01),
          isTrue,
        );
      }
      expect(find.text('Resource Comment Page'), findsNothing);
      final clip = find.byKey(const Key('resourceDetailViewportClip'));
      expect(clip, findsOneWidget);
      expect(
        tester.getRect(clip).top,
        greaterThan(0),
        reason: 'HTML video content must clip below the AppBar',
      );
    });
  }

  testWidgets('comment count opens comments once and Back returns to list', (
    tester,
  ) async {
    final value = Resource(
      id: 'resource',
      name: 'Article with comments',
      type: ResourceType.article,
    );
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        resource: value,
        resources: [value],
        usersProfile: rider,
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: ResourcesItem(resource: value, isResourceList: true),
          ),
          routes: [
            GoRoute(
              path: ResourceCommentPage.path,
              name: ResourceCommentPage.name,
              builder: (context, state) => ResourceCommentPage(
                id: state.pathParameters[ResourceCommentPage.pathParams]!,
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider.value(
        value: harness.cubit,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final count = find.widgetWithIcon(IconButton, Icons.comment);
    expect(tester.widget<IconButton>(count).onPressed, isNotNull);
    await tester.tap(count);
    await tester.pumpAndSettle();
    expect(find.byType(ResourceCommentPage), findsOneWidget);
    expect(tester.widget<IconButton>(count).onPressed, isNull);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send))
          .onPressed,
      isNotNull,
    );

    await tester.tap(count);
    await tester.tap(count);
    await tester.tap(find.byKey(const Key('ResourceTypeBadge')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithIcon(IconButton, Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byType(ResourceCommentPage), findsNothing);
    expect(find.byType(ResourcesItem), findsOneWidget);
    expect(tester.widget<IconButton>(count).onPressed, isNotNull);
  });

  testWidgets('eleven stored comments render exactly eleven comment rows', (
    tester,
  ) async {
    final comments = [
      comment('a'),
      comment('a1', parent: 'a'),
      comment('a2', parent: 'a'),
      comment('a11', parent: 'a1'),
      comment('b'),
      comment('b1', parent: 'b'),
      comment('b2', parent: 'b'),
      comment('c'),
      comment('c1', parent: 'c'),
      comment('d'),
      comment('d1', parent: 'd'),
    ];
    await pumpPage(tester, resource(comments));

    expect(find.byType(CommentItem), findsNWidgets(11));
    for (final item in comments) {
      expect(row(item.id!), findsOneWidget);
      expect(find.text(item.comment!), findsOneWidget);
    }
    expect(find.widgetWithText(IconButton, '11'), findsNWidgets(2));
    expect(harness.cubit.state.resource!.comments, hasLength(11));
    verifyNever(
      () => harness.resources.createOrUpdateResource(
        resource: any(named: 'resource'),
      ),
    );
  });

  testWidgets('nested replies appear once under their parent thread', (
    tester,
  ) async {
    await pumpPage(
      tester,
      resource([
        comment('parent'),
        comment('reply', parent: 'parent'),
        comment('nested', parent: 'reply'),
        comment('next'),
      ]),
    );

    expect(find.byType(CommentItem), findsNWidgets(4));
    final parent = tester.getTopLeft(find.text('Comment parent'));
    final reply = tester.getTopLeft(find.text('Comment reply'));
    final nested = tester.getTopLeft(find.text('Comment nested'));
    final next = tester.getTopLeft(find.text('Comment next'));
    expect(reply.dy, greaterThan(parent.dy));
    expect(nested.dy, greaterThan(reply.dy));
    expect(next.dy, greaterThan(nested.dy));
    expect(reply.dx, greaterThan(parent.dx));
    expect(nested.dx, greaterThan(reply.dx));

    // Use a scrollable viewport when checking the parent navigation controls.
    tester.view.physicalSize = const Size(1000, 600);
    await tester.pumpAndSettle();
    var navigation = tester.widget<ScrollButton>(find.byType(ScrollButton));
    expect(navigation.isAtFirstParent, isTrue);
    navigation.onScrollDown();
    await tester.pumpAndSettle();
    navigation = tester.widget<ScrollButton>(find.byType(ScrollButton));
    expect(navigation.isAtLastParent, isTrue);
    navigation.onScrollUp();
    await tester.pumpAndSettle();
    expect(find.byType(CommentItem), findsNWidgets(4));
  });

  testWidgets('rating a reply updates its single row and leaves others alone', (
    tester,
  ) async {
    final parent = comment('parent');
    final reply = comment('reply', parent: parent.id);
    final other = comment('other');
    final value = resource([parent, reply, other]);
    final rated = reply.copyWith(
      rating: 1,
      usersWhoRated: [BaseListItem(id: rider.email, isSelected: true)],
    );
    when(
      () => harness.resources.rateComment(
        resourceId: 'resource',
        commentId: 'reply',
        userEmail: rider.email,
        vote: 1,
      ),
    ).thenAnswer((_) async => rated);
    await pumpPage(tester, value);

    expect(row('reply'), findsOneWidget);
    await tester.tap(
      find.descendant(of: row('reply'), matching: find.text('0')),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Recommend comment'));
    await tester.pumpAndSettle();
    verify(
      () => harness.resources.rateComment(
        resourceId: 'resource',
        commentId: 'reply',
        userEmail: rider.email,
        vote: 1,
      ),
    ).called(1);

    final updated = value.copyWith(comments: [parent, rated, other]);
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        resource: updated,
        resources: [updated],
        resourceComments: updated.comments,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommentItem), findsNWidgets(3));
    expect(tester.widget<CommentItem>(row('reply')).comment.rating, 1);
    expect(tester.widget<CommentItem>(row('parent')).comment.rating, 0);
    expect(tester.widget<CommentItem>(row('other')).comment.rating, 0);
  });

  testWidgets('comment page applies the selected sort order', (tester) async {
    final low = comment(
      'low',
    ).copyWith(date: DateTime.utc(2025, 1, 2), rating: 1);
    final high = comment('high').copyWith(date: DateTime.utc(2025), rating: 5);
    final value = resource([low, high]);
    await pumpPage(tester, value);

    List<String?> order() {
      final ids = ['low', 'high']
        ..sort(
          (a, b) => tester
              .getTopLeft(row(a))
              .dy
              .compareTo(tester.getTopLeft(row(b)).dy),
        );
      return ids;
    }

    harness.cubit.sortComments(CommentSortState.Best);
    await tester.pumpAndSettle();
    expect(order(), ['high', 'low']);

    harness.cubit.sortComments(CommentSortState.Worst);
    await tester.pumpAndSettle();
    expect(order(), ['low', 'high']);

    harness.cubit.sortComments(CommentSortState.Recent);
    await tester.pumpAndSettle();
    expect(order(), ['low', 'high']);

    harness.cubit.sortComments(CommentSortState.Oldest);
    await tester.pumpAndSettle();
    expect(order(), ['high', 'low']);
    expect(harness.cubit.state.resource?.comments?.map((c) => c.id), [
      'low',
      'high',
    ]);
  });

  testWidgets(
    'ResourceCommentList uses ListView.builder and sorts without mutating',
    (tester) async {
      final older = comment(
        'older',
      ).copyWith(date: DateTime.utc(2025), rating: 1);
      final higherRated = comment(
        'higher',
      ).copyWith(date: DateTime.utc(2025, 1, 2), rating: 5);
      final value = resource([older, higherRated]);
      harness.cubit.emit(
        harness.cubit.state.copyWith(
          resource: value,
          resources: [value],
          resourceComments: value.comments,
        ),
      );
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: MaterialApp(
            home: Scaffold(
              body: ResourceCommentList(
                resource: value,
                scrollController: controller,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listView = tester.widget<ListView>(find.byType(ListView));
      expect(listView.childrenDelegate, isA<SliverChildBuilderDelegate>());

      final items = tester
          .widgetList<CommentItem>(find.byType(CommentItem))
          .toList();
      expect(items.map((item) => item.comment.id), ['higher', 'older']);
      expect(harness.cubit.state.resourceComments.map((c) => c.id), [
        'older',
        'higher',
      ]);
    },
  );

  testWidgets(
    'article overflow menu omits URL-based Edit Resource for author in Slice 1',
    (tester) async {
      final article = Resource(
        id: 'resource',
        name: 'Balanced Halt',
        type: ResourceType.article,
        status: ResourceStatus.published,
        authorId: rider.email,
        lastEditBy: rider.email,
        content: r'[{"insert":"Prepare two strides early.\n"}]',
        contentFormat: 'quill_delta_v1',
        contentSchemaVersion: 1,
        articleRevision: 1,
      );
      harness.cubit.emit(harness.cubit.state.copyWith(isGuest: false));
      await pumpPage(tester, article);
      expect(harness.cubit.canEditResource(article), isTrue);
      expect(find.text('null'), findsNothing);
      final menuFinder = find.byKey(const Key('resourceOverflowMenu_resource'));
      expect(menuFinder, findsOneWidget);
      await tester.tap(menuFinder);
      await tester.pumpAndSettle();
      expect(find.text('Edit Resource'), findsNothing);
      expect(find.text('Report'), findsOneWidget);
    },
  );

  testWidgets(
    'published article detail header renders structured cover photo once',
    (tester) async {
      final article = Resource(
        id: 'resource',
        name: 'Balanced Halt',
        type: ResourceType.article,
        status: ResourceStatus.published,
        authorId: rider.email,
        lastEditBy: rider.email,
        content: r'[{"insert":"Prepare two strides early.\n"}]',
        contentFormat: 'quill_delta_v1',
        contentSchemaVersion: 1,
        articleRevision: 1,
        coverImageUrl: 'https://storage.googleapis.com/demo/cover.png',
        coverImage: const ArticleImage(
          storagePath: 'resources/articles/resource/v1/cover.png',
          generation: '1',
          url: 'https://storage.googleapis.com/demo/cover.png',
          caption: 'Square halt cover',
          altText: 'Horse standing square',
        ),
      );
      await pumpPage(tester, article);
      expect(find.byType(ResourceImage), findsNothing);
      expect(find.byType(ArticlePhoto), findsOneWidget);
      expect(find.text('Square halt cover'), findsOneWidget);
    },
  );
}
