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
    drafts = load('curriculum/dictionary/batch_02_drafts.json');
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

  test(
    'archived draft meanings have stable unique identities and valid links',
    () {
      expect(drafts, hasLength(27));
      final allEntries = [...published, ...drafts];
      expect(drafts.map((entry) => entry.id).toSet(), hasLength(drafts.length));
      expect(
        drafts.map((entry) => entry.slug).toSet(),
        hasLength(drafts.length),
      );
      final allIds = allEntries.map((entry) => entry.id).toSet();
      final nameOwners = <String, String>{};
      for (final entry in allEntries) {
        for (final rawName in [entry.term, ...entry.strings('synonyms')]) {
          final name = rawName.trim().toLowerCase();
          if (nameOwners.containsKey(name)) {
            expect(
              nameOwners[name],
              entry.id,
              reason: 'The name "$name" belongs to another meaning.',
            );
          }
          nameOwners[name] = entry.id;
        }
      }
      for (final entry in drafts) {
        expect(entry.id, matches(RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')));
        expect(entry.slug, matches(RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')));
        expect(entry.definition.trim(), isNotEmpty);
        expect(entry.definition.length, lessThanOrEqualTo(500));
        expect(entry.explanation.trim(), isNotEmpty);
        expect(entry.strings('categories'), isNotEmpty);
        expect(entry.strings('examples'), isNotEmpty);
        expect(entry.strings('skillIds'), isNotEmpty);
        for (final id in entry.strings('skillIds')) {
          expect(
            skillIds,
            contains(id),
            reason: '${entry.id}: unknown skill $id',
          );
        }
        for (final id in entry.strings('relatedTerms')) {
          expect(
            allIds,
            contains(id),
            reason: '${entry.id}: unknown meaning $id',
          );
        }
        expect(entry.data['attributions'], isEmpty);
      }
    },
  );

  test(
    'draft wording never enters contextual matches or manual definitions',
    () {
      for (final entry in drafts) {
        expect(entry.published, isFalse);
        final label = entry.term;
        expect(
          matchDictionaryTerms(label, drafts),
          isEmpty,
          reason: '${entry.id}: archived draft data must remain private.',
        );
        expect(lookupSelectedDictionaryTerm(label, drafts).hasMatch, isFalse);
      }
    },
  );

  test(
    'approved meanings preserve reviewed content and exclude private fields',
    () {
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
      for (final draft in drafts) {
        final live = published.singleWhere((entry) => entry.id == draft.id);
        expect(live.published, isTrue);
        expect(live.data['revision'], 1);
        expect(live.data.keys.toSet().difference(publicFields), isEmpty);
        expect(live.data, {
          for (final field in draft.data.entries)
            if (publicFields.contains(field.key)) field.key: field.value,
          'status': 'published',
        });
        expect(draft.data['editorial'], isNotEmpty);
        // An archive with the same ID must never replace the public record.
        final mixedLookup = lookupSelectedDictionaryTerm(draft.term, [
          ...drafts,
          ...published,
        ]);
        expect(mixedLookup.exactMatch?.published, isTrue);
        expect(mixedLookup.exactMatch?.data, live.data);
      }
    },
  );

  test('published batch respects ambiguous terms and specific vocabulary', () {
    for (final draft in drafts) {
      final lookup = lookupSelectedDictionaryTerm(draft.term, published);
      expect(
        lookup.exactMatch?.id,
        draft.id,
        reason: 'Exact lookup should resolve the reviewed meaning.',
      );
      final matches = matchDictionaryTerms(draft.term, published);
      if (draft.contextual) {
        expect(matches.map((match) => match.entry.id), contains(draft.id));
      } else {
        expect(
          matches.any((match) => match.entry.id == draft.id),
          isFalse,
          reason: 'Ambiguous vocabulary must remain manual-only.',
        );
      }
    }
  });
}
