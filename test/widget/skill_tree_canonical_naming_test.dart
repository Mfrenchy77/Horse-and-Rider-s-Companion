import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

const _skillId = 'horse.in_hand.yield_hindquarters';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppTestHarness harness;
  late SettingsController settings;
  late SkillTreeV2Repository repository;
  final previousDictionaryStore = DictionaryRepository.defaultStore;

  setUpAll(() async {
    DictionaryRepository.defaultStore = InMemoryDictionaryStore();
    await loadPortableTestFonts();
  });
  tearDownAll(() {
    DictionaryRepository.defaultStore = previousDictionaryStore;
  });
  setUp(() async {
    harness = await AppTestHarness.create();
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        isForRider: false,
        hasResourceCatalogue: true,
      ),
    );
    settings = SettingsController(SettingsService());
    await settings.loadSettings();
    repository = SkillTreeV2Repository(
      store: await const AssetCurriculumV2Loader().loadInMemoryStore(),
    );
  });
  tearDown(() async {
    settings.dispose();
    await harness.close();
  });

  for (final size in [const Size(390, 844), const Size(1200, 900)]) {
    final layout = size.width < 600 ? 'mobile' : 'desktop';
    testWidgets('V2 opens canonical Horse In-Hand skill on $layout', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const boundaryKey = Key('canonicalNamingV2Screen');
      final theme = mainThemeDark.copyWith(
        textTheme: mainThemeDark.textTheme.apply(fontFamily: 'Roboto'),
        primaryTextTheme: mainThemeDark.primaryTextTheme.apply(
          fontFamily: 'Roboto',
        ),
        chipTheme: mainThemeDark.chipTheme.copyWith(
          labelStyle: mainThemeDark.chipTheme.labelStyle?.copyWith(
            fontFamily: 'Roboto',
          ),
        ),
      );
      await tester.pumpWidget(
        SettingsControllerScope(
          controller: settings,
          child: BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: RepositoryProvider<ResourcesRepository>.value(
              value: harness.resources,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: theme,
                home: RepaintBoundary(
                  key: boundaryKey,
                  child: SkillTreeV2View(
                    repository: repository,
                    initialSkillId: _skillId,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final panel = find.byKey(const Key('skillDetailV2_$_skillId'));
      expect(panel, findsOneWidget);
      expect(
        find.descendant(of: panel, matching: find.text('Turn on the Forehand')),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.text('Horse · In-Hand · Ground Control & Yielding'),
        ),
        findsOneWidget,
      );
      expect(harness.cubit.state.isForRider, isFalse);
      expect(find.text('While learning'), findsOneWidget);
      expect(find.text('What Proficient looks like'), findsOneWidget);
      expect(find.text('Progress for this level'), findsOneWidget);
      expect(find.text('What this level includes'), findsOneWidget);
      const guidanceExplanation =
          'Examples and practice ideas, not a separate checklist.';
      expect(find.text(guidanceExplanation), findsNothing);

      const previousTitle = 'Yielding the Hindquarters (In-Hand)';
      final aliasesFinder = find.byKey(const Key('skillDetailAliasesText'));
      String aliasesText() =>
          tester.widget<Text>(aliasesFinder).textSpan!.toPlainText();
      expect(aliasesFinder, findsNothing);
      final otherNames = find.text('Other names (5)');
      expect(otherNames, findsOneWidget);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'skill_tree_readability_${layout}_dark.png',
      );

      await tester.ensureVisible(otherNames);
      await tester.tap(otherNames);
      await tester.pumpAndSettle();
      expect(aliasesText(), contains(previousTitle));
      expect(find.text('Show fewer names'), findsOneWidget);
      expect(
        find.descendant(of: aliasesFinder, matching: find.byType(Chip)),
        findsNothing,
      );

      await tester.tap(find.text('Show fewer names'));
      await tester.pumpAndSettle();
      expect(aliasesFinder, findsNothing);
      await tester.tap(otherNames);
      await tester.pumpAndSettle();

      // Opening a different skill must not carry over alias disclosure state.
      final cubit = tester.element(panel).read<SkillTreeV2Cubit>()
        ..selectSkill('horse.in_hand.yield_forequarters');
      await tester.pumpAndSettle();
      expect(otherNames, findsOneWidget);
      expect(aliasesFinder, findsNothing);
      expect(find.text('Show fewer names'), findsNothing);
      cubit.selectSkill(_skillId);
      await tester.pumpAndSettle();
      expect(aliasesFinder, findsNothing);

      final componentsToggle = find.byKey(
        const Key('educationalComponentsToggle'),
      );
      await tester.ensureVisible(componentsToggle);
      await tester.tap(componentsToggle);
      await tester.pumpAndSettle();
      expect(find.text(guidanceExplanation), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
