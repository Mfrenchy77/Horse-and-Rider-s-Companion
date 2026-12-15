import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/Initialization/firebase_emulators.dart';
import 'package:horseandriderscompanion/MainPages/Delete/firebase_account_deletion_repository.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Connections/connection_repository.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Logbook/logbook_connection_repository.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Settings/resource_layout.dart';
import 'package:horseandriderscompanion/Settings/resource_notification_preferences.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/skill_tree_layout.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Utilities/notifications/fcm_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';

class App extends StatefulWidget {
  const App({
    super.key,
    required this.settingsController,
    MessagesStore? messagesRepository,
    required this._skillTreeRepository,
    required this._resourcesRepository,
    required this._riderProfileRepository,
    required this._horseProfileRepository,
    required this._authenticationRepository,
    this._mediaStorageRepository,
    this._keysRepository,
    this._connectionRequestStore,
    this._skillTreeSuggestionsStore,
    this._skillTreeV2Repository,
    this._invitationStore,
    this.useCompositeRequestStore = kUseCompositeRequestStore,
    this.mirrorRequestWritesToLegacy = kMirrorRequestWritesToLegacy,
    this._firestore,
    this._pushNotificationService,
    this._notificationPreferencesStore,
    // ignore: prefer_initializing_formals
  }) : _messagesRepository = messagesRepository;

  /// Opt-in flag for dual-reading `Requests` alongside legacy
  /// `Conversations`/`Messages` during the migration window.
  static const bool kUseCompositeRequestStore = bool.fromEnvironment(
    'USE_COMPOSITE_REQUEST_STORE',
  );

  /// Opt-in flag to mirror new `Requests` writes to legacy
  /// `Conversations`/`Messages` for older client builds during transition.
  static const bool kMirrorRequestWritesToLegacy = bool.fromEnvironment(
    'MIRROR_REQUEST_WRITES_TO_LEGACY',
  );

  final SettingsController settingsController;
  final MessagesStore? _messagesRepository;
  final SkillTreeStore _skillTreeRepository;
  final ResourcesStore _resourcesRepository;
  final RiderProfileStore _riderProfileRepository;
  final HorseProfileStore _horseProfileRepository;
  final AuthGateway _authenticationRepository;
  final MediaStorageRepository? _mediaStorageRepository;
  final ApiKeyProvider? _keysRepository;
  final ConnectionRequestStore? _connectionRequestStore;
  final SkillTreeSuggestionsStore? _skillTreeSuggestionsStore;
  final SkillTreeV2Repository? _skillTreeV2Repository;
  final InvitationStore? _invitationStore;
  final bool useCompositeRequestStore;
  final bool mirrorRequestWritesToLegacy;
  final FirebaseFirestore? _firestore;
  final PushNotificationService? _pushNotificationService;
  final ResourceNotificationPreferencesStore? _notificationPreferencesStore;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final AppCubit _appCubit;
  late final ConnectionRepository _connections = ConnectionRepository(
    authGateway: widget._authenticationRepository,
  );
  late final AccountDeletionRepository _accountDeletionRepository =
      FirebaseAccountDeletionRepository(
        authGateway: widget._authenticationRepository,
      );
  late final SkillTreeSuggestionsRepository _skillTreeSuggestionsRepository =
      SkillTreeSuggestionsRepository(
        store:
            widget._skillTreeSuggestionsStore ??
            CloudSkillTreeSuggestionsStore(
              firestore: widget._firestore,
              tokenProvider: widget._authenticationRepository.getAccessToken,
              submitEndpoint: FirebaseEmulators.enabled
                  ? FirebaseEmulators.submitSuggestionEndpoint()
                  : null,
              reviewEndpoint: FirebaseEmulators.enabled
                  ? FirebaseEmulators.reviewSuggestionEndpoint()
                  : null,
            ),
      );
  late final SkillTreeDraftRepository _skillTreeDraftRepository =
      SkillTreeDraftRepository(
        store: CloudSkillTreeDraftStore(
          firestore: widget._firestore,
          tokenProvider: widget._authenticationRepository.getAccessToken,
          fetchEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.fetchCurriculumDraftEndpoint()
              : null,
          saveEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.saveCurriculumDraftEndpoint()
              : null,
          discardEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.discardCurriculumDraftEndpoint()
              : null,
          publishEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.publishCurriculumDraftEndpoint()
              : null,
          rollbackEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.rollbackCurriculumRevisionEndpoint()
              : null,
          abortEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.abortCurriculumPublicationEndpoint()
              : null,
        ),
      );
  late final SkillTreeV2Repository _skillTreeV2Repository =
      widget._skillTreeV2Repository ??
      SkillTreeV2Repository(
        store: HybridCurriculumSkillTreeV2Store(
          primaryStore: FirestoreSkillTreeV2Store(firestore: widget._firestore),
        ),
      );
  late final InvitationRepository _invitationRepository = InvitationRepository(
    store:
        widget._invitationStore ??
        CloudInvitationStore(
          tokenProvider: widget._authenticationRepository.getAccessToken,
          previewEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.invitationPreviewEndpoint()
              : null,
          createEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.createInvitationEndpoint()
              : null,
          redeemEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.redeemInvitationEndpoint()
              : null,
          listEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.listInvitationsEndpoint()
              : null,
          revokeEndpoint: FirebaseEmulators.enabled
              ? FirebaseEmulators.revokeInvitationEndpoint()
              : null,
        ),
  );
  late final ConnectionRequestStore _connectionRequestStore =
      widget._connectionRequestStore ??
      (widget.useCompositeRequestStore && widget._messagesRepository != null
          ? CompositeConnectionRequestStore(
              primary: FirestoreConnectionRequestStore(
                firestore: widget._firestore,
              ),
              legacy: FirebaseConnectionRequestStore(
                messagesStore: widget._messagesRepository,
              ),
              mirrorWritesToLegacy: widget.mirrorRequestWritesToLegacy,
            )
          : FirestoreConnectionRequestStore(firestore: widget._firestore));
  late final PushNotificationService _pushNotificationService =
      widget._pushNotificationService ?? const FcmService();
  late final ResourceNotificationPreferencesStore
  _notificationPreferencesStore =
      widget._notificationPreferencesStore ??
      FirestoreResourceNotificationPreferencesStore(
        firestore: widget._firestore,
      );
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();

