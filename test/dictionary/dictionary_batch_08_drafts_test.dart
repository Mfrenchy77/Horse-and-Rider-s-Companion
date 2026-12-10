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

const _draftIds = {
  'halt',
  'lead-rope',
  'physical-conditioning',
  'warm-up',
  'cool-down',
  'feed-ration',
  'monocular-vision',
  'binocular-vision',
  'depth-perception',
  'visual-adaptation',
  'slow-wave-sleep',
  'rem-sleep',
  'disease-isolation',
  'quarantine',
  'cross-contamination',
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
  late Map<String, Map<String, dynamic>> skills;

  setUpAll(() {
    List<DictionaryEntry> load(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as List)
            .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
            .toList();
    drafts = load('curriculum/dictionary/batch_08_drafts.json');
    published = load('functions/dictionary_seed.json');
    skills = {
      for (final file in Directory(
        'curriculum/v2',
      ).listSync().whereType<File>())
        if (file.path.split('/').last.startsWith('skills_'))
          for (final raw in jsonDecode(file.readAsStringSync()) as List)
            (raw as Map)['id'] as String: raw.cast<String, dynamic>(),
    };
  });

  test('Batch 08 meanings have unique identities and exact current usage', () {
    expect(drafts, hasLength(15));
    expect(drafts.map((entry) => entry.id).toSet(), _draftIds);
    expect(drafts.map((entry) => entry.slug).toSet(), _draftIds);
    expect(published, hasLength(463));
    expect(
      published.map((entry) => entry.id).toSet().intersection(_draftIds),
      equals(_draftIds),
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
      expect(draft.id, draft.slug);
      expect(draft.data['revision'], 1);
      expect(draft.data['schemaVersion'], 1);
      expect(draft.definition.trim(), isNotEmpty);
      expect(draft.definition.length, lessThanOrEqualTo(500));
      expect(draft.data['attributions'], isEmpty);
      expect(draft.strings('skillIds'), isNotEmpty);
      for (final id in draft.strings('skillIds')) {
        expect(skills, contains(id));
        expect(id, isNot(contains('.driving.')));
      }
      for (final id in draft.strings('relatedTerms')) {
        expect(meaningIds, contains(id), reason: '${draft.id}: private link');
      }
      final editorial = draft.data['editorial'] as Map;
      expect(editorial['source'], contains('pending owner editorial review'));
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
          reason: '${draft.id}: evidence must match the exact stated field',
        );
      }
      final sources = editorial['sources'] as List;
      expect(sources, isNotEmpty);
      for (final source in sources.cast<Map<dynamic, dynamic>>()) {
        expect(source['title'], isNotEmpty);
        expect(Uri.parse(source['url'] as String).scheme, 'https');
      }
    }
  });

  test('Batch 08 drafts stay out of real lookup and contextual help', () {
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
          if (_draftIds.contains(matched.entry.id)) {
            expect(matched.entry.data.containsKey('editorial'), isFalse);
          }
        }
      }
    }
  });

  test('Batch 08 published seed contains public whitelist fields only', () {
    expect(published, hasLength(463));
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
    expect(published, hasLength(463));
  });

  test('Batch 08 published seed keeps ambiguous words available manually', () {
    expect(
      drafts
          .where((entry) => !entry.contextual)
          .map((entry) => entry.id)
          .toSet(),
      {
        'halt',
        'physical-conditioning',
        'warm-up',
        'cool-down',
        'feed-ration',
        'disease-isolation',
        'quarantine',
        'cross-contamination',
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
        'Halt the script during its warm-up or cool-down. '
        'The school quarantine ended while the reader preferred isolation. '
        'Conditioning and ration have several meanings.';
    expect(matchDictionaryTerms(ordinary, published), isEmpty);
  });

  test('Batch 08 qualified help honors Known Terms and word boundaries', () {
    const text = 'Compare lead rope, binocular vision, and REM sleep.';
    expect(
      matchDictionaryTerms(text, published).map((match) => match.entry.id),
      ['lead-rope', 'binocular-vision', 'rem-sleep'],
    );
    expect(
      matchDictionaryTerms(
        text,
        published,
        knownTermIds: const {'lead-rope', 'binocular-vision', 'rem-sleep'},
      ),
      isEmpty,
    );
    expect(
      matchDictionaryTerms(
        'A lead roper and binocular visions are different strings.',
        published,
      ).any((match) => _draftIds.contains(match.entry.id)),
      isFalse,
    );
  });

  test('Batch 08 preserves distinct movement, learning, vision, and sleep', () {
    String? selected(String name) =>
        lookupSelectedDictionaryTerm(name, published).exactMatch?.id;
    expect(selected('Halt'), 'halt');
    expect(selected('Square Halt'), 'square-halt');
    expect(selected('Half-Halt'), 'half-halt');
    expect(selected('conditioning'), 'physical-conditioning');
    expect(selected('Classical Conditioning'), 'classical-conditioning');
    expect(selected('Operant Conditioning'), 'operant-conditioning');
    expect(selected('Monocular Vision'), 'monocular-vision');
    expect(selected('Binocular Vision'), 'binocular-vision');
    expect(selected('Visual Adaptation'), 'visual-adaptation');
    expect(selected('Slow-Wave Sleep'), 'slow-wave-sleep');
    expect(selected('Rapid Eye Movement Sleep'), 'rem-sleep');
    expect(selected('isolation'), 'disease-isolation');
    expect(selected('quarantine'), 'quarantine');
    expect(selected('biosecurity'), 'biosecurity');
    final byId = {for (final draft in drafts) draft.id: draft};
    expect(
      byId['slow-wave-sleep']!.strings('synonyms'),
      isNot(contains('non-REM sleep')),
    );
    expect(byId['rem-sleep']!.strings('synonyms'), isNot(contains('REM')));
    expect(
      byId['visual-adaptation']!.strings('synonyms'),
      isNot(anyOf(contains('light adaptation'), contains('dark adaptation'))),
    );
    expect(byId['lead-rope']!.strings('synonyms'), isNot(contains('lead')));
  });
}
