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
    drafts = load('curriculum/dictionary/batch_07_drafts.json');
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

  test('private Batch 07 identities and exact usage evidence are current', () {
    expect(drafts, hasLength(21));
    expect(draftIds, hasLength(21));
    expect(drafts.map((entry) => entry.slug).toSet(), hasLength(21));
    expect(published, hasLength(449));
    expect(
      published.map((entry) => entry.id).toSet().intersection(draftIds),
      equals(draftIds),
    );
    final meaningIds = published.map((entry) => entry.id).toSet();
    final categories = published
        .expand((entry) => entry.strings('categories'))
        .toSet();
    final nameOwners = <String, String>{};
    for (final entry in published) {
      for (final rawName in [entry.term, ...entry.strings('synonyms')]) {
        final name = rawName.trim().toLowerCase();
        if (nameOwners.containsKey(name)) {
          expect(nameOwners[name], entry.id, reason: 'Shared meaning: $name');
        }
        nameOwners[name] = entry.id;
      }
    }
    for (final entry in drafts) {
      expect(entry.published, isFalse);
      expect(entry.data['revision'], 1);
      expect(entry.data['schemaVersion'], 1);
      expect(entry.id, entry.slug);
      expect(entry.definition.trim(), isNotEmpty);
      expect(entry.definition.length, lessThanOrEqualTo(500));
      expect(entry.strings('skillIds'), isNotEmpty);
      expect(entry.strings('categories').every(categories.contains), isTrue);
      for (final id in entry.strings('skillIds')) {
        expect(skills, contains(id));
      }
      for (final id in entry.strings('relatedTerms')) {
        expect(
          meaningIds,
          contains(id),
          reason: '${entry.id}: unresolved meaning',
        );
      }
      final editorial = entry.data['editorial'] as Map;
      final usages = editorial['curriculumUsage'] as List;
      expect(usages, isNotEmpty);
      for (final raw in usages) {
        final usage = raw as Map;
        expect(entry.strings('skillIds'), contains(usage['skillId']));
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
          reason: '${entry.id}: evidence must match the stated current field',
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

  test(
    'drafts stay out of real lookup and autolinking, even in a mixed list',
    () {
      final mixed = [...drafts, ...published];
      for (final draft in drafts) {
        for (final term in [draft.term, ...draft.strings('synonyms')]) {
          expect(lookupSelectedDictionaryTerm(term, drafts).hasMatch, isFalse);
          expect(matchDictionaryTerms(term, drafts), isEmpty);
          final match = lookupSelectedDictionaryTerm(term, mixed).exactMatch;
          expect(match?.id, draft.id);
          expect(match?.published, isTrue);
          expect(match?.data.containsKey('editorial'), isFalse);
          for (final match in matchDictionaryTerms(term, mixed)) {
            expect(match.entry.published, isTrue);
            if (draftIds.contains(match.entry.id)) {
              expect(match.entry.data.containsKey('editorial'), isFalse);
            }
          }
        }
      }
    },
  );

  test(
    'approved public seed preserves reviewed content and only public fields',
    () {
      expect(published, hasLength(449));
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
        final projected = published.singleWhere(
          (entry) => entry.id == draft.id,
        );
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
      expect(published, hasLength(449));
    },
  );

  test(
    'published meanings resolve aliases and honor every manual-only decision',
    () {
      expect(
        drafts
            .where((entry) => !entry.contextual)
            .map((entry) => entry.id)
            .toSet(),
        {
          'saddle-panel',
          'saddle-d-ring',
          'trailer-divider',
          'hoof-rasp',
          'hoof-nippers',
          'muzzle-body',
          'sensory-whiskers',
          'stimulus-learning',
          'mucking-out',
          'bedding-horse',
          'saline-wound-care',
          'veterinary-triage',
        },
      );
      for (final draft in drafts) {
        for (final term in [draft.term, ...draft.strings('synonyms')]) {
          expect(
            lookupSelectedDictionaryTerm(term, published).exactMatch?.id,
            draft.id,
            reason: 'Public lookup: $term',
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
      const ordinaryText =
          'Triage the reports beside the panel divider. '
          'Pack the bedding, D-rings and nippers; the stimulus was unrelated.';
      expect(matchDictionaryTerms(ordinaryText, published), isEmpty);
    },
  );

  test(
    'walk and canter pirouettes remain distinct and Known Terms is per meaning',
    () {
      for (final term in [
        'Walk Pirouette',
        'pirouette in walk',
        'half-pirouette in walk',
      ]) {
        expect(
          lookupSelectedDictionaryTerm(term, published).exactMatch?.id,
          'walk-pirouette',
        );
      }
      for (final term in [
        'Canter Pirouette',
        'pirouette in canter',
        'half-pirouette in canter',
      ]) {
        expect(
          lookupSelectedDictionaryTerm(term, published).exactMatch?.id,
          'canter-pirouette',
        );
      }
      expect(
        lookupSelectedDictionaryTerm('pirouette', published).exactMatch,
        isNull,
      );
      const text = 'Compare a walk pirouette with a canter pirouette.';
      expect(
        matchDictionaryTerms(text, published).map((match) => match.entry.id),
        ['walk-pirouette', 'canter-pirouette'],
      );
      expect(
        matchDictionaryTerms(
          text,
          published,
          knownTermIds: const {'walk-pirouette'},
        ).map((match) => match.entry.id),
        ['canter-pirouette'],
      );
      expect(
        matchDictionaryTerms(
          text,
          published,
          knownTermIds: const {'walk-pirouette', 'canter-pirouette'},
        ),
        isEmpty,
      );
      expect(
        lookupSelectedDictionaryTerm(
          'Turn on the Haunches',
          published,
        ).exactMatch?.id,
        'turn-on-the-haunches',
      );
    },
  );
}
