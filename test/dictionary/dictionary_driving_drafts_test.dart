import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';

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

Object? _fieldValue(Map<String, dynamic> record, String path) {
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
  late Set<String> draftIds;
  late Map<String, Map<String, dynamic>> skills;

  setUpAll(() {
    List<DictionaryEntry> load(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as List)
            .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
            .toList();
    drafts = load('curriculum/dictionary/driving_drafts.json');
    published = load('functions/dictionary_seed.json');
    draftIds = drafts.map((entry) => entry.id).toSet();
    skills = {
      for (final file in Directory(
        'curriculum/v2',
      ).listSync().whereType<File>())
        if (file.path.split('/').last.startsWith('skills_'))
          for (final raw in jsonDecode(file.readAsStringSync()) as List)
            (raw as Map)['id'] as String: raw.cast<String, dynamic>(),
    };
  });

  test(
    'Driving drafts have unique identities and precise curriculum evidence',
    () {
      expect(drafts, hasLength(9));
      expect(published, hasLength(570));
      expect(draftIds, hasLength(drafts.length));
      expect(
        drafts.map((entry) => entry.slug).toSet(),
        hasLength(drafts.length),
      );
      expect(
        published.map((entry) => entry.id).toSet().intersection(draftIds),
        equals(draftIds),
      );
      final meaningIds = published.map((entry) => entry.id).toSet();
      final nameOwners = <String, String>{};
      for (final entry in published) {
        for (final name in [entry.term, ...entry.strings('synonyms')]) {
          final key = name.trim().toLowerCase();
          if (nameOwners.containsKey(key)) {
            expect(nameOwners[key], entry.id, reason: 'Shared meaning: $name');
          }
          nameOwners[key] = entry.id;
        }
      }
      for (final draft in drafts) {
        expect(draft.published, isFalse);
        expect(draft.data['revision'], 1);
        expect(draft.data['schemaVersion'], 1);
        expect(draft.id, draft.slug);
        expect(draft.definition.trim(), isNotEmpty);
        expect(draft.definition.length, lessThanOrEqualTo(500));
        expect(draft.data['attributions'], isEmpty);
        expect(draft.strings('skillIds'), isNotEmpty);
        for (final id in draft.strings('skillIds')) {
          expect(skills, contains(id));
        }
        for (final id in draft.strings('relatedTerms')) {
          expect(
            meaningIds,
            contains(id),
            reason: '${draft.id}: unresolved meaning',
          );
        }
        final editorial = draft.data['editorial'] as Map;
        final usages = editorial['curriculumUsage'] as List;
        expect(usages, isNotEmpty);
        for (final raw in usages) {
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
            _fieldValue(record, usage['field'] as String),
            contains(usage['phrase'] as String),
            reason: '${draft.id}: usage must match the exact stated field',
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

  test('Driving archive stays private in lookup and contextual matching', () {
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
          if (draftIds.contains(matched.entry.id)) {
            expect(matched.entry.data.containsKey('editorial'), isFalse);
          }
        }
      }
    }
  });

  test('Driving published seed uses only public-whitelist projections', () {
    expect(published, hasLength(570));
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
      final projected = published.singleWhere((entry) => entry.id == draft.id);
      final wording = wordingUpdates[draft.id];
      final expected = <String, dynamic>{
        for (final field in draft.data.entries)
          if (_publicFields.contains(field.key)) field.key: field.value,
        'status': 'published',
        if (wording != null) ...{
          for (final entry in wording.entries)
            entry.key: (entry.value as Map)['after'],
          'revision': (draft.data['revision'] as int) + 1,
        },
      };
      expect(projected.published, isTrue);
      expect(projected.data.keys.toSet().difference(_publicFields), isEmpty);
      expect(projected.data, expected);
      expect(projected.data, isNot(contains('editorial')));
      expect(draft.data['editorial'], isNotEmpty);
    }
    expect(drafts.every((entry) => !entry.published), isTrue);
    expect(published, hasLength(570));
  });

  test('Driving published seed keeps ambiguous vocabulary manual-only', () {
    expect(
      drafts
          .where((entry) => !entry.contextual)
          .map((entry) => entry.id)
          .toSet(),
      {
        'driving-harness',
        'driving-traces',
        'vehicle-shafts',
        'hitching-driving',
        'unhitching-driving',
        'driving-groom',
      },
    );
    for (final draft in drafts) {
      for (final name in [draft.term, ...draft.strings('synonyms')]) {
        expect(
          lookupSelectedDictionaryTerm(name, published).exactMatch?.id,
          draft.id,
        );
      }
      expect(
        matchDictionaryTerms(
          draft.term,
          published,
        ).any((match) => match.entry.id == draft.id),
        draft.contextual,
      );
    }
    const ordinary =
        'The test harness collects traces. The groom inspected a shaft. '
        'They were putting to a vote what to do before taking out the bins.';
    expect(matchDictionaryTerms(ordinary, published), isEmpty);
  });

  test('harness and riding meanings remain distinct and honor Known Terms', () {
    const text =
        'Compare driving breastcollar, harness breeching, and driving pole.';
    expect(
      matchDictionaryTerms(text, published).map((match) => match.entry.id),
      ['driving-breastcollar', 'harness-breeching', 'driving-pole'],
    );
    expect(
      matchDictionaryTerms(
        text,
        published,
        knownTermIds: const {
          'driving-breastcollar',
          'harness-breeching',
          'driving-pole',
        },
      ),
      isEmpty,
    );
    expect(
      matchDictionaryTerms(
        'A driving breastcollar differs from a riding breastcollar.',
        published,
      ).map((match) => match.entry.id),
      ['driving-breastcollar', 'breastplate'],
    );
    expect(
      matchDictionaryTerms(
        'Check harness breeching and the trailer breeching bar.',
        published,
      ).map((match) => match.entry.id),
      ['harness-breeching', 'trailer-butt-bar'],
    );
    expect(
      lookupSelectedDictionaryTerm('breastcollar', published).exactMatch?.id,
      'breastplate',
    );
    expect(
      lookupSelectedDictionaryTerm('breeching bar', published).exactMatch?.id,
      'trailer-butt-bar',
    );
    expect(
      lookupSelectedDictionaryTerm('ground driving', published).exactMatch?.id,
      'ground-driving',
    );
    expect(
      lookupSelectedDictionaryTerm('garrocha', published).exactMatch?.id,
      'garrocha',
    );
  });
}
