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
  'bracing-horse',
  'pivot-horse',
  'bucking',
  'head-shyness',
  'saddle-horn',
  'ribcage',
  'biomechanics',
  'cross-training',
  'feed-mash',
  'overgrazing',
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
  late List<DictionaryEntry> otherArchives;
  late Map<String, Map<String, dynamic>> skills;

  setUpAll(() {
    List<DictionaryEntry> load(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as List)
            .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
            .toList();
    drafts = load('curriculum/dictionary/batch_09_drafts.json');
    published = load('functions/dictionary_seed.json');
    otherArchives = [
      for (final file in Directory(
        'curriculum/dictionary',
      ).listSync().whereType<File>())
        if (file.path.endsWith('.json') &&
            !file.path.endsWith('/batch_09_drafts.json'))
          ...load(file.path),
    ];
    skills = {
      for (final file in Directory(
        'curriculum/v2',
      ).listSync().whereType<File>())
        if (file.path.split('/').last.startsWith('skills_'))
          for (final raw in jsonDecode(file.readAsStringSync()) as List)
            (raw as Map)['id'] as String: raw.cast<String, dynamic>(),
    };
  });

  test('Batch 09 meanings have unique identities and exact current usage', () {
    expect(drafts, hasLength(10));
    expect(drafts.map((entry) => entry.id).toSet(), _draftIds);
    expect(drafts.map((entry) => entry.slug).toSet(), _draftIds);
    expect(published, hasLength(560));
    expect(
      published.map((entry) => entry.id).toSet().intersection(_draftIds),
      equals(_draftIds),
    );
    expect(
      otherArchives.map((entry) => entry.id).toSet().intersection(_draftIds),
      isEmpty,
    );
    final earlierNames = {
      for (final entry in [
        ...published.where((entry) => !_draftIds.contains(entry.id)),
        ...otherArchives,
      ])
        for (final name in [entry.term, ...entry.strings('synonyms')])
          name.trim().toLowerCase(),
    };
    for (final draft in drafts) {
      for (final name in [draft.term, ...draft.strings('synonyms')]) {
        expect(
          earlierNames,
          isNot(contains(name.trim().toLowerCase())),
          reason: '${draft.id}: already owned by another meaning',
        );
      }
    }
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

  test('Batch 09 drafts stay out of real lookup and contextual help', () {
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

  test('Batch 09 published seed contains public whitelist fields only', () {
    expect(published, hasLength(560));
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
    expect(published, hasLength(560));
  });

  test('Batch 09 published seed keeps ambiguous words available manually', () {
    expect(
      drafts
          .where((entry) => !entry.contextual)
          .map((entry) => entry.id)
          .toSet(),
      {
        'bracing-horse',
        'pivot-horse',
        'bucking',
        'cross-training',
        'feed-mash',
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
        'A pivot in the bracing frame cost ten bucks. '
        'The staff finished cross-training before making a mash.';
    expect(matchDictionaryTerms(ordinary, published), isEmpty);
  });

  test('Batch 09 qualified help honors Known Terms and word boundaries', () {
    const text = 'Compare saddle horn, ribcage, and head-shyness.';
    expect(
      matchDictionaryTerms(text, published).map((match) => match.entry.id),
      ['saddle-horn', 'ribcage', 'head-shyness'],
    );
    expect(
      matchDictionaryTerms(
        text,
        published,
        knownTermIds: const {'saddle-horn', 'ribcage', 'head-shyness'},
      ),
      isEmpty,
    );
    expect(
      matchDictionaryTerms(
        'A saddle horner and ribcaged illustrations are different strings.',
        published,
      ).any((match) => _draftIds.contains(match.entry.id)),
      isFalse,
    );
  });

  test('Batch 09 keeps related movements and anatomy independently named', () {
    String? selected(String name) =>
        lookupSelectedDictionaryTerm(name, published).exactMatch?.id;
    expect(selected('Pivot'), 'pivot-horse');
    expect(selected('Turn on the Forehand'), 'turn-on-the-forehand');
    expect(selected('Turn on the Haunches'), 'turn-on-the-haunches');
    expect(selected('Spin'), 'spin');
    expect(selected('Walk Pirouette'), 'walk-pirouette');
    expect(selected('Bracing'), 'bracing-horse');
    expect(selected('Suppleness'), 'suppleness');
    expect(selected('Bucking'), 'bucking');
    expect(selected('Bolting'), 'bolting');
    expect(selected('Head-Shyness'), 'head-shyness');
    expect(selected('Saddle Horn'), 'saddle-horn');
    expect(selected('Cantle'), 'cantle');
    expect(selected('Ribcage'), 'ribcage');
    expect(selected('Cross-Training'), 'cross-training');
    expect(selected('Classical Conditioning'), 'classical-conditioning');
    expect(selected('Feed Mash'), 'feed-mash');
    expect(selected('Concentrate Feed'), 'concentrate-feed');
    expect(selected('Overgrazing'), 'overgrazing');
    expect(selected('Rotational Grazing'), 'rotational-grazing');
    final byId = {for (final draft in drafts) draft.id: draft};
    expect(byId['pivot-horse']!.strings('synonyms'), isNot(contains('spin')));
    expect(byId['ribcage']!.strings('synonyms'), isNot(contains('barrel')));
    expect(byId['saddle-horn']!.strings('synonyms'), isNot(contains('horn')));
    expect(
      byId['biomechanics']!.strings('synonyms'),
      isNot(contains('mechanics')),
    );
    expect(
      matchDictionaryTerms('The horn sounded loudly.', published),
      isEmpty,
    );
  });
}
