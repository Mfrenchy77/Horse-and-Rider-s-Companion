import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_matcher.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Working Equitation package adds 9 optional Advanced teaching components '
    'without altering published standards or adding new skills',
    () async {
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      expect(skills, hasLength(146));
      CurriculumSkill byId(String id) => skills.firstWhere((s) => s.id == id);

      final expectedOptionalTitles = <String, String>{
        'rider.mounted.half_pass': 'Canter Half-Pass (optional)',
        'horse.mounted.half_pass': 'Canter Half-Pass (optional)',
        'rider.mounted.travers': 'Canter Haunches-In (optional)',
        'horse.mounted.travers': 'Canter Haunches-In (optional)',
        'rider.mounted.rein_back': 'Rein Back to Canter (optional)',
        'horse.mounted.rein_back': 'Rein Back to Canter (optional)',
        'rider.mounted.flying_lead_changes':
            'Linked Flying Changes in Figures (optional)',
        'horse.mounted.flying_lead_changes':
            'Linked Flying Changes in Figures (optional)',
        'rider.mounted.steering_navigation':
            'One-Handed Riding and Rein Handling (optional)',
      };

      for (final entry in expectedOptionalTitles.entries) {
        final skill = byId(entry.key);
        final adv = skill.levels[DifficultyState.Advanced]!;
        expect(
          adv.components.length,
          inInclusiveRange(1, 4),
          reason: entry.key,
        );
        final matched = adv.components
            .where((c) => c.title == entry.value)
            .firstOrNull;
        expect(matched, isNotNull, reason: '${entry.key}: ${entry.value}');
        expect(
          matched!.description.trim(),
          isNotEmpty,
          reason: entry.key,
        );
      }

      // Rider Rein Back component 0 removes awkward "harsh direct canter leaps"
      // wording while preserving walk/trot departure standard.
      final riderReinBack = byId('rider.mounted.rein_back');
      expect(
        riderReinBack
            .levels[DifficultyState.Advanced]!
            .components
            .first
            .description,
        contains('A direct canter departure is optional.'),
      );

      // Steering & Navigation keeps one-handed rein handling distinct from
      // neck reining.
      final steeringText = byId('rider.mounted.steering_navigation')
          .levels[DifficultyState.Advanced]!
          .components
          .firstWhere(
            (c) => c.title == 'One-Handed Riding and Rein Handling (optional)',
          )
          .description;
      expect(steeringText, contains('Neck reining is a separate skill.'));
    },
  );

  test('Working Equitation 13 existing Dictionary clarifications preserve '
      '551-entry public seed and key horsemanship distinctions', () {
    final seedList =
        (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
    expect(seedList, hasLength(551));
    final byId = {for (final item in seedList) item['id'] as String: item};

    expect(
      byId['simple-lead-change']!['usage'],
      contains('USA Working Equitation'),
    );
    expect(byId['canter-pirouette']!['usage'], contains('half turn'));
    expect(byId['half-pass']!['usage'], contains('counterchange of hand'));
    expect(byId['travers']!['usage'], contains('half-circle in travers'));
    expect(
      byId['sliding-stop']!['usage'],
      contains('stop on the hindquarters'),
    );
    expect(byId['overtrack']!['usage'], contains('overstride'));
    expect(byId['halt']!['usage'], contains('immobility'));
    expect(byId['square-halt']!['explanation'], contains('Immobility'));
    expect(byId['rein-contact']!['usage'], contains('on the bridle'));
    expect(byId['engagement']!['definition'], contains('hind legs'));
    expect(byId['collection']!['explanation'], contains('uphill balance'));
    expect(byId['self-carriage']!['usage'], contains('überstreichen'));
    expect(byId['reins']!['usage'], contains('on the left rein'));
  });

  test(
    'Working Equitation 22 Dictionary entries are published in public seed '
    'without private editorial fields and honor all 11 manual-context flags',
    () async {
      final drafts =
          (jsonDecode(
                    File(
                      'curriculum/dictionary/we_new_dictionary_entries.json',
                    ).readAsStringSync(),
                  )
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(drafts, hasLength(22));

      final seedList =
          (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(seedList, hasLength(551));
      final seedById = {
        for (final item in seedList) item['id'] as String: item,
      };
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      final skillIds = skills.map((s) => s.id).toSet();

      const expectedManualIds = {
        'circle',
        'half-circle',
        'figure-eight',
        'centerline',
        'arena-diagonal',
        'track',
        'salute',
        'frame',
        'submission',
        'balance',
        'coefficient',
      };

      final publishedEntries = <DictionaryEntry>[
        for (final item in seedList) DictionaryEntry(item),
      ];

      for (final draft in drafts) {
        final id = draft['id'] as String;
        expect(draft['status'], 'draft', reason: id);
        expect(draft.containsKey('editorial'), isTrue, reason: id);

        final published = seedById[id];
        expect(published, isNotNull, reason: '$id should be published in seed');
        expect(published!['status'], 'published', reason: id);
        expect(published.containsKey('editorial'), isFalse, reason: id);
        expect(
          published['contextual'],
          expectedManualIds.contains(id) ? isFalse : isTrue,
          reason: 'Contextual flag for $id',
        );
        for (final rel
            in (draft['relatedTerms'] as List<dynamic>).cast<String>()) {
          expect(
            seedById.containsKey(rel),
            isTrue,
            reason: '$id references unknown term $rel',
          );
        }
        for (final skillId
            in (draft['skillIds'] as List<dynamic>).cast<String>()) {
          expect(
            skillIds.contains(skillId),
            isTrue,
            reason: '$id references unknown skill $skillId',
          );
        }
      }

      // All 11 manual-context terms must NOT auto-highlight in prose, yet MUST
      // resolve via direct manual lookup.
      for (final id in expectedManualIds) {
        final entry = publishedEntries.firstWhere((e) => e.id == id);
        final autoMatches = matchDictionaryTerms(
          'Practice ${entry.term} calmly in the arena.',
          publishedEntries,
        );
        expect(
          autoMatches.any((m) => m.entry.id == id),
          isFalse,
          reason: '$id must not auto-highlight in contextual text',
        );
        final manualLookup = lookupSelectedDictionaryTerm(
          entry.term,
          publishedEntries,
        );
        expect(
          manualLookup.exactMatch?.id,
          id,
          reason: '$id must remain directly searchable by term',
        );
      }

      // Key alias lookups resolve cleanly without colliding with Trot Diagonal.
      expect(
        lookupSelectedDictionaryTerm(
          'long diagonal',
          publishedEntries,
        ).exactMatch?.id,
        'arena-diagonal',
      );
      expect(
        lookupSelectedDictionaryTerm(
          'trot diagonal',
          publishedEntries,
        ).exactMatch?.id,
        'trot-diagonal',
      );
      expect(
        lookupSelectedDictionaryTerm(
          'centreline',
          publishedEntries,
        ).exactMatch?.id,
        'centerline',
      );
      expect(
        lookupSelectedDictionaryTerm('coeff', publishedEntries).exactMatch?.id,
        'coefficient',
      );
    },
  );
}
