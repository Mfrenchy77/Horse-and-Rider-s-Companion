import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';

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
    drafts = load('curriculum/dictionary/batch_06_drafts.json');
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

  test('Batch 06 archive has distinct meanings and current usage evidence', () {
    expect(drafts, hasLength(26));
    expect(published, hasLength(288));
    expect(drafts.map((entry) => entry.id).toSet(), hasLength(26));
    final ids = published.map((entry) => entry.id).toSet();
    for (final entry in drafts) {
      expect(entry.published, isFalse);
      expect(entry.data['revision'], 1);
      expect(entry.id, entry.slug);
      expect(entry.definition.length, lessThanOrEqualTo(500));
      expect(entry.strings('skillIds'), isNotEmpty);
      for (final id in entry.strings('skillIds')) {
        expect(skills, contains(id));
      }
      for (final id in entry.strings('relatedTerms')) {
        expect(ids, contains(id), reason: '${entry.id}: unresolved meaning');
      }
      final editorial = entry.data['editorial'] as Map;
      final usages = editorial['curriculumUsage'] as List;
      expect(usages, isNotEmpty);
      for (final raw in usages) {
        final usage = raw as Map;
        final file = File(usage['file'] as String);
        final records = jsonDecode(file.readAsStringSync()) as List;
        final record =
            (records.singleWhere(
                      (raw) => (raw as Map)['id'] == usage['skillId'],
                    )
                    as Map)
                .cast<String, dynamic>();
        expect(
          _fieldValue(record, usage['field'] as String),
          contains(usage['phrase'] as String),
          reason: '${entry.id}: editorial evidence must match current text',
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

  test('private archive is excluded from lookup and contextual matching', () {
    for (final entry in drafts) {
      expect(matchDictionaryTerms(entry.term, drafts), isEmpty);
      expect(
        lookupSelectedDictionaryTerm(entry.term, drafts).hasMatch,
        isFalse,
      );
    }
  });

  test('approved Batch 06 meanings expose only their public projection', () {
    const fields = {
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
      final live = published.singleWhere((entry) => entry.id == draft.id);
      final wording = wordingUpdates[draft.id];
      final expected = <String, dynamic>{
        for (final field in draft.data.entries)
          if (fields.contains(field.key)) field.key: field.value,
        'status': 'published',
        if (wording != null) ...{
          for (final entry in wording.entries)
            entry.key: (entry.value as Map)['after'],
          'revision': (draft.data['revision'] as int) + 1,
        },
      };
      expect(live.published, isTrue);
      expect(live.data.keys.toSet().difference(fields), isEmpty);
      expect(live.data, expected);
      expect(live.data, isNot(contains('editorial')));
      final lookup = lookupSelectedDictionaryTerm(draft.term, [
        ...drafts,
        ...published,
      ]);
      expect(lookup.exactMatch?.data, live.data);
    }
  });

  test('reviewed ambiguous aliases remain manual-only and still resolve', () {
    expect(
      drafts.where((entry) => !entry.contextual).map((e) => e.id).toSet(),
      {
        'pastern-dermatitis',
        'cooler-rug',
        'behind-the-vertical',
        'turnout',
        'spooking',
        'bolting',
        'tack',
        'body-clipping',
      },
    );
    for (final draft in drafts) {
      for (final term in [draft.term, ...draft.strings('synonyms')]) {
        expect(
          lookupSelectedDictionaryTerm(term, published).exactMatch?.id,
          draft.id,
          reason: 'Manual lookup: $term',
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
        'Put scratches on the tack board beside the cooler. '
        'Turnout was high. A spook in a clipped video was bolting a door.';
    expect(matchDictionaryTerms(ordinaryText, published), isEmpty);
  });

  test('walk vocabulary matches precisely and respects Known Terms', () {
    const text = 'Compare collected walk, extended walk, and overtrack.';
    final matches = matchDictionaryTerms(text, published);
    expect(matches.map((match) => match.entry.id), [
      'collected-walk',
      'extended-walk',
      'overtrack',
    ]);
    expect(
      matchDictionaryTerms(
        text,
        published,
        knownTermIds: const {'collected-walk', 'extended-walk', 'overtrack'},
      ),
      isEmpty,
    );
    expect(
      lookupSelectedDictionaryTerm('overreaching', published).exactMatch?.id,
      'overreaching',
    );
  });
}
