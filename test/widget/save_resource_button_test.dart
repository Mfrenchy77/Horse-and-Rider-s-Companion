import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart'
    show User;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/save_resource_button.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';

void main() {
  const account = User(
    id: 'rider',
    email: 'rider@example.com',
    name: 'Alex',
    isGuest: false,
    emailVerified: true,
  );
  final guide = Resource(id: 'guide', name: 'Leading guide');
  late AppTestHarness harness;
  late AppCubit cubit;

  setUp(() async {
    harness = await AppTestHarness.create();
    cubit = harness.cubit;
    cubit.emit(
      cubit.state.copyWith(
        isGuest: false,
        user: account,
        resources: [guide],
        usersProfile: RiderProfile(
          id: account.id,
          name: account.name,
          email: account.email,
        ),
      ),
    );
  });
  tearDown(() => harness.close());

  Future<void> showButton(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          home: Scaffold(body: SaveResourceButton(resource: guide)),
        ),
      ),
    );
  }

  Future<void> write({required bool saved}) => harness.riders.setResourceSaved(
    email: account.email,
    resourceId: guide.id!,
    saved: saved,
  );

  testWidgets('only acknowledged writes show success and update the tooltip', (
    tester,
  ) async {
    final ack = Completer<void>();
    when(() => write(saved: true)).thenAnswer((_) => ack.future);
    when(() => write(saved: false)).thenAnswer((_) async {});
    await showButton(tester);
    await tester.tap(find.byTooltip('Save Resource'));
    await tester.pump();
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    await cubit.saveResource(resource: guide);
    verify(() => write(saved: true)).called(1);
    expect(cubit.state.isMessage, isFalse);
    expect(cubit.state.usersProfile!.savedResourcesList, isEmpty);

    cubit.emit(
      cubit.state.copyWith(
        usersProfile: cubit.state.usersProfile!.copyWith(
          bio: 'New bio',
          savedResourcesList: ['other'],
        ),
      ),
    );
    ack.complete();
    await tester.pumpAndSettle();
    expect(cubit.state.isMessage, isTrue);
    expect(
      cubit.state.errorMessage,
      'Added "Leading guide" to saved resources',
    );
    expect(cubit.state.usersProfile!.bio, 'New bio');
    expect(cubit.state.usersProfile!.savedResourcesList, ['other', 'guide']);
    expect(cubit.state.savedResources, [guide]);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    await tester.tap(find.byTooltip('Remove from Saved'));
    await tester.pumpAndSettle();
    verify(() => write(saved: false)).called(1);
    expect(cubit.state.usersProfile!.savedResourcesList, ['other']);
    expect(cubit.state.savedResources, isEmpty);
    expect(
      cubit.state.errorMessage,
      'Removed "Leading guide" from saved resources',
    );
    expect(find.byTooltip('Save Resource'), findsOneWidget);
  });

  for (final saved in [false, true]) {
    testWidgets(
      'failed ${saved ? 'removal' : 'save'} preserves state and allows retry',
      (tester) async {
        final initial = saved ? ['guide'] : <String>[];
        cubit.emit(
          cubit.state.copyWith(
            usersProfile: cubit.state.usersProfile!.copyWith(
              savedResourcesList: initial,
            ),
            isMessage: true,
            errorMessage: 'Previous success',
          ),
        );
        when(
          () => write(saved: !saved),
        ).thenAnswer((_) async => throw StateError('private details'));
        await showButton(tester);
        final action = find.byTooltip(
          saved ? 'Remove from Saved' : 'Save Resource',
        );
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(cubit.state.isError, isTrue);
        expect(cubit.state.isMessage, isFalse);
        expect(
          cubit.state.errorMessage,
          saved
              ? 'Could not remove this resource from Saved. Try again.'
              : 'Could not save this resource. Try again.',
        );
        expect(cubit.state.usersProfile!.savedResourcesList, initial);
        expect(action, findsOneWidget);
        when(() => write(saved: !saved)).thenAnswer((_) async {});
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(cubit.state.isError, isFalse);
        expect(cubit.state.isMessage, isTrue);
        expect(action, findsNothing);
      },
    );
  }

  test(
    'an old write cannot change the next account or show its feedback',
    () async {
      final ack = Completer<void>();
      when(() => write(saved: true)).thenAnswer((_) => ack.future);
      final pending = cubit.saveResource(resource: guide);
      final next = account.copyWith(id: 'other', email: 'other@example.com');
      cubit.emit(
        AppState.authenticated(next).copyWith(
          isGuest: false,
          usersProfile: RiderProfile(
            id: next.id,
            name: 'Taylor',
            email: next.email,
          ),
        ),
      );
      ack.complete();
      await pending;
      expect(cubit.state.usersProfile!.savedResourcesList, isEmpty);
      expect(cubit.state.isMessage, isFalse);
      expect(cubit.state.pendingResourceSaves, isEmpty);
    },
  );

  test('a missing profile shows only the error and skips the write', () async {
    cubit.emit(cubit.state.copyWith(clearUsersProfile: true, isMessage: true));
    await cubit.saveResource(resource: guide);
    expect(cubit.state.isError, isTrue);
    expect(cubit.state.isMessage, isFalse);
    expect(cubit.state.errorMessage, contains('open your profile'));
    verifyNever(() => write(saved: true));
  });

  testWidgets('guests cannot save', (tester) async {
    cubit.emit(const AppState.unauthenticated());
    await showButton(tester);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    verifyNever(() => write(saved: true));
  });
}
