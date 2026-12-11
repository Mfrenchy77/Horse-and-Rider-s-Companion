import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_info_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySkillTreeV2Store v2Store;

  setUpAll(() async {
    v2Store = await const AssetCurriculumV2Loader().loadInMemoryStore();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
  });

  testWidgets(
    'ResourceInfoBar resolves canonical V2 skill titles even when all '
    'resource skillTreeIds exist in the legacy Skills collection',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      final v2Repo = SkillTreeV2Repository(store: v2Store);

      final legacySkill = Skill(
        id: 'rider.husbandry.grooming_basics',
        rider: true,
        position: 1,
        skillName: 'Grooming basics',
        lastEditBy: 'Admin',
        lastEditDate: DateTime.utc(2025),
        description: 'Legacy grooming skill',
        category: SkillCategory.Husbandry,
        learningDescription: 'Learning grooming',
        proficientDescription: 'Proficient grooming',
      );

      // Seed AppCubit with the legacy skill so legacy matches cover all IDs.
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      harness.cubit.emit(
        harness.cubit.state.copyWith(allSkills: [legacySkill]),
      );

      final resource = Resource(
        id: 'res-legacy-grooming',
        name: 'Step-By-Step Guide To Grooming Your Horse',
        sourceName: 'Example Barn',
        url: 'https://example.com/grooming',
        skillTreeIds: const ['rider.husbandry.grooming_basics'],
      );

      await tester.pumpWidget(
        RepositoryProvider<SkillTreeV2Repository>.value(
          value: v2Repo,
          child: BlocProvider.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: HorseAndRidersTheme().getTheme(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ResourceInfoBar(resource: resource),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Must show canonical V2 title ("Grooming"), not legacy title.
      expect(find.text('Grooming'), findsOneWidget);
      expect(find.text('Grooming basics'), findsNothing);
    },
  );

  testWidgets(
    'recycled ResourceInfoBar stays compact after failed thumbnail and '
    'renders cached skill chips on frame 1',
    (tester) async {
      ResourceInfoBar.clearFailedImageCache();
      addTearDown(ResourceInfoBar.clearFailedImageCache);
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      final v2Repo = SkillTreeV2Repository(store: v2Store);
      await ResourceSkillCatalog.loadActiveSkills(repository: v2Repo);

      final resource = Resource(
        id: 'res-recycled-scroll',
        name: 'Broken Thumb Guide',
        url: 'https://example.com/guide',
        thumbnail: 'https://example.com/broken.jpg',
        skillTreeIds: const ['rider.husbandry.grooming_basics'],
      );

      Widget wrap(Key key) => RepositoryProvider<SkillTreeV2Repository>.value(
        value: v2Repo,
        child: BlocProvider.value(
          value: harness.cubit,
          child: MaterialApp(
            theme: HorseAndRidersTheme().getTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ResourceInfoBar(key: key, resource: resource),
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(wrap(const ValueKey('first')));
      // Cached V2 skill chip must appear immediately on frame 1.
      expect(find.text('Grooming'), findsOneWidget);
      final image = tester.widget<ResourceImage>(find.byType(ResourceImage));
      image.onLoadFailed?.call();
      await tester.pump();
      expect(find.byType(ResourceImage), findsNothing);

      // Remounting with a brand-new State (as SliverList does when scrolling
      // back up) must stay compact on frame 1 with zero banner inflation.
      await tester.pumpWidget(wrap(const ValueKey('recycled')));
      expect(find.byType(ResourceImage), findsNothing);
      expect(find.text('Grooming'), findsOneWidget);
    },
  );
}
