// ignore_for_file: lines_longer_than_80_chars

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_matcher.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

class _StubDictionaryRepo extends DictionaryRepository {
  _StubDictionaryRepo(this._entries, {super.firestore});

  final List<DictionaryEntry> _entries;

  @override
  Future<Map<String, String>> skillLabels() async => const {};

  @override
  Future<List<DictionaryEntry>> load() async => _entries;
}

List<DictionaryEntry> _fixtureEntries({bool includeSpeed = true}) => [
  if (includeSpeed)
    DictionaryEntry({
      'id': 'pace-speed',
      'slug': 'pace-speed',
      'term': 'Pace (Speed)',
      'definition': 'How fast a horse travels over the ground.',
      'explanation':
          'Riders adjust pace to fit the horse, the footing, and the distance.',
      'synonyms': ['pacing a ride', 'ride pace', 'pace of travel'],
      'categories': ['Riding', 'Conditioning'],
      'examples': [
        'Let’s keep an easy pace. We’ve still got that long climb back to the trailer.',
      ],
      'usage': 'Trail and distance riders manage pace over hills and stops.',
      'relatedTerms': ['pace-gait'],
      'skillIds': ['rider.theory.progressive_conditioning'],
      'resourceIds': <String>[],
      'contextual': false,
      'status': 'published',
      'revision': 1,
    }),
  DictionaryEntry({
    'id': 'pace-gait',
    'slug': 'pace-gait',
    'term': 'Pace (Gait)',
    'definition':
        'A two-beat gait. The front and hind legs on one side move together, then the pair on the other side.',
    'explanation':
        'A lateral two-beat gait seen in harness racing and some gaited horses.',
    'synonyms': ['two-beat pace', 'lateral two-beat gait'],
    'categories': ['Gaits'],
    'examples': [
      'Watch him go into a pace. See how both left feet move together?',
    ],
    'usage': 'Distinct from the diagonal two-beat trot.',
    'relatedTerms': <String>[],
    'skillIds': ['horse.mounted.trot'],
    'resourceIds': <String>[],
    'contextual': false,
    'status': 'published',
    'revision': 1,
  }),
  DictionaryEntry({
    'id': 'saddle-gullet',
    'slug': 'saddle-gullet',
    'term': 'Saddle Gullet',
    'definition':
        'The open space down the middle of the saddle underside that clears the spine.',
    'explanation': 'Provides spine clearance.',
    'synonyms': ['gullet channel'],
    'categories': ['Tack & Equipment'],
    'examples': ['Check the space in the gullet before saddling.'],
    'relatedTerms': <String>[],
    'skillIds': <String>[],
    'resourceIds': <String>[],
    'contextual': false,
    'status': 'published',
    'revision': 1,
  }),
  DictionaryEntry({
    'id': 'trailer-divider',
    'slug': 'trailer-divider',
    'term': 'Trailer Divider',
    'definition':
        'A partition inside a horse trailer that separates each horse’s space during travel.',
    'explanation': 'Keeps horses separated.',
    'synonyms': <String>[],
    'categories': ['Transport'],
    'examples': ['She latched the divider before loading.'],
    'relatedTerms': <String>[],
    'skillIds': <String>[],
    'resourceIds': <String>[],
    'contextual': false,
    'status': 'published',
    'revision': 1,
  }),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('whole-word search prevents "pace" from matching "space" in definitions '
      'and ranks exact headwords first', () {
    final entries = _fixtureEntries();
    final results = DictionaryRepository.search(entries, query: 'pace');

    expect(results.map((e) => e.id).toList(), ['pace-gait', 'pace-speed']);
    expect(
      results.any((e) => e.id == 'saddle-gullet' || e.id == 'trailer-divider'),
      isFalse,
    );

    final phraseSpeed = DictionaryRepository.search(
      entries,
      query: 'pacing a ride',
    );
    expect(phraseSpeed.map((e) => e.id).toList(), ['pace-speed']);

    final phraseGait = DictionaryRepository.search(
      entries,
      query: 'two beat pace',
    );
    expect(phraseGait.map((e) => e.id).toList(), ['pace-gait']);

    // Manual selection lookup returns both Pace senses in curated order.
    final lookup = lookupSelectedDictionaryTerm('pace', entries);
    expect(lookup.ambiguousMatches.map((e) => e.id).toList(), [
      'pace-speed',
      'pace-gait',
    ]);
    // Neither bare "pace" sense auto-highlights in prose.
    expect(
      matchDictionaryTerms('Keep an easy pace on the trail.', entries),
      isEmpty,
    );
  });

  test(
    'DictionaryRepository.resolve preserves exact sense URLs while resolving '
    'the grouped Pace headword to the first published sense',
    () {
      final entries = _fixtureEntries();
      expect(DictionaryRepository.resolve(entries, 'pace')?.id, 'pace-speed');
      expect(
        DictionaryRepository.resolve(entries, 'pace-gait')?.id,
        'pace-gait',
      );
      expect(
        DictionaryRepository.resolve(entries, 'pace-speed')?.id,
        'pace-speed',
      );
      expect(
        DictionaryRepository.resolve(entries, 'two-beat pace')?.id,
        'pace-gait',
      );

      // Single-sense fallback when pace-speed is absent or draft.
      final gaitOnly = _fixtureEntries(includeSpeed: false);
      expect(DictionaryRepository.resolve(gaitOnly, 'pace')?.id, 'pace-gait');
    },
  );

  testWidgets(
    'DictionaryPage shows one Pace browse tile, renders both numbered meanings '
    'on one card, and switches sense-scoped details smoothly',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      final fakeDb = FakeFirebaseFirestore();
      final repo = _StubDictionaryRepo(_fixtureEntries(), firestore: fakeDb);
      final totwRepo = TermOfTheWeekRepository(firestore: fakeDb);

      final router = GoRouter(
        initialLocation: '/Dictionary',
        routes: [
          GoRoute(
            path: '/Dictionary',
            builder: (_, __) => DictionaryPage(
              repository: repo,
              termOfTheWeekRepository: totwRepo,
            ),
          ),
          GoRoute(
            path: '/Dictionary/:slug',
            builder: (_, state) => DictionaryPage(
              slug: state.pathParameters['slug'],
              repository: repo,
              termOfTheWeekRepository: totwRepo,
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: MaterialApp.router(theme: mainThemeDark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Browse view collapses Pace (Speed) and Pace (Gait) into ONE "Pace" tile.
      expect(find.text('Pace'), findsOneWidget);
      expect(find.text('2 meanings'), findsOneWidget);
      expect(find.text('Pace (Speed)'), findsNothing);
      expect(find.text('Pace (Gait)'), findsNothing);

      // Tap "Pace" -> opens grouped card showing 1. Speed and 2. Gait together.
      await tester.tap(find.text('Pace'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dictionaryGroupedSenses')), findsOneWidget);
      expect(find.text('1. Speed'), findsOneWidget);
      expect(find.text('2. Gait'), findsOneWidget);
      expect(
        find.text('How fast a horse travels over the ground.'),
        findsOneWidget,
      );
      expect(find.textContaining('A two-beat gait.'), findsOneWidget);
      expect(
        find.text('Detailed explanation & related links — 1. Speed'),
        findsOneWidget,
      );

      // Switch to 2. Gait -> disclosure updates to 2. Gait's explanation.
      await tester.tap(find.byKey(const Key('dictionarySenseCard_pace-gait')));
      await tester.pumpAndSettle();

      expect(
        find.text('Detailed explanation & related links — 2. Gait'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('dictionaryDetailsToggle')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('harness racing and some gaited horses'),
        findsOneWidget,
      );
    },
  );

  test(
    'Barrel (3 senses) and Right of Way (2 senses) group cleanly and preserve stable numbering when a sense is unpublished',
    () {
      final barrelGroup = dictionaryWordGroupForSlug('barrel')!;
      expect(barrelGroup.headword, 'Barrel');
      final rowGroup = dictionaryWordGroupForSlug('right-of-way')!;
      expect(rowGroup.headword, 'Right of Way');

      final partialEntries = [
        DictionaryEntry({
          'id': 'barrel-horse',
          'slug': 'barrel-horse',
          'term': 'Barrel (Horse)',
          'definition': 'The ribcage area of a horse.',
          'explanation': 'Anatomy',
          'synonyms': ['barrel'],
          'status': 'published',
          'contextual': false,
        }),
        DictionaryEntry({
          'id': 'barrel-pattern-marker',
          'slug': 'barrel-pattern-marker',
          'term': 'Barrel (Pattern Marker)',
          'definition': 'A drum used as a course marker.',
          'explanation': 'Pattern marker',
          'status': 'draft',
          'contextual': false,
        }),
        DictionaryEntry({
          'id': 'vaulting-barrel',
          'slug': 'vaulting-barrel',
          'term': 'Vaulting Barrel',
          'definition': 'A stationary practice apparatus for vaulting.',
          'explanation': 'Apparatus',
          'status': 'published',
          'contextual': true,
        }),
      ];

      final resolved = resolvePublishedGroupSenses(barrelGroup, partialEntries);
      expect(resolved.map((s) => (s.spec.order, s.spec.entryId)).toList(), [
        (1, 'barrel-horse'),
        (3, 'vaulting-barrel'),
      ]);
    },
  );
}