    _appCubit = AppCubit(
      messagesRepository: widget._messagesRepository,
      connectionRequestRepository: _connectionRequestStore,
      skillTreeRepository: widget._skillTreeRepository,
      resourcesRepository: widget._resourcesRepository,
      horseProfileRepository: widget._horseProfileRepository,
      riderProfileRepository: widget._riderProfileRepository,
      authenticationRepository: widget._authenticationRepository,
      accountDeletionRepository: _accountDeletionRepository,
      pushNotificationService: _pushNotificationService,
      submitCoachingAction: _connections.submit,
      fetchConnection: (id) async {
        final firestore = widget._firestore ?? FirebaseFirestore.instance;
        final snap = await firestore
            .collection('CoachingConnections')
            .doc(id)
            .get();
        return snap.data();
      },
    );

    _router = Routes().router(
      settingsContoller: widget.settingsController,
      appCubit: _appCubit,
    );
  }

  @override
  void dispose() {
    _appCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: _connections),
        RepositoryProvider<LogbookConnectionRepository>.value(
          value: _connections,
        ),
        RepositoryProvider<MediaStorageRepository>(
          create: (_) => widget._mediaStorageRepository ?? CloudRepository(),
        ),
        RepositoryProvider<ApiKeyProvider>(
          create: (_) => widget._keysRepository ?? KeysRepository(),
        ),
        if (widget._messagesRepository case final MessagesStore store)
          RepositoryProvider<MessagesStore>.value(value: store),
        RepositoryProvider<ConnectionRequestStore>.value(
          value: _connectionRequestStore,
        ),
        if (widget._messagesRepository case final MessagesRepository repo)
          RepositoryProvider<MessagesRepository>.value(value: repo),
        RepositoryProvider<SkillTreeStore>.value(
          value: widget._skillTreeRepository,
        ),
        if (widget._skillTreeRepository case final SkillTreeRepository repo)
          RepositoryProvider<SkillTreeRepository>.value(value: repo),
        RepositoryProvider<ResourcesStore>.value(
          value: widget._resourcesRepository,
        ),
        if (widget._resourcesRepository case final ResourcesRepository repo)
          RepositoryProvider<ResourcesRepository>.value(value: repo),
        RepositoryProvider<RiderProfileStore>.value(
          value: widget._riderProfileRepository,
        ),
        if (widget._riderProfileRepository
            case final RiderProfileRepository repo)
          RepositoryProvider<RiderProfileRepository>.value(value: repo),
        RepositoryProvider<LogbookRiderProfileRepository>.value(
          value: widget._riderProfileRepository,
        ),
        RepositoryProvider<HorseProfileStore>.value(
          value: widget._horseProfileRepository,
        ),
        if (widget._horseProfileRepository
            case final HorseProfileRepository repo)
          RepositoryProvider<HorseProfileRepository>.value(value: repo),
        RepositoryProvider<AuthGateway>.value(
          value: widget._authenticationRepository,
        ),
        RepositoryProvider<AccountDeletionRepository>.value(
          value: _accountDeletionRepository,
        ),
        RepositoryProvider<SkillTreeSuggestionsRepository>.value(
          value: _skillTreeSuggestionsRepository,
        ),
        RepositoryProvider<SkillTreeDraftRepository>.value(
          value: _skillTreeDraftRepository,
        ),
        RepositoryProvider<SkillTreeV2Repository>.value(
          value: _skillTreeV2Repository,
        ),
        RepositoryProvider<InvitationRepository>.value(
          value: _invitationRepository,
        ),
        RepositoryProvider<PushNotificationService>.value(
          value: _pushNotificationService,
        ),
        RepositoryProvider<ResourceNotificationPreferencesStore>.value(
          value: _notificationPreferencesStore,
        ),
        if (widget._authenticationRepository
            case final AuthenticationRepository repo)
          RepositoryProvider<AuthenticationRepository>.value(value: repo),
      ],
      child: BlocProvider.value(
        value: _appCubit,
        child: BlocProvider(
          create: (context) =>
              ConnectionsCubit(context.read<ConnectionRepository>(), _appCubit),
          child: AppView(
            settingsController: widget.settingsController,
            router: _router,
            scaffoldMessengerKey: _scaffoldMessengerKey,
            pushNotificationService: _pushNotificationService,
          ),
        ),
      ),
    );
  }
}

