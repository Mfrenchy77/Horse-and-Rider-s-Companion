import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/App/View/app.dart';
import 'package:horseandriderscompanion/Settings/resource_notification_preferences.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Settings/settings_view.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:horseandriderscompanion/Utilities/notifications/fcm_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockMessagesStore extends Mock implements MessagesStore {}

class _MockSkillTreeStore extends Mock implements SkillTreeStore {}

class _MockResourcesStore extends Mock implements ResourcesStore {}

class _MockRiderProfileStore extends Mock implements RiderProfileStore {}

class _MockHorseProfileStore extends Mock implements HorseProfileStore {}

class _MockAuthGateway extends Mock implements AuthGateway {}

class _MockAccountDeletionRepository extends Mock
    implements AccountDeletionRepository {}

class _FakePushService implements PushNotificationService {
  _FakePushService({
    this.initialDeviceState = const PushDeviceState(
      status: PushDeviceStatus.permissionNeeded,
    ),
    this.enableResult = const PushDeviceState(
      status: PushDeviceStatus.enabled,
      token: 'web-push-token-1',
    ),
  });

  final PushDeviceState initialDeviceState;
  final PushDeviceState enableResult;
  final StreamController<PushNotificationTap> tapController =
      StreamController<PushNotificationTap>.broadcast();
  final StreamController<PushNotificationTap> foregroundController =
      StreamController<PushNotificationTap>.broadcast();

  int ensureRegisteredCalls = 0;
  int enableCalls = 0;
  late PushDeviceState currentState = initialDeviceState;

  @override
  Future<void> ensureRegistered(String userEmail) async {
    ensureRegisteredCalls++;
  }

  @override
  Future<PushDeviceState> getDeviceStatus(String userEmail) async =>
      currentState;

  @override
  Future<PushDeviceState> enableOnThisDevice(
    String userEmail, {
    String? uid,
  }) async {
    enableCalls++;
    return currentState = enableResult;
  }

  @override
  Future<PushDeviceState> disableOnThisDevice(String userEmail) async {
    return currentState = const PushDeviceState(
      status: PushDeviceStatus.permissionNeeded,
    );
  }

  @override
  Stream<PushNotificationTap> get onNotificationTap => tapController.stream;

  @override
  Stream<PushNotificationTap> get onForegroundNotification =>
      foregroundController.stream;

  @override
  Future<PushNotificationTap?> getInitialNotificationTap() async => null;

