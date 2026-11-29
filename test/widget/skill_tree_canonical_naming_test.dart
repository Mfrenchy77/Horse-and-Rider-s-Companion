import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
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
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'skill_tree_canonical_naming_${layout}_dark.png',
      );
    });
  }
}
