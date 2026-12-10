import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Batch A gait quality notes enrich Mounted Walk, Trot, Canter, and '
    'Transitions without altering assessment standards or Stretching Trot',
    () async {
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      CurriculumSkill byId(String id) => skills.firstWhere((s) => s.id == id);

      // Walk Intermediate distinguishes Medium Walk.
      for (final id in ['rider.mounted.walk', 'horse.mounted.walk']) {
        final interText = byId(id)
            .levels[DifficultyState.Intermediate]!
            .components
            .map((c) => c.description)
            .join(' ');
        expect(interText, contains('Medium Walk'), reason: id);
      }

      // Trot Introductory covers Working Trot; Advanced distinguishes
      // Collected/Medium Trot and Stretching Trot; Intermediate retains
      // Stretching Trot untouched.
      for (final id in ['rider.mounted.trot', 'horse.mounted.trot']) {
        final skill = byId(id);
        final introText = skill.levels[DifficultyState.Introductory]!.components
            .map((c) => c.description)
            .join(' ');
        final advText = skill.levels[DifficultyState.Advanced]!.components
            .map((c) => c.description)
            .join(' ');
        expect(introText, contains('Working Trot'), reason: id);
        expect(advText, contains('Collected Trot'), reason: id);
        expect(advText, contains('Medium Trot'), reason: id);
        expect(advText, contains('Stretching Trot'), reason: id);
        expect(
          skill.levels[DifficultyState.Intermediate]!.components.any(
            (c) => c.title == 'Stretching Trot',
          ),
          isTrue,
          reason: '$id must preserve Stretching Trot component',
        );
        expect(skill.learningGuide!.exercises.length, 3, reason: id);
      }

      // Canter Introductory covers Working Canter; Advanced covers Collected,
      // Medium, and Extended Canter.
      for (final id in ['rider.mounted.canter', 'horse.mounted.canter']) {
        final skill = byId(id);
        final introText = skill.levels[DifficultyState.Introductory]!.components
            .map((c) => c.description)
            .join(' ');
        final advText = skill.levels[DifficultyState.Advanced]!.components
            .map((c) => c.description)
            .join(' ');
        expect(introText, contains('Working Canter'), reason: id);
        expect(advText, contains('Collected'), reason: id);
        expect(advText, contains('Medium'), reason: id);
        expect(advText, contains('Extended Canter'), reason: id);
      }

      // Transitions Advanced separates stride length, tempo, and ground speed.
      for (final id in [
        'rider.mounted.transitions',
        'horse.mounted.transitions',
      ]) {
        final advText = byId(id).levels[DifficultyState.Advanced]!.components
            .map((c) => c.description)
            .join(' ');
        expect(advText.toLowerCase(), contains('ground speed'), reason: id);
        expect(advText.toLowerCase(), contains('tempo'), reason: id);
      }
    },
  );

  test('Batch A 9 private Dictionary drafts stay private, have valid links, '
      'and disable contextual auto-highlighting on plain Walk', () {
    final drafts =
        (jsonDecode(
                  File(
                    'curriculum/dictionary/batch_a_gait_qualities_drafts.json',
                  ).readAsStringSync(),
                )
                as List<dynamic>)
            .cast<Map<String, dynamic>>();

    expect(drafts, hasLength(9));
    final expectedIds = [
      'walk',
      'medium-walk',
      'working-trot',
      'collected-trot',
      'medium-trot',
      'working-canter',
      'collected-canter',
      'medium-canter',
      'extended-canter',
    ];
    expect(drafts.map((d) => d['id']).toList(), expectedIds);

    final seedList =
        (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
    expect(seedList, hasLength(297));
    final publishedIds = {for (final item in seedList) item['id'] as String};

    for (final draft in drafts) {
      final id = draft['id'] as String;
      expect(draft['status'], 'draft', reason: id);
      expect(
        publishedIds.contains(id),
        isFalse,
        reason: '$id must remain private until publication',
      );
      expect(
        draft['contextual'],
        id == 'walk' ? isFalse : isTrue,
        reason: 'Contextual matching flag for $id',
      );
      for (final rel
          in (draft['relatedTerms'] as List<dynamic>).cast<String>()) {
        expect(
          publishedIds.contains(rel),
          isTrue,
          reason: '$id references missing published term $rel',
        );
      }
    }
  });
}