class AppView extends StatefulWidget {
  const AppView({
    super.key,
    required this.settingsController,
    required this.router,
    this.scaffoldMessengerKey,
    this.pushNotificationService,
  });

  final SettingsController settingsController;
  final GoRouter router;
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;
  final PushNotificationService? pushNotificationService;

  @override
  State<AppView> createState() => _AppViewState();
}

class _AppViewState extends State<AppView> {
  StreamSubscription<PushNotificationTap>? _tapSubscription;
  StreamSubscription<PushNotificationTap>? _foregroundSubscription;

  @override
  void initState() {
    super.initState();
    final pushService = widget.pushNotificationService;
    if (pushService != null) {
      _tapSubscription = pushService.onNotificationTap.listen(
        _openNotificationTarget,
      );
      _foregroundSubscription = pushService.onForegroundNotification.listen(
        _showForegroundNotification,
      );
      unawaited(_handleInitialNotificationTap(pushService));
    }
  }

  Future<void> _handleInitialNotificationTap(
    PushNotificationService pushService,
  ) async {
    final initialTap = await pushService.getInitialNotificationTap();
    if (!mounted || initialTap == null) return;
    _openNotificationTarget(initialTap);
  }

  void _openNotificationTarget(PushNotificationTap tap) {
    final resourceId = tap.resourceId?.trim() ?? '';
    if (resourceId.isNotEmpty) {
      widget.router.goNamed(
        ResourceCommentPage.name,
        pathParameters: {ResourceCommentPage.pathParams: resourceId},
      );
      return;
    }
    final route = tap.route?.trim() ?? '';
    if (route.startsWith('/')) {
      widget.router.go(route);
    }
  }

  void _showForegroundNotification(PushNotificationTap tap) {
    final messenger = widget.scaffoldMessengerKey?.currentState;
    if (messenger == null) return;
    final title = tap.title?.trim() ?? '';
    final body = tap.body?.trim() ?? '';
    final message = [
      if (title.isNotEmpty) title,
      if (body.isNotEmpty) body,
    ].join(' — ');
    if (message.isEmpty) return;

    final hasTarget =
        (tap.resourceId?.trim().isNotEmpty ?? false) ||
        (tap.route?.startsWith('/') ?? false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: hasTarget
              ? SnackBarAction(
                  label: 'Open',
                  onPressed: () => _openNotificationTarget(tap),
                )
              : null,
        ),
      );
  }

  @override
  void dispose() {
    _tapSubscription?.cancel();
    _foregroundSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.settingsController,
      builder: (context, child) {
        return MaterialApp.router(
          scaffoldMessengerKey: widget.scaffoldMessengerKey,
          title: "Horse & Rider's Companion",
          debugShowCheckedModeBanner: false,

          // Theme
          theme: widget.settingsController.theme,
          darkTheme: widget.settingsController.darkTheme,
          themeMode: widget.settingsController.darkMode,
          builder: (context, child) {
            final gradients = Theme.of(context).extension<SurfaceGradients>();
            return DecoratedBox(
              decoration: BoxDecoration(gradient: gradients?.background),
              child: SettingsControllerScope(
                controller: widget.settingsController,
                child: ResourceLayoutScope(
                  layout: widget.settingsController.resourceLayout,
                  child: SkillTreeLayoutScope(
                    layout: widget.settingsController.skillTreeLayout,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: AppTokens.maxTextScale,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            );
          },

          // Modern, single-parameter config
          routerConfig: widget.router,

          // Localization (English only + Quill)
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('en', 'US')],
        );
      },
    );
  }
}
