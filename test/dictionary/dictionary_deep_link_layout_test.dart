import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_card.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';

import '../support/app_test_harness.dart';

void main() {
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
