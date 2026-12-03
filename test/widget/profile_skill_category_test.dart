import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/profile_skills.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:mocktail/mocktail.dart';

import '../support/visual_test_helpers.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

const _profileId = 'profile';
const _boundaryKey = Key('profileCategoryBoundary');
const _layouts = [
  (name: 'mobile', size: Size(390, 844)),
  (name: 'desktop', size: Size(1200, 900)),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<CurriculumSkill> curriculum;

  setUpAll(() async {
    await loadPortableTestFonts();
    curriculum = await const AssetCurriculumV2Loader().loadSkills();
  });

  for (final subject in SkillSubject.values) {
    for (final kind in SuggestedNextKind.values) {
      testWidgets('${subject.name} profile shows Category for ${kind.name}', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        try {
          final app = _MockAppCubit();
          when(() => app.state).thenReturn(
            const AppState.unauthenticated().copyWith(isGuest: false),
          );
          addTearDown(app.close);
          final repository = _repository(curriculum, subject, kind);

          for (final layout in _layouts) {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = layout.size;
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.view.resetPhysicalSize);
            await tester.pumpWidget(
              BlocProvider<AppCubit>.value(
                value: app,
                child: MaterialApp(
                  theme: layout.name == 'mobile'
                      ? mainThemeDark
                      : mainThemeLight,
                  home: RepaintBoundary(
                    key: _boundaryKey,
                    child: AppScaffoldBackdrop(
                      child: Scaffold(
                        body: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: ProfileSkills(
                            key: ValueKey('${kind.name}-${layout.name}'),
                            repository: repository,
                            subject: subject,
                            profileDocId: _profileId,
                            skillLevels: null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final drivingEntry = find.byKey(
              Key('profileSkillV2_${subject.name}.driving.walk_Introductory'),
            );
            final mountedChip = find.byKey(
              Key('profileSkillV2_${subject.name}.mounted.walk_Introductory'),
            );
            final suggestion = find.byKey(
              const Key('profileSkillsSuggestedNextButton'),
            );
            if (kind == SuggestedNextKind.continueLearning) {
              _expectContext(
                tester,
                drivingEntry,
                'Walk',
                'Driving',
                'Introductory',
              );
              expect(suggestion, findsNothing);
              await tester.tap(
                find.byKey(const Key('profileSkillsProficientMetric')),
              );
              await tester.pumpAndSettle();
              _expectContext(
                tester,
                mountedChip,
                'Walk',
                'Mounted',
                'Introductory',
              );
            } else {
              _expectContext(
                tester,
                mountedChip,
                'Walk',
                'Mounted',
                'Introductory',
              );
              _expectContext(
                tester,
                suggestion,
                'Walk',
                'Driving',
                kind == SuggestedNextKind.nextAvailableLevel
                    ? 'Intermediate'
                    : 'Introductory',
              );
              if (kind != SuggestedNextKind.sameFamilySkill) {
                _expectContext(
                  tester,
                  drivingEntry,
                  'Walk',
                  'Driving',
                  'Introductory',
                );
              }
            }
            expect(tester.takeException(), isNull);

            if (subject == SkillSubject.rider &&
                kind == SuggestedNextKind.continueLearning) {
              await captureBoundaryArtifact(
                tester,
                find.byKey(_boundaryKey),
                'profile-category-${subject.name}-${layout.name}.png',
              );
            }
          }
        } finally {
          semantics.dispose();
        }
      });
    }

    testWidgets('${subject.name} same-name profile entries navigate by ID', (
      tester,
    ) async {
      final app = _MockAppCubit();
      when(
        () => app.state,
      ).thenReturn(const AppState.unauthenticated().copyWith(isGuest: false));
      addTearDown(app.close);
      final repository = _repository(
        curriculum,
        subject,
        SuggestedNextKind.continueLearning,
      );
      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(
            path: '/profile',
            builder: (context, state) => Scaffold(
              body: SingleChildScrollView(
                child: ProfileSkills(
                  repository: repository,
                  subject: subject,
                  profileDocId: _profileId,
                  skillLevels: null,
                ),
              ),
            ),
          ),
          GoRoute(
            name: SkillTreePage.name,
            path: SkillTreePage.path,
            builder: (context, state) => Scaffold(
              body: Text(
                '${state.uri.queryParameters['skillId']} '
                '${state.uri.queryParameters['level']}',
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: app,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      for (final category in ['mounted', 'driving']) {
        await tester.tap(
          find.byKey(
            Key(
              category == 'mounted'
                  ? 'profileSkillsProficientMetric'
                  : 'profileSkillsLearningMetric',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final id = '${subject.name}.$category.walk';
        await tester.ensureVisible(
          find.byKey(Key('profileSkillV2_${id}_Introductory')),
        );
        await tester.tap(find.byKey(Key('profileSkillV2_${id}_Introductory')));
        await tester.pumpAndSettle();
        expect(find.text('$id Introductory'), findsOneWidget);
        verify(
          () => app.setSkillSubject(isForRider: subject == SkillSubject.rider),
        ).called(1);
        router.go('/profile');
        await tester.pumpAndSettle();
      }
      expect(
        find.byKey(const Key('profileSkillsSuggestedNextButton')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

void _expectContext(
  WidgetTester tester,
  Finder target,
  String name,
  String category,
  String level,
) {
  expect(target, findsOneWidget);
  expect(
    find.descendant(of: target, matching: find.text(name)),
    findsOneWidget,
  );
  expect(
    find.descendant(of: target, matching: find.text('$category · $level')),
    findsOneWidget,
  );
  expect(tester.getSemantics(target).label, contains('Category: $category'));
}

SkillTreeV2Repository _repository(
  List<CurriculumSkill> curriculum,
  SkillSubject subject,
  SuggestedNextKind kind,
) {
  CurriculumSkill fixture(String id, {bool intermediate = false}) {
    final skill = curriculum.singleWhere((skill) => skill.id == id);
    final levels = [
      DifficultyState.Introductory,
      if (intermediate) DifficultyState.Intermediate,
    ];
    return skill.copyWith(
      availableLevels: levels,
      levels: {
        for (final level in levels) level: skill.levelDefinition(level)!,
      },
    );
  }

  final mounted = fixture('${subject.name}.mounted.walk');
  final driving = fixture(
    '${subject.name}.driving.walk',
    intermediate: kind == SuggestedNextKind.nextAvailableLevel,
  );
  final anchor = kind == SuggestedNextKind.sameFamilySkill
      ? fixture('${subject.name}.driving.trot')
      : driving;
  SkillProgressRecord progress(
    CurriculumSkill skill,
    LevelState state,
    int day,
  ) => SkillProgressRecord(
    skillId: skill.id,
    subject: subject,
    levels: {
      DifficultyState.Introductory: LevelProgress(
        state: state,
        updatedAt: DateTime.utc(2026, 11, day),
      ),
    },
  );
  return SkillTreeV2Repository(
    store: InMemorySkillTreeV2Store(
      skills: [mounted, driving, if (anchor.id != driving.id) anchor],
      initialProgress: {
        '${subject.name}:$_profileId': {
          mounted.id: progress(mounted, LevelState.PROFICIENT, 1),
          anchor.id: progress(
            anchor,
            kind == SuggestedNextKind.continueLearning
                ? LevelState.LEARNING
                : LevelState.PROFICIENT,
            2,
          ),
        },
      },
    ),
  );
}
