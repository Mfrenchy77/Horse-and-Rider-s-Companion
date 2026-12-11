// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';

void main() {
  group('Published Dictionary seed cross-reference & matching integrity', () {
    late List<DictionaryEntry> seedEntries;
    late Set<String> seedIds;
    late Set<String> curriculumSkillIds;

    setUpAll(() {
      final raw =
          jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
              as List<dynamic>;
      seedEntries = raw
          .map((item) => DictionaryEntry((item as Map).cast<String, dynamic>()))
          .toList();
      seedIds = seedEntries.map((e) => e.id).toSet();

      const skillFiles = [
        'curriculum/v2/skills_rider_husbandry.json',
        'curriculum/v2/skills_rider_in_hand.json',
        'curriculum/v2/skills_rider_mounted.json',
        'curriculum/v2/skills_rider_driving.json',
        'curriculum/v2/skills_rider_theory.json',
        'curriculum/v2/skills_horse_in_hand.json',
        'curriculum/v2/skills_horse_mounted.json',
        'curriculum/v2/skills_horse_driving.json',
      ];
      curriculumSkillIds = <String>{};
      for (final path in skillFiles) {
        final skills =
            jsonDecode(File(path).readAsStringSync()) as List<dynamic>;
        for (final skill in skills) {
          curriculumSkillIds.add((skill as Map)['id'] as String);
        }
      }
    });

    test(
      'every seed entry has unique id/slug, valid skillIds, and valid relatedTerms',
      () {
        expect(seedEntries, hasLength(570));
        expect(seedIds, hasLength(seedEntries.length));
        expect(
          seedEntries.map((e) => e.slug).toSet(),
          hasLength(seedEntries.length),
        );

        final nameOwners = <String, Set<String>>{};
        for (final entry in seedEntries) {
          for (final rawName in [entry.term, ...entry.strings('synonyms')]) {
            final key = rawName.trim().toLowerCase();
            if (key.isEmpty) continue;
            nameOwners.putIfAbsent(key, () => <String>{}).add(entry.id);
          }
          expect(
            entry.published,
            isTrue,
            reason: '${entry.id} must be published',
          );
          expect(entry.term.trim(), isNotEmpty);
          expect(entry.definition.trim(), isNotEmpty);
          expect(entry.explanation.trim(), isNotEmpty);
          expect(entry.strings('categories'), isNotEmpty);
          expect(entry.strings('examples'), isNotEmpty);
          // Standalone competition/scoring entries without a direct skill
          // target are asserted as an exact reviewed allowlist below.
          for (final skillId in entry.strings('skillIds')) {
            expect(
              curriculumSkillIds.contains(skillId),
              isTrue,
              reason: '${entry.id} references unknown skillId $skillId',
            );
          }
          for (final relatedId in entry.strings('relatedTerms')) {
            expect(
              seedIds.contains(relatedId),
              isTrue,
              reason: '${entry.id} references unknown relatedTerm $relatedId',
            );
          }
        }

        final collisions = nameOwners.entries
            .where((e) => e.value.length > 1)
            .toList();
        expect(
          collisions,
          isEmpty,
          reason: 'Terms and synonyms must not collide across meanings',
        );

        final emptySkillIds = seedEntries
            .where((e) => e.strings('skillIds').isEmpty)
            .map((e) => e.id)
            .toSet();
        expect(
          emptySkillIds,
          {
            'collective-marks',
            'coefficient',
            'directive-idea',
            'clear-round',
            'eventing',
            'combined-test',
            'minimum-eligibility-requirement',
            'reining',
            'maneuver-score-reining',
            'penalty-reining',
            'zero-score-reining',
            'no-score-reining',
            'freestyle-reining',
            'working-cow-horse',
            'ranch-riding',
            'versatility-ranch-horse',
            'off-pattern',
            'barrel-racing',
            'divisional-barrel-racing',
            'no-time-barrel-racing',
            'exhibition-run-barrel-racing',
            'alleyway-arena',
            'pole-bending',
            'gymkhana',
            'equestrian-vaulting',
            'vaulting-barrel',
            'vaulting-compulsories',
            'vaulting-freestyle',
            'vaulting-technical-test',
            'pas-de-deux-vaulting',
            'polo',
            'arena-polo',
            'chukker',
            'polo-pony',
            'line-of-the-ball-polo',
            'right-of-way-polo',
            'ride-off-polo',
            'hook-polo',
            'polo-handicap',
            'cutting',
            'hot-quit-cutting',
            'time-line-cutting',
            'roping',
            'team-roping',
            'breakaway-roping',
            'roping-box',
            'barrier-roping',
            'western-pleasure',
            'equine-assisted-services',
            'therapeutic-riding',
            'hippotherapy',
            'para-equestrian',
            'dressage',
            'western-dressage',
            'dressage-test',
            'musical-freestyle',
            'scribe',
            'test-caller',
            'show-jumping',
            'hunter-derby',
            'knockdown',
            'english-pleasure',
            'foul-line-sorting',
            'dirty-cattle',
            'mounted-games',
            'relay-mounted-games',
            'changeover-area-mounted-games',
            'combined-driving',
            'driving-marathon',
            'saddle-seat',
            'three-gaited',
            'five-gaited',
            'park-show-class',
            'fine-harness',
            'roadster-show-class',
          },
          reason:
              'Empty skillIds must match the exact reviewed standalone '
              'competition/scoring allowlist',
        );

        final nonContextualIds = seedEntries
            .where((e) => !e.contextual)
            .map((e) => e.id)
            .toSet();
        expect(nonContextualIds, {
          'walk',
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
          'vertical-jump',
          'ground-line',
          'bounce-jump',
          'refusal',
          'optimum-time',
          'cross-country-eventing',
          'bank-jump',
          'drop-jump',
          'ditch-jump',
          'skinny-jump',
          'corner-jump',
          'table-jump',
          'trakehner-jump',
          'coffin-jump',
          'optimum-time-eventing',
          'speed-faults-eventing',
          'minimum-eligibility-requirement',
          'coop-jump',
          'rolltop-jump',
          'reining-pattern',
          'rundown-reining',
          'pattern-entry-reining',
          'hesitation-reining',
          'maneuver-score-reining',
          'penalty-reining',
          'zero-score-reining',
          'no-score-reining',
          'overspin-reining',
          'underspin-reining',
          'degree-of-difficulty-reining',
          'reined-work',
          'boxing-cattle',
          'fence-work-cattle',
          'fence-turn-cattle',
          'circling-a-cow',
          'cow-sense',
          'point-of-balance-livestock',
          'versatility-ranch-horse',
          'off-pattern',
          'crewing-endurance',
          'crew-point-endurance',
          'loop-endurance',
          'mandatory-out-of-competition-period',
          'barrel-pattern-marker',
          'divisional-barrel-racing',
          'no-time-barrel-racing',
          'rate-barrel-racing',
          'pocket-barrel-racing',
          'exhibition-run-barrel-racing',
          'alleyway-arena',
          'lunger-vaulting',
          'vaulting-compulsories',
          'vaulting-freestyle',
          'vaulting-technical-test',
          'pas-de-deux-vaulting',
          'line-of-the-ball-polo',
          'right-of-way-polo',
          'ride-off-polo',
          'hook-polo',
          'polo-handicap',
          'cutting',
          'deep-cut-cutting',
          'hot-quit-cutting',
          'time-line-cutting',
          'roping',
          'header-roping',
          'heeler-roping',
          'dally-roping',
          'barrier-roping',
          'honda-lariat',
          'quarter-system-showmanship',
          'equine-assisted-services',
          'horse-leader-therapeutic',
          'scribe',
          'liverpool-jump',
          'chip-jumping',
          'foul-line-sorting',
          'sorter-cattle',
          'western-riding-class',
          'relay-mounted-games',
          'handover-mounted-games',
          'changeover-area-mounted-games',
          'driving-marathon',
          'cones-driving',
          'marathon-obstacle-driving',
          'slow-gait-saddlebred',
          'park-show-class',
          'roadster-show-class',
          'separation-anxiety',
          'napping-riding',
          'right-of-way-trail',
          'singletrack',
          'trail-marker',
          'wash-trail',
          'deadfall',
          'highline-horse',
          'pannier-horse',
          'saddlebags',
          'trail-challenge',
          'back-through',
          'competitive-trail-riding',
          'limited-distance',
          'pace-speed',
          'ride-time-window',
          'rider-card',
          'pulse-and-respiration-check',
          'fit-to-continue',
          'hold-time',
          'ride-time',
          'ride-completion',
          'best-condition',
          'green',
          'collection',
          'poll',
          'aids',
          'bend',
          'flexion',
          'choke',
          'flooding',
          'engagement',
          'stifle',
          'hoof-frog',
          'curb-bit',
          'gait-suspension',
          'rack-gait',
          'fox-trot-gait',
          'concentrate-feed',
          'saddle-gullet',
          'croup',
          'loins',
          'flank-horse',
          'barrel-horse',
          'neck-crest',
          'hoof-sole',
          'shaping-learning',
          'generalization-learning',
          'punishment-learning',
          'serpentine',
          'spin',
          'halter',
          'mouth-bars',
          'saddle-flocking',
          'saddle-bridging',
          'lumbar-spine',
          'sensitization-learning',
          'overshadowing-learning',
          'overreaching',
          'passage',
          'throatlatch-body',
          'throatlash-bridle',
          'neck-strap-riding',
          'spur-riding',
          'riding-whip',
          'brushing-limb-contact',
          'medication-withdrawal-period',
          'pace-gait',
          'related-distance-jumping',
          'jumping-combination',
          'pastern-dermatitis',
          'cooler-rug',
          'behind-the-vertical',
          'turnout',
          'spooking',
          'bolting',
          'tack',
          'body-clipping',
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
          'driving-harness',
          'driving-traces',
          'vehicle-shafts',
          'hitching-driving',
          'unhitching-driving',
          'driving-groom',
          'halt',
          'physical-conditioning',
          'warm-up',
          'cool-down',
          'feed-ration',
          'disease-isolation',
          'quarantine',
          'cross-contamination',
          'bracing-horse',
          'pivot-horse',
          'bucking',
          'cross-training',
          'feed-mash',
          'paddock',
          'balking',
          'jigging',
          'falling-in',
          'falling-out',
          'behind-the-leg',
          'rider-pelvis',
          'training-periodization',
          'lay-up-horse',
          'rollback',
          'driving-turnout',
          'footing',
          'stride',
          'bit',
          'equine-soundness',
          'pawing',
        });

        final leakedPattern = RegExp(
          'contextual=|manual Define|Welfare and safety note:|'
          'Clinical and welfare caution:|Welfare caution:|curriculum/v2',
          caseSensitive: false,
        );
        for (final entry in seedEntries) {
          final combinedText = [
            entry.definition,
            entry.explanation,
            entry.text('usage'),
            entry.text('regionalUsage'),
            ...entry.strings('examples'),
          ].join(' ');
          expect(
            leakedPattern.hasMatch(combinedText),
            isFalse,
            reason:
                '${entry.id} must not expose internal audit/technical strings',
          );
          expect(
            entry.definition.length,
            lessThanOrEqualTo(500),
            reason: '${entry.id} definition must stay concise',
          );
          for (final ex in entry.strings('examples')) {
            expect(
              ex.length,
              lessThanOrEqualTo(240),
              reason: '${entry.id} examples must fit validation limit',
            );
          }
        }
      },
    );

    test(
      'Batch 2 and Wave 3 terms auto-highlight cleanly while ambiguous standalone words stay quiet',
      () {
        // Bare/ambiguous terms must NOT auto-highlight in ordinary language.
        final ambiguous = matchDictionaryTerms(
          'Please contact support about posting aids, cues, a green collection, '
          'a poll, a diagonal line, backing up, a founder, a simple change, '
          'a transition, a lunge, bend, knee flexion, choke, flooding, '
          'engagement, or a lead.',
          seedEntries,
        );
        expect(ambiguous, isEmpty);

        // Specific Batch 2 equestrian terms & synonyms DO auto-highlight.
        final hits = matchDictionaryTerms(
          'Check your cinch and TPR, then work on rhythm, rein contact, '
          'pressure-and-release, and self-carriage.',
          seedEntries,
        );
        expect(hits.map((m) => m.entry.id), [
          'girth-cinch',
          'vital-signs-tpr',
          'rhythm',
          'rein-contact',
          'negative-reinforcement',
          'self-carriage',
        ]);

        // Wave 3 Priority A/B/C terms + upgraded hyphen/plural variants highlight cleanly.
        final wave3Hits = matchDictionaryTerms(
          'Develop an independent seat and two-point position before learning '
          'rein back, avoiding learned helplessness, checking for colic and '
          'laminitis, and respecting half-halts and ground-tying.',
          seedEntries,
          maxMatches: 12,
        );
        expect(
          wave3Hits.map((m) => m.entry.id),
          containsAll([
            'independent-seat',
            'two-point-position',
            'rein-back',
            'learned-helplessness',
            'colic',
            'laminitis',
            'half-halt',
            'ground-tie',
          ]),
        );

        // Known Terms suppresses selected Wave 3 IDs immediately.
        final suppressed = matchDictionaryTerms(
          'Build an independent seat and avoid learned helplessness.',
          seedEntries,
          knownTermIds: const {'independent-seat', 'learned-helplessness'},
        );
        expect(suppressed, isEmpty);

        // Manual Define resolves both contextual and non-contextual terms/synonyms.
        for (final pair in [
          ('cinch', 'girth-cinch'),
          ('girthiness', 'girth-cinch'),
          ('lunging', 'longeing'),
          ('haunches', 'hindquarters'),
          ('R+', 'positive-reinforcement'),
          ('R-', 'negative-reinforcement'),
          ('pressure-and-release', 'negative-reinforcement'),
          ('elastic contact', 'rein-contact'),
          ('safety knot', 'quick-release-knot'),
          ('aids', 'aids'),
          ('cues', 'aids'),
          ('green', 'green'),
          ('bend', 'bend'),
          ('flexion', 'flexion'),
          ('choke', 'choke'),
          ('flooding', 'flooding'),
          ('engagement', 'engagement'),
          ('proprioception', 'proprioception'),
        ]) {
          expect(
            lookupSelectedDictionaryTerm(pair.$1, seedEntries).exactMatch?.id,
            pair.$2,
            reason:
                'Manual lookup of "${pair.$1}" should resolve to ${pair.$2}',
          );
        }
      },
    );

    test('published prose follows plain-language US English without learner or '
        'carer wording', () {
      final forbiddenRoles = RegExp(
        r'\b(learners?|carers?)\b',
        caseSensitive: false,
      );
      final ukSpelling = RegExp(
        r'\b(behaviours?|behavioural|centres?|centred|travelling|travelled|'
        'practise[ds]?|practising|colour(?:less)?|favour|organised|fibre|'
        r'recognising|odour|defence)\b',
        caseSensitive: false,
      );
      for (final entry in seedEntries) {
        final text = [
          entry.definition,
          entry.explanation,
          entry.text('usage'),
          ...entry.strings('examples'),
        ].join(' ');
        expect(
          forbiddenRoles.hasMatch(text),
          isFalse,
          reason: '${entry.id} uses disallowed role wording: $text',
        );
        expect(
          ukSpelling.hasMatch(text),
          isFalse,
          reason: '${entry.id} uses UK spelling in prose: $text',
        );
      }
    });
  });
}
