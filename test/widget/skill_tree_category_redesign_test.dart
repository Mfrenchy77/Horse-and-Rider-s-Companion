import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/featured_category_navigation.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_category_illustration.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_list_v2.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:mocktail/mocktail.dart';

import '../support/visual_test_helpers.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

class _CountingStore implements SkillTreeV2Store {
  _CountingStore(this._inner);

  final SkillTreeV2Store _inner;

  int curriculumReads = 0;
  int progressReads = 0;
  int verificationReads = 0;

  @override
  Future<List<SkillFamily>> fetchFamilies() {
    curriculumReads++;
    return _inner.fetchFamilies();
  }

  @override
  Future<List<CurriculumSkill>> fetchSkills() {
    curriculumReads++;
    return _inner.fetchSkills();
  }

  @override
  Future<Map<String, SkillProgressRecord>> fetchProgress({
    required SkillSubject subject,
    required String profileDocId,
  }) {
    progressReads++;
    return _inner.fetchProgress(subject: subject, profileDocId: profileDocId);
  }

  @override
  Future<Map<String, SkillVerificationRecord>> fetchVerifications({
    required SkillSubject subject,
    required String profileDocId,
  }) {
    verificationReads++;
    return _inner.fetchVerifications(
      subject: subject,
      profileDocId: profileDocId,
    );
  }

  @override
  Future<List<VerificationEvent>> fetchVerificationEvents({
    required SkillSubject subject,
    required String profileDocId,
  }) => _inner.fetchVerificationEvents(
    subject: subject,
    profileDocId: profileDocId,
  );

  @override
  Future<void> setLevelProgress({
    required SkillSubject subject,
    required String profileDocId,
    required String skillId,
    required DifficultyState level,
    required LevelState? state,
    required String actorUid,
    String? actorName,
  }) => _inner.setLevelProgress(
    subject: subject,
    profileDocId: profileDocId,
    skillId: skillId,
    level: level,
    state: state,
    actorUid: actorUid,
    actorName: actorName,
  );
}

AppState _buildTestAppState({
  bool isForRider = true,
  HorseProfile? horseProfile,
}) {
  final rider = RiderProfile(
    id: 'uid-alex',
    email: 'alex@example.com',
    name: 'Alex Rider',
    homeUrl: '',
    picUrl: '',
  );
  return const AppState.authenticated(
    User(id: 'uid-alex', name: 'Alex Rider', email: 'alex@example.com'),
  ).copyWith(
    isGuest: false,
    isForRider: isForRider,
    usersProfile: rider,
    horseProfile: horseProfile,
    hasResourceCatalogue: true,
    resources: const [],
  );
}

ThemeData _withScreenshotFonts(ThemeData base) {
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: (base.chipTheme.labelStyle ?? const TextStyle()).copyWith(
        fontFamily: 'Roboto',
      ),
    ),
  );
}

Future<void> _loadScreenshotFonts() => loadPortableTestFonts();

Widget _wrapTree({
  required AppCubit appCubit,
  required SkillTreeV2Repository repo,
  required SettingsController settings,
  ThemeData? themeOverride,
  bool disableAnimations = false,
  bool useAppViewBackdrop = true,
  String? initialSkillId,
}) {
  final theme = themeOverride ?? mainThemeDark;
  return SettingsControllerScope(
    controller: settings,
    child: BlocProvider<AppCubit>.value(
      value: appCubit,
      child: MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: theme,
        themeMode: theme.brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        builder: (context, child) {
          var result = child ?? const SizedBox.shrink();
          if (useAppViewBackdrop) {
            final gradients = Theme.of(context).extension<SurfaceGradients>();
            result = DecoratedBox(
              decoration: BoxDecoration(gradient: gradients?.background),
              child: result,
            );
          }
          if (disableAnimations) {
            result = MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: result,
            );
          }
          return result;
        },
        home: SkillTreeV2View(repository: repo, initialSkillId: initialSkillId),
      ),
    ),
  );
}

Future<List<int>> _samplePixelRgba(
  WidgetTester tester,
  GlobalKey key, {
  required int x,
  required int y,
}) async {
  late List<int> rgba;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final byteData = await image.toByteData();
    final width = image.width;
    image.dispose();
    final offset = (y * width + x) * 4;
    rgba = [
      byteData!.getUint8(offset),
      byteData.getUint8(offset + 1),
      byteData.getUint8(offset + 2),
      byteData.getUint8(offset + 3),
    ];
  });
  return rgba;
}

