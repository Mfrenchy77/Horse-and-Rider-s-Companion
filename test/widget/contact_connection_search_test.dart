import 'dart:convert';
import 'dart:io';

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

const _seatId = 'rider.mounted.seat_balance';
const _seatName = 'Independent Seat, Position & Balance';
const _pyramidId = 'rider.theory.training_pyramid';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppTestHarness harness;
  late SettingsController settings;
  late SkillTreeV2Repository repository;
  final previousDictionaryStore = DictionaryRepository.defaultStore;

  setUpAll(() async {
    final seed =
        jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
            as List<dynamic>;
    final reinContact = seed.cast<Map<String, dynamic>>().singleWhere(
      (entry) => entry['slug'] == 'rein-contact',
    );
    DictionaryRepository.defaultStore = InMemoryDictionaryStore(
      publishedEntries: [DictionaryEntry(reinContact)],
    );
    await loadPortableTestFonts();
  });
  tearDownAll(() {
    DictionaryRepository.defaultStore = previousDictionaryStore;
  });
  setUp(() async {
    harness = await AppTestHarness.create();
    harness.cubit.emit(
      harness.cubit.state.copyWith(hasResourceCatalogue: true),
    );
    settings = SettingsController(SettingsService());
    await settings.loadSettings();
    repository = SkillTreeV2Repository(
      store: await const AssetCurriculumV2Loader().loadInMemoryStore(),
    );
    await DictionaryRepository.cachedEntries();
  });
  tearDown(() async {
    settings.dispose();
    await harness.close();
  });

  for (final size in [const Size(390, 844), const Size(1200, 900)]) {
    final layout = size.width < 600 ? 'mobile' : 'desktop';
    testWidgets('Contact search explains existing skills on $layout', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const boundaryKey = Key('contactConnectionScreen');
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
                  child: SkillTreeV2View(repository: repository),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        MediaQuery.sizeOf(tester.element(find.byType(SkillTreeV2View))),
        size,
      );

      final search = find.byKey(const Key('skillTreeV2SearchField'));
      final seatRow = find.byKey(const Key('skillCard_$_seatId'));
      final seatHint = find.byKey(const Key('skillSearchMatch_$_seatId'));
      final pyramidRow = find.byKey(const Key('skillCard_$_pyramidId'));
      final pyramidHint = find.byKey(const Key('skillSearchMatch_$_pyramidId'));

      Future<void> searchFor(String query) async {
        await tester.ensureVisible(search);
        await tester.enterText(search, query);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      }

      await searchFor('contact');
      expect(seatRow, findsOneWidget);
      expect(
        find.descendant(of: seatRow, matching: find.text(_seatName)),
        findsOneWidget,
      );
      expect(seatHint, findsOneWidget);
      expect(tester.widget<Text>(seatHint).data, 'Matches: Rein contact');
      expect(
        tester.widget<Text>(pyramidHint).data,
        'Includes: Contact and connection · Introductory',
      );
      await tester.ensureVisible(seatRow);
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'contact_connection_search_${layout}_dark.png',
      );

      // A retained search phrase does not become a competing skill title.
      await searchFor('Contact/Connection');
      expect(pyramidRow, findsOneWidget);
      expect(
        find.descendant(
          of: pyramidRow,
          matching: find.text('Training Principles & the Training Pyramid'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(pyramidHint).data,
        'Matches: Contact/Connection',
      );

      // A matching component is more useful than repeating a matching AKA.
      await searchFor('following hands');
      expect(
        tester.widget<Text>(seatHint).data,
        'Includes: Following hands and soft rein feel · Introductory',
      );
      expect(find.text('Matches: Following hands'), findsNothing);

      // A direct title match needs no additional explanation.
      await searchFor('Independent Seat');
      expect(seatRow, findsOneWidget);
      expect(seatHint, findsNothing);

      await searchFor('following hands');
      await tester.ensureVisible(seatRow);
      await tester.tap(seatRow);
      await tester.pumpAndSettle();
      final panel = find.byKey(const Key('skillDetailV2_$_seatId'));
      expect(panel, findsOneWidget);
      expect(
        find.descendant(of: panel, matching: find.text(_seatName)),
        findsWidgets,
      );
      final includes = find.descendant(
        of: panel,
        matching: find.byKey(const Key('educationalComponentsToggle')),
      );
      await tester.ensureVisible(includes);
      await tester.tap(includes);
      await tester.pumpAndSettle();
      final followingHands = find.text('• Following hands and soft rein feel');
      expect(followingHands, findsOneWidget);
      expect(
        find.descendant(
          of: panel,
          matching: find.textContaining(
            'loose or draped rein',
            findRichText: true,
          ),
        ),
        findsWidgets,
      );
      await tester.ensureVisible(followingHands);
      await tester.pumpAndSettle();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'contact_connection_guidance_${layout}_dark.png',
      );

      final developToggle = find.byKey(
        const Key('developThisSkillAccordionToggle'),
      );
      await tester.ensureVisible(developToggle);
      if (find
          .byKey(const Key('developSkillFeaturedExerciseCard'))
          .evaluate()
          .isEmpty) {
        await tester.tap(developToggle);
        await tester.pumpAndSettle();
      }
      final dictionaryLink = find.byKey(
        const Key('developSkillDictTerm_rein-contact'),
      );
      expect(dictionaryLink, findsOneWidget);
      await tester.ensureVisible(dictionaryLink);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'contact_connection_footer_${layout}_dark.png',
      );
      await tester.tap(dictionaryLink);
      await tester.pumpAndSettle();
      expect(find.text('Rein Contact'), findsWidgets);
      expect(
        find.byKey(const Key('dictionaryDefinitionDialog')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
