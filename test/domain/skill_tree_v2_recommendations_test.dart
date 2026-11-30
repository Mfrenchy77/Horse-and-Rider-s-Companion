import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_recommendations.dart';

const intro = DifficultyState.Introductory;
const intermediate = DifficultyState.Intermediate;
const advanced = DifficultyState.Advanced;

CurriculumSkill _skill(
  String id, {
  String? name,
  SkillSubject subject = SkillSubject.rider,
  SkillCategory realm = SkillCategory.In_Hand,
  CurriculumSkillStatus status = CurriculumSkillStatus.active,
  List<DifficultyState> levels = const [intro],
  List<String> relatedIds = const [],
  List<RelatedSkill> relatedSkills = const [],
  int sortOrder = 0,
}) => CurriculumSkill(
  id: id,
  subject: subject,
  realm: realm,
  status: status,
  familyId: '${subject.name}.${realm.name}.family',
  name: name ?? id,
  summary: 'Practice $id.',
  purpose: '',
  availableLevels: levels,
  levels: {
    for (final level in levels)
      level: const SkillLevelDefinition(
        overview: '',
        learning: '',
        proficient: '',
      ),
  },
  relatedSkills: relatedSkills,
  learningGuide: SkillLearningGuide(relatedSkillIds: relatedIds),
  sortOrder: sortOrder,
);

SkillProgressRecord _progress(
  CurriculumSkill skill,
  Map<DifficultyState, LevelProgress> levels, {
  DateTime? updatedAt,
}) => SkillProgressRecord(
  skillId: skill.id,
  subject: skill.subject,
  levels: levels,
  updatedAt: updatedAt,
);

SkillTreeLandingSuggestions _suggest(
  List<CurriculumSkill> skills, {
  SkillSubject subject = SkillSubject.rider,
  List<SkillProgressRecord> progress = const [],
  List<SkillVerificationRecord> verifications = const [],
  Set<String> withResources = const {},
}) => buildSkillTreeLandingSuggestions(
  subject: subject,
  skills: skills,
  progressBySkillId: {for (final record in progress) record.skillId: record},
  verificationsBySkillId: {
    for (final record in verifications) record.skillId: record,
  },
  linkedResourceCount: (skill) => withResources.contains(skill.id) ? 1 : 0,
);

