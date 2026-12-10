import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_card.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/Settings/notifications_settings_section.dart';
import 'package:horseandriderscompanion/Settings/resource_notification_preferences.dart';
import 'package:horseandriderscompanion/Settings/term_of_the_week_preferences.dart';
import 'package:horseandriderscompanion/Settings/term_of_the_week_settings_section.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';
import 'package:horseandriderscompanion/Utilities/share_helper.dart';
import 'package:mocktail/mocktail.dart';

class _MockAppCubit extends Mock implements AppCubit {}

class _FakePushService implements PushNotificationService {
  PushDeviceState currentState = const PushDeviceState(
    status: PushDeviceStatus.permissionNeeded,
  );
  int enableCalls = 0;
  int disableCalls = 0;

  @override
  Future<void> ensureRegistered(String userEmail) async {}

  @override
  Future<PushDeviceState> getDeviceStatus(String userEmail) async =>
      currentState;

  @override
  Future<PushDeviceState> enableOnThisDevice(
    String userEmail, {
    String? uid,
  }) async {
    enableCalls += 1;
    return currentState = const PushDeviceState(
      status: PushDeviceStatus.enabled,
      token: 'device-token-1',
    );
  }

  @override
  Future<PushDeviceState> disableOnThisDevice(String userEmail) async {
    disableCalls += 1;
    return currentState = const PushDeviceState(
      status: PushDeviceStatus.permissionNeeded,
    );
  }

  @override
  Stream<PushNotificationTap> get onNotificationTap =>
      const Stream<PushNotificationTap>.empty();

  @override
  Stream<PushNotificationTap> get onForegroundNotification =>
      const Stream<PushNotificationTap>.empty();

  @override
  Future<PushNotificationTap?> getInitialNotificationTap() async => null;
}

