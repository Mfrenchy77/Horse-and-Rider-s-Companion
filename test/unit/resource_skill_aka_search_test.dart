import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'searching "Yielding the Hindquarters" resolves to canonical Turn on the '
    'Forehand records',
    () async {
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      final legacySkills = ResourceSkillCatalog.toSkillList(skills);
      final v2ById = {for (final s in skills) s.id: s};

      final matches = legacySkills
          .where(
            (s) => ResourceSkillCatalog.matchesSearch(
              s,
              'Yielding the Hindquarters',
              v2ById: v2ById,
            ),
          )
          .toList();

      expect(matches, isNotEmpty);
      expect(
        matches.map((s) => s.id),
        containsAll([
          'rider.mounted.turn_on_forehand',
          'rider.in_hand.turn_on_forehand',
          'horse.mounted.turn_on_forehand',
          'horse.in_hand.yield_hindquarters',
        ]),
      );
      expect(
        matches.every((s) => s.skillName == 'Turn on the Forehand'),
        isTrue,
      );
    },
  );
}
