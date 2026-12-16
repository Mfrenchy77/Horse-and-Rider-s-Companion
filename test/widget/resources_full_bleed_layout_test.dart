import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/ratings_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_magazine_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_rating_buttons.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_view.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

void main() {
  setUpAll(() async {
    await loadPortableTestFonts();
  });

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
            'squarely without pulling on the reins.',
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
            'Everyday Handling for Horses That Crowd Doorways',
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

  Future<AppTestHarness> pumpResources(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    bool disableAnimations = false,
    bool isGuest = false,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final harness = await AppTestHarness.create();
    addTearDown(harness.close);

    final resources = sampleResources();
    final profile = isGuest
        ? null
        : RiderProfile(
            id: 'reader@example.com',
            email: 'reader@example.com',
            name: 'Alex Rider',
            savedResourcesList: const ['hoof-care-pdf'],
          );

    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        resources: resources,
        savedResources: [resources[1]],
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
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          home: const RepaintBoundary(
            key: ValueKey('resourcesFullBleedShot'),
            child: ResourcesView(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final element = tester.element(find.byType(ResourcesView));
      await precacheImage(const AssetImage('assets/horse_text.png'), element);
    });
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets(
    'Keeps V1 AppBar Search and consolidated menu while rendering full-bleed '
    'alternating-shade rows without filigree and with collapsible Details',
    (tester) async {
      await pumpResources(tester, size: const Size(390, 844));

      // V1 AppBar Search + Back + consolidated menu are intact.
      expect(find.byKey(const Key('ResourcesTitle')), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byKey(const Key('appBarSearchButton')), findsOneWidget);
      expect(find.byKey(const Key('resourcesOverflowMenu')), findsOneWidget);
      expect(find.text('Resources'), findsOneWidget);
      expect(find.byKey(const Key('resourcesSortControl')), findsOneWidget);

      // List items render full-bleed edge-to-edge without AppSurfaceCard boxes
      // or ornamental filigree dividers.
      expect(find.byType(AppSurfaceCard), findsNothing);
      expect(find.byType(ResourcesItem), findsNWidgets(3));
      expect(find.byType(AppOrnamentalDivider), findsNothing);

      final items = tester
          .widgetList<ResourcesItem>(find.byType(ResourcesItem))
          .toList();
      expect(items[0].fullBleed, isTrue);
      expect(items[0].isOpening, isTrue);
      expect(items[0].bandGradient, isNotNull);
      expect(items[1].bandColor, isNotNull);
      expect(items[2].bandColor, isNotNull);
      expect(items[1].bandColor, isNot(equals(items[2].bandColor)));

      final itemRect = tester.getRect(find.byType(ResourcesItem).first);
      expect(itemRect.left, closeTo(0, 0.5));
      expect(itemRect.width, closeTo(390, 0.5));

      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesFullBleedShot')),
        'phone_full_bleed_dark_390x844.png',
      );

      // Details are collapsed by default and reveal skills + ratings + buttons.
      expect(find.byType(RatingsBar), findsNothing);
      expect(find.byType(ResourceRatingButtons), findsNothing);

      await tester.tap(
        find.byKey(const Key('resourceDetailsToggle_balanced-halt')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RatingsBar), findsOneWidget);
      expect(find.byType(ResourceRatingButtons), findsOneWidget);
      expect(find.text('Halt'), findsOneWidget);

      // Resource Search stays inline and leaves Dictionary in main navigation.
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await tester.pumpAndSettle();
      expect(find.text('Search Resources'), findsOneWidget);
      expect(find.byTooltip('Search Dictionary'), findsNothing);
    },
  );

  for (final width in [320.0, 390.0]) {
    testWidgets('Search suggestions fit at large text on a $width px phone', (
      tester,
    ) async {
      await pumpResources(tester, size: Size(width, 844), textScale: 2);
      final search = find.byKey(const Key('appBarSearchButton'));
      expect(find.bySemanticsLabel('Search Resources'), findsOneWidget);
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'barn');
      await tester.pumpAndSettle();
      final option = find.byKey(
        const Key('resourceSearchOption_barn-aisle-long'),
      );
      final rect = tester.getRect(option);
      expect(rect.left, greaterThanOrEqualTo(8));
      expect(rect.right, lessThanOrEqualTo(width - 8));
      expect(option.hitTestable(), findsOneWidget);
      expect(find.byTooltip('Search Dictionary'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Wide desktop magazine grid aligns to workspace width while Light Warm '
    'Parchment phone renders full-bleed alternating shades at 2.0x text',
    (tester) async {
      await pumpResources(tester, size: const Size(1280, 800));
      final cards = tester
          .widgetList<ResourceMagazineCard>(find.byType(ResourceMagazineCard))
          .toList();
      expect(cards.length, greaterThanOrEqualTo(2));
      expect(cards[0].variant, ResourceMagazineCardVariant.lead);
      expect(cards[1].variant, ResourceMagazineCardVariant.lead);
      final lead0Rect = tester.getRect(
        find.byKey(ValueKey('mag_${cards[0].resource.id}')),
      );
      final lead1Rect = tester.getRect(
        find.byKey(ValueKey('mag_${cards[1].resource.id}')),
      );
      expect(lead0Rect.top, closeTo(lead1Rect.top, 0.5));
      expect(lead1Rect.left, greaterThan(lead0Rect.right));
      final workspaceLeft =
          (1280 - AppTokens.desktopWorkspaceWidth(1280)) / 2;
      expect(lead0Rect.left, greaterThanOrEqualTo(workspaceLeft));
      expect(lead1Rect.right, lessThanOrEqualTo(1280 - workspaceLeft));
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesFullBleedShot')),
        'desktop_full_bleed_dark_1280x800.png',
      );

      // Light Warm Parchment alternating shades + 2.0x text scaling on phone.
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpResources(
        tester,
        size: const Size(390, 844),
        theme: mainThemeLight,
      );
      final lightItems = tester
          .widgetList<ResourcesItem>(find.byType(ResourcesItem))
          .toList();
      expect(lightItems[1].bandColor, const Color(0xFFF5F1E7));
      expect(lightItems[2].bandColor, const Color(0xFFEEE8DA));
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesFullBleedShot')),
        'phone_full_bleed_light_390x844.png',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await pumpResources(
        tester,
        size: const Size(390, 844),
        textScale: 2,
        disableAnimations: true,
        theme: mainThemeDark,
      );
      await tester.tap(
        find.byKey(const Key('resourceDetailsToggle_balanced-halt')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
