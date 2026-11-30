import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';

void main() {
  late List<DictionaryEntry> drafts;
  late List<DictionaryEntry> updates;
  late List<DictionaryEntry> published;
  late Set<String> skillIds;

  setUpAll(() {
    List<DictionaryEntry> load(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as List)
            .map((raw) => DictionaryEntry((raw as Map).cast<String, dynamic>()))
            .toList();
    drafts = load('curriculum/dictionary/batch_05_drafts.json');
    updates = load('curriculum/dictionary/batch_05_updates.json');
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

  test('draft meanings have distinct identities and resolvable links', () {
    expect(drafts, isNotEmpty);
    final entries = [...published, ...drafts];
    final ids = entries.map((entry) => entry.id).toSet();
    expect(ids, hasLength(entries.length));
    expect(
      entries.map((entry) => entry.slug).toSet(),
      hasLength(entries.length),
    );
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
        expect(published.any((live) => live.id == entry.id), isFalse);
        expect(matchDictionaryTerms(entry.term, drafts), isEmpty);
        expect(
          lookupSelectedDictionaryTerm(entry.term, drafts).hasMatch,
          isFalse,
        );
      }
    },
  );

  test('review preview preserves manual lookup and ambiguity decisions', () {
    final preview = [
      ...published,
      for (final entry in drafts)
        DictionaryEntry({...entry.data, 'status': 'published'}),
    ];
    for (final entry in drafts) {
      expect(
        lookupSelectedDictionaryTerm(entry.term, preview).exactMatch?.id,
        entry.id,
        reason: 'Exact lookup should find ${entry.id} after approval.',
      );
      final matches = matchDictionaryTerms(entry.term, preview);
      expect(
        matches.any((match) => match.entry.id == entry.id),
        entry.contextual,
        reason: 'Respect the reviewed context setting for ${entry.id}.',
      );
    }
  });

  test('canonical rename preserves the meaning identity and stays private', () {
    expect(updates, hasLength(1));
    final update = updates.single;
    final previous = published.singleWhere((entry) => entry.id == update.id);
    expect(update.id, 'travers');
    expect(update.slug, previous.slug);
    expect(update.term, 'Haunches-In');
    expect(update.published, isFalse);
    expect(update.data['revision'], (previous.data['revision'] as int) + 1);
    expect(update.strings('synonyms'), contains('Travers'));
    expect(update.data['editorial'], isNotEmpty);
    expect(matchDictionaryTerms('Travers', updates), isEmpty);
    expect(
      lookupSelectedDictionaryTerm('Travers', [
        ...published,
        ...updates,
      ]).exactMatch?.data,
      previous.data,
    );

    final preview = [
      ...published.where((entry) => entry.id != update.id),
      for (final entry in drafts)
        DictionaryEntry({...entry.data, 'status': 'published'}),
      DictionaryEntry({...update.data, 'status': 'published'}),
    ];
    final ids = preview.map((entry) => entry.id).toSet();
    for (final term in ['Travers', 'Haunches-In']) {
      final match = lookupSelectedDictionaryTerm(term, preview).exactMatch;
      expect(match?.id, previous.id);
      expect(match?.slug, previous.slug);
      expect(match?.term, 'Haunches-In');
    }
    for (final related in update.strings('relatedTerms')) {
      expect(ids, contains(related));
    }
    for (final skillId in update.strings('skillIds')) {
      expect(skillIds, contains(skillId));
    }
  });
}
