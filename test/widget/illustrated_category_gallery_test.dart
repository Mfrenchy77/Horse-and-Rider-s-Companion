import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/visual_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPortableTestFonts);

  for (final width in [390.0, 700.0, 1440.0]) {
    for (final subject in SkillSubject.values) {
      testWidgets('One ordered stop per ${subject.name} card at $width', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1400);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final realms = realmsForSubject(subject);
        final opened = <SkillCategory>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: mainThemeLight,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: IllustratedCategoryGallery(
                  subject: subject,
                  realms: realms,
                  selectedRealm: null,
                  onSelectRealm: opened.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final (index, realm) in realms.indexed) {
          final node = tester.getSemantics(
            find.byKey(Key('skillTreeV2Realm_${realm.name}')),
          );
          final label = realmDisplayLabel(realm);
          expect(label.allMatches(node.label), hasLength(1));
          expect(node.label.length, greaterThan(label.length));
          expect((node.sortKey! as OrdinalSortKey).order, index.toDouble());
          expect(
            node.getSemanticsData().hasAction(SemanticsAction.tap),
            isTrue,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
        }
        expect(opened, realms);
      });
    }
  }

  testWidgets('Desktop category labels are legible and announced once', (
    tester,
  ) async {
    final realms = realmsForSubject(SkillSubject.rider);
    for (final theme in [mainThemeDark, mainThemeLight, christmasTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: DesktopCategorySwitchStrip(
                subject: SkillSubject.rider,
                realms: realms,
                selectedRealm: SkillCategory.Mounted,
                openSkillRealm: SkillCategory.Mounted,
                onSelectRealm: (_) {},
                onAllCategories: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final realm in realms) {
        final chip = find.byKey(Key('skillTreeV2Realm_${realm.name}'));
        expect(tester.getSemantics(chip).label, realmDisplayLabel(realm));
        expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
        final material = tester.widget<Material>(
          find.descendant(of: chip, matching: find.byType(Material)),
        );
        final text = tester.widget<Text>(
          find.descendant(of: chip, matching: find.byType(Text)),
        );
        final colors = [
          material.color!.computeLuminance(),
          text.style!.color!.computeLuminance(),
        ]..sort();
        expect(material.color!.a, 1);
        expect(
          (colors.last + 0.05) / (colors.first + 0.05),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });
}
