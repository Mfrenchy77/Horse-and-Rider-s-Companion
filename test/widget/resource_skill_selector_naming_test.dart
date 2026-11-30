import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_live_preview_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_selector.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/visual_test_helpers.dart';

const _title = 'Turn on the Forehand';

ThemeData _visualTheme(ThemeData base) => base.copyWith(
  textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
  primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
  chipTheme: base.chipTheme.copyWith(
    labelStyle: (base.chipTheme.labelStyle ?? const TextStyle()).copyWith(
      fontFamily: 'Roboto',
    ),
    secondaryLabelStyle:
        (base.chipTheme.secondaryLabelStyle ?? const TextStyle()).copyWith(
          fontFamily: 'Roboto',
        ),
  ),
);

Skill _skill(
  String id, {
  required bool rider,
  required SkillCategory category,
}) => Skill(
  id: id,
  rider: rider,
  category: category,
  position: 10,
  skillName: _title,
  description: '',
  lastEditBy: null,
  lastEditDate: null,
  learningDescription: '',
  proficientDescription: '',
);

final _skills = [
  _skill(
    'rider.in_hand.turn_on_forehand',
    rider: true,
    category: SkillCategory.In_Hand,
  ),
  _skill(
    'rider.mounted.turn_on_forehand',
    rider: true,
    category: SkillCategory.Mounted,
  ),
  _skill(
    'horse.in_hand.yield_hindquarters',
    rider: false,
    category: SkillCategory.In_Hand,
  ),
  _skill(
    'horse.mounted.turn_on_forehand',
    rider: false,
    category: SkillCategory.Mounted,
  ),
];

CreateResourceDialogState _state(Set<String> selected) =>
    CreateResourceDialogState(
      title: 'Developing calm, clear communication',
      skills: _skills,
      filteredSkills: _skills,
      resourceSkills: _skills.where((s) => selected.contains(s.id)).toList(),
      suggestedSkills: _skills.where((s) => !selected.contains(s.id)).toList(),
      skillsStatus: SkillsCatalogStatus.loaded,
    );

ResourceSkillSelector _selector({
  required Set<String> selected,
  required ValueChanged<String> onToggle,
  required ValueChanged<String> onRecommend,
}) => ResourceSkillSelector(
  state: _state(selected),
  enabled: true,
  onSearchChanged: (_) {},
  onSubjectFilterChanged: (_) {},
  onToggleSkill: onToggle,
  onSelectSuggestedSkill: onRecommend,
  onRetryLoadSkills: () {},
);

void main() {
  setUpAll(loadPortableTestFonts);

  testWidgets('category filters follow the canonical browsing order', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = <CategoryFilter?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: mainThemeDark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ResourceSkillSelector(
              state: _state({}),
              enabled: true,
              showCategoryFilter: true,
              onCategoryFilterChanged: selected.add,
              onSearchChanged: (_) {},
              onSubjectFilterChanged: (_) {},
              onToggleSkill: (_) {},
              onSelectSuggestedSkill: (_) {},
              onRetryLoadSkills: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<FilterChip>(find.byType(FilterChip))
          .map((chip) => (chip.label as Text).data),
      [
        'All',
        'Husbandry',
        'In-Hand',
        'Mounted',
        'Driving',
        'Theory & Knowledge',
      ],
    );
    await tester.tap(find.byKey(const Key('skillCategory_Driving')));
    await tester.pumpAndSettle();
    expect(selected, [CategoryFilter.Driving]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('equal titles keep context and independent selections by ID', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = {_skills.first.id};
    final toggles = <String>[];
    final recommendations = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: mainThemeDark,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _selector(
                  selected: selected,
                  onToggle: (id) => setState(() {
                    toggles.add(id);
                    if (!selected.remove(id)) selected.add(id);
                  }),
                  onRecommend: (id) => setState(() {
                    recommendations.add(id);
                    selected.add(id);
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const contexts = [
      'Rider · In-Hand',
      'Rider · Mounted',
      'Horse · In-Hand',
      'Horse · Mounted',
    ];
    for (var i = 0; i < _skills.length; i++) {
      final sections = i == 0 ? ['selected'] : ['suggested', 'available'];
      for (final section in sections) {
        final chip = find.byKey(Key('${section}Skill_${_skills[i].id}'));
        expect(chip, findsOneWidget);
        expect(
          find.descendant(of: chip, matching: find.text(_title)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: chip, matching: find.text(contexts[i])),
          findsOneWidget,
        );
      }
    }

    // Choosing a Mounted record does not remove its In-Hand namesake.
    await tester.tap(find.byKey(Key('availableSkill_${_skills[1].id}')));
    await tester.pumpAndSettle();
    expect(toggles, [_skills[1].id]);
    expect(selected, {_skills[0].id, _skills[1].id});
    await tester.tap(find.byKey(Key('suggestedSkill_${_skills[2].id}')));
    await tester.pumpAndSettle();
    expect(recommendations, [_skills[2].id]);
    expect(selected, {_skills[0].id, _skills[1].id, _skills[2].id});

    final firstChip = find.byKey(Key('selectedSkill_${_skills[0].id}'));
    await tester.tap(
      find.descendant(of: firstChip, matching: find.byIcon(Icons.close)),
    );
    await tester.pumpAndSettle();
    expect(toggles, [_skills[1].id, _skills[0].id]);
    expect(selected, {_skills[1].id, _skills[2].id});
    expect(find.byKey(Key('selectedSkill_${_skills[1].id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 1400), const Size(1200, 1100)]) {
    for (final dark in [true, false]) {
      final layout = size.width < 600 ? 'mobile' : 'desktop';
      final brightness = dark ? 'dark' : 'light';
      testWidgets('canonical skill labels render at $layout $brightness', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const boundaryKey = Key('skillNamingPreview');
        final selected = {_skills[0].id, _skills[3].id};
        final selector = AppSurfaceCard(
          child: _selector(
            selected: selected,
            onToggle: (_) {},
            onRecommend: (_) {},
          ),
        );
        final preview = ResourceLivePreviewCard(
          resource: Resource(
            name: 'Developing calm, clear communication',
            description: 'Groundwork and mounted applications.',
          ),
          skills: _skills.where((s) => selected.contains(s.id)),
          isFetchingMetadata: false,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: _visualTheme(dark ? mainThemeDark : mainThemeLight),
            home: Scaffold(
              body: SingleChildScrollView(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: size.width < 600
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              selector,
                              const SizedBox(height: 16),
                              preview,
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: selector),
                              const SizedBox(width: 24),
                              SizedBox(width: 360, child: preview),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Rider · In-Hand'), findsNWidgets(2));
        expect(find.text('Horse · Mounted'), findsNWidgets(2));
        await captureBoundaryArtifact(
          tester,
          find.byKey(boundaryKey),
          'resource_skill_naming_${layout}_$brightness.png',
        );
      });
    }
  }
}
