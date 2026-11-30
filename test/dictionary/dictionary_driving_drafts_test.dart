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
  late List<DictionaryEntry> preview;
  late Map<String, Map<String, dynamic>> skills;

  setUpAll(() {
    List<DictionaryEntry> load(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as List)
            .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
            .toList();
    drafts = load('curriculum/dictionary/driving_drafts.json');
    published = load('functions/dictionary_seed.json');
    preview = [
      ...published,
      for (final draft in drafts)
        DictionaryEntry({
          for (final field in draft.data.entries)
            if (_publicFields.contains(field.key)) field.key: field.value,
          'status': 'published',
        }),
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

  test(
    'Driving drafts have unique identities and precise curriculum evidence',
    () {
      expect(drafts, hasLength(9));
      expect(published, hasLength(235));
      final draftIds = drafts.map((entry) => entry.id).toSet();
      expect(draftIds, hasLength(drafts.length));
      expect(
        drafts.map((entry) => entry.slug).toSet(),
        hasLength(drafts.length),
      );
      expect(
        published.map((entry) => entry.id).toSet().intersection(draftIds),
        isEmpty,
      );
      final meaningIds = preview.map((entry) => entry.id).toSet();
      final nameOwners = <String, String>{};
      for (final entry in preview) {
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
    final draftIds = drafts.map((entry) => entry.id).toSet();
    for (final draft in drafts) {
      for (final name in [draft.term, ...draft.strings('synonyms')]) {
        expect(lookupSelectedDictionaryTerm(name, drafts).hasMatch, isFalse);
        expect(matchDictionaryTerms(name, drafts), isEmpty);
        final mixed = [...drafts, ...published];
        expect(
          draftIds.contains(
            lookupSelectedDictionaryTerm(name, mixed).exactMatch?.id,
          ),
          isFalse,
        );
        expect(
          matchDictionaryTerms(
            name,
            mixed,
          ).any((match) => draftIds.contains(match.entry.id)),
          isFalse,
        );
      }
    }
  });

  test('Driving review uses only public-whitelist in-memory projections', () {
    for (final draft in drafts) {
      final projected = preview.singleWhere((entry) => entry.id == draft.id);
      expect(projected.published, isTrue);
      expect(projected.data.keys.toSet().difference(_publicFields), isEmpty);
      expect(projected.data, {
        for (final field in draft.data.entries)
          if (_publicFields.contains(field.key)) field.key: field.value,
        'status': 'published',
      });
      expect(projected.data, isNot(contains('editorial')));
      expect(draft.data['editorial'], isNotEmpty);
    }
    expect(drafts.every((entry) => !entry.published), isTrue);
    expect(published, hasLength(235));
  });

  test('Driving preview keeps ambiguous vocabulary manual-only', () {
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
          lookupSelectedDictionaryTerm(name, preview).exactMatch?.id,
          draft.id,
        );
      }
      expect(
        matchDictionaryTerms(
          draft.term,
          preview,
        ).any((match) => match.entry.id == draft.id),
        draft.contextual,
      );
    }
    const ordinary =
        'The test harness collects traces. The groom inspected a shaft. '
        'They were putting to a vote what to do before taking out the bins.';
    expect(matchDictionaryTerms(ordinary, preview), isEmpty);
  });

  test('harness and riding meanings remain distinct and honor Known Terms', () {
    const text =
        'Compare driving breastcollar, harness breeching, and driving pole.';
    expect(matchDictionaryTerms(text, preview).map((match) => match.entry.id), [
      'driving-breastcollar',
      'harness-breeching',
      'driving-pole',
    ]);
    expect(
      matchDictionaryTerms(
        text,
        preview,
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
        preview,
      ).map((match) => match.entry.id),
      ['driving-breastcollar', 'breastplate'],
    );
    expect(
      matchDictionaryTerms(
        'Check harness breeching and the trailer breeching bar.',
        preview,
      ).map((match) => match.entry.id),
      ['harness-breeching', 'trailer-butt-bar'],
    );
    expect(
      lookupSelectedDictionaryTerm('breastcollar', preview).exactMatch?.id,
      'breastplate',
    );
    expect(
      lookupSelectedDictionaryTerm('breeching bar', preview).exactMatch?.id,
      'trailer-butt-bar',
    );
    expect(
      lookupSelectedDictionaryTerm('ground driving', preview).exactMatch?.id,
      'ground-driving',
    );
    expect(
      lookupSelectedDictionaryTerm('garrocha', preview).exactMatch?.id,
      'garrocha',
    );
  });
}
