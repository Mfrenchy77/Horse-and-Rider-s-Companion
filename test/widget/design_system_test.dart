import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/Constants/color_constants.dart';

import '../support/visual_test_helpers.dart';

void main() {
  testWidgets(
    'Phase A design system components render cleanly and keep destructive '
    'distinct',
    (tester) async {
      final shotKey = GlobalKey();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 960);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: mainThemeDark,
          home: RepaintBoundary(
            key: shotKey,
            child: Scaffold(
              body: AppScaffoldBackdrop(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppSectionHeader(
                              title: 'Design System',
                              actionLabel: 'View All',
                              showArrow: true,
                              onAction: () {},
                            ),
                            const SizedBox(height: 12),
                            const Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AppStatusBadge(
                                  label: 'Proficient',
                                  icon: Icons.verified,
                                  tone: AppStatusTone.success,
                                ),
                                AppStatusBadge(
                                  label: 'Learning',
                                  icon: Icons.school_outlined,
                                  tone: AppStatusTone.coral,
                                ),
                                AppStatusBadge(
                                  label: 'Warning',
                                  icon: Icons.warning_amber_rounded,
                                  tone: AppStatusTone.warning,
                                ),
                                AppStatusBadge(
                                  label: 'Error',
                                  icon: Icons.error_outline,
                                  tone: AppStatusTone.error,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                AppPrimaryButton(
                                  label: 'Save Changes',
                                  icon: Icons.check,
                                  onPressed: () {},
                                ),
                                AppOutlinedButton(
                                  label: 'Cancel',
                                  icon: Icons.close,
                                  onPressed: () {},
                                ),
                                AppDestructiveButton(
                                  label: 'Delete',
                                  onPressed: () {},
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            const TextField(
                              decoration: InputDecoration(
                                labelText: 'Rider Name',
                                hintText: 'Enter full name',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const AppFeedbackBanner(
                        message: 'Profile updated successfully.',
                      ),
                      const SizedBox(height: 16),
                      AppEmptyState(
                        title: 'No entries yet',
                        description: 'Start logging rides to track progress.',
                        actionLabel: 'Add Entry',
                        onAction: () {},
                      ),
                      const SizedBox(height: 16),
                      AppErrorState(
                        message: 'Unable to load records right now.',
                        onRetry: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Design System'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Profile updated successfully.'), findsOneWidget);
      expect(find.text('No entries yet'), findsOneWidget);
      expect(find.text('Unable to load records right now.'), findsOneWidget);

      // Verify destructive button uses error color, distinct from coral.
      final primaryBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save Changes'),
      );
      final destructiveBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Delete'),
      );
      final primaryBg = primaryBtn.style?.backgroundColor?.resolve({});
      final destructiveBg = destructiveBtn.style?.backgroundColor?.resolve({});
      expect(primaryBg, AppTokens.coralAccent);
      expect(destructiveBg, ColorConst.errorDarkBlueGrey);
      expect(destructiveBg, isNot(AppTokens.coralAccent));

      await captureBoundaryArtifact(
        tester,
        find.byKey(shotKey),
        'phase_a_design_system.png',
        pixelRatio: 2,
      );
    },
  );

  testWidgets(
    'AppOrnamentalDivider renders without overflow at narrow and wide widths',
    (tester) async {
      for (final theme in [mainThemeLight, mainThemeDark]) {
        for (final width in [220.0, 520.0]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width,
                    child: const AppOrnamentalDivider(),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.byType(AppOrnamentalDivider), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'AppSurfaceCard supports B2 doubleLedger, B4 brassPlate, and B7 '
    'fieldGuide without blocking inner taps',
    (tester) async {
      var taps = 0;
      for (final theme in [mainThemeLight, mainThemeDark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    AppSurfaceCard(
                      frameStyle: AppCardFrameStyle.doubleLedger,
                      child: TextButton(
                        onPressed: () => taps++,
                        child: const Text('Ledger Action'),
                      ),
                    ),
                    AppSurfaceCard(
                      frameStyle: AppCardFrameStyle.brassPlate,
                      child: TextButton(
                        onPressed: () => taps++,
                        child: const Text('Brass Plate Action'),
                      ),
                    ),
                    AppSurfaceCard(
                      frameStyle: AppCardFrameStyle.fieldGuide,
                      frameLabel: 'SKILL FIELD GUIDE',
                      child: TextButton(
                        onPressed: () => taps++,
                        child: const Text('Field Guide Action'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(AppCardFrameOverlay), findsNWidgets(3));
        for (final label in [
          'Ledger Action',
          'Brass Plate Action',
          'Field Guide Action',
        ]) {
          await tester.tap(find.text(label));
          await tester.pump();
        }
      }
      expect(taps, 6);
    },
  );

  testWidgets(
    'AppGlassDialog includes default doubleLedger frame and D2 divider',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: mainThemeLight,
          home: Scaffold(
            body: AppGlassDialog(
              title: const Text('Record Practice Session'),
              content: const Text('Log notes for today’s ride.'),
              actions: [
                TextButton(onPressed: () {}, child: const Text('Close')),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      final surface = tester.widget<AppGlassSurface>(
        find.byType(AppGlassSurface),
      );
      expect(surface.frameStyle, AppCardFrameStyle.doubleLedger);
      expect(find.byType(AppOrnamentalDivider), findsOneWidget);
      expect(find.text('Record Practice Session'), findsOneWidget);
    },
  );
}