Future<void> _captureBoundaryPng(
  WidgetTester tester,
  GlobalKey key,
  String outputPath, {
  double pixelRatio = 1.5,
}) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData != null) {
      final file = File(outputPath);
      file.parent.createSync(recursive: true);
      await file.writeAsBytes(byteData.buffer.asUint8List());
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsController settings;
  late List<SkillFamily> allFamilies;
  late List<CurriculumSkill> allSkills;

  setUpAll(() async {
    settings = SettingsController(SettingsService());
    await settings.loadSettings();
    await _loadScreenshotFonts();
    await DictionaryRepository.cachedEntries();
    final baseStore = await const AssetCurriculumV2Loader().loadInMemoryStore();
    allFamilies = await baseStore.fetchFamilies();
    allSkills = await baseStore.fetchSkills();
  });

  group('Animated Skill Tree Category Redesign', () {
    void expectCompactCategory(String title) {
      expect(find.byType(CompactSelectedCategoryBanner), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(
        find.byKey(const Key('skillTreeCategoryFamiliesHeading')),
        findsNothing,
      );
      expect(
        find.textContaining(RegExp(r'^\d+ famil(?:y|ies)$')),
        findsNothing,
      );
    }

    test('bundles all 9 optimized monochrome category SVGs cleanly', () {
      expect(SkillCategoryIllustrationAssets.allAssets.length, 9);
      for (final assetPath in SkillCategoryIllustrationAssets.allAssets) {
        final file = File(assetPath);
        expect(file.existsSync(), isTrue, reason: 'Missing $assetPath');
        expect(file.lengthSync(), lessThan(30 * 1024));
        final svg = file.readAsStringSync();
        expect(svg, contains('viewBox="0 0 384 224"'));
        expect(svg, contains('fill="#000000"'));
        expect(svg, isNot(contains('<image')));
        expect(svg, isNot(contains('fill="#ffffff"')));
      }

      // Six Driving families extend the existing curriculum.
      final familiesJson =
          jsonDecode(File('curriculum/v2/families.json').readAsStringSync())
              as List<dynamic>;
      expect(familiesJson.length, 39);

      // Existing illustrations retain mappings; Driving shares vehicle art.
      for (final subject in SkillSubject.values) {
        expect(
          SkillCategoryIllustrationAssets.assetFor(
            subject: subject,
            realm: SkillCategory.Driving,
          ),
          SkillCategoryIllustrationAssets.driving,
        );
      }
      expect(
        SkillCategoryIllustrationAssets.assetFor(
          subject: SkillSubject.rider,
          realm: SkillCategory.Husbandry,
        ),
        SkillCategoryIllustrationAssets.riderHusbandry,
      );
      expect(
        SkillCategoryIllustrationAssets.assetFor(
          subject: SkillSubject.rider,
          realm: SkillCategory.In_Hand,
        ),
        SkillCategoryIllustrationAssets.riderInHand,
      );
      expect(
        SkillCategoryIllustrationAssets.assetFor(
          subject: SkillSubject.rider,
          realm: SkillCategory.Mounted,
        ),
        SkillCategoryIllustrationAssets.riderMounted,
      );
      expect(
        SkillCategoryIllustrationAssets.assetFor(
          subject: SkillSubject.rider,
          realm: SkillCategory.Other,
        ),
        SkillCategoryIllustrationAssets.riderTheoryKnowledge,
      );
      expect(
        SkillCategoryIllustrationAssets.assetFor(
          subject: SkillSubject.horse,
          realm: SkillCategory.In_Hand,
        ),
        SkillCategoryIllustrationAssets.horseInHand,
      );
      expect(
        SkillCategoryIllustrationAssets.assetFor(
          subject: SkillSubject.horse,
          realm: SkillCategory.Mounted,
        ),
        SkillCategoryIllustrationAssets.horseMounted,
      );
    });

    testWidgets('fits unselected Rider and Horse tiles in one even row on '
        'tablet and desktop', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final width in [768.0, 1280.0]) {
        tester.view.physicalSize = Size(width, 800);
        for (final subject in SkillSubject.values) {
          final realms = realmsForSubject(subject);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: FeaturedCategoryNavigation(
                  subject: subject,
                  availableRealms: realms,
                  selectedRealm: null,
                  familyCountsByRealm: const {},
                  onSelectRealm: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final rects = [
            for (final realm in realms)
              tester.getRect(find.byKey(Key('skillTreeV2Realm_${realm.name}'))),
          ];
          expect(rects.first.left, 0);
          expect(rects.last.right, closeTo(width, 0.1));
          for (var i = 0; i < rects.length; i++) {
            expect(rects[i].top, rects.first.top);
            expect(rects[i].width, closeTo(rects.first.width, 0.1));
            expect(rects[i].height, rects.first.height);
            if (i > 0) expect(rects[i].left, greaterThan(rects[i - 1].right));
          }
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets(
      'promotes categories smoothly on tap, supports rapid taps, preserves '
      'canonical ordering, and incurs zero extra backend reads',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final inner = InMemorySkillTreeV2Store(
          families: allFamilies,
          skills: allSkills,
        );
        final counting = _CountingStore(inner);
        final repo = SkillTreeV2Repository(store: counting);
        final mockAppCubit = _MockAppCubit();
        when(() => mockAppCubit.state).thenReturn(_buildTestAppState());

        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            themeOverride: _withScreenshotFonts(mainThemeDark),
          ),
        );
        await tester.pumpAndSettle();

        final readsAfterInit =
            counting.curriculumReads +
            counting.progressReads +
            counting.verificationReads;

        expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
        expect(find.byType(SvgPicture), findsWidgets);

        final initialHusbandryRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
        );
        final initialInHandRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_In_Hand')),
        );
        final initialMountedRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Mounted')),
        );
        final initialDrivingRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Driving')),
        );
        final initialOtherRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Other')),
        );

        expect(initialHusbandryRect.bottom, lessThan(initialInHandRect.top));
        expect(initialInHandRect.bottom, lessThan(initialMountedRect.top));
        expect(initialMountedRect.bottom, lessThan(initialDrivingRect.top));
        expect(initialDrivingRect.bottom, lessThan(initialOtherRect.top));
        expect(initialDrivingRect.height, greaterThanOrEqualTo(48));
        expect(find.byType(SkillFamilyListV2), findsNothing);

        // Tap Mounted -> enters Category step without auto-opening a skill.
        final mountedCard = find.byKey(const Key('skillTreeV2Realm_Mounted'));
        await tester.ensureVisible(mountedCard);
        await tester.tap(mountedCard);
        await tester.pumpAndSettle();

        expectCompactCategory('Mounted');
        expect(
          find.byKey(
            const Key('skillFamily_rider.mounted.position_balance_safety'),
          ),
          findsOneWidget,
        );
        expect(find.byType(SkillDetailV2Panel), findsNothing);

        // Opening a family focuses just that family. The category cue
        // returns to the full list, still without selecting a skill.
        final position = find.byKey(
          const Key('skillFamilyHeader_rider.mounted.position_balance_safety'),
        );
        final gaits = find.byKey(
          const Key('skillFamilyHeader_rider.mounted.gaits_rhythm_transitions'),
        );
        expect(gaits, findsOneWidget);
        await tester.ensureVisible(position);
        await tester.tap(position);
        await tester.pumpAndSettle();
        expect(position, findsOneWidget);
        expect(gaits, findsNothing);
        expect(
          find.byKey(const Key('skillCard_rider.mounted.seat_balance')),
          findsOneWidget,
        );
        expect(find.byType(SkillDetailV2Panel), findsNothing);
        expect(find.byKey(const Key('skillTreeV2AllCategories')), findsNothing);
        await tester.tap(find.byKey(const Key('skillTreeV2BackToCategory')));
        await tester.pumpAndSettle();
        expectCompactCategory('Mounted');
        expect(gaits, findsOneWidget);
        expect(
          find.byKey(const Key('skillCard_rider.mounted.seat_balance')),
          findsNothing,
        );

        // Return to All categories, tap In-Hand, then return and tap Other.
        final allCategories = find.byKey(const Key('skillTreeV2AllCategories'));
        await tester.ensureVisible(allCategories);
        await tester.tap(allCategories);
        await tester.pumpAndSettle();
        final inHandCard = find.byKey(const Key('skillTreeV2Realm_In_Hand'));
        await tester.ensureVisible(inHandCard);
        await tester.tap(inHandCard);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pumpAndSettle();
        final otherCard = find.byKey(const Key('skillTreeV2Realm_Other'));
        await tester.ensureVisible(otherCard);
        await tester.tap(otherCard);
        await tester.pumpAndSettle();

        expectCompactCategory('Theory & Knowledge');

        await tester.tap(allCategories);
        await tester.pumpAndSettle();
        expect(find.byType(SkillFamilyListV2), findsNothing);
        expect(allCategories, findsNothing);
        expect(
          find.byKey(const Key('skillTreeV2Realm_Mounted')),
          findsOneWidget,
        );

        // Zero additional backend reads during category navigation.
        final readsAfterNav =
            counting.curriculumReads +
            counting.progressReads +
            counting.verificationReads;
        expect(readsAfterNav, readsAfterInit);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays actual 3-category navigation for Horse Skills without '
      'fabricating categories',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repo = SkillTreeV2Repository(
          store: InMemorySkillTreeV2Store(
            families: allFamilies,
            skills: allSkills,
          ),
        );
        final mockAppCubit = _MockAppCubit();
        when(() => mockAppCubit.state).thenReturn(
          _buildTestAppState(
            isForRider: false,
            horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
          ),
        );

        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            themeOverride: _withScreenshotFonts(mainThemeDark),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('skillTreeV2Realm_In_Hand')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Mounted')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Driving')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
          findsNothing,
        );
        expect(find.byKey(const Key('skillTreeV2Realm_Other')), findsNothing);

        final initialInHandRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_In_Hand')),
        );
        final initialMountedRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Mounted')),
        );
        final initialDrivingRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Driving')),
        );
        expect(initialInHandRect.top, lessThan(initialMountedRect.top));
        expect(initialMountedRect.top, lessThan(initialDrivingRect.top));
        expect(find.byType(SkillFamilyListV2), findsNothing);
        expect(initialMountedRect.height, greaterThanOrEqualTo(48));

        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();

        expectCompactCategory('Mounted');
        expect(
          find.byKey(const Key('skillTreeV2AllCategories')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'preserves selected category across Explore/My Skills, handles search, '
      'deep links, reduced motion, and Light/Dark responsive breakpoints',
      (tester) async {
        final repo = SkillTreeV2Repository(
          store: InMemorySkillTreeV2Store(
            families: allFamilies,
            skills: allSkills,
          ),
        );
        final mockAppCubit = _MockAppCubit();
        when(() => mockAppCubit.state).thenReturn(_buildTestAppState());

        // 1) Deep link directly into a Mounted skill promotes Mounted banner.
        final mountedSkill = allSkills.firstWhere(
          (s) =>
              s.subject == SkillSubject.rider &&
              s.realm == SkillCategory.Mounted,
        );
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            themeOverride: _withScreenshotFonts(mainThemeLight),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(Key('skillFamilyHeader_${mountedSkill.familyId}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(Key('skillCard_${mountedSkill.id}')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byType(DesktopCategorySwitchStrip),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Mounted')),
          findsOneWidget,
        );
        expect(find.byType(SkillDetailV2Panel), findsOneWidget);

        // Toggle via All categories -> My Skills -> Explore Skills.
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('My Skills'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('skillTreeV2ViewModeSelector')),
            matching: find.text('Explore Skills'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

        // Search -> close search restores cleanly -> open In-Hand category.
        await tester.tap(
          find.byKey(const Key('skillTreeV2AppBarSearchButton')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('skillTreeV2SearchField')),
          'grooming',
        );
        await tester.pumpAndSettle();
        expect(find.text('Search Results'), findsOneWidget);

        await tester.tap(find.byTooltip('Close search'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
        await tester.pumpAndSettle();
        expect(find.text('In-Hand Skill Families'), findsOneWidget);
        expect(find.text('Search Results'), findsNothing);

        // 2) Narrow Mobile 320x700 + Reduced Motion + Light Theme.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        tester.view.physicalSize = const Size(320, 700);
        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            themeOverride: _withScreenshotFonts(mainThemeLight),
            disableAnimations: true,
          ),
        );
        await tester.pumpAndSettle();

        final narrowHusbandryRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
        );
        final narrowInHandRect = tester.getRect(
          find.byKey(const Key('skillTreeV2Realm_In_Hand')),
        );
        expect(narrowHusbandryRect.bottom, lessThan(narrowInHandRect.top));
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pump();
        expect(
          find.byKey(const Key('skillTreeV2AllCategories')),
          findsOneWidget,
        );

        // 3) Tablet 768x1024 + Dark Theme.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        tester.view.physicalSize = const Size(768, 1024);
        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            themeOverride: _withScreenshotFonts(mainThemeDark),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SkillFamilyListV2), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'light theme renders opaque Classic Blue-Gray backdrop cleanly even '
      'without AppView builder, and supports live Rider/Horse, theme, and '
      'narrow rapid-tap switching',
      (tester) async {
        final repo = SkillTreeV2Repository(
          store: InMemorySkillTreeV2Store(
            families: allFamilies,
            skills: allSkills,
          ),
        );
        final mockAppCubit = _MockAppCubit();
        final stateController = StreamController<AppState>.broadcast();
        addTearDown(stateController.close);

        final riderState = _buildTestAppState();
        final horseState = _buildTestAppState(
          isForRider: false,
          horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
        );
        whenListen(
          mockAppCubit,
          stateController.stream,
          initialState: riderState,
        );

        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Standalone MaterialApp without AppView gradient builder still renders
        // an opaque Classic Blue-Gray light backdrop via AppScaffoldBackdrop.
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _wrapTree(
              appCubit: mockAppCubit,
              repo: repo,
              settings: settings,
              themeOverride: _withScreenshotFonts(mainThemeLight),
              useAppViewBackdrop: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final marginRgba = await _samplePixelRgba(
          tester,
          boundaryKey,
          x: 8,
          y: 260,
        );
        expect(marginRgba[3], 255, reason: 'Light backdrop must be opaque');
        expect(marginRgba[0], greaterThan(170));
        expect(marginRgba[1], greaterThan(190));
        expect(marginRgba[2], greaterThan(205));

        // Select Theory & Knowledge (Rider-only category), then switch live to
        // Horse: stale Other selection must clear to the Horse overview.
        final otherBtn = find.byKey(const Key('skillTreeV2Realm_Other'));
        await tester.ensureVisible(otherBtn);
        await tester.tap(otherBtn);
        await tester.pumpAndSettle();
        expectCompactCategory('Theory & Knowledge');

        when(() => mockAppCubit.state).thenReturn(horseState);
        stateController.add(horseState);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('skillTreeV2Realm_In_Hand')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Mounted')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
          findsNothing,
        );
        expect(find.byKey(const Key('skillTreeV2Realm_Other')), findsNothing);
        expect(find.byType(SkillFamilyListV2), findsNothing);

        // Switch Horse to Mounted -> All categories -> My Skills ->
        // Explore Skills.
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('My Skills'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('skillTreeV2ViewModeSelector')),
            matching: find.text('Explore Skills'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

        // Switch live back to Rider and stress-test rapid category taps on
        // narrow mobile across Dark -> Light theme swap.
        when(() => mockAppCubit.state).thenReturn(riderState);
        stateController.add(riderState);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('skillTreeV2Realm_Other')), findsOneWidget);

        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pump(const Duration(milliseconds: 50));
        final rapidOther = find.byKey(const Key('skillTreeV2Realm_Other'));
        await tester.ensureVisible(rapidOther);
        await tester.tap(rapidOther);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        expectCompactCategory('Mounted');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays Wave 1 new families and skills cleanly across Rider & Horse '
      'category navigation',
      (tester) async {
        final repo = SkillTreeV2Repository(
          store: InMemorySkillTreeV2Store(
            families: allFamilies,
            skills: allSkills,
          ),
        );
        final mockAppCubit = _MockAppCubit();
        final stateController = StreamController<AppState>.broadcast();
        addTearDown(stateController.close);

        final riderState = _buildTestAppState();
        final horseState = _buildTestAppState(
          isForRider: false,
          horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
        );
        when(() => mockAppCubit.state).thenReturn(riderState);
        whenListen(
          mockAppCubit,
          stateController.stream,
          initialState: riderState,
        );

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 900);

        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            disableAnimations: true,
          ),
        );
        await tester.pumpAndSettle();

        // 1. Rider -> Mounted -> Gaits, Rhythm & Transitions shows Canter,
        //    Counter-Canter, and Flying Lead Changes.
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(
            const Key(
              'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
            ),
          ),
        );
        await tester.tap(
          find.byKey(
            const Key(
              'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillCard_rider.mounted.canter')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillCard_rider.mounted.counter_canter')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillCard_rider.mounted.flying_lead_changes')),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.byKey(const Key('skillCard_rider.mounted.flying_lead_changes')),
        );
        await tester.tap(
          find.byKey(const Key('skillCard_rider.mounted.flying_lead_changes')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(
            const Key('skillDetailV2_rider.mounted.flying_lead_changes'),
          ),
          findsOneWidget,
        );

        // 2. Rider -> Theory & Knowledge shows renamed Training Principles.
        final theory = find.byKey(const Key('skillTreeV2Realm_Other'));
        await tester.ensureVisible(theory);
        await tester.tap(theory);
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(
            const Key('skillFamilyHeader_rider.theory.training_principles'),
          ),
        );
        await tester.tap(
          find.byKey(
            const Key('skillFamilyHeader_rider.theory.training_principles'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillCard_rider.theory.training_pyramid')),
          findsOneWidget,
        );
        expect(
          find.text('Training Principles & the Training Pyramid'),
          findsWidgets,
        );

        // 3. Horse -> In-Hand shows Ground Control & Yielding with 3 skills.
        when(() => mockAppCubit.state).thenReturn(horseState);
        stateController.add(horseState);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
        await tester.pumpAndSettle();
        final horseYieldHeader = find.byKey(
          const Key('skillFamilyHeader_horse.in_hand.ground_control_yielding'),
        );
        expect(horseYieldHeader, findsOneWidget);
        await tester.ensureVisible(horseYieldHeader);
        await tester.tap(horseYieldHeader);
        await tester.pumpAndSettle();
        for (final id in const [
          'horse.in_hand.yield_hindquarters',
          'horse.in_hand.yield_forequarters',
          'horse.in_hand.sidepass_in_hand',
        ]) {
          expect(find.byKey(Key('skillCard_$id')), findsOneWidget);
        }
        final horseHindquartersCard = find.byKey(
          const Key('skillCard_horse.in_hand.yield_hindquarters'),
        );
        await tester.ensureVisible(horseHindquartersCard);
        await tester.tap(horseHindquartersCard);
        await tester.pumpAndSettle();
        expect(
          find.byKey(
            const Key('skillDetailV2_horse.in_hand.yield_hindquarters'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays Wave 3 foundational skills cleanly inside target Rider & '
      'Horse families',
      (tester) async {
        final repo = SkillTreeV2Repository(
          store: InMemorySkillTreeV2Store(
            families: allFamilies,
            skills: allSkills,
          ),
        );
        final mockAppCubit = _MockAppCubit();
        final stateController = StreamController<AppState>.broadcast();
        addTearDown(stateController.close);

        final riderState = _buildTestAppState();
        final horseState = _buildTestAppState(
          isForRider: false,
          horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
        );
        when(() => mockAppCubit.state).thenReturn(riderState);
        whenListen(
          mockAppCubit,
          stateController.stream,
          initialState: riderState,
        );

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 900);

        await tester.pumpWidget(
          _wrapTree(
            appCubit: mockAppCubit,
            repo: repo,
            settings: settings,
            disableAnimations: true,
          ),
        );
        await tester.pumpAndSettle();

        // 1. Rider Mounted Position, Balance & Safety shows Seat & Balance
        //    and Emergency Situations & Recovery.
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        final posHeader = find.byKey(
          const Key('skillFamilyHeader_rider.mounted.position_balance_safety'),
        );
        await tester.ensureVisible(posHeader);
        await tester.tap(posHeader);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillCard_rider.mounted.seat_balance')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillCard_rider.mounted.emergency_control')),
          findsOneWidget,
        );

        // 2. Horse -> In-Hand displays Catching/Turnout, Obstacles/Outings,
        //    and Longeing inside their respective target families.
        when(() => mockAppCubit.state).thenReturn(horseState);
        stateController.add(horseState);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
        await tester.pumpAndSettle();

        for (final entry in const [
          ('horse.in_hand.leading_manners', 'horse.in_hand.catching_turnout'),
          (
            'horse.in_hand.travel_environments',
            'horse.in_hand.obstacles_outings',
          ),
          ('horse.in_hand.work_on_line', 'horse.in_hand.longeing'),
        ]) {
          final famHeader = find.byKey(Key('skillFamilyHeader_${entry.$1}'));
          await tester.ensureVisible(famHeader);
          await tester.tap(famHeader);
          await tester.pumpAndSettle();
          expect(find.byKey(Key('skillCard_${entry.$2}')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('captures Skill Tree category screenshots when '
        'CAPTURE_CATEGORY_SCREENSHOTS=1', (tester) async {
      if (Platform.environment['CAPTURE_CATEGORY_SCREENSHOTS'] != '1') return;

      final outDir = resolveVisualTestOutputDir(fallbackToTempDir: true)!;
      final repo = SkillTreeV2Repository(
        store: InMemorySkillTreeV2Store(
          families: allFamilies,
          skills: allSkills,
        ),
      );
      final mockAppCubit = _MockAppCubit();
      final mountedSkill = allSkills.firstWhere(
        (s) =>
            s.subject == SkillSubject.rider && s.realm == SkillCategory.Mounted,
      );

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

      Future<void> renderAndSnap({
        required Size size,
        required ThemeData theme,
        required AppState appState,
        required String fileName,
        bool tapMounted = true,
        bool landing = false,
      }) async {
        when(() => mockAppCubit.state).thenReturn(appState);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        final key = GlobalKey();
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: _wrapTree(
              appCubit: mockAppCubit,
              repo: repo,
              settings: settings,
              themeOverride: _withScreenshotFonts(theme),
              initialSkillId:
                  !landing && appState.isForRider && size.width >= 900
                  ? mountedSkill.id
                  : null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (tapMounted && !landing) {
          await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
          await tester.pumpAndSettle();
        }
        if (landing) {
          expect(
            tester
                .widget<FeaturedCategoryNavigation>(
                  find.byType(FeaturedCategoryNavigation),
                )
                .selectedRealm,
            isNull,
          );
          expect(find.byType(SkillFamilyListV2), findsNothing);
          expect(find.byType(SkillDetailV2Panel), findsNothing);
          expect(
            find.byKey(const Key('skillTreeV2LandingOpen')).hitTestable(),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
        await _captureBoundaryPng(
          tester,
          key,
          '$outDir/$fileName',
          pixelRatio: landing ? 1 : 1.5,
        );
      }

      final riderState = _buildTestAppState();
      final horseState = _buildTestAppState(
        isForRider: false,
        horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
      );

      for (final (device, size) in const [
        ('mobile', Size(390, 844)),
        ('desktop', Size(1280, 800)),
      ]) {
        for (final (appearance, theme) in [
          ('dark', mainThemeDark),
          ('light', mainThemeLight),
        ]) {
          await renderAndSnap(
            size: size,
            theme: theme,
            appState: riderState,
            fileName: 'skill_tree_landing_${device}_$appearance.png',
            landing: true,
          );
        }
      }

      await renderAndSnap(
        size: const Size(390, 844),
        theme: mainThemeDark,
        appState: riderState,
        fileName: 'skill_tree_cat_mobile_dark_rider.png',
      );
      await renderAndSnap(
        size: const Size(390, 844),
        theme: mainThemeDark,
        appState: horseState,
        fileName: 'skill_tree_cat_mobile_dark_horse.png',
      );
      await renderAndSnap(
        size: const Size(390, 844),
        theme: mainThemeLight,
        appState: riderState,
        fileName: 'skill_tree_cat_mobile_light_rider.png',
      );
      await renderAndSnap(
        size: const Size(768, 1024),
        theme: mainThemeDark,
        appState: riderState,
        fileName: 'skill_tree_cat_tablet_dark_rider.png',
      );
      await renderAndSnap(
        size: const Size(768, 1024),
        theme: mainThemeLight,
        appState: riderState,
        fileName: 'skill_tree_cat_tablet_light_rider.png',
      );
      await renderAndSnap(
        size: const Size(1280, 860),
        theme: mainThemeDark,
        appState: riderState,
        fileName: 'skill_tree_cat_desktop_dark_rider.png',
        tapMounted: false,
      );
      await renderAndSnap(
        size: const Size(1280, 860),
        theme: mainThemeLight,
        appState: riderState,
        fileName: 'skill_tree_cat_desktop_light_rider.png',
        tapMounted: false,
      );
    });
  });
}