  Future<void> dispose() => Future.wait([
    tapController.close(),
    foregroundController.close(),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockAuthGateway authGateway;
  late _MockRiderProfileStore riderStore;
  late _MockSkillTreeStore skillStore;
  late _MockResourcesStore resourcesStore;
  late _MockHorseProfileStore horseStore;
  late _MockMessagesStore messagesStore;
  late _MockAccountDeletionRepository deletionRepo;
  late SettingsController settingsController;
  late InMemoryResourceNotificationPreferencesStore prefsStore;
  late _FakePushService pushService;
  late InMemoryConnectionRequestStore connectionStore;
  late SkillTreeV2Repository skillTreeV2Repository;
  late StreamController<User?> userController;
  AppCubit? appCubit;
  late GoRouter router;

  const user = User(
    id: 'uid-matt',
    email: 'matt@example.com',
    name: 'Matt',
    isGuest: false,
    emailVerified: true,
  );

  final riderProfile = RiderProfile(
    id: RiderProfileRepository.profileDocIdForEmail('matt@example.com'),
    name: 'Matt',
    email: 'matt@example.com',
    ownedHorses: [
      BaseListItem(id: 'horse-atlas', name: 'Atlas'),
      BaseListItem(id: 'horse-archived', name: 'Retired Buddy'),
    ],
    archivedHorses: [
      BaseListItem(id: 'horse-archived', name: 'Retired Buddy'),
    ],
    studentHorses: [
      BaseListItem(id: 'horse-student-bella', name: 'Bella'),
    ],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      SharedPrefs.PREF_SHOW_ONBOARDING: false,
      SharedPrefs.PREF_IS_FIRST_LAUNCH: false,
    });
    await SharedPrefs().init();
    settingsController = SettingsController(SettingsService());
    await settingsController.loadSettings();
    prefsStore = InMemoryResourceNotificationPreferencesStore();
    pushService = _FakePushService();
    connectionStore = InMemoryConnectionRequestStore();
    skillTreeV2Repository = SkillTreeV2Repository(
      store: InMemorySkillTreeV2Store(),
    );
    userController = StreamController<User?>.broadcast();

    authGateway = _MockAuthGateway();
    riderStore = _MockRiderProfileStore();
    skillStore = _MockSkillTreeStore();
    resourcesStore = _MockResourcesStore();
    horseStore = _MockHorseProfileStore();
    messagesStore = _MockMessagesStore();
    deletionRepo = _MockAccountDeletionRepository();

    when(() => authGateway.currentUser).thenReturn(user);
    when(() => authGateway.user).thenAnswer((_) => userController.stream);
    when(authGateway.getAccessToken).thenAnswer((_) async => null);
    when(
      () => riderStore.getRiderProfile(email: 'matt@example.com'),
    ).thenAnswer((_) => Stream.value(riderProfile));
    when(
      () => _ridersEmptyPublic(riderStore),
    ).thenAnswer((_) => Stream.value(null));
    when(
      () => horseStore.getPublicHorseProfileById(id: any(named: 'id')),
    ).thenAnswer((_) => Stream.value(null));
    when(
      skillStore.getSkills,
    ).thenAnswer((_) => const Stream<List<Skill>>.empty());
    when(
      resourcesStore.getResources,
    ).thenAnswer((_) => const Stream<List<Resource>>.empty());
    when(() => resourcesStore.getResourceById(any())).thenAnswer(
      (invocation) async => Resource(
        id: invocation.positionalArguments.first as String,
        name: 'Shoulder-In Course',
        sourceName: 'Eliza Sydnor Dressage',
        skillTreeIds: const ['rider.mounted.shoulder_in'],
        comments: const [],
      ),
    );
  });

  tearDown(() async {
    await appCubit?.close();
    settingsController.dispose();
    await prefsStore.close();
    await pushService.dispose();
    await connectionStore.dispose();
    await userController.close();
  });

  Widget buildTestApp() {
    final cubit = AppCubit(
      messagesRepository: messagesStore,
      connectionRequestRepository: connectionStore,
      skillTreeRepository: skillStore,
      resourcesRepository: resourcesStore,
      horseProfileRepository: horseStore,
      riderProfileRepository: riderStore,
      authenticationRepository: authGateway,
      accountDeletionRepository: deletionRepo,
      pushNotificationService: pushService,
    );
    appCubit = cubit;
    router = Routes().router(
      settingsContoller: settingsController,
      appCubit: cubit,
    );
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ConnectionRequestStore>.value(
          value: connectionStore,
        ),
        RepositoryProvider<SkillTreeStore>.value(value: skillStore),
        RepositoryProvider<ResourcesStore>.value(value: resourcesStore),
        RepositoryProvider<RiderProfileStore>.value(value: riderStore),
        RepositoryProvider<HorseProfileStore>.value(value: horseStore),
        RepositoryProvider<AuthGateway>.value(value: authGateway),
        RepositoryProvider<AccountDeletionRepository>.value(
          value: deletionRepo,
        ),
        RepositoryProvider<SkillTreeV2Repository>.value(
          value: skillTreeV2Repository,
        ),
        RepositoryProvider<PushNotificationService>.value(value: pushService),
        RepositoryProvider<ResourceNotificationPreferencesStore>.value(
          value: prefsStore,
        ),
      ],
      child: BlocProvider<AppCubit>.value(
        value: cubit,
        child: AppView(
          settingsController: settingsController,
          router: router,
          pushNotificationService: pushService,
        ),
      ),
    );
  }

  test('FcmService.platformNameFor reports web when running on web', () {
    expect(FcmService.platformNameFor(isWeb: true), 'web');
    expect(
      FcmService.platformNameFor(
        platform: TargetPlatform.android,
        isWeb: false,
      ),
      'android',
    );
  });

  test(
    'FcmService distinguishes first-time Android 13+ denied status from '
    'post-request refusal',
    () {
      expect(
        FcmService.statusForUnauthorizedSettings(
          status: AuthorizationStatus.denied,
          isAndroid: true,
          hasRequestedBefore: false,
        ),
        PushDeviceStatus.permissionNeeded,
      );
      expect(
        FcmService.statusForUnauthorizedSettings(
          status: AuthorizationStatus.denied,
          isAndroid: true,
          hasRequestedBefore: true,
        ),
        PushDeviceStatus.denied,
      );
      expect(
        FcmService.statusForUnauthorizedSettings(
          status: AuthorizationStatus.denied,
          isAndroid: false,
          hasRequestedBefore: false,
        ),
        PushDeviceStatus.denied,
      );
      expect(
        FcmService.shouldRequestPermission(
          currentStatus: AuthorizationStatus.denied,
          isAndroid: true,
        ),
        isTrue,
      );
      expect(
        FcmService.shouldRequestPermission(
          currentStatus: AuthorizationStatus.denied,
          isAndroid: false,
        ),
        isFalse,
      );
      expect(
        FcmService.shouldRequestPermission(
          currentStatus: AuthorizationStatus.notDetermined,
          isAndroid: false,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'Settings -> Notifications supports Off, Weekly roundup, As they are '
    'added, explicit push enable, and selective horses',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 1400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildTestApp());
      userController.add(user);
      await tester.pumpAndSettle();

      router.goNamed(SettingsView.name);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsView), findsOneWidget);
      expect(
        find.byKey(const Key('resourceNotificationsSettingsCard')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<RadioGroup<ResourceNotificationMode>>(
              find.descendant(
                of: find.byKey(const Key('resourceNotificationsSettingsCard')),
                matching: find.byType(RadioGroup<ResourceNotificationMode>),
              ),
            )
            .groupValue,
        ResourceNotificationMode.off,
      );
      expect(pushService.enableCalls, 0);

      // Select Weekly roundup -> shows My learning skills & active horses only.
      await tester.drag(find.byType(ListView).first, const Offset(0, 250));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('resourceNotifMode_weekly')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('resourceNotifMode_weekly')));
      await tester.pumpAndSettle();

      var saved = await prefsStore.fetch('uid-matt');
      expect(saved.mode, ResourceNotificationMode.weekly);
      expect(saved.includeMyLearningSkills, isTrue);
      expect(find.byKey(const Key('includeHorse_horse-atlas')), findsOneWidget);
      expect(
        find.byKey(const Key('includeHorse_horse-student-bella')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('includeHorse_horse-archived')),
        findsNothing,
      );

      // Trainer opts in to Bella only (leaving Atlas unchecked).
      await tester.ensureVisible(
        find.byKey(const Key('includeHorse_horse-student-bella')),
      );
      await tester.tap(
        find.byKey(const Key('includeHorse_horse-student-bella')),
      );
      await tester.pumpAndSettle();
      saved = await prefsStore.fetch('uid-matt');
      expect(saved.selectedHorseIds, ['horse-student-bella']);

      // Switch to As they're added -> explicit Enable push on this device.
      await tester.ensureVisible(
        find.byKey(const Key('resourceNotifMode_instant')),
      );
      await tester.tap(find.byKey(const Key('resourceNotifMode_instant')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('enablePushOnThisDeviceButton')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('enablePushOnThisDeviceButton')),
      );
      await tester.tap(find.byKey(const Key('enablePushOnThisDeviceButton')));
      await tester.pumpAndSettle();

      expect(pushService.enableCalls, 1);
      saved = await prefsStore.fetch('uid-matt');
      expect(saved.mode, ResourceNotificationMode.instant);
      expect(saved.emailEnabled, isTrue);
      expect(saved.pushEnabled, isTrue);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('pushDeviceStatusText')))
            .data,
        'Push notifications are enabled on this device.',
      );

      // Switching from push-only instant delivery to Weekly roundup must
      // explicitly re-enable email so saved channel preferences agree.
      await tester.ensureVisible(
        find.byKey(const Key('resourceNotifChannel_email')),
      );
      await tester.tap(find.byKey(const Key('resourceNotifChannel_email')));
      await tester.pumpAndSettle();
      saved = await prefsStore.fetch('uid-matt');
      expect(saved.emailEnabled, isFalse);
      expect(saved.pushEnabled, isTrue);

      await tester.drag(find.byType(ListView).first, const Offset(0, 250));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('resourceNotifMode_weekly')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('resourceNotifMode_weekly')));
      await tester.pumpAndSettle();
      saved = await prefsStore.fetch('uid-matt');
      expect(saved.mode, ResourceNotificationMode.weekly);
      expect(saved.emailEnabled, isTrue);
    },
  );

  testWidgets(
    'Settings -> Notifications clearly reports denied browser/device '
    'permission without error',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 1400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      pushService = _FakePushService(
        initialDeviceState: const PushDeviceState(
          status: PushDeviceStatus.denied,
        ),
        enableResult: const PushDeviceState(status: PushDeviceStatus.denied),
      );

      await tester.pumpWidget(buildTestApp());
      userController.add(user);
      await tester.pumpAndSettle();

      router.goNamed(SettingsView.name);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('resourceNotifMode_instant')),
      );
      await tester.tap(find.byKey(const Key('resourceNotifMode_instant')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('blocked in browser or device settings'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'tapping a Resource push notification navigates directly to that Resource',
    (tester) async {
      await tester.pumpWidget(buildTestApp());
      userController.add(user);
      await tester.pumpAndSettle();

      pushService.tapController.add(
        const PushNotificationTap(
          resourceId: 'res-eliza-shoulder-in',
          route: '/Resources/Comments/res-eliza-shoulder-in',
          title: 'New Resource for Shoulder-In',
          body: 'Shoulder-In Course · Eliza Sydnor Dressage',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shoulder-In Course'), findsOneWidget);
    },
  );
}

Stream<RiderProfile?> _ridersEmptyPublic(_MockRiderProfileStore riderStore) =>
    riderStore.getPublicRiderProfile(email: any(named: 'email'));
