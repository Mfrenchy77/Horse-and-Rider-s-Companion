import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, CurriculumSkill> skills;

  setUpAll(() {
    skills = {
      for (final file in Directory(
        'curriculum/v2',
      ).listSync().whereType<File>())
        if (file.path.split('/').last.startsWith('skills_'))
          for (final data
              in jsonDecode(file.readAsStringSync()) as List<dynamic>)
            (data as Map<String, dynamic>)['id'] as String:
                CurriculumSkill.fromMap(data),
    };
  });

  // Published titles before the naming migration are discovery contracts:
  // someone searching their previous title must still reach the same record.
  const renamed = <String, (String, String)>{
    'horse.in_hand.catching_turnout': (
      'Catching, Haltering & Turnout',
      'Catching, Haltering & Turnout (Horse)',
    ),
    'horse.in_hand.leading': ('Leading', 'Leading & Halter Response'),
    'horse.in_hand.obstacles_outings': (
      'Obstacles & Outings',
      'In-Hand Obstacles & Outings (Horse)',
    ),
    'horse.in_hand.longeing': ('Longeing', 'Longeing (In-Hand)'),
    'horse.in_hand.yield_hindquarters': (
      'Turn on the Forehand',
      'Yielding the Hindquarters (In-Hand)',
    ),
    'horse.in_hand.yield_forequarters': (
      'Turn on the Haunches',
      'Yielding the Forequarters (In-Hand)',
    ),
    'horse.in_hand.sidepass_in_hand': (
      'Sidepass',
      'Lateral Yielding / Sidepass (In-Hand)',
    ),
    'horse.mounted.walk': ('Walk', 'Walk (Under Saddle)'),
    'horse.mounted.trot': ('Trot', 'Trot (Under Saddle)'),
    'horse.mounted.canter': ('Canter', 'Canter (Under Saddle)'),
    'horse.mounted.counter_canter': (
      'Counter-Canter',
      'Counter-Canter (Under Saddle)',
    ),
    'horse.mounted.flying_lead_changes': (
      'Flying Lead Changes',
      'Flying Lead Changes (Under Saddle)',
    ),
    'horse.mounted.transitions': ('Transitions', 'Transitions (Under Saddle)'),
    'horse.mounted.steering_navigation': (
      'Steering & Navigation',
      'Steering & Navigation (Under Saddle)',
    ),
    'horse.mounted.turn_on_forehand': (
      'Turn on the Forehand',
      'Turn on the Forehand (Under Saddle)',
    ),
    'horse.mounted.turn_on_haunches': (
      'Turn on the Haunches',
      'Turn on the Haunches (Under Saddle)',
    ),
    'horse.mounted.rein_back': ('Rein Back', 'Rein Back (Under Saddle)'),
    'horse.mounted.sidepass': ('Sidepass', 'Sidepass (Under Saddle)'),
    'horse.mounted.leg_yield': ('Leg Yield', 'Leg Yield (Under Saddle)'),
    'horse.mounted.shoulder_in': ('Shoulder-In', 'Shoulder-In (Under Saddle)'),
    'horse.mounted.travers': (
      'Haunches-In',
      'Travers (Haunches-In, Under Saddle)',
    ),
    'horse.mounted.terrain_obstacles': (
      'Terrain & Obstacle Negotiation',
      'Terrain & Obstacle Negotiation (Under Saddle)',
    ),
    'horse.mounted.object_handling': (
      'Object Handling',
      'Object Handling (Under Saddle)',
    ),
    'rider.in_hand.turn_on_forehand': (
      'Turn on the Forehand',
      'Turn on the Forehand (In-Hand)',
    ),
    'rider.in_hand.yield_forequarters': (
      'Turn on the Haunches',
      'Turn on the Haunches (In-Hand)',
    ),
    'rider.in_hand.sidepass_in_hand': ('Sidepass', 'Sidepass (In-Hand)'),
    'rider.in_hand.obstacles_outings': (
      'Obstacles & Outings',
      'In-Hand Obstacles & Outings',
    ),
    'rider.mounted.half_halt': ('Half-Halt', 'Half-Halt (Rebalancing)'),
    'rider.mounted.travers': ('Haunches-In', 'Travers (Haunches-In)'),
  };

  test(
    'canonical titles retain stable records and searchable previous titles',
    () {
      for (final entry in renamed.entries) {
        final skill = skills[entry.key]!;
        expect(skill.name, entry.value.$1, reason: entry.key);
        expect(skill.aliases, contains(entry.value.$2), reason: entry.key);
        expect(skill.matchesQuery(entry.value.$2), isTrue, reason: entry.key);
        final resourceSkill = ResourceSkillCatalog.toLegacyCompatibleSkill(
          skill,
        );
        expect(resourceSkill.id, entry.key);
        expect(resourceSkill.skillName, entry.value.$1);
        expect(
          ResourceSkillCatalog.matchesSearch(
            resourceSkill,
            entry.value.$2,
            v2ById: skills,
          ),
          isTrue,
        );
      }
      for (final skill in skills.values) {
        expect(skill.name, isNot(contains('(')), reason: skill.id);
      }
    },
  );

  test('equivalent movements share titles without sharing identities', () {
    for (final (title, ids) in <(String, List<String>)>[
      (
        'Turn on the Forehand',
        [
          'rider.in_hand.turn_on_forehand',
          'rider.mounted.turn_on_forehand',
          'horse.in_hand.yield_hindquarters',
          'horse.mounted.turn_on_forehand',
        ],
      ),
      (
        'Turn on the Haunches',
        [
          'rider.in_hand.yield_forequarters',
          'rider.mounted.turn_on_haunches',
          'horse.in_hand.yield_forequarters',
          'horse.mounted.turn_on_haunches',
        ],
      ),
      (
        'Sidepass',
        [
          'rider.in_hand.sidepass_in_hand',
          'rider.mounted.sidepass',
          'horse.in_hand.sidepass_in_hand',
          'horse.mounted.sidepass',
        ],
      ),
      (
        'Haunches-In',
        [
          'rider.in_hand.travers',
          'rider.mounted.travers',
          'horse.in_hand.travers',
          'horse.mounted.travers',
        ],
      ),
      for (final (slug, title) in [
        ('walk', 'Walk'),
        ('trot', 'Trot'),
        ('canter', 'Canter'),
        ('leg_yield', 'Leg Yield'),
        ('shoulder_in', 'Shoulder-In'),
      ])
        (title, ['rider.mounted.$slug', 'horse.mounted.$slug']),
    ]) {
      final records = ids.map((id) => skills[id]!).toList();
      expect(records.map((s) => s.name).toSet(), {title});
      expect(records.map((s) => s.id).toSet(), hasLength(ids.length));
      expect(
        records.map((s) => (s.subject, s.realm)).toSet(),
        hasLength(ids.length),
      );
    }
  });

  test('removed descriptive terminology remains discoverable', () {
    for (final id in [
      'rider.in_hand.travers',
      'rider.mounted.travers',
      'horse.in_hand.travers',
      'horse.mounted.travers',
    ]) {
      expect(skills[id]!.matchesQuery('Haunches-In'), isTrue);
      expect(skills[id]!.matchesQuery('Travers'), isTrue);
      expect(skills[id]!.aliases, contains('Travers'));
    }
    expect(
      skills['rider.mounted.half_halt']!.matchesQuery('Rebalancing'),
      isTrue,
    );
  });

  test(
    'Dictionary skill labels use canonical titles and separate context',
    () async {
      final labels = await FirebaseDictionaryStore().loadSkillLabels();
      expect(
        labels['horse.in_hand.yield_hindquarters'],
        'Horse · In-Hand · Turn on the Forehand',
      );
      expect(
        labels['horse.mounted.turn_on_forehand'],
        'Horse · Mounted · Turn on the Forehand',
      );
      expect(labels['rider.mounted.travers'], 'Rider · Mounted · Haunches-In');
    },
  );
}
