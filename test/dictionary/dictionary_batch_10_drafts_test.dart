import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_matcher.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';

const _publicFields = {
  'id',
  'slug',
  'schemaVersion',
  'term',
  'definition',
  'explanation',
  'synonyms',
  'categories',
  'usage',
  'regionalUsage',
  'examples',
  'relatedTerms',
  'skillIds',
  'resourceIds',
  'contextual',
  'media',
  'status',
  'revision',
  'attributions',
};
const _ids = {
  'paddock',
  'balking',
  'jigging',
  'falling-in',
  'falling-out',
  'behind-the-leg',
  'oral-syringe',
  'rider-pelvis',
  'ammonia',
  'starch',
  'musculoskeletal-system',
  'training-periodization',
  'lay-up-horse',
  'cue-transfer',
};
const _manualOnly = {
  'paddock',
  'balking',
  'jigging',
  'falling-in',
  'falling-out',
  'behind-the-leg',
  'rider-pelvis',
  'training-periodization',
  'lay-up-horse',
};

List<DictionaryEntry> _load(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as List)
        .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
        .toList();

String _normalized(String value) => normalizeSelectedDictionaryText(value)
    .toLowerCase()
    .replaceAll(RegExp('[-–—]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

DictionaryEntry _publicPreview(DictionaryEntry draft) => DictionaryEntry({
  for (final field in draft.data.entries)
    if (_publicFields.contains(field.key)) field.key: field.value,
  'status': 'published',
});

Object? _field(Map<String, dynamic> record, String path) {
  Object? value = record;
  for (final part in RegExp(r'([^.\[\]]+)|\[(\d+)\]').allMatches(path)) {
    value = part.group(2) != null
        ? (value! as List)[int.parse(part.group(2)!)]
        : (value! as Map)[part.group(1)];
  }
  return value;
}

void main() {
  late List<DictionaryEntry> drafts;
  late List<DictionaryEntry> published;
  late List<DictionaryEntry> previous;

  setUpAll(() {
    drafts = _load('curriculum/dictionary/batch_10_drafts.json');
    published = _load('functions/dictionary_seed.json');
    previous = [
      ...published.where((e) => !_ids.contains(e.id)),
      for (final file in Directory(
        'curriculum/dictionary',
      ).listSync().whereType<File>())
        if (file.path.endsWith('.json') &&
            !file.path.endsWith('/batch_10_drafts.json'))
          ..._load(file.path),
    ];
  });

  test(
    'Batch 10 has unique normalized identities and exact existing usage',
    () {
      expect(drafts, hasLength(14));
      expect(drafts.map((e) => e.id).toSet(), _ids);
      expect(drafts.map((e) => e.slug).toSet(), _ids);
      expect(published, hasLength(328));
      expect(published.map((e) => e.id).toSet().intersection(_ids), _ids);
      final owners = <String, Set<String>>{};
      for (final entry in previous) {
        for (final name in [
          entry.id,
          entry.slug,
          entry.term,
          ...entry.strings('synonyms'),
        ]) {
          owners.putIfAbsent(_normalized(name), () => {}).add(entry.id);
        }
      }
      final newOwners = <String, String>{};
      final meanings = published.map((e) => e.id).toSet();
      for (final draft in drafts) {
        expect(draft.published, isFalse);
        expect(draft.data['revision'], 1);
        expect(draft.data['schemaVersion'], 1);
        expect(draft.definition.trim(), isNotEmpty);
        expect(draft.definition.length, lessThanOrEqualTo(500));
        expect(draft.data['attributions'], isEmpty);
        for (final name in [
          draft.id,
          draft.slug,
          draft.term,
          ...draft.strings('synonyms'),
        ]) {
          final key = _normalized(name);
          expect(
            owners[key] ?? <String>{},
            isEmpty,
            reason: '$name already owned',
          );
          expect(
            newOwners[key] ?? draft.id,
            draft.id,
            reason: '$name collides inside Batch 10',
          );
          newOwners[key] = draft.id;
        }
        for (final id in draft.strings('relatedTerms')) {
          expect(
            meanings,
            contains(id),
            reason: '${draft.id}: unresolved meaning',
          );
        }
        final editorial = draft.data['editorial'] as Map;
        final evidence = editorial['curriculumUsage'] as List;
        expect(evidence, isNotEmpty);
        for (final raw in evidence) {
          final usage = raw as Map;
          expect(draft.strings('skillIds'), contains(usage['skillId']));
          final records =
              jsonDecode(File(usage['file'] as String).readAsStringSync())
                  as List;
          final record =
              (records.singleWhere(
                        (raw) => (raw as Map)['id'] == usage['skillId'],
                      )
                      as Map)
                  .cast<String, dynamic>();
          expect(
            _field(record, usage['field'] as String),
            contains(usage['phrase'] as String),
            reason: draft.id,
          );
        }
        final sources = editorial['sources'] as List;
        expect(sources, isNotEmpty);
        for (final source in sources.cast<Map<dynamic, dynamic>>()) {
          expect(source['title'], isNotEmpty);
          expect(Uri.parse(source['url'] as String).scheme, 'https');
        }
      }
    },
  );

  test(
    'raw Batch 10 drafts remain private while published entries '
    'resolve cleanly',
    () {
      final mixed = [...drafts, ...published];
      for (final draft in drafts) {
        for (final name in [draft.term, ...draft.strings('synonyms')]) {
          expect(lookupSelectedDictionaryTerm(name, drafts).hasMatch, isFalse);
          expect(matchDictionaryTerms(name, drafts), isEmpty);
          final match = lookupSelectedDictionaryTerm(name, mixed).exactMatch;
          expect(match?.id, draft.id);
          expect(match?.published, isTrue);
          expect(match?.data.containsKey('editorial'), isFalse);
          for (final matched in matchDictionaryTerms(name, mixed)) {
            expect(matched.entry.published, isTrue);
            if (_ids.contains(matched.entry.id)) {
              expect(matched.entry.data.containsKey('editorial'), isFalse);
            }
          }
        }
      }
    },
  );

  test('published seed uses only public projections without repeated IDs', () {
    expect(published, hasLength(328));
    expect(published.map((e) => e.id).toSet(), hasLength(published.length));
    final wordingUpdates = {
      for (final raw
          in (jsonDecode(
                    File(
                      'docs/review/dictionary_example_wording_updates.json',
                    ).readAsStringSync(),
                  )
                  as Map)['entries']
              as List)
        (raw as Map)['id'] as String:
            (raw['fields'] as Map).cast<String, dynamic>(),
    };
    for (final draft in drafts) {
      final entry = published.singleWhere((e) => e.id == draft.id);
      final wording = wordingUpdates[draft.id];
      final expected = <String, dynamic>{
        ..._publicPreview(draft).data,
        if (wording != null) ...{
          for (final item in wording.entries)
            item.key: (item.value as Map)['after'],
          'revision': (draft.data['revision'] as int) + 1,
        },
      };
      expect(entry.published, isTrue);
      expect(entry.data, expected);
      expect(entry.data.keys.toSet().difference(_publicFields), isEmpty);
      expect(entry.data, isNot(contains('editorial')));
      expect(draft.data['editorial'], isNotEmpty);
    }
  });

  test(
    'ambiguous terms stay manual and all names are available when published',
    () {
      expect(
        drafts.where((e) => !e.contextual).map((e) => e.id).toSet(),
        _manualOnly,
      );
      for (final draft in drafts) {
        for (final name in [draft.term, ...draft.strings('synonyms')]) {
          expect(
            lookupSelectedDictionaryTerm(name, published).exactMatch?.id,
            draft.id,
            reason: name,
          );
        }
        expect(
          matchDictionaryTerms(
            draft.term,
            published,
          ).any((m) => m.entry.id == draft.id),
          draft.contextual,
        );
      }
      const ordinary =
          'They are falling in love after falling out. '
          'The athlete practised a layup; the angler went jigging. '
          'The historian discussed periodization.';
      expect(
        matchDictionaryTerms(
          ordinary,
          published,
        ).any((m) => _ids.contains(m.entry.id)),
        isFalse,
      );
    },
  );

  test('qualified help respects Known Terms and whole-word boundaries', () {
    const text = 'Compare oral syringe, starch, and cue transfer.';
    expect(matchDictionaryTerms(text, published).map((m) => m.entry.id), [
      'oral-syringe',
      'starch',
      'cue-transfer',
    ]);
    expect(
      matchDictionaryTerms(
        text,
        published,
        knownTermIds: const {'oral-syringe', 'starch', 'cue-transfer'},
      ),
      isEmpty,
    );
    expect(
      matchDictionaryTerms(
        'Oral syringeful and starchy are other strings.',
        published,
      ).any((m) => _ids.contains(m.entry.id)),
      isFalse,
    );
  });

  test('related observations and anatomy are not interchangeable aliases', () {
    final byId = {for (final draft in drafts) draft.id: draft};
    expect(
      byId['behind-the-leg']!.strings('synonyms'),
      isNot(contains('behind the aids')),
    );
    expect(
      byId['oral-syringe']!.strings('synonyms'),
      isNot(contains('syringe')),
    );
    expect(
      byId['rider-pelvis']!.strings('synonyms'),
      isNot(contains('pelvic girdle')),
    );
    expect(
      byId['paddock']!.strings('synonyms'),
      isNot(
        anyOf(
          contains('pasture'),
          contains('dry lot'),
          contains('parade ring'),
        ),
      ),
    );
    String? selected(String name) =>
        lookupSelectedDictionaryTerm(name, published).exactMatch?.id;
    expect(selected('Falling In'), 'falling-in');
    expect(selected('Falling Out'), 'falling-out');
    expect(selected('Jigging'), 'jigging');
    expect(selected('Jog'), 'trot');
    expect(selected('Behind the Leg'), 'behind-the-leg');
    expect(selected('Behind the Vertical'), 'behind-the-vertical');
    expect(selected('Pelvis'), 'rider-pelvis');
    expect(selected('Seat Bones'), 'rider-seat-bones');
    expect(selected('Cue Transfer'), 'cue-transfer');
    expect(selected('Generalization'), 'generalization-learning');
  });
}
