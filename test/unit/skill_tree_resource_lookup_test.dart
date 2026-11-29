import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';

Skill legacySkill(String id, SkillCategory category, {bool rider = true}) =>
    Skill(
      id: id,
      rider: rider,
      position: 0,
      skillName: 'Turn on the Forehand',
      category: category,
      lastEditBy: null,
      lastEditDate: null,
      description: '',
      learningDescription: '',
      proficientDescription: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CurriculumSkill inHand;

  setUpAll(() async {
    final skills = await const AssetCurriculumV2Loader().loadSkills();
    inHand = skills.firstWhere((s) => s.id == 'rider.in_hand.turn_on_forehand');
  });

  test(
    'same names cannot add Resource links from another Subject or Category',
    () {
      final legacy = [
        legacySkill('rider.mounted.turn_on_forehand', SkillCategory.Mounted),
        legacySkill('opaque-ground-id', SkillCategory.In_Hand),
        legacySkill('horse-ground-id', SkillCategory.In_Hand, rider: false),
      ];
      final ids = effectiveResourceLookupIds(
        skill: inHand,
        legacySkills: legacy,
      );
      expect(ids, contains('opaque-ground-id'));
      expect(ids, isNot(contains('rider.mounted.turn_on_forehand')));
      expect(ids, isNot(contains('horse-ground-id')));

      final resources = [
        Resource(
          id: 'mounted',
          skillTreeIds: ['rider.mounted.turn_on_forehand'],
        ),
        Resource(id: 'ground', skillTreeIds: ['opaque-ground-id']),
        Resource(id: 'canonical', skillTreeIds: [inHand.id]),
      ];
      expect(
        filterAndRankResourcesForSkill(
          skill: inHand,
          allResources: resources,
          legacySkills: legacy,
        ).map((r) => r.id),
        unorderedEquals(['ground', 'canonical']),
      );
    },
  );

  test(
    'explicit IDs remain authoritative even when legacy metadata differs',
    () {
      final explicit = inHand.allResourceLookupIds;
      final legacy = [
        for (final id in explicit) legacySkill(id, SkillCategory.Mounted),
      ];
      expect(
        effectiveResourceLookupIds(skill: inHand, legacySkills: legacy),
        containsAll(explicit),
      );
    },
  );
}
