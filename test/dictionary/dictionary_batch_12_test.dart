import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_matcher.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';

void main() {
  late List<DictionaryEntry> seedEntries;
  late Map<String, DictionaryEntry> byId;
  late List<Map<String, dynamic>> rawSeed;

  setUpAll(() {
    rawSeed =
        (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
    seedEntries = rawSeed.map(DictionaryEntry.new).toList();
    byId = {for (final entry in seedEntries) entry.id: entry};
  });

  test(
    'Batch 12 public seed entries publish cleanly without private notes',
    () {
    expect(seedEntries, hasLength(493));
    const expectedContextual = {
      'breakaway-link': true,
      'manger': true,
      'waterer': true,
      'horse-blanket': true,
      'bit': false,
      'equine-soundness': false,
      'palpation': true,
      'pawing': false,
    };

    for (final entry in expectedContextual.entries) {
      final raw = rawSeed.singleWhere((item) => item['id'] == entry.key);
      expect(raw['status'], 'published', reason: entry.key);
      expect(raw['contextual'], entry.value, reason: entry.key);
      expect(raw.containsKey('editorial'), isFalse, reason: entry.key);
    }

    final breakaway = byId['breakaway-link']!;
    expect(
      breakaway.text('explanation').toLowerCase(),
      allOf(contains('hand'), contains('breakaway halter')),
    );

    final drafts =
        (jsonDecode(
                  File(
                    'curriculum/dictionary/batch_12_drafts.json',
                  ).readAsStringSync(),
                )
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
    expect(drafts, hasLength(8));
    for (final draft in drafts) {
      expect(draft['status'], 'draft');
    }
  });

  test('Batch 12 contextual links and manual lookup match philosophies', () {
    final mangerMatches = matchDictionaryTerms(
      'Clean buckets/mangers daily before feeding.',
      seedEntries,
    );
    expect(mangerMatches.map((m) => m.entry.id), contains('manger'));

    final blanketMatches = matchDictionaryTerms(
      'Safe handling while fitting, putting on, and removing horse blankets.',
      seedEntries,
    );
    expect(blanketMatches.map((m) => m.entry.id), contains('horse-blanket'));

    final palpationMatches = matchDictionaryTerms(
      'Palpating digital pulses and light limb palpation help catch '
      'heat early.',
      seedEntries,
    );
    expect(
      palpationMatches.where((m) => m.entry.id == 'palpation'),
      hasLength(1),
    );

    final vehicleMatches = matchDictionaryTerms(
      'Check harness fit and vehicle soundness before driving.',
      seedEntries,
    );
    expect(
      vehicleMatches.map((m) => m.entry.id),
      isNot(contains('equine-soundness')),
    );

    final manualMatches = matchDictionaryTerms(
      'Wait a bit and watch for pawing near the trailer.',
      seedEntries,
    );
    expect(
      manualMatches.map((m) => m.entry.id),
      allOf(isNot(contains('bit')), isNot(contains('pawing'))),
    );

    final bitResults = DictionaryRepository.search(seedEntries, query: 'Bit');
    expect(bitResults.any((entry) => entry.id == 'bit'), isTrue);
  });
}
