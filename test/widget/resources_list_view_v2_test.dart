import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_view.dart';
import 'package:horseandriderscompanion/Theme/app_ornaments.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

void main() {
  List<Resource> sampleResources() {
    final now = DateTime(2026, 12, 11, 12);
    return <Resource>[
      Resource(
        id: 'balanced-halt',
        name: 'Helping Your Horse Find a Balanced Halt',
        type: ResourceType.article,
        authorName: 'Matthew French',
        description:
            'How timing your exhale and seat balance helps your horse halt '
            'squarely.',
        lastEditBy: 'owner@example.com',
        lastEditDate: now.subtract(const Duration(days: 2)),
        rating: 14,
        skillTreeIds: const ['s-halt'],
      ),
      Resource(
        id: 'hoof-care-pdf',
        name: 'Spring Hoof Care & Thrush Prevention Checklist',
        type: ResourceType.pdf,
        url: 'https://example.com/hoof-care.pdf',
        description: 'Mud-season frog inspection and drying checklist.',
        lastEditBy: 'vet@example.com',
        lastEditDate: now.subtract(const Duration(days: 10)),
        rating: 27,
      ),
      Resource(
        id: 'barn-aisle-long',
        name:
            'Practical Barn-Aisle Leading, Personal Space Boundaries, and Calm '
            'Everyday Handling for Horses That Crowd or Rush Through Doorways',
        type: ResourceType.article,
        authorName: 'Claire Bennett',
        description:
            'Everyday groundwork steps for calm pauses before narrow gates.',
        lastEditBy: 'coach@example.com',
        lastEditDate: now.subtract(const Duration(days: 15)),
        rating: 9,
      ),
    ];
  }

  List<Skill> sampleSkills() => <Skill>[
    Skill(
      id: 's-halt',
      skillName: 'Halt',
      description: 'Balanced square halt.',
      learningDescription: 'Steady rhythm into halt.',
      proficientDescription: 'Light, responsive square halt.',
      rider: true,
      position: 0,
      lastEditBy: 'owner@example.com',
      lastEditDate: DateTime(2026),
    ),
  ];

  Future<AppTestHarness> pumpResourcesV2(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    bool isGuest = false,
    bool isEditor = false,
    List<String> savedIds = const ['hoof-care-pdf'],
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final harness = await AppTestHarness.create();
    addTearDown(harness.close);

    final resources = sampleResources();
    final savedResources = resources
        .where((r) => savedIds.contains(r.id))
        .toList();
    final profile = isGuest
        ? null
        : RiderProfile(
            id: 'reader@example.com',
            email: 'reader@example.com',
            name: 'Alex Rider',
            editor: isEditor,
            savedResourcesList: savedIds,
          );

    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        resources: resources,
        savedResources: savedResources,
        allSkills: sampleSkills(),
        hasResourceCatalogue: true,
        isGuest: isGuest,
        usersProfile: profile,
      ),
    );

    await tester.pumpWidget(
      BlocProvider<AppCubit>.value(
        value: harness.cubit,
        child: MaterialApp(
          theme: theme ?? mainThemeDark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const ResourcesView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets(
    'Desktop renders inline Search, extended + Add resource FAB, centered '
    'AppOrnamentalDivider, and collapsible Details',
    (tester) async {
      await pumpResourcesV2(tester, size: const Size(1280, 800));

      // Wide desktop shows inline search and extended FAB label.
      expect(find.byKey(const Key('v2ResourcesSearchInput')), findsOneWidget);
      expect(find.byKey(const Key('v2MobileSearchIconButton')), findsNothing);
      expect(find.text('Add resource'), findsOneWidget);

      // Opening + centered existing filigree + continuing rows.
      expect(find.byKey(const Key('v2OpeningResource')), findsOneWidget);
      expect(find.byType(AppOrnamentalDivider), findsOneWidget);
      expect(
        find.text('Helping Your Horse Find a Balanced Halt'),
        findsOneWidget,
      );
      expect(
        find.text('Spring Hoof Care & Thrush Prevention Checklist'),
        findsOneWidget,
      );

      // Details are collapsed at rest and expand cleanly on tap.
      expect(
        find.byKey(const Key('v2DetailsPanel_balanced-halt')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('v2DetailsToggle_balanced-halt')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('v2DetailsPanel_balanced-halt')),
        findsOneWidget,
      );
      expect(find.text('Halt'), findsOneWidget);

      // Typing in inline Search filters to uniform rows without opening split.
      await tester.enterText(
        find.byKey(const Key('v2ResourcesSearchInput')),
        'hoof',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2OpeningResource')), findsNothing);
      expect(
        find.byKey(const Key('v2ResourceRow_hoof-care-pdf')),
        findsOneWidget,
      );
      expect(
        find.text('Helping Your Horse Find a Balanced Halt'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Phone collapses Search to 1-tap auto-focusing icon, uses compact + FAB, '
    'and passes 2.0x text scaling without overflow',
    (tester) async {
      await pumpResourcesV2(tester, size: const Size(390, 844));

      // Narrow phone hides inline search until tapped and uses compact + FAB.
      expect(find.byKey(const Key('v2MobileSearchIconButton')), findsOneWidget);
      expect(find.byKey(const Key('v2ResourcesSearchInput')), findsNothing);
      expect(find.text('Add resource'), findsNothing);
      expect(find.byKey(const Key('addResourceButton')), findsOneWidget);

      // Tapping search icon expands input and requests focus immediately.
      await tester.tap(find.byKey(const Key('v2MobileSearchIconButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2ResourcesSearchInput')), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const Key('v2ResourcesSearchInput')),
      );
      expect(field.focusNode?.hasFocus, isTrue);

      // Clear closes mobile search cleanly.
      await tester.tap(find.byKey(const Key('v2MobileSearchCloseButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2ResourcesSearchInput')), findsNothing);

      // Re-pump at true 2.0x text scaling on 390x844 phone — zero overflow.
      await pumpResourcesV2(
        tester,
        size: const Size(390, 844),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Options dialog sorts to image-free PDF lead, toggles Saved, and gates '
    'Edit/Delete by permission',
    (tester) async {
      await pumpResourcesV2(tester, size: const Size(1280, 800));

      // Open options dialog -> select Most Recommended (auto-closes).
      await tester.tap(find.byKey(const Key('v2ResourcesOptionsButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2MenuMyDrafts')), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('v2SortOption_mostRecommended')),
      );
      await tester.pumpAndSettle();

      // Dialog auto-closed, active sort chip shown, PDF promoted to opening.
      expect(find.byKey(const Key('resourcesOptionsDialogV2')), findsNothing);
      expect(find.byKey(const Key('v2ActiveSortChip')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('v2OpeningResource')),
          matching: find.text('Spring Hoof Care & Thrush Prevention Checklist'),
        ),
        findsOneWidget,
      );

      // Toggle Saved -> shows uniform row for saved PDF only.
      await tester.tap(find.byKey(const Key('v2SavedToggleButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2OpeningResource')), findsNothing);
      expect(
        find.byKey(const Key('v2ResourceRow_hoof-care-pdf')),
        findsOneWidget,
      );

      // Non-editor opening More actions dialog sees Report, NOT Edit/Delete.
      await tester.tap(find.byKey(const Key('v2DetailsToggle_hoof-care-pdf')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v2MoreButton_hoof-care-pdf')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('v2ReportResource_hoof-care-pdf')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('v2DeleteResource_hoof-care-pdf')),
        findsNothing,
      );
    },
  );
}
