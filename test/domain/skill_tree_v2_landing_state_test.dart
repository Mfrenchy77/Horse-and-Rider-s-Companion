import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _introductory = DifficultyState.Introductory;
const _intermediate = DifficultyState.Intermediate;
const _level = SkillLevelDefinition(
  overview: 'Practice with guidance.',
  learning: 'Needs occasional guidance.',
  proficient: 'Works independently.',
);

const _skills = [
  CurriculumSkill(
    id: 'rider.in_hand.leading',
    subject: SkillSubject.rider,
    realm: SkillCategory.In_Hand,
    familyId: 'rider.in_hand.leading_foundations',
    name: 'Leading',
    summary: 'Lead a horse with clear cues.',
    purpose: 'Develop safe communication.',
    availableLevels: [_introductory, _intermediate],
    levels: {_introductory: _level, _intermediate: _level},
  ),
  CurriculumSkill(
    id: 'rider.mounted.walk',
    subject: SkillSubject.rider,
    realm: SkillCategory.Mounted,
    familyId: 'rider.mounted.gaits',
    name: 'Walk',
    summary: 'Ride each step in balance.',
    purpose: 'Develop comfortable movement.',
    availableLevels: [_introductory],
    levels: {_introductory: _level},
  ),
  CurriculumSkill(
    id: 'horse.mounted.walk',
    subject: SkillSubject.horse,
    realm: SkillCategory.Mounted,
    familyId: 'horse.mounted.gaits',
    name: 'Walk',
    summary: 'Walk in balance under saddle.',
    purpose: 'Develop comfortable movement.',
    availableLevels: [_introductory],
    levels: {_introductory: _level},
  ),
];

void main() {
  late SkillTreeV2Cubit cubit;

  setUp(() {
    cubit = SkillTreeV2Cubit(
      repository: SkillTreeV2Repository(
        store: InMemorySkillTreeV2Store(skills: _skills),
      ),
    );
    addTearDown(cubit.close);
  });

  for (final subject in SkillSubject.values) {
    test('opens a deselected category overview for ${subject.name}', () async {
      await cubit.initialize(initialSubject: subject);

      expect(cubit.state.subject, subject);
      expect(cubit.state.realm, isNull);
      expect(cubit.state.selectedSkill, isNull);
      expect(cubit.state.visibleSkills, isEmpty);

      cubit.selectRealm(SkillCategory.Mounted);
      expect(cubit.state.realm, SkillCategory.Mounted);
      expect(
        cubit.state.visibleSkills.single.id,
        '${subject.name}.mounted.walk',
      );

      cubit.clearRealm();
      expect(cubit.state.realm, isNull);
      expect(cubit.state.selectedSkill, isNull);
      expect(cubit.state.visibleSkills, isEmpty);
    });
  }

  test(
    'clearing a search restores the overview after opening a result',
    () async {
      await cubit.initialize();

      cubit.setSearchQuery('Walk');
      expect(cubit.state.realm, isNull);
      expect(cubit.state.selectedSkill, isNull);
      expect(cubit.state.visibleSkills.single.id, 'rider.mounted.walk');

      cubit.selectSkill('rider.mounted.walk');
      expect(cubit.state.realm, SkillCategory.Mounted);
      cubit.setSearchQuery('');

      expect(cubit.state.realm, isNull);
      expect(cubit.state.selectedSkill, isNull);
      expect(cubit.state.effectiveSelectedLevel, isNull);
    },
  );

  test(
    'clearing a search restores the prior category, skill and level',
    () async {
      await cubit.initialize();
      cubit
        ..openSkillInExplore(_skills[0], level: _intermediate)
        ..setSearchQuery('Walk')
        ..selectSkill('rider.mounted.walk');
      expect(cubit.state.realm, SkillCategory.Mounted);
      cubit.setSearchQuery('');

      expect(cubit.state.realm, SkillCategory.In_Hand);
      expect(cubit.state.selectedSkillId, 'rider.in_hand.leading');
      expect(cubit.state.effectiveSelectedLevel, _intermediate);
      expect(cubit.state.expandedFamilyIds, {_skills[0].familyId});

      cubit
        ..clearRealm()
        ..selectRealm(SkillCategory.In_Hand);
      expect(cubit.state.browseStep, SkillTreeV2BrowseStep.category);
      expect(cubit.state.selectedSkill, isNull);
      expect(cubit.state.effectiveSelectedLevel, isNull);
      expect(cubit.state.expandedFamilyIds, {_skills[0].familyId});
    },
  );

  test(
    'narrow categories start closed without losing wide family memory',
    () async {
      await cubit.initialize();
      cubit
        ..selectRealm(SkillCategory.In_Hand)
        ..toggleFamilyExpanded(_skills[0].familyId)
        ..clearRealm()
        ..selectRealm(SkillCategory.In_Hand, restoreFamily: false);
      expect(cubit.state.expandedFamilyIds, isEmpty);
      expect(cubit.state.browseStep, SkillTreeV2BrowseStep.category);
      expect(cubit.state.selectedSkill, isNull);
      cubit
        ..clearRealm()
        ..selectRealm(SkillCategory.In_Hand);
      expect(cubit.state.expandedFamilyIds, {_skills[0].familyId});
      cubit.selectRealm(SkillCategory.In_Hand, restoreFamily: false);
      expect(cubit.state.expandedFamilyIds, isEmpty);
    },
  );

  test(
    'search restores the previous profile view and browse selection',
    () async {
      await cubit.initialize();
      cubit
        ..selectRealm(SkillCategory.In_Hand)
        ..toggleFamilyExpanded(_skills[0].familyId);
      final category = cubit.state;
      cubit.setViewMode(SkillTreeV2ViewMode.summary);
      final summary = cubit.state;
      cubit
        ..setSearchQuery('Walk')
        ..selectSkill('rider.mounted.walk')
        ..closeDirectSkill()
        ..setSearchQuery('');
      expect(cubit.state, summary);
      cubit
        ..openSkillInExplore(_skills[1])
        ..closeDirectSkill()
        ..setViewMode(SkillTreeV2ViewMode.browse);
      expect(cubit.state, category);
    },
  );

  test(
    'search restores a split reader with a different left category',
    () async {
      await cubit.initialize();
      cubit
        ..openSkillFromCategory(_skills[0], level: _intermediate)
        ..selectRealm(SkillCategory.Mounted, preserveOpenSkill: true)
        ..toggleFamilyExpanded(_skills[1].familyId);
      final pane = cubit.state;
      cubit
        ..setSearchQuery('W')
        ..setSearchQuery('Walk')
        ..selectSkill('rider.mounted.walk')
        ..closeDirectSkill()
        ..setSearchQuery('');
      expect(cubit.state, pane);
      expect(cubit.state.effectiveSelectedLevel, _intermediate);
    },
  );

  test(
    'changing profile context leaves search and returns to its overview',
    () async {
      await cubit.initialize();
      cubit
        ..selectRealm(SkillCategory.In_Hand)
        ..setSearchQuery('Walk')
        ..selectSkill('rider.mounted.walk');

      await cubit.switchProfileContext(
        subject: SkillSubject.horse,
        profileDocId: 'horse-1',
      );

      expect(cubit.state.subject, SkillSubject.horse);
      expect(cubit.state.loadedProfileKey, 'horse:horse-1');
      expect(cubit.state.realm, isNull);
      expect(cubit.state.searchQuery, isEmpty);
      expect(cubit.state.selectedSkill, isNull);
      expect(cubit.state.progressBySkillId, isEmpty);
    },
  );
}
