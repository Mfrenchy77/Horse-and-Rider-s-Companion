import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart'
    show User;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/rider_profile.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';

void main() {
  const owner = User(
    id: 'uid',
    name: 'Alex',
    email: 'alex@example.com',
    isGuest: false,
    emailVerified: true,
  );
  const review = Key('reviewLegacySkillLevels');
  const confirm = Key('confirmLegacySkillRemoval');
  late AppTestHarness h;
  late RiderProfile rider;
  late SkillTreeV2Repository curriculum;
  late Skill active;

  SkillLevel level(String id, String name) => SkillLevel(
    skillId: id,
    skillName: name,
    lastEditBy: 'Alex',
    lastEditDate: DateTime(2024),
    levelState: LevelState.LEARNING,
  );

  setUp(() async {
    h = await AppTestHarness.create();
    rider = RiderProfile(
      id: 'profile',
      email: owner.email,
      name: owner.name,
      skillLevels: [
        level('valid', 'Halt'),
        level('old-1', 'Old walk'),
        level('mapped', 'Mapped skill'),
        level('old-2', 'Old canter'),
        level('rider.walk', 'V2 skill'),
      ],
    );
    active = Skill(
      id: 'valid',
      skillName: 'Halt',
      rider: true,
      position: 0,
      lastEditBy: 'Alex',
      lastEditDate: DateTime(2024),
      description: 'Halt',
      learningDescription: 'Practice',
      proficientDescription: 'Reliable',
    );
    curriculum = SkillTreeV2Repository(
      store: InMemorySkillTreeV2Store(
        skills: const [
          CurriculumSkill(
            id: 'rider.walk',
            name: 'Walk',
            subject: SkillSubject.rider,
            realm: SkillCategory.In_Hand,
            familyId: 'rider.family',
            summary: 'Walk',
            purpose: 'Walk',
            legacyIds: ['mapped'],
            availableLevels: [DifficultyState.Introductory],
            levels: {
              DifficultyState.Introductory: SkillLevelDefinition(
                overview: 'Walking',
                learning: 'Practice',
                proficient: 'Reliable',
              ),
            },
          ),
        ],
      ),
    );
    h.cubit.emit(
      h.cubit.state.copyWith(
        user: owner,
        isGuest: false,
        usersProfile: rider,
        allSkills: [active],
      ),
    );
  });
  tearDown(() => h.close());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      RepositoryProvider.value(
        value: curriculum,
        child: BlocProvider.value(
          value: h.cubit,
          child: MaterialApp(
            theme: mainThemeDark,
            home: RiderProfileView(profile: rider),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(review));
    await tester.tap(find.byKey(review));
    await tester.pumpAndSettle();
  }

  Future<void> remove() => h.riders.removeLegacySkillLevels(
    email: owner.email,
    confirmedLevels: any(named: 'confirmedLevels'),
  );

  testWidgets('lists exact unmatched records and Cancel or Back never writes', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    expect(find.text('Remove 2 old skill records?'), findsOneWidget);
    expect(
      find.textContaining('Old walk · Learning\nID old-1'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Old canter · Learning\nID old-2'),
      findsOneWidget,
    );
    expect(find.textContaining('ID mapped'), findsNothing);
    expect(find.textContaining('ID valid'), findsNothing);
    expect(find.textContaining('ID rider.walk'), findsNothing);
    expect(
      find.textContaining('progress and verifications unchanged'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    verifyNever(remove);
  });

  testWidgets(
    'pending write blocks repeat review and success leaves mapped skills',
    (tester) async {
      final ack = Completer<void>();
      when(remove).thenAnswer((_) => ack.future);
      await pump(tester);
      await open(tester);
      await tester.tap(find.byKey(confirm));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(review)).onPressed, isNull);
      expect(find.text('Removed 2 old skill records.'), findsNothing);
      ack.complete();
      await tester.pumpAndSettle();
      verify(remove).called(1);
      expect(h.cubit.state.usersProfile!.skillLevels!.map((l) => l.skillId), [
        'valid',
        'mapped',
        'rider.walk',
      ]);
      expect(find.text('Removed 2 old skill records.'), findsOneWidget);
      expect(find.byKey(review), findsNothing);
    },
  );

  testWidgets('a failed write leaves records available for another review', (
    tester,
  ) async {
    when(remove).thenThrow(Exception('internal'));
    await pump(tester);
    await open(tester);
    await tester.tap(find.byKey(confirm));
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn’t remove'), findsOneWidget);
    expect(find.byKey(review), findsOneWidget);
    expect(h.cubit.state.usersProfile!.skillLevels, hasLength(5));
  });

  testWidgets('a changed catalog or account invalidates confirmation', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    h.cubit.emit(h.cubit.state.copyWith(allSkills: []));
    await tester.pump();
    await tester.tap(find.byKey(confirm));
    await tester.pumpAndSettle();
    verifyNever(remove);
    expect(find.byKey(review), findsNothing);
    h.cubit.emit(h.cubit.state.copyWith(allSkills: [active]));
    await tester.pumpAndSettle();
    await open(tester);
    h.cubit.emit(
      h.cubit.state.copyWith(
        user: owner.copyWith(id: 'another', email: 'other@example.com'),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(confirm));
    await tester.pumpAndSettle();
    verifyNever(remove);
    expect(find.byKey(review), findsNothing);
  });

  testWidgets('a changed record cannot be removed from a stale review', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    rider.skillLevels![1].verified = true;
    await tester.tap(find.byKey(confirm));
    await tester.pumpAndSettle();
    verifyNever(remove);
    expect(find.textContaining('Review the records again'), findsOneWidget);
  });
}