void main() {
  const sampleEdition = TermOfTheWeekEdition(
    editionId: 'totw_000004',
    slug: 'stretching-trot',
    term: 'Stretching Trot',
    alsoKnownAs: 'stretchy trot',
    definition:
        'A trot exercise in which the horse lengthens its neck forward and '
        'down into soft rein contact while keeping its balance, an even '
        'two-beat rhythm, and a steady tempo.',
    noticeThis:
        'Does the horse reach forward and down without hurrying or losing its '
        'regular trot?',
    canonicalPath: '/Dictionary/stretching-trot',
    shareCaption:
        'Stretching Trot, also called “stretchy trot”.\n'
        'https://horseandriderscompanion.com/Dictionary/stretching-trot',
    altText: 'Term of the Week: Stretching Trot.',
  );

  late _MockAppCubit mockAppCubit;
  late StreamController<AppState> appStateController;

  AppState signedInState() =>
      const AppState.authenticated(
        User(id: 'uid-rider-1', email: 'rider@example.com', name: 'Rider One'),
      ).copyWith(
        isGuest: false,
        usersProfile: RiderProfile(
          id: 'rider1',
          name: 'Rider One',
          email: 'rider@example.com',
        ),
      );

  setUp(() {
    debugNativeShareOverride =
        ({required title, required url, String? text}) async => false;
    mockAppCubit = _MockAppCubit();
    appStateController = StreamController<AppState>.broadcast();
    final state = signedInState();
    when(() => mockAppCubit.state).thenReturn(state);
    when(
      () => mockAppCubit.stream,
    ).thenAnswer((_) => appStateController.stream);
  });

  tearDown(() async {
    debugNativeShareOverride = null;
    await appStateController.close();
  });

  testWidgets(
    'TermOfTheWeekSettingsSection defaults Off, derives master switch, '
    'keeps device push transport-only, and isolates Resource settings',
    (tester) async {
      final totwStore = InMemoryTermOfTheWeekPreferencesStore();
      final resourceStore = InMemoryResourceNotificationPreferencesStore(
        initialByUid: {
          'uid-rider-1': const ResourceNotificationPreferences(
            mode: ResourceNotificationMode.instant,
            emailEnabled: false,
            pushEnabled: true,
          ),
        },
      );
      final pushService = _FakePushService();
      addTearDown(totwStore.close);
      addTearDown(resourceStore.close);

      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<AppCubit>.value(
            value: mockAppCubit,
            child: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    ResourceNotificationsSettingsSection(
                      preferencesStore: resourceStore,
                      pushService: pushService,
                    ),
                    TermOfTheWeekSettingsSection(
                      preferencesStore: totwStore,
                      pushService: pushService,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      SwitchListTile masterSwitch() => tester.widget<SwitchListTile>(
        find.byKey(const Key('termOfTheWeekMasterSwitch')),
      );

      // Starts Off with channel list collapsed.
      expect(masterSwitch().value, isFalse);
      expect(find.byKey(const Key('termOfTheWeekChannel_email')), findsNothing);

      // Turning master switch On reveals channels without auto-subscribing.
      await tester.tap(find.byKey(const Key('termOfTheWeekMasterSwitch')));
      await tester.pumpAndSettle();
      expect(masterSwitch().value, isFalse);
      expect(
        find.byKey(const Key('termOfTheWeekChannel_email')),
        findsOneWidget,
      );
      expect((await totwStore.fetch('uid-rider-1')).isEnabled, isFalse);

      // Enabling push on this device is transport-only: does NOT subscribe!
      await tester.tap(
        find.byKey(const Key('termOfTheWeekEnableDevicePushButton')),
      );
      await tester.pumpAndSettle();
      expect(pushService.enableCalls, 1);
      expect((await totwStore.fetch('uid-rider-1')).pushEnabled, isFalse);
      expect(masterSwitch().value, isFalse);

      // Explicitly checking Email turns master On (email v1, push v0).
      await tester.tap(find.byKey(const Key('termOfTheWeekChannel_email')));
      await tester.pumpAndSettle();
      var saved = await totwStore.fetch('uid-rider-1');
      expect(saved.emailEnabled, isTrue);
      expect(saved.email.consentVersion, 1);
      expect(saved.pushEnabled, isFalse);
      expect(saved.push.consentVersion, 0);
      expect(masterSwitch().value, isTrue);

      // Explicitly checking Push enables push independently without altering
      // email consentVersion.
      await tester.tap(find.byKey(const Key('termOfTheWeekChannel_push')));
      await tester.pumpAndSettle();
      saved = await totwStore.fetch('uid-rider-1');
      expect(saved.emailEnabled, isTrue);
      expect(saved.email.consentVersion, 1);
      expect(saved.pushEnabled, isTrue);
      expect(saved.push.consentVersion, 1);

      // Turning Email off while Push remains On leaves master switch On.
      await tester.tap(find.byKey(const Key('termOfTheWeekChannel_email')));
      await tester.pumpAndSettle();
      saved = await totwStore.fetch('uid-rider-1');
      expect(saved.emailEnabled, isFalse);
      expect(saved.email.consentVersion, 2);
      expect(saved.pushEnabled, isTrue);
      expect(saved.push.consentVersion, 1);
      expect(masterSwitch().value, isTrue);

      // Disabling push on this device is transport-only: leaves BOTH Term push
      // and Resource push subscriptions untouched!
      await tester.tap(
        find.byKey(const Key('termOfTheWeekDisableDevicePushButton')),
      );
      await tester.pumpAndSettle();
      expect(pushService.disableCalls, 1);
      expect((await totwStore.fetch('uid-rider-1')).pushEnabled, isTrue);
      expect((await resourceStore.fetch('uid-rider-1')).pushEnabled, isTrue);
      expect((await resourceStore.fetch('uid-rider-1')).emailEnabled, isFalse);

      // Switching master switch Off disables remaining enabled channel.
      await tester.tap(find.byKey(const Key('termOfTheWeekMasterSwitch')));
      await tester.pumpAndSettle();
      saved = await totwStore.fetch('uid-rider-1');
      expect(saved.isEnabled, isFalse);
      expect(saved.pushEnabled, isFalse);
      expect(saved.push.consentVersion, 2);
      expect(masterSwitch().value, isFalse);
    },
  );

  testWidgets(
    'TermOfTheWeekCard renders cleanly on mobile, opens canonical Dictionary '
    'route, and offers Copy text and link fallback',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? navigatedPath;
      final router = GoRouter(
        initialLocation: '/Dictionary',
        routes: [
          GoRoute(
            path: '/Dictionary',
            builder: (context, state) => const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: TermOfTheWeekCard(edition: sampleEdition),
              ),
            ),
          ),
          GoRoute(
            path: '/Dictionary/:slug',
            builder: (context, state) {
              navigatedPath = state.uri.toString();
              return Scaffold(
                body: Text('Opened ${state.pathParameters['slug']}'),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('TERM OF THE WEEK'), findsOneWidget);
      expect(find.text('Stretching Trot'), findsOneWidget);
      expect(find.text('Also known as stretchy trot'), findsOneWidget);
      expect(find.text('Notice this'), findsOneWidget);

      // Share falls back to copy dialog when native share is unavailable.
      await tester.tap(find.byKey(const Key('termOfTheWeekShareButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termOfTheWeekShareDialog')), findsOneWidget);
      expect(find.text('Copy text and link'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Explore the term navigates to the canonical guest Dictionary route.
      await tester.tap(find.byKey(const Key('termOfTheWeekExploreButton')));
      await tester.pumpAndSettle();
      expect(navigatedPath, '/Dictionary/stretching-trot');
      expect(find.text('Opened stretching-trot'), findsOneWidget);
    },
  );

  test('PushNotificationTap parses Term of the Week deep-link route', () {
    final tap = PushNotificationTap.parseFromData(
      const {
        'type': 'term_of_the_week',
        'editionId': 'totw_000001',
        'slug': 'rhythm',
        'route': '/Dictionary/rhythm',
      },
      title: 'Term of the Week: Rhythm',
      body: 'Listen for the footfall pattern that repeats with each stride.',
    );
    expect(tap, isNotNull);
    expect(tap!.route, '/Dictionary/rhythm');
    expect(tap.resourceId, isNull);
  });
}
