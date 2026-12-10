import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Stretching Trot additions extend Rider and Horse Trot cleanly without '
      'altering canonical titles or assessment metadata', () async {
    final skills = await const AssetCurriculumV2Loader().loadSkills();
    final riderTrot = skills.firstWhere((s) => s.id == 'rider.mounted.trot');
    final horseTrot = skills.firstWhere((s) => s.id == 'horse.mounted.trot');

    expect(riderTrot.name, 'Trot');
    expect(horseTrot.name, 'Trot');

    expect(
      riderTrot.aliases,
      containsAll(['Stretching trot', 'Stretchy trot']),
    );
    expect(
      horseTrot.aliases,
      containsAll(['Stretching trot', 'Stretchy trot']),
    );

    expect(riderTrot.matchesQuery('stretchy trot'), isTrue);
    expect(horseTrot.matchesQuery('stretching trot'), isTrue);

    final riderInterComponents =
        riderTrot.levels[DifficultyState.Intermediate]!.components;
    final horseInterComponents =
        horseTrot.levels[DifficultyState.Intermediate]!.components;
    expect(riderInterComponents.length, 3);
    expect(riderInterComponents.last.title, 'Stretching Trot');
    expect(horseInterComponents.length, 2);
    expect(horseInterComponents.last.title, 'Stretching Trot');

    expect(riderTrot.learningGuide!.exercises.length, 3);
    expect(
      riderTrot.learningGuide!.exercises.last.title,
      'Following the Stretch at Trot',
    );
    expect(horseTrot.learningGuide!.exercises.length, 3);
    expect(
      horseTrot.learningGuide!.exercises.last.title,
      'A Brief Stretch and Calm Return',
    );
  });

  test('Stretching Trot Dictionary entry is published in public seed without '
      'private editorial fields while retaining its private draft archive', () {
    final draftList =
        jsonDecode(
              File(
                'curriculum/dictionary/stretching_trot_draft.json',
              ).readAsStringSync(),
            )
            as List<dynamic>;
    expect(draftList.length, 1);
    final draft = draftList.single as Map<String, dynamic>;
    expect(draft['id'], 'stretching-trot');
    expect(draft['slug'], 'stretching-trot');
    expect(draft['term'], 'Stretching Trot');
    expect(draft['status'], 'draft');
    expect(draft['synonyms'], contains('stretchy trot'));
    expect(
      draft['skillIds'],
      containsAll(['rider.mounted.trot', 'horse.mounted.trot']),
    );

    final seedList =
        jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
            as List<dynamic>;
    final seedById = {
      for (final item in seedList)
        (item as Map<String, dynamic>)['id'] as String: item,
    };
    final published = seedById['stretching-trot'];
    expect(published, isNotNull);
    expect(published!['status'], 'published');
    expect(published['contextual'], isTrue);
    expect(published.containsKey('editorial'), isFalse);
    for (final rel in (draft['relatedTerms'] as List<dynamic>).cast<String>()) {
      expect(seedById.containsKey(rel), isTrue, reason: 'Missing $rel in seed');
    }
  });
}
