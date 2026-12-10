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
      expect(skills, hasLength(142));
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
        expect(adv.components.last.title, entry.value, reason: entry.key);
        expect(
          adv.components.last.description.trim(),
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
      final steeringText = byId(
        'rider.mounted.steering_navigation',
      ).levels[DifficultyState.Advanced]!.components.last.description;
      expect(steeringText, contains('Neck reining is a separate skill.'));
    },
  );

  test('Working Equitation 13 existing Dictionary clarifications preserve '
      '306-entry public seed and key horsemanship distinctions', () {
    final seedList =
        (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
    expect(seedList, hasLength(306));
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
    'Working Equitation 22 private Dictionary drafts stage cleanly and '
    'simulate a collision-free 328-entry public catalogue with 11 manual terms',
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

      final projected = <DictionaryEntry>[
        for (final item in seedList) DictionaryEntry(item),
      ];

      for (final draft in drafts) {
        final id = draft['id'] as String;
        expect(draft['status'], 'draft', reason: id);
        expect(draft.containsKey('editorial'), isTrue, reason: id);
        expect(
          seedById.containsKey(id),
          isFalse,
          reason:
              '$id must remain private draft until approved for publication',
        );
        expect(
          draft['contextual'],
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

        // Simulate public projection (strip editorial, mark published).
        final publicMap = Map<String, dynamic>.from(draft)
          ..remove('editorial')
          ..['status'] = 'published';
        projected.add(DictionaryEntry(publicMap));
      }

      expect(projected, hasLength(328));

      // All 11 manual-context terms must NOT auto-highlight in prose, yet MUST
      // resolve via direct manual lookup.
      for (final id in expectedManualIds) {
        final entry = projected.firstWhere((e) => e.id == id);
        final autoMatches = matchDictionaryTerms(
          'Practice ${entry.term} calmly in the arena.',
          projected,
        );
        expect(
          autoMatches.any((m) => m.entry.id == id),
          isFalse,
          reason: '$id must not auto-highlight in contextual text',
        );
        final manualLookup = lookupSelectedDictionaryTerm(
          entry.term,
          projected,
        );
        expect(
          manualLookup.exactMatch?.id,
          id,
          reason: '$id must remain directly searchable by term',
        );
      }

      // Key alias lookups resolve cleanly without colliding with Trot Diagonal.
      expect(
        lookupSelectedDictionaryTerm('long diagonal', projected).exactMatch?.id,
        'arena-diagonal',
      );
      expect(
        lookupSelectedDictionaryTerm('trot diagonal', projected).exactMatch?.id,
        'trot-diagonal',
      );
      expect(
        lookupSelectedDictionaryTerm('centreline', projected).exactMatch?.id,
        'centerline',
      );
      expect(
        lookupSelectedDictionaryTerm('coeff', projected).exactMatch?.id,
        'coefficient',
      );
    },
  );
}
