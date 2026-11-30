import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/curriculum_draft_dialogs.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_category_illustration.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/suggest_improvement_dialog.dart';
import 'package:horseandriderscompanion/horse_and_rider_icons.dart';
import 'package:mocktail/mocktail.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

void main() {
  for (final subject in SkillSubject.values) {
    testWidgets(
      'New ${subject.name} Driving family keeps its category and ID',
      (tester) async {
        SkillFamily? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    created = await showDialog<SkillFamily>(
                      context: context,
                      builder: (_) => EditSkillFamilyDialog(
                        defaultSubject: subject,
                        defaultRealm: SkillCategory.Driving,
                        existingFamilyIds: const {},
                      ),
                    );
                  },
                  child: const Text('Add driving family'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Add driving family'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Family Name *'),
          'Driving Control & Coordination',
        );
        await tester.tap(find.text('Add Family'));
        await tester.pumpAndSettle();
        expect(created, isNotNull);
        expect(created!.subject, subject);
        expect(created!.realm, SkillCategory.Driving);
        expect(
          created!.id,
          '${subject.name}.driving.driving_control_coordination',
        );
        expect(created!.toMap()['realm'], 'Driving');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '${subject.name} Driving suggestions submit exact wire context',
      (tester) async {
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(
          const AppState.authenticated(
            User(
              id: 'person',
              name: 'Person',
              email: 'person@example.com',
              emailVerified: true,
            ),
          ).copyWith(isGuest: false),
        );
        final repository = SkillTreeSuggestionsRepository(
          store: InMemorySkillTreeSuggestionsStore(
            actorUid: 'person',
            actorEmail: 'person@example.com',
            actorName: 'Person',
          ),
        );
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: app,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showSuggestImprovementDialog(
                      context,
                      subject: subject,
                      realm: SkillCategory.Driving,
                      familyId: '${subject.name}.driving.control_coordination',
                      repository: repository,
                    ),
                    child: const Text('Suggest'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Suggest'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(Chip, 'Driving'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('suggestionTitleField')),
          'Clarify driving preparation',
        );
        await tester.enterText(
          find.byKey(const Key('suggestionDescriptionField')),
          'Explain the driving helper communication before moving off.',
        );
        await tester.tap(find.byKey(const Key('suggestionSubmitButton')));
        await tester.pumpAndSettle();
        final submitted = await repository.fetchMySuggestions(
          submitterUid: 'person',
        );
        expect(submitted.single.subject, subject.name);
        expect(submitted.single.realm, 'Driving');
        expect(
          submitted.single.familyId,
          '${subject.name}.driving.control_coordination',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Driving category uses the owner horse icon for both subjects', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            for (final subject in SkillSubject.values)
              SkillCategoryIllustration(
                subject: subject,
                realm: SkillCategory.Driving,
                color: Colors.teal,
                width: 64,
                height: 48,
              ),
          ],
        ),
      ),
    );
    expect(find.byIcon(HorseAndRiderIcons.horseIcon), findsNWidgets(2));
    expect(find.byIcon(Icons.pets_outlined), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
