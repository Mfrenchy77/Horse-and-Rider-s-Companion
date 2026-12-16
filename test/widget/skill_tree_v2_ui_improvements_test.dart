import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySkillTreeV2Store store;
  late SkillTreeV2Repository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
    store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    repository = SkillTreeV2Repository(store: store);
  });

  testWidgets(
    'Skill Tree V2 hides duplicate Suggest an Improvement in mobile detail '
    'and keeps Educational Components collapsed by default',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 840);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final settings = SettingsController(SettingsService());
      await settings.loadSettings();
      addTearDown(settings.dispose);

      final harness = await AppTestHarness.create();
      addTearDown(harness.close);

      // Find a Rider skill in a category that has educational
      // components.
      final families = (await store.fetchFamilies())
          .where((f) => f.subject == SkillSubject.rider)
          .toList();
      final defaultRealm = families.first.realm;
      final skills = await store.fetchSkills();
      final sampleSkill = skills.firstWhere(
        (s) =>
            s.subject == SkillSubject.rider &&
            s.realm == defaultRealm &&
            s.levels.isNotEmpty &&
            s.levels.values.every((d) => d.components.isNotEmpty),
      );
      final sampleFamily = families.firstWhere(
        (f) => f.id == sampleSkill.familyId,
      );
      final firstComponent = sampleSkill.levels.values.first.components.first;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(420, 840)),
          child: SettingsControllerScope(
            controller: settings,
            child: BlocProvider<AppCubit>.value(
              value: harness.cubit,
              child: MaterialApp(
                theme: mainThemeDark,
                home: SkillTreeV2View(repository: repository),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // General Suggest an Improvement is available on the Skill Tree list.
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarOverflowMenu')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2MenuSuggestImprovement')),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();

      // Open the sample skill in mobile detail.
      await tester.tap(
        find.byKey(Key('skillTreeV2Realm_${defaultRealm.name}')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(sampleFamily.name));
      await tester.tap(find.text(sampleFamily.name));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      await tester.ensureVisible(find.text(sampleSkill.name));
      await tester.tap(find.text(sampleSkill.name));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      // Contextual Suggest Improvement for This Skill is shown.
      expect(
        find.byKey(const Key('skillDetailV2SuggestButton')),
        findsOneWidget,
      );

      // Educational Components is collapsed by default and expands on tap.
      final toggleFinder = find.byKey(
        const Key('educationalComponentsToggle'),
        skipOffstage: false,
      );
      expect(toggleFinder, findsOneWidget);
      expect(find.textContaining(firstComponent.title), findsNothing);

      await tester.ensureVisible(toggleFinder);
      await tester.tap(toggleFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.textContaining(firstComponent.title), findsOneWidget);

      await tester.tap(toggleFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.textContaining(firstComponent.title), findsNothing);

      // Share takes the menu's place without moving Search.
      expect(
        find.byKey(const Key('skillTreeV2AppBarOverflowMenu')),
        findsNothing,
      );
      expect(find.byKey(const Key('skillTreeV2ShareSkill')), findsOneWidget);
      final search = find.byKey(const Key('skillTreeV2AppBarSearchButton'));
      final searchX = tester.getCenter(search).dx;

      // Back to list restores general Suggest an Improvement.
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.getCenter(search).dx, searchX);
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarOverflowMenu')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2MenuSuggestImprovement')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Desktop and mobile skill navigation transitions are keyed by skill ID '
    'and respect reduced motion',
    (tester) async {
      final families = (await store.fetchFamilies())
          .where((f) => f.subject == SkillSubject.rider)
          .toList();
      final defaultRealm = families.first.realm;
      final skills = (await store.fetchSkills())
          .where(
            (s) => s.subject == SkillSubject.rider && s.realm == defaultRealm,
          )
          .toList();
      final firstSkill = skills.first;
      final firstFamily = families.firstWhere(
        (f) => f.id == firstSkill.familyId,
      );

      final settings = SettingsController(SettingsService());
      await settings.loadSettings();
      addTearDown(settings.dispose);

      final harness = await AppTestHarness.create();
      addTearDown(harness.close);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final dispatcher = tester.platformDispatcher
        ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);

      Future<void> mount(String layout) async {
        await tester.pumpWidget(
          SettingsControllerScope(
            controller: settings,
            child: BlocProvider<AppCubit>.value(
              value: harness.cubit,
              child: MaterialApp(
                theme: mainThemeDark,
                home: SkillTreeV2View(
                  key: ValueKey(layout),
                  repository: repository,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      final category = find.byKey(Key('skillTreeV2Realm_${defaultRealm.name}'));
      final family = find.byKey(Key('skillFamilyHeader_${firstFamily.id}'));
      final skill = find.byKey(Key('skillCard_${firstSkill.id}'));
      final back = find.byKey(const Key('skillTreeV2AppBarBackButton'));
      Future<void> choose(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pump();
      }

      await mount('desktop');
      await choose(category);
      await choose(family);
      await choose(skill);
      final detail = find.byKey(ValueKey('desktopDetail_${firstSkill.id}'));
      expect(detail, findsOneWidget);
      final position = tester.getTopLeft(detail);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(detail), position);

      tester.view.physicalSize = const Size(420, 840);
      await mount('phone');
      final categoryId = 'category:${defaultRealm.name}';
      final familyId = 'family:${firstFamily.id}';
      final skillId = 'skill:${firstSkill.id}';
      Finder moving(String id) => find.byKey(ValueKey('moving_$id'));
      await choose(category);
      expect(moving(categoryId), findsNothing);
      expect(family, findsOneWidget);
      await choose(back);

      dispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pumpAndSettle();
      Future<void> travel(
        Finder target,
        String id, {
        bool reverse = false,
      }) async {
        await choose(target);
        await tester.pump(const Duration(milliseconds: 1));
        final heading = moving(id);
        expect(heading, findsOneWidget);
        final startY = tester.getCenter(heading).dy;
        await tester.pump(const Duration(milliseconds: 155));
        expect(
          tester.getCenter(heading).dy,
          reverse ? greaterThan(startY) : lessThan(startY),
          reason: id,
        );
        final arrival = find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) => widget is SkillTreeMotionAnchor && widget.id == id,
              ),
              matching: find.byType(FadeTransition),
            )
            .first;
        // The label should never be painted twice mid-flight.
        expect(tester.widget<FadeTransition>(arrival).opacity.value, 0);
        await tester.pumpAndSettle();
        expect(tester.widget<FadeTransition>(arrival).opacity.value, 1);
        expect(heading, findsNothing);
        expect(tester.takeException(), isNull);
      }

      await travel(category, categoryId);
      await travel(family, familyId);
      await travel(skill, skillId);
      expect(find.byKey(Key('skillDetailV2_${firstSkill.id}')), findsOneWidget);
      await travel(back, skillId, reverse: true);
      expect(skill, findsOneWidget);
      await travel(back, familyId, reverse: true);
      expect(family, findsOneWidget);
      await travel(back, categoryId, reverse: true);
      expect(category, findsOneWidget);
    },
  );
}
