import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_matcher.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';

DictionaryEntry _entry({
  required String id,
  required String term,
  required String definition,
  List<String> synonyms = const [],
  List<String> categories = const [],
  bool contextual = true,
}) => DictionaryEntry({
  'id': id,
  'slug': id,
  'term': term,
  'definition': definition,
  'synonyms': synonyms,
  'categories': categories,
  'contextual': contextual,
  'status': 'published',
  'revision': 1,
});

void main() {
  setUp(() {
    DictionaryRepository.invalidateCache();
    DictionaryWordGroupsRegistry.resetToBundled();
  });

  tearDown(() {
    DictionaryRepository.invalidateCache();
    DictionaryWordGroupsRegistry.resetToBundled();
  });

  group('G2 DictionaryWordGroupsManifest validation', () {
    test('parses valid v1 manifest and intentionally empty groups list', () {
      final empty = DictionaryWordGroupsManifest.tryParse({
        'schemaVersion': 1,
        'manifestVersion': 3,
        'minCatalogueVersion': 2,
        'groups': <Map<String, dynamic>>[],
      });
      expect(empty, isNotNull);
      expect(empty!.manifestVersion, 3);
      expect(empty.groups, isEmpty);

      final parsed = DictionaryWordGroupsManifest.tryParse({
        'schemaVersion': 1,
        'manifestVersion': 4,
        'minCatalogueVersion': 1,
        'groups': [
          {
            'groupId': 'grp_lead',
            'slug': 'lead',
            'headword': 'Lead',
            'lookupKeys': ['lead', 'leads'],
            'routeAliases': ['lead-term'],
            'senses': [
              {'entryId': 'canter-lead', 'label': 'Canter Gait', 'order': 2},
              {'entryId': 'lead-rope', 'label': 'Equipment', 'order': 1},
            ],
          },
        ],
      });
      expect(parsed, isNotNull);
      expect(parsed!.groups.single.groupId, 'grp_lead');
      expect(parsed.groups.single.routeAliases, ['lead-term']);
      // Sorted by explicit order, not array position.
      expect(parsed.groups.single.senses.map((s) => s.entryId).toList(), [
        'lead-rope',
        'canter-lead',
      ]);
    });

    test('rejects unsupported schemaVersion and duplicate IDs/senses', () {
      expect(
        DictionaryWordGroupsManifest.tryParse({
          'schemaVersion': 2,
          'manifestVersion': 1,
          'groups': <Map<String, dynamic>>[],
        }),
        isNull,
      );
      // Duplicate sense entryId across groups must fail.
      expect(
        DictionaryWordGroupsManifest.tryParse({
          'schemaVersion': 1,
          'manifestVersion': 1,
          'groups': [
            {
              'groupId': 'grp_one',
              'slug': 'one',
              'headword': 'One',
              'lookupKeys': ['one'],
              'senses': [
                {'entryId': 'shared-id', 'label': 'A', 'order': 1},
                {'entryId': 'other-a', 'label': 'B', 'order': 2},
              ],
            },
            {
              'groupId': 'grp_two',
              'slug': 'two',
              'headword': 'Two',
              'lookupKeys': ['two'],
              'senses': [
                {'entryId': 'shared-id', 'label': 'C', 'order': 1},
                {'entryId': 'other-b', 'label': 'D', 'order': 2},
              ],
            },
          ],
        }),
        isNull,
      );
    });
  });

  group('G2 DictionaryRepository coherence, fallback, and matcher', () {
    test(
      'empty server manifest clears bundled groups without fallback',
      () async {
        final store = InMemoryDictionaryStore(
          publishedEntries: [
            _entry(
              id: 'pace-speed',
              term: 'Pace (Speed)',
              definition: 'Speed.',
            ),
            _entry(id: 'pace-gait', term: 'Pace (Gait)', definition: 'Gait.'),
          ],
          wordGroupsResult: const DictionaryWordGroupsFetchResult(
            status: DictionaryWordGroupsFetchStatus.loaded,
            manifest: DictionaryWordGroupsManifest(
              schemaVersion: 1,
              manifestVersion: 5,
              minCatalogueVersion: 0,
              groups: [],
            ),
          ),
        );
        final repo = DictionaryRepository(store: store);
        await repo.loadWordGroups(forceRefresh: true);
        expect(DictionaryRepository.activeWordGroups, isEmpty);
        expect(dictionaryWordGroupForSlug('pace'), isNull);
      },
    );

    test('invalid or error fetch retains last-known-good manifest', () async {
      final validManifest = DictionaryWordGroupsManifest.tryParse({
        'schemaVersion': 1,
        'manifestVersion': 2,
        'minCatalogueVersion': 0,
        'groups': [
          {
            'groupId': 'grp_lead',
            'slug': 'lead',
            'headword': 'Lead',
            'lookupKeys': ['lead'],
            'routeAliases': ['lead-old'],
            'senses': [
              {'entryId': 'lead-canter', 'label': 'Canter', 'order': 1},
              {'entryId': 'lead-rope', 'label': 'Handling', 'order': 2},
            ],
          },
        ],
      })!;

      final store = InMemoryDictionaryStore(
        publishedEntries: [
          _entry(
            id: 'lead-canter',
            term: 'Lead (Canter)',
            definition: 'Leading foreleg.',
          ),
          _entry(
            id: 'lead-rope',
            term: 'Lead (Handling)',
            definition: 'Leading line.',
          ),
        ],
        wordGroupsResult: DictionaryWordGroupsFetchResult(
          status: DictionaryWordGroupsFetchStatus.loaded,
          manifest: validManifest,
        ),
      );
      final repo = DictionaryRepository(store: store);
      await repo.loadWordGroups(forceRefresh: true);
      expect(dictionaryWordGroupForSlug('lead-old')?.groupId, 'grp_lead');

      // Subsequent invalid/error fetch must retain grp_lead.
      store.wordGroupsResult = const DictionaryWordGroupsFetchResult(
        status: DictionaryWordGroupsFetchStatus.invalid,
      );
      await repo.loadWordGroups(forceRefresh: true);
      expect(dictionaryWordGroupForSlug('lead')?.groupId, 'grp_lead');

      store.wordGroupsResult = const DictionaryWordGroupsFetchResult(
        status: DictionaryWordGroupsFetchStatus.error,
      );
      await repo.loadWordGroups(forceRefresh: true);
      expect(dictionaryWordGroupForSlug('lead')?.groupId, 'grp_lead');
    });

    test(
      'missing entries keep prior coherent groups until catalogue catches up',
      () async {
        final futureManifest = DictionaryWordGroupsManifest.tryParse({
          'schemaVersion': 1,
          'manifestVersion': 7,
          'minCatalogueVersion': 0,
          'groups': [
            {
              'groupId': 'grp_future',
              'slug': 'future-word',
              'headword': 'Future Word',
              'lookupKeys': ['future word'],
              'routeAliases': <String>[],
              'senses': [
                {'entryId': 'future-a', 'label': 'Sense A', 'order': 1},
                {'entryId': 'future-b', 'label': 'Sense B', 'order': 2},
              ],
            },
          ],
        })!;

        final store = InMemoryDictionaryStore(
          publishedEntries: [
            _entry(
              id: 'future-a',
              term: 'Future A',
              definition: 'Only one published locally.',
            ),
          ],
          wordGroupsResult: DictionaryWordGroupsFetchResult(
            status: DictionaryWordGroupsFetchStatus.loaded,
            manifest: futureManifest,
          ),
        );
        final repo = DictionaryRepository(store: store);
        await repo.loadWordGroups(forceRefresh: true);

        // Must NOT partially activate grp_future while future-b is missing.
        expect(dictionaryWordGroupForSlug('future-word'), isNull);
        expect(dictionaryWordGroupForSlug('pace')?.groupId, 'grp_pace');
      },
    );

    test(
      'grouped headword blocks ambiguous bare contextual auto-linking',
      () async {
        final entries = [
          _entry(
            id: 'lead-canter',
            term: 'Lead',
            definition: 'Leading foreleg in canter.',
          ),
          _entry(
            id: 'lead-rope',
            term: 'Lead Rope',
            definition: 'Line clipped to a halter.',
            synonyms: ['lead'],
          ),
        ];
        final manifest = DictionaryWordGroupsManifest.tryParse({
          'schemaVersion': 1,
          'manifestVersion': 8,
          'minCatalogueVersion': 0,
          'groups': [
            {
              'groupId': 'grp_lead',
              'slug': 'lead',
              'headword': 'Lead',
              'lookupKeys': ['lead', 'leads'],
              'routeAliases': ['lead-term'],
              'senses': [
                {'entryId': 'lead-canter', 'label': 'Canter', 'order': 1},
                {'entryId': 'lead-rope', 'label': 'Handling', 'order': 2},
              ],
            },
          ],
        })!;
        DictionaryWordGroupsRegistry.setActiveManifest(manifest);

        // Bare "lead" must NOT auto-link once grouped across 2 senses.
        final autoMatches = matchDictionaryTerms(
          'Pick up the right lead.',
          entries,
        );
        expect(autoMatches, isEmpty);

        // Manual lookup still resolves both meanings as ambiguousMatches.
        final lookup = lookupSelectedDictionaryTerm('lead', entries);
        expect(lookup.exactMatch, isNull);
        expect(lookup.ambiguousMatches.map((e) => e.id).toList(), [
          'lead-canter',
          'lead-rope',
        ]);

        // Route alias resolves to first sense; meaning slugs stay intact.
        expect(
          DictionaryRepository.resolve(entries, 'lead-term')?.id,
          'lead-canter',
        );
        expect(
          DictionaryRepository.resolve(entries, 'lead-rope')?.id,
          'lead-rope',
        );
      },
    );

    test(
      'F4: cold default-store awaits compatible catalogue and version',
      () async {
        addTearDown(() {
          DictionaryRepository.defaultStore = null;
          DictionaryRepository.invalidateCache();
        });
        final futureManifest = DictionaryWordGroupsManifest.tryParse({
          'schemaVersion': 1,
          'manifestVersion': 10,
          'minCatalogueVersion': 99,
          'groups': [
            {
              'groupId': 'grp_future',
              'slug': 'future-word',
              'headword': 'Future Word',
              'lookupKeys': ['future word'],
              'senses': [
                {'entryId': 'future-a', 'label': 'A', 'order': 1},
                {'entryId': 'future-b', 'label': 'B', 'order': 2},
              ],
            },
          ],
        })!;

        // Cold default backend: missing sense + unknown version -> no activate.
        DictionaryRepository.defaultStore = InMemoryDictionaryStore(
          publishedEntries: [
            _entry(id: 'future-a', term: 'A', definition: 'A.'),
          ],
          wordGroupsResult: DictionaryWordGroupsFetchResult(
            status: DictionaryWordGroupsFetchStatus.loaded,
            manifest: futureManifest,
          ),
        );
        await DictionaryRepository.cachedWordGroups(forceRefresh: true);
        expect(dictionaryWordGroupForSlug('future-word'), isNull);

        // Even with both senses present, unknown (null) version must NOT
        // satisfy positive minCatalogueVersion = 99.
        DictionaryRepository.invalidateCache();
        DictionaryRepository.defaultStore = InMemoryDictionaryStore(
          publishedEntries: [
            _entry(id: 'future-a', term: 'A', definition: 'A.'),
            _entry(id: 'future-b', term: 'B', definition: 'B.'),
          ],
          wordGroupsResult: DictionaryWordGroupsFetchResult(
            status: DictionaryWordGroupsFetchStatus.loaded,
            manifest: futureManifest,
          ),
        );
        await DictionaryRepository.cachedWordGroups(forceRefresh: true);
        expect(dictionaryWordGroupForSlug('future-word'), isNull);

        // Compatible knownCatalogueVersion >= 99 activates the manifest!
        DictionaryRepository.invalidateCache();
        DictionaryRepository.defaultStore = InMemoryDictionaryStore(
          publishedEntries: [
            _entry(id: 'future-a', term: 'A', definition: 'A.'),
            _entry(id: 'future-b', term: 'B', definition: 'B.'),
          ],
          knownCatalogueVersion: 99,
          wordGroupsResult: DictionaryWordGroupsFetchResult(
            status: DictionaryWordGroupsFetchStatus.loaded,
            manifest: futureManifest,
          ),
        );
        await DictionaryRepository.cachedWordGroups(forceRefresh: true);
        expect(
          dictionaryWordGroupForSlug('future-word')?.groupId,
          'grp_future',
        );

        // Stale lower manifestVersion (5 < 10) must NOT replace active v10!
        final staleManifest = DictionaryWordGroupsManifest.tryParse({
          'schemaVersion': 1,
          'manifestVersion': 5,
          'minCatalogueVersion': 0,
          'groups': <Map<String, dynamic>>[],
        })!;
        (DictionaryRepository.defaultStore! as InMemoryDictionaryStore)
            .wordGroupsResult = DictionaryWordGroupsFetchResult(
          status: DictionaryWordGroupsFetchStatus.loaded,
          manifest: staleManifest,
        );
        await DictionaryRepository.cachedWordGroups(forceRefresh: true);
        expect(
          dictionaryWordGroupForSlug('future-word')?.groupId,
          'grp_future',
        );
      },
    );
  });
}