void main() {
  const learning = LevelProgress(state: LevelState.LEARNING);
  const proficient = LevelProgress(state: LevelState.PROFICIENT);

  test('starts with the subject’s specified introductory skill', () {
    final health = _skill(
      'rider.husbandry.health_monitoring',
      realm: SkillCategory.Husbandry,
    );
    final standing = _skill(
      'horse.in_hand.standing_quietly',
      subject: SkillSubject.horse,
    );
    final skills = [_skill('another'), standing, health];
    final rider = _suggest(skills);
    expect(rider.mode, SkillTreeLandingMode.start);
    expect(rider.primary?.skill, health);
    expect(rider.primary?.level, intro);
    expect(rider.primary?.cue, contains('eats, moves, and behaves'));

    final horse = _suggest(skills, subject: SkillSubject.horse);
    expect(horse.mode, SkillTreeLandingMode.start);
    expect(horse.primary?.skill, standing);
    expect(horse.primary?.level, intro);
    expect(horse.primary?.cue, contains('standing calmly'));
  });

  test('discovery offers higher levels across distinct categories first', () {
    final stable = _skill(
      'stable',
      realm: SkillCategory.Husbandry,
      levels: [intermediate],
    );
    final leading = _skill('leading', levels: [intro, advanced]);
    final trot = _skill(
      'trot',
      realm: SkillCategory.Mounted,
      levels: [intro, intermediate, advanced],
    );
    final drive = _skill(
      'drive',
      realm: SkillCategory.Driving,
      levels: [intermediate],
    );
    final secondStable = _skill(
      'second_stable',
      realm: SkillCategory.Husbandry,
      levels: [advanced],
      sortOrder: 2,
    );
    final skills = [
      secondStable,
      leading,
      stable,
      trot,
      drive,
      _skill('intro_only'),
      _skill(
        'archived',
        levels: [advanced],
        status: CurriculumSkillStatus.retired,
      ),
      _skill('horse', subject: SkillSubject.horse, levels: [advanced]),
    ];
    final expected = [stable, leading, trot, drive, secondStable];
    final options = _suggest(skills);
    expect(options.discovery.map((entry) => entry.skill), expected);
    expect(options.discovery.map((entry) => entry.level), [
      intermediate,
      advanced,
      advanced,
      intermediate,
      advanced,
    ]);
    expect(
      _suggest(skills.reversed.toList()).discovery.map((entry) => entry.skill),
      expected,
    );
  });

  test(
    'continue uses skill recency and the latest Learning level within it',
    () {
      final trot = _skill('trot', levels: [intro, intermediate, advanced]);
      final leading = _skill('leading');
      final options = _suggest(
        [leading, trot],
        progress: [
          _progress(leading, {intro: learning}, updatedAt: DateTime(2026, 5)),
          _progress(trot, {
            intro: LevelProgress(
              state: LevelState.LEARNING,
              updatedAt: DateTime(2026),
            ),
            intermediate: LevelProgress(
              state: LevelState.LEARNING,
              updatedAt: DateTime(2026, 2),
            ),
            advanced: proficient,
          }, updatedAt: DateTime(2026, 6)),
        ],
      );
      expect(options.mode, SkillTreeLandingMode.continuePracticing);
      expect(options.primary?.skill, trot);
      expect(options.primary?.level, intermediate);
    },
  );

  test('null or tied timestamps fall back to stable skill and level order', () {
    final first = _skill('a', levels: [advanced, intro]);
    final other = _skill('b');
    for (final timestamp in [null, DateTime(2026, 6)]) {
      final options = _suggest(
        [other, first],
        progress: [
          _progress(other, {intro: learning}, updatedAt: timestamp),
          _progress(first, {
            advanced: learning,
            intro: learning,
          }, updatedAt: timestamp),
        ],
      );
      expect(options.primary?.skill, first);
      expect(options.primary?.level, intro);
    }
  });

  test('ignores inaccessible levels and progress from another subject', () {
    final rider = _skill('rider');
    final horse = _skill('horse', subject: SkillSubject.horse);
    final retired = _skill('retired', status: CurriculumSkillStatus.retired);
    final incomplete = _skill(
      'incomplete',
      levels: [advanced],
    ).copyWith(levels: const {});
    final options = _suggest(
      [horse, rider, retired, incomplete],
      progress: [
        _progress(rider, {advanced: learning}),
        _progress(horse, {intro: learning}),
        _progress(retired, {intro: learning}),
        _progress(incomplete, {advanced: learning}),
      ],
    );
    expect(options.mode, SkillTreeLandingMode.start);
    expect(options.primary?.skill, rider);
    expect(options.discovery, isEmpty);

    final incorrectlyScoped = _suggest(
      [rider],
      progress: [
        const SkillProgressRecord(
          skillId: 'rider',
          subject: SkillSubject.horse,
          levels: {intro: learning},
        ),
      ],
    );
    expect(incorrectlyScoped.mode, SkillTreeLandingMode.start);
  });

  test('try next prefers an available higher level on a recent skill', () {
    final leading = _skill(
      'leading',
      name: 'Leading',
      levels: [intro, advanced],
    );
    final old = _skill('older', levels: [intro, intermediate]);
    final options = _suggest(
      [old, leading, _skill('other')],
      progress: [
        _progress(old, {intro: proficient}, updatedAt: DateTime(2026)),
        _progress(leading, {intro: proficient}, updatedAt: DateTime(2026, 2)),
      ],
    );
    expect(options.mode, SkillTreeLandingMode.tryNext);
    expect(options.primary?.skill, leading);
    expect(options.primary?.level, advanced);
    expect(options.primary?.cue, 'Next level after Leading · Introductory');
  });

  test('try next prefers linked introductory skills and then resources', () {
    final trailer = _skill(
      'trailer',
      name: 'Trailer Loading',
      relatedIds: ['horse', 'advanced', 'walk', 'care'],
    );
    final care = _skill('care', levels: [intro, intermediate]);
    final walk = _skill('walk');
    final advancedOnly = _skill('advanced', levels: [advanced]);
    final horse = _skill('horse', subject: SkillSubject.horse);
    final options = _suggest(
      [walk, advancedOnly, _skill('a_unrelated'), care, horse, trailer],
      progress: [
        _progress(trailer, {intro: proficient}),
      ],
      withResources: {'care', 'advanced', 'horse'},
    );
    expect(options.mode, SkillTreeLandingMode.tryNext);
    expect(options.primary?.skill, care);
    expect(options.primary?.level, intro);
    expect(options.primary?.cue, 'Pairs well with Trailer Loading');
  });

  test('try next uses a skill’s relatedSkills links as well', () {
    final related = _skill('related');
    final done = _skill(
      'done',
      relatedSkills: const [
        RelatedSkill(skillId: 'related', relation: SkillRelationType.next),
      ],
    );
    final options = _suggest(
      [_skill('a_unrelated'), related, done],
      progress: [
        _progress(done, {intro: proficient}),
      ],
    );
    expect(options.primary?.skill, related);
    expect(options.primary?.cue, 'Pairs well with done');
  });

  test('try next falls back to an unstarted active skill or no candidate', () {
    final done = _skill('done', levels: [intro, intermediate, advanced]);
    final newSkill = _skill('unstarted');
    final options = _suggest(
      [newSkill, done],
      progress: [
        _progress(done, {intro: proficient, advanced: proficient}),
        _progress(newSkill, {
          intro: const LevelProgress(state: LevelState.NO_PROGRESS),
        }),
      ],
    );
    expect(options.mode, SkillTreeLandingMode.tryNext);
    expect(options.primary?.skill, newSkill);
    expect(
      _suggest(
        [done],
        progress: [
          _progress(done, {advanced: proficient}),
        ],
      ).primary,
      isNull,
    );
  });

  test('a verified level counts as completed for suggestions', () {
    final skill = _skill('verified', levels: [intro, intermediate]);
    final options = _suggest(
      [skill],
      verifications: [
        SkillVerificationRecord(
          skillId: skill.id,
          levels: const {
            intro: LevelVerification(verifiedByName: 'Instructor'),
          },
        ),
      ],
    );
    expect(options.mode, SkillTreeLandingMode.tryNext);
    expect(options.primary?.level, intermediate);
  });
}
