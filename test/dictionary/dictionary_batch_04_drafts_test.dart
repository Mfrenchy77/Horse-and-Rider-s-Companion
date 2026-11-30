import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';

void main() {
  late List<DictionaryEntry> drafts;
  late List<DictionaryEntry> published;
  late Set<String> skillIds;

  setUpAll(() {
    List<DictionaryEntry> load(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as List)
            .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
            .toList();
    drafts = load('curriculum/dictionary/batch_04_drafts.json');
    published = load('functions/dictionary_seed.json');
    skillIds = {
      for (final file in Directory(
        'curriculum/v2',
      ).listSync().whereType<File>())
        if (file.path.split('/').last.startsWith('skills_'))
          for (final raw in jsonDecode(file.readAsStringSync()) as List)
            (raw as Map)['id'] as String,
    };
  });

  test('archived meanings have distinct identities and resolvable links', () {
    expect(drafts, hasLength(25));
    final entries = [...published, ...drafts];
    final ids = entries.map((entry) => entry.id).toSet();
    expect(drafts.map((entry) => entry.id).toSet(), hasLength(drafts.length));
    expect(drafts.map((entry) => entry.slug).toSet(), hasLength(drafts.length));
    final nameOwners = <String, String>{};
    for (final entry in entries) {
      for (final rawName in [entry.term, ...entry.strings('synonyms')]) {
        final name = rawName.trim().toLowerCase();
        if (nameOwners.containsKey(name)) {
          expect(nameOwners[name], entry.id, reason: 'Shared meaning: $name');
        }
        nameOwners[name] = entry.id;
      }
    }
    for (final entry in drafts) {
      expect(entry.definition.trim(), isNotEmpty);
      expect(entry.definition.length, lessThanOrEqualTo(500));
      expect(entry.strings('skillIds'), isNotEmpty);
      for (final id in entry.strings('skillIds')) {
        expect(
          skillIds,
          contains(id),
          reason: '${entry.id}: unknown skill $id',
        );
      }
      for (final id in entry.strings('relatedTerms')) {
        expect(ids, contains(id), reason: '${entry.id}: unknown meaning $id');
      }
      expect(entry.data['attributions'], isEmpty);
    }
  });

  test(
    'unpublished wording stays out of public lookup and contextual help',
    () {
      for (final entry in drafts) {
        expect(entry.published, isFalse);
        expect(matchDictionaryTerms(entry.term, drafts), isEmpty);
        expect(
          lookupSelectedDictionaryTerm(entry.term, drafts).hasMatch,
          isFalse,
        );
      }
    },
  );

  test('approved meanings expose only the reviewed public projection', () {
    const publicFields = {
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
      final updates = wordingUpdates[draft.id];
      final expected = <String, dynamic>{
        for (final field in draft.data.entries)
          if (publicFields.contains(field.key)) field.key: field.value,
        'status': 'published',
        if (updates != null) ...{
          for (final entry in updates.entries)
            entry.key: (entry.value as Map)['after'],
          'revision': (draft.data['revision'] as int) + 1,
        },
      };
      expect(live.published, isTrue);
      expect(live.data['revision'], expected['revision']);
      expect(live.data.keys.toSet().difference(publicFields), isEmpty);
      expect(live.data, expected);
      expect(draft.data['editorial'], isNotEmpty);
      // Historical draft content must not replace its approved public meaning.
      final mixedLookup = lookupSelectedDictionaryTerm(draft.term, [
        ...drafts,
        ...published,
      ]);
      expect(mixedLookup.exactMatch?.published, isTrue);
      expect(mixedLookup.exactMatch?.data, live.data);
    }
  });

  test('published meanings preserve manual lookup and ambiguity decisions', () {
    for (final entry in drafts) {
      expect(
        lookupSelectedDictionaryTerm(entry.term, published).exactMatch?.id,
        entry.id,
        reason: 'Exact lookup should find the approved ${entry.id} meaning.',
      );
      final matches = matchDictionaryTerms(entry.term, published);
      expect(
        matches.any((match) => match.entry.id == entry.id),
        entry.contextual,
        reason: 'Respect the reviewed context setting for ${entry.id}.',
      );
    }
  });
}
