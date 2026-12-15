import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/banner_ad_view.dart';
import 'package:horseandriderscompanion/CommonWidgets/nav_svg_icon.dart';
import 'package:horseandriderscompanion/MainPages/Auth/Widgets/email_verification_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Invitations/pending_invitation_storage.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/classic_blue_gray.dart';
import 'package:horseandriderscompanion/Theme/ocean_coral.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Utilities/Constants/color_constants.dart';

/// App "chrome" (desktop top bar or phone bottom bar + banner) that wraps the
/// [StatefulNavigationShell].
///
/// The branch slide transition itself lives inside `BranchSlideContainer` so
/// navigation controls stay stationary above/below the animated content.
class NavigationView extends StatefulWidget {
  const NavigationView({
    super.key,
    required this.child,
    this.rootNavigatorKey,
    this.rootObserver,
    this.branchNavigatorKeys = const <GlobalKey<NavigatorState>>[],
    this.branchObservers = const <ShellNavigatorObserver>[],
    this.navigationEvents,
  });

  final StatefulNavigationShell child;
  final GlobalKey<NavigatorState>? rootNavigatorKey;
  final ShellNavigatorObserver? rootObserver;
  final List<GlobalKey<NavigatorState>> branchNavigatorKeys;
  final List<ShellNavigatorObserver> branchObservers;
  final Listenable? navigationEvents;

  static const double mediumScreenWidth = 600;
  static const double largeScreenWidth = 1024;
  static const double desktopTopNavBreakpoint = 900;

  @override
  State<NavigationView> createState() => _NavigationViewState();
}

class _SettledNavState {
  const _SettledNavState({
    required this.branchIndex,
    required this.location,
    required this.canPop,
    required this.showLeadingBack,
    required this.activeRouteToken,
    required this.rootNavigator,
    required this.activeBranchNavigator,
  });

  final int branchIndex;
  final String location;
  final bool canPop;
  final bool showLeadingBack;
  final Object? activeRouteToken;
  final NavigatorState? rootNavigator;
  final NavigatorState? activeBranchNavigator;
}

class _NavigationViewState extends State<NavigationView> {
  String? _promptedVerificationEmail;
  final bool _onboardingDialogOpen = false;
  late int _lastHandledHomeReturnNonce;
  final ShellTopBarController _topBarController = ShellTopBarController();
  GoRouter? _observedRouter;
  Listenable? _observedNavEvents;
  bool _settledSyncScheduled = false;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<AppCubit>();
    _lastHandledHomeReturnNonce = cubit.state.homeReturnNonce;
    _showEmailVerificationIfNeeded(cubit);
    _restorePendingInvitationIfReady(cubit);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (!identical(_observedRouter, router)) {
      final oldRouter = _observedRouter;
      oldRouter?.routerDelegate.removeListener(_onNavigationSourceChanged);
      oldRouter?.routeInformationProvider.removeListener(
        _onNavigationSourceChanged,
      );
      _observedRouter = router;
      _observedRouter?.routerDelegate.addListener(_onNavigationSourceChanged);
      _observedRouter?.routeInformationProvider.addListener(
        _onNavigationSourceChanged,
      );
    }
    if (!identical(_observedNavEvents, widget.navigationEvents)) {
      _observedNavEvents?.removeListener(_onNavigationSourceChanged);
      _observedNavEvents = widget.navigationEvents;
      _observedNavEvents?.addListener(_onNavigationSourceChanged);
    }
    _scheduleSettledNavigationSync();
  }

  @override
  void dispose() {
    _observedRouter?.routerDelegate.removeListener(_onNavigationSourceChanged);
    _observedRouter?.routeInformationProvider.removeListener(
      _onNavigationSourceChanged,
    );
    _observedNavEvents?.removeListener(_onNavigationSourceChanged);
    _topBarController.dispose();
    super.dispose();
  }

  (int, String, bool, bool, Object?, String)? _lastSettledSignature;

  void _onNavigationSourceChanged() {
    _scheduleSettledNavigationSync();
  }

  void _scheduleSettledNavigationSync() {
    if (!mounted || _settledSyncScheduled) return;
    _settledSyncScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _settledSyncScheduled = false;
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      final appState = context.read<AppCubit>().state;
      final settled = _resolveSettledNavState(router, appState);
      final accountKey = _accountKeyFor(appState);
      _syncTopBarControllerContext(settled, appState);
      final nextSignature = (
        settled.branchIndex,
        settled.location,
        settled.canPop,
        settled.showLeadingBack,
        settled.activeRouteToken,
        accountKey,
      );
      if (_lastSettledSignature != nextSignature) {
        _lastSettledSignature = nextSignature;
        setState(() {});
      }
    });
  }

  String _accountKeyFor(AppState appState) {
    if (appState.isGuest || appState.user.isEmpty) {
      return 'guest';
    }
    return appState.user.id;
  }

  void _syncTopBarControllerContext(
    _SettledNavState settled,
    AppState appState,
  ) {
    _topBarController.setActiveContext(
      branchIndex: settled.branchIndex,
      routeToken: settled.activeRouteToken,
      accountKey: _accountKeyFor(appState),
    );
  }

  _SettledNavState _resolveSettledNavState(
    GoRouter? router,
    AppState appState,
  ) {
    final branchIndex = widget.child.currentIndex;
    final rootNavigator = widget.rootNavigatorKey?.currentState;
    final activeBranchNavigator =
        branchIndex >= 0 && branchIndex < widget.branchNavigatorKeys.length
        ? widget.branchNavigatorKeys[branchIndex].currentState
        : null;
    final activeBranchObserver =
        branchIndex >= 0 && branchIndex < widget.branchObservers.length
        ? widget.branchObservers[branchIndex]
        : null;
    final rootCanPopPage = widget.rootObserver != null
        ? widget.rootObserver!.canPopPageFor(rootNavigator)
        : (rootNavigator?.canPop() ?? false);
    final branchCanPopPage = activeBranchObserver != null
        ? activeBranchObserver.canPopPageFor(activeBranchNavigator)
        : (activeBranchNavigator?.canPop() ?? false);
    final activeRouteToken = rootCanPopPage
        ? widget.rootObserver?.topPageRouteFor(rootNavigator)
        : (activeBranchObserver?.topPageRouteFor(activeBranchNavigator) ??
              widget.rootObserver?.topPageRouteFor(rootNavigator));

    final delegatePath =
        router?.routerDelegate.currentConfiguration.uri.path ?? '';
    final infoPath = router?.routeInformationProvider.value.uri.path ?? '';
    final location = delegatePath.isNotEmpty ? delegatePath : infoPath;

    final hasRootSource =
        widget.rootObserver != null || widget.rootNavigatorKey != null;
    final hasBranchSource =
        activeBranchObserver != null ||
        (branchIndex >= 0 && branchIndex < widget.branchNavigatorKeys.length);
    final canPop = (hasRootSource || hasBranchSource)
        ? (rootCanPopPage || branchCanPopPage)
        : (router?.canPop() ?? false);

    final isHorseHome =
        !appState.isForRider &&
        appState.horseId.isNotEmpty &&
        location == '/Horse_Profile/${appState.horseId}' &&
        !canPop;
    final showLeadingBack =
        branchIndex != 0 ||
        canPop ||
        (location != ProfilePage.path && !isHorseHome);

    return _SettledNavState(
      branchIndex: branchIndex,
      location: location,
      canPop: canPop,
      showLeadingBack: showLeadingBack,
      activeRouteToken: activeRouteToken,
      rootNavigator: rootNavigator,
      activeBranchNavigator: activeBranchNavigator,
    );
  }

  void _dismissTransientPopupsForBranch(int branchIndex) {
    if (branchIndex >= 0 && branchIndex < widget.branchNavigatorKeys.length) {
      final branchNav = widget.branchNavigatorKeys[branchIndex].currentState;
      final branchObs = branchIndex < widget.branchObservers.length
          ? widget.branchObservers[branchIndex]
          : null;
      if (branchNav != null &&
          (branchObs?.hasPopupRouteFor(branchNav) ?? false)) {
        branchNav.popUntil(
          (route) =>
              !identical(route.navigator, branchNav) ||
              ShellNavigatorObserver.isPageRoute(route),
        );
      }
    }
  }

  Future<void> _handleTopNavBack(BuildContext context) async {
    if (!mounted) return;
    final router = GoRouter.of(context);
    final cubit = context.read<AppCubit>();
    final startSettled = _resolveSettledNavState(router, cubit.state);
    final startBranchObs =
        startSettled.branchIndex >= 0 &&
            startSettled.branchIndex < widget.branchObservers.length
        ? widget.branchObservers[startSettled.branchIndex]
        : null;
    if (startSettled.rootNavigator != null &&
        startSettled.rootNavigator!.canPop() &&
        (widget.rootObserver?.hasPopupRouteFor(startSettled.rootNavigator) ??
            false)) {
      await startSettled.rootNavigator!.maybePop();
      _scheduleSettledNavigationSync();
      return;
    }
    if (startSettled.activeBranchNavigator != null &&
        startSettled.activeBranchNavigator!.canPop() &&
        (startBranchObs?.hasPopupRouteFor(
              startSettled.activeBranchNavigator,
            ) ??
            false)) {
      await startSettled.activeBranchNavigator!.maybePop();
      _scheduleSettledNavigationSync();
      return;
    }
    final startAccountKey = _accountKeyFor(cubit.state);
    final startEpoch = _topBarController.contextEpoch;
    final backResult = await _topBarController.handleBackWithResult();
    if (backResult != ShellBackHandleResult.notHandled || !mounted) {
      _scheduleSettledNavigationSync();
      return;
    }
    final settled = _resolveSettledNavState(router, cubit.state);
    if (_topBarController.contextEpoch != startEpoch ||
        settled.branchIndex != startSettled.branchIndex ||
        _accountKeyFor(cubit.state) != startAccountKey ||
        !identical(settled.activeRouteToken, startSettled.activeRouteToken)) {
      _scheduleSettledNavigationSync();
      return;
    }

    if (settled.rootNavigator != null &&
        settled.rootNavigator!.canPop() &&
        (widget.rootObserver == null ||
            widget.rootObserver!.canPopPageFor(settled.rootNavigator))) {
      await settled.rootNavigator!.maybePop();
      _scheduleSettledNavigationSync();
      return;
    }
    final activeBranchObserver =
        settled.branchIndex >= 0 &&
            settled.branchIndex < widget.branchObservers.length
        ? widget.branchObservers[settled.branchIndex]
        : null;
    if (settled.activeBranchNavigator != null &&
        settled.activeBranchNavigator!.canPop() &&
        (activeBranchObserver == null ||
            activeBranchObserver.canPopPageFor(
              settled.activeBranchNavigator,
            ))) {
      await settled.activeBranchNavigator!.maybePop();
      _scheduleSettledNavigationSync();
      return;
    }
    if (router.canPop() && settled.canPop) {
      await router.routerDelegate.popRoute();
      _scheduleSettledNavigationSync();
      return;
    }

    final location = settled.location;
    if (location.startsWith('${DictionaryPage.path}/')) {
      router.go(DictionaryPage.path);
      _scheduleSettledNavigationSync();
      return;
    }
    if (location.startsWith('${ResourcesPage.path}/')) {
      router.go(ResourcesPage.path);
      _scheduleSettledNavigationSync();
      return;
    }
    cubit.backPressed();
    _scheduleSettledNavigationSync();
  }

  @override
  void didUpdateWidget(covariant NavigationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(_observedNavEvents, widget.navigationEvents)) {
      _observedNavEvents?.removeListener(_onNavigationSourceChanged);
      _observedNavEvents = widget.navigationEvents;
      _observedNavEvents?.addListener(_onNavigationSourceChanged);
    }
    final index = widget.child.currentIndex;
    if (index != oldWidget.child.currentIndex) {
      _dismissTransientPopupsForBranch(oldWidget.child.currentIndex);
      final cubit = context.read<AppCubit>();
      if (cubit.state.index != index) {
        switch (index) {
          case 0:
            cubit.setProfile();
          case 1:
            cubit.setSkillTree();
          case 2:
            cubit.setResourcesList();
          case 3:
            cubit.setDictionary();
        }
      }
      _scheduleSettledNavigationSync();
    }
  }

  void _onDestinationSelected(int index) {
    if (index == widget.child.currentIndex) {
      GuestSpotlightTour.notifyNavBranchSelected(index);
      return;
    }
    // Trigger the branch slide immediately on tap. The BlocListener below still
    // handles programmatic index changes (e.g. deep links). Notify any active
    // spotlight tour after the branch frame mounts so target hooks are live
    // even with reduced motion (zero settle delay).
    _dismissTransientPopupsForBranch(widget.child.currentIndex);
    widget.child.goBranch(index);
    context.read<AppCubit>().changeIndex(index);
    _scheduleSettledNavigationSync();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      GuestSpotlightTour.notifyNavBranchSelected(index);
    });
  }

  void _restorePendingInvitationIfReady(AppCubit cubit) {
    final state = cubit.state;
    if (state.isGuest ||
        !state.user.emailVerified ||
        state.user.id.isEmpty ||
        state.status != AppStatus.authenticated) {
      return;
    }
    final pendingToken = PendingInvitationStorage.readToken();
    if (pendingToken == null) return;
    if (!PendingInvitationStorage.shouldAutoRedirect(
      uid: state.user.id,
      token: pendingToken,
    )) {
      return;
    }
    PendingInvitationStorage.markAutoRedirected(
      uid: state.user.id,
      token: pendingToken,
    );
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentPath = GoRouter.of(
        context,
      ).routeInformationProvider.value.uri.path;
      if (currentPath.startsWith('/invite/')) return;
      GoRouter.of(context).go('/invite/${Uri.encodeComponent(pendingToken)}');
    });
  }

  void _showEmailVerificationIfNeeded(AppCubit cubit) {
    final state = cubit.state;
    if (!state.showEmailVerification) {
      _promptedVerificationEmail = null;
      return;
    }

    final email = state.user.email;
    if (_promptedVerificationEmail == email) return;
    _promptedVerificationEmail = email;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !cubit.state.showEmailVerification ||
          cubit.state.user.email != email) {
        return;
      }
      GoRouter.of(context).pushNamed(
        EmailVerificationDialog.name,
        pathParameters: {EmailVerificationDialog.pathParms: email},
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AppCubit>();
    final (isForRider, _, accountKey) = context.select(
      (AppCubit c) => (
        c.state.isForRider,
        c.state.horseId,
        _accountKeyFor(c.state),
      ),
    );
    final router = GoRouter.of(context);
    final appState = cubit.state;
    final settled = _resolveSettledNavState(router, appState);
    final showLeadingBack = settled.showLeadingBack;
    _topBarController.setActiveContext(
      branchIndex: settled.branchIndex,
      routeToken: settled.activeRouteToken,
      accountKey: accountKey,
    );

    return BlocListener<AppCubit, AppState>(
      listenWhen: (previous, current) =>
          previous.index != current.index ||
          previous.homeReturnNonce != current.homeReturnNonce ||
          previous.status != current.status ||
          previous.isGuest != current.isGuest ||
          previous.user.id != current.user.id ||
          previous.user.emailVerified != current.user.emailVerified ||
          previous.showOnboarding != current.showOnboarding ||
          previous.isError != current.isError ||
          previous.isMessage != current.isMessage ||
          previous.errorMessage != current.errorMessage ||
          previous.showEmailVerification != current.showEmailVerification ||
          previous.user.email != current.user.email,
      listener: (context, state) {
        // Explicit root Back-to-Profile from Skill Tree / Resources /
        // Dictionary: return to Profile/Home root (or active Horse Profile
        // without silently switching Rider/Horse context).
        if (state.homeReturnNonce != _lastHandledHomeReturnNonce) {
          _lastHandledHomeReturnNonce = state.homeReturnNonce;
          if (!state.isForRider &&
              state.horseProfile != null &&
              state.horseId.isNotEmpty) {
            GoRouter.of(context).goNamed(
              HorseProfilePage.name,
              pathParameters: {HorseProfilePage.pathParams: state.horseId},
            );
          } else {
            widget.child.goBranch(0, initialLocation: true);
          }
          _scheduleSettledNavigationSync();
        } else {
          // Switch shell branch when AppCubit index changes.
          final newIndex = state.index;
          final currentIndex = widget.child.currentIndex;
          if (newIndex != currentIndex) {
            final path = GoRouter.of(
              context,
            ).routeInformationProvider.value.uri;
            final location = path.path;
            final routerBranchIndex = location.startsWith(SkillTreePage.path)
                ? 1
                : location.startsWith(ResourcesPage.path)
                ? 2
                : location.startsWith(DictionaryPage.path)
                ? 3
                : 0;
            if (routerBranchIndex != newIndex) {
              _dismissTransientPopupsForBranch(currentIndex);
              widget.child.goBranch(newIndex);
              _scheduleSettledNavigationSync();
            }
          }
        }

        // Manual onboarding presentation (guest vs signed-in)
        if (state.showOnboarding && !_onboardingDialogOpen) {
          // Preserved placeholder for future onboarding modal gating.
        }

        // Errors
        if (state.isError) {
          SchedulerBinding.instance.addPostFrameCallback((_) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    state.errorMessage,
                    style: const TextStyle(color: Colors.white),
                  ),
                  backgroundColor: Colors.red,
                ),
              ).closed.then((_) => cubit.clearErrorMessage());
          });
        }

        // Messages
        if (state.isMessage) {
          SchedulerBinding.instance.addPostFrameCallback((_) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    state.errorMessage,
                    style: const TextStyle(color: Colors.white),
                  ),
                  backgroundColor: Theme.of(context).primaryColor,
                ),
              ).closed.then((_) => cubit.clearErrorMessage());
          });
        }

        _showEmailVerificationIfNeeded(cubit);
        _restorePendingInvitationIfReady(cubit);
        _scheduleSettledNavigationSync();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mq = MediaQuery.of(context);
          final safeHorizontal = mq.padding.left + mq.padding.right;
          final availableWidth = (constraints.maxWidth - safeHorizontal).clamp(
            0.0,
            double.infinity,
          );

          // Both bars measure and render the same pre-scaled label sizes.
          final navScaler = mq.textScaler.clamp(
            minScaleFactor: 1,
            maxScaleFactor: AppTokens.maxNavigationLabelScale,
          );
          final bottomNavFontSize = navScaler.scale(12);
          final topNavFontSize = navScaler.scale(14);
          final theme = Theme.of(context);
          final labelStyle = theme.textTheme.labelLarge;
          final destinations = _buildDestinations(isForRider: isForRider);
          final activeHeaderSlot = _topBarController.activeHeaderSlot;
          final topNavFit = _measureTopNavFit(
            availableWidth: availableWidth,
            topNavFontSize: topNavFontSize,
            fontFamily: labelStyle?.fontFamily,
            fontFamilyFallback: labelStyle?.fontFamilyFallback,
            textDirection: Directionality.of(context),
            minHeaderCenterWidth: activeHeaderSlot?.compactWidth ?? 0,
          );
          final useTopNav = topNavFit.fits;
          final chromeStyle = _resolveChromeStyle(
            theme,
            isOceanCoralDark: isOceanCoralDarkTheme(context),
          );

          final shellContent = NavigationShellScope(
            usesTopNavigation: useTopNav,
            controller: _topBarController,
            activeAccountKey: accountKey,
            child: Column(
              children: [
                if (useTopNav)
                  ListenableBuilder(
                    listenable: _topBarController,
                    builder: (context, _) {
                      final headerSlot = _topBarController.activeHeaderSlot;
                      final decision = _resolveHeaderLayout(
                        availableWidth: availableWidth,
                        topNavFit: topNavFit,
                        headerSlot: headerSlot,
                      );
                      return DesktopTopNavigationBar(
                        key: const Key('desktopTopNavigationBar'),
                        selectedIndex: widget.child.currentIndex,
                        destinations: destinations,
                        onDestinationSelected: _onDestinationSelected,
                        showLeadingBack: showLeadingBack,
                        onBackPressed: () => _handleTopNavBack(context),
                        hasDrawerToggle:
                            !showLeadingBack &&
                            _topBarController.hasDrawerToggle,
                        onDrawerToggle: _topBarController.toggleDrawer,
                        compactBrand: decision.compactBrand,
                        fontSize: topNavFontSize,
                        style: chromeStyle,
                        headerSlot: headerSlot,
                        slotMode: decision.slotMode,
                        showExpandedStrip: decision.showExpandedStrip,
                      );
                    },
                  ),
                Expanded(
                  child: ClipRect(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: useTopNav,
                      child: widget.child,
                    ),
                  ),
                ),
                if (!useTopNav)
                  _PhoneBottomNavigationBar(
                    selectedIndex: widget.child.currentIndex,
                    destinations: destinations,
                    onTap: _onDestinationSelected,
                    fontSize: bottomNavFontSize,
                    style: chromeStyle,
                  ),
                const BannerAdView(key: Key('BannerAdView')),
              ],
            ),
          );

          // Host a shell-level Overlay below ModalRoute's Semantics boundary so
          // top-bar Autocomplete overlays never cause Flutter Web's semantics
          // tree to reparent the shell (detaching focused <input> nodes).
          return _ShellOverlayHost(child: shellContent);
        },
      ),
    );
  }
}

class NavDestinationSpec {
  const NavDestinationSpec({
    required this.label,
    required this.deselectedAsset,
    required this.selectedAsset,
    this.tourKey,
  });

  final String label;
  final String deselectedAsset;
  final String selectedAsset;
  final GlobalKey? tourKey;
}

List<NavDestinationSpec> _buildDestinations({required bool isForRider}) => [
  NavDestinationSpec(
    label: isForRider ? 'Profile' : 'Horse',
    deselectedAsset: isForRider
        ? NavIconAssets.riderDeselected
        : NavIconAssets.horseDeselected,
    selectedAsset: isForRider
        ? NavIconAssets.riderSelected
        : NavIconAssets.horseSelected,
    tourKey: GuestSpotlightTour.profileNavKey,
  ),
  NavDestinationSpec(
    label: 'Skill Tree',
    deselectedAsset: isForRider
        ? NavIconAssets.riderSkillDeselected
        : NavIconAssets.horseSkillDeselected,
    selectedAsset: isForRider
        ? NavIconAssets.riderSkillSelected
        : NavIconAssets.horseSkillSelected,
    tourKey: GuestSpotlightTour.skillTreeNavKey,
  ),
  NavDestinationSpec(
    label: 'Resources',
    deselectedAsset: NavIconAssets.resourcesDeselected,
    selectedAsset: NavIconAssets.resourcesSelected,
    tourKey: GuestSpotlightTour.resourcesNavKey,
  ),
  const NavDestinationSpec(
    label: 'Dictionary',
    deselectedAsset: NavIconAssets.dictionaryDeselected,
    selectedAsset: NavIconAssets.dictionarySelected,
  ),
];

class _TopNavFitResult {
  const _TopNavFitResult({
    required this.fits,
    required this.compactBrand,
    required this.buttonsWidth,
  });

  final bool fits;
  final bool compactBrand;
  final double buttonsWidth;
}

class _HeaderLayoutDecision {
  const _HeaderLayoutDecision({
    required this.compactBrand,
    required this.slotMode,
    required this.showExpandedStrip,
  });

  final bool compactBrand;
  final ShellHeaderLayoutMode slotMode;
  final bool showExpandedStrip;
}

const double _kUnifiedHeaderMaxWidth = 1440;
const double _kBarHorizontalPadding = 24; // 12 left + 12 right
const double _kLeadingSlotWidth = 52; // 48 leading control + 4 gap
const double _kMinBrandGap = 12;
const double _kMinCenterToNavGap = 12;
const double _kFullBrandWidth = 340;
const double _kCompactShieldWidth = 34;
const double _kLayoutBuffer = 4;

_HeaderLayoutDecision _resolveHeaderLayout({
  required double availableWidth,
  required _TopNavFitResult topNavFit,
  required ShellHeaderSlotConfig? headerSlot,
}) {
  if (headerSlot == null) {
    return _HeaderLayoutDecision(
      compactBrand: topNavFit.compactBrand,
      slotMode: ShellHeaderLayoutMode.preferred,
      showExpandedStrip: false,
    );
  }

  final rowWidth = math.min(availableWidth, _kUnifiedHeaderMaxWidth);
  final fixedChrome =
      _kBarHorizontalPadding +
      _kLeadingSlotWidth +
      _kMinBrandGap +
      _kMinCenterToNavGap +
      topNavFit.buttonsWidth +
      _kLayoutBuffer;
  final fullCenterSpace = rowWidth - fixedChrome - _kFullBrandWidth;
  final compactCenterSpace = rowWidth - fixedChrome - _kCompactShieldWidth;

  if (headerSlot.expandedSearchActive) {
    if (fullCenterSpace >= headerSlot.expandedInlineMinWidth) {
      return const _HeaderLayoutDecision(
        compactBrand: false,
        slotMode: ShellHeaderLayoutMode.preferred,
        showExpandedStrip: false,
      );
    }
    if (headerSlot.expandedStripBuilder != null) {
      final keepFullBrand =
          !topNavFit.compactBrand &&
          fullCenterSpace >= headerSlot.compactWidth;
      return _HeaderLayoutDecision(
        compactBrand: !keepFullBrand,
        slotMode: ShellHeaderLayoutMode.compactWithStrip,
        showExpandedStrip: true,
      );
    }
    return const _HeaderLayoutDecision(
      compactBrand: true,
      slotMode: ShellHeaderLayoutMode.compact,
      showExpandedStrip: false,
    );
  }

  if (fullCenterSpace >= headerSlot.preferredWidth) {
    return const _HeaderLayoutDecision(
      compactBrand: false,
      slotMode: ShellHeaderLayoutMode.preferred,
      showExpandedStrip: false,
    );
  }
  if (fullCenterSpace >= headerSlot.compactWidth && !topNavFit.compactBrand) {
    return const _HeaderLayoutDecision(
      compactBrand: false,
      slotMode: ShellHeaderLayoutMode.compact,
      showExpandedStrip: false,
    );
  }
  if (compactCenterSpace >= headerSlot.preferredWidth) {
    return const _HeaderLayoutDecision(
      compactBrand: true,
      slotMode: ShellHeaderLayoutMode.preferred,
      showExpandedStrip: false,
    );
  }
  return const _HeaderLayoutDecision(
    compactBrand: true,
    slotMode: ShellHeaderLayoutMode.compact,
    showExpandedStrip: false,
  );
}

TextStyle _desktopNavLabelStyle({
  required String? fontFamily,
  required List<String>? fontFamilyFallback,
  required double fontSize,
  required bool selected,
  Color? color,
}) => TextStyle(
  fontFamily: fontFamily,
  fontFamilyFallback: fontFamilyFallback,
  fontSize: fontSize,
  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
  color: color,
);

/// Measures whether horizontal top navigation fits [availableWidth] using the
/// wider of `Profile`/`Horse`, the active capped [topNavFontSize], bold
/// selected text metrics, and any compact contextual tools required by the
/// active migrated page.
_TopNavFitResult _measureTopNavFit({
  required double availableWidth,
  required double topNavFontSize,
  required String? fontFamily,
  required List<String>? fontFamilyFallback,
  required TextDirection textDirection,
  double minHeaderCenterWidth = 0,
}) {
  if (availableWidth < NavigationView.desktopTopNavBreakpoint) {
    return const _TopNavFitResult(
      fits: false,
      compactBrand: false,
      buttonsWidth: 0,
    );
  }

  double measureLabel(String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: _desktopNavLabelStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontSize: topNavFontSize,
          selected: true,
        ),
      ),
      textDirection: textDirection,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  final profileOrHorseWidth = measureLabel(
    'Profile',
  ).clamp(measureLabel('Horse'), double.infinity);
  final labelsWidth =
      profileOrHorseWidth +
      measureLabel('Skill Tree') +
      measureLabel('Resources') +
      measureLabel('Dictionary');

  // 4 destinations: icon slot (28) + gap (6) + horizontal padding (12) +
  // 2px border on left and right (4) + subpixel slack (4) = 54 per item, plus
  // 3 * 4px inter-item gaps.
  const double perItemChrome = 54;
  const double interItemGaps = 12;
  final buttonsWidth = labelsWidth + (4 * perItemChrome) + interItemGaps;

  const barHorizontalPadding = _kBarHorizontalPadding;
  const leadingSlotWidth = _kLeadingSlotWidth;
  const minBrandGap = _kMinBrandGap;
  const fullBrandWidth = _kFullBrandWidth;
  const compactShieldWidth = _kCompactShieldWidth;
  const layoutBuffer = _kLayoutBuffer;

  final minCenterExtra = minHeaderCenterWidth > 0
      ? minHeaderCenterWidth + _kMinCenterToNavGap
      : 0.0;

  final fullRequired =
      barHorizontalPadding +
      leadingSlotWidth +
      fullBrandWidth +
      minBrandGap +
      minCenterExtra +
      buttonsWidth +
      layoutBuffer;
  if (availableWidth >= fullRequired) {
    return _TopNavFitResult(
      fits: true,
      compactBrand: false,
      buttonsWidth: buttonsWidth,
    );
  }

  final compactRequired =
      barHorizontalPadding +
      leadingSlotWidth +
      compactShieldWidth +
      minBrandGap +
      minCenterExtra +
      buttonsWidth +
      layoutBuffer;
  if (availableWidth >= compactRequired) {
    return _TopNavFitResult(
      fits: true,
      compactBrand: true,
      buttonsWidth: buttonsWidth,
    );
  }

  return _TopNavFitResult(
    fits: false,
    compactBrand: false,
    buttonsWidth: buttonsWidth,
  );
}

class NavChromeStyle {
  const NavChromeStyle({
    required this.isOceanCoralDark,
    required this.isMainLight,
    required this.isSeasonalLight,
    required this.backgroundColor,
    required this.gradient,
    required this.topBarGradient,
    required this.borderColor,
    required this.selectedLabelColor,
    required this.unselectedColor,
    required this.selectedIconColor,
    required this.selectedIconPillColor,
    required this.indicatorColor,
    required this.useLightSelectedPill,
  });

  final bool isOceanCoralDark;
  final bool isMainLight;
  final bool isSeasonalLight;
  final Color? backgroundColor;
  final Gradient? gradient;
  final Gradient? topBarGradient;
  final Color? borderColor;
  final Color selectedLabelColor;
  final Color unselectedColor;
  final Color selectedIconColor;
  final Color? selectedIconPillColor;
  final Color indicatorColor;
  final bool useLightSelectedPill;

  ShellHeaderChromeColors toHeaderChromeColors() => ShellHeaderChromeColors(
    foreground: Colors.white,
    mutedForeground: const Color(0xFFEAF1F4),
    accent: isOceanCoralDark
        ? ColorConst.mainAccentDark
        : isMainLight
        ? ClassicBlueGray.selected
        : Colors.white,
    pillFill: Colors.black.withValues(alpha: 0.24),
    pillBorder: Colors.white.withValues(alpha: 0.28),
    hoverFill: Colors.black.withValues(alpha: 0.36),
    focusBorder: Colors.white,
    inputFill: Colors.black.withValues(alpha: 0.30),
    inputBorder: Colors.white.withValues(alpha: 0.38),
  );
}

NavChromeStyle _resolveChromeStyle(
  ThemeData theme, {
  required bool isOceanCoralDark,
}) {
  final gradients = theme.extension<SurfaceGradients>();
  final chromeGradient = gradients?.chrome;
  final isMainLight =
      !isOceanCoralDark &&
      theme.brightness == Brightness.light &&
      chromeGradient == ClassicBlueGray.appBar;
  final isSeasonalLight =
      !isOceanCoralDark &&
      !isMainLight &&
      theme.brightness == Brightness.light &&
      chromeGradient != null;

  final bottomNavGradient = isOceanCoralDark
      ? null
      : isMainLight
      ? ClassicBlueGray.bottomNav
      : isSeasonalLight
      ? LinearGradient(
          begin: chromeGradient.begin,
          end: chromeGradient.end,
          stops: chromeGradient.stops,
          colors: chromeGradient.colors
              .map((c) => Color.lerp(c, Colors.black, 0.28)!)
              .toList(),
        )
      : chromeGradient;

  const oceanTopGradient = LinearGradient(
    colors: [ColorConst.mainPrimaryDark, ColorConst.backgroundDark],
  );

  if (isOceanCoralDark) {
    return const NavChromeStyle(
      isOceanCoralDark: true,
      isMainLight: false,
      isSeasonalLight: false,
      backgroundColor: ColorConst.mainPrimaryDark,
      gradient: null,
      topBarGradient: oceanTopGradient,
      borderColor: ColorConst.dividerDarkBlueGrey,
      selectedLabelColor: ColorConst.mainAccentDark,
      unselectedColor: ColorConst.darkMuted,
      selectedIconColor: ColorConst.mainAccentDark,
      selectedIconPillColor: null,
      indicatorColor: ColorConst.mainAccentDark,
      useLightSelectedPill: false,
    );
  }

  if (isMainLight) {
    return const NavChromeStyle(
      isOceanCoralDark: false,
      isMainLight: true,
      isSeasonalLight: false,
      backgroundColor: Colors.transparent,
      gradient: ClassicBlueGray.bottomNav,
      topBarGradient: ClassicBlueGray.bottomNav,
      borderColor: Color(0xFF1F333E),
      selectedLabelColor: ClassicBlueGray.bottomNavSelectedLabel,
      unselectedColor: ClassicBlueGray.bottomNavUnselected,
      selectedIconColor: ClassicBlueGray.selectedInk,
      selectedIconPillColor: ClassicBlueGray.selected,
      indicatorColor: ClassicBlueGray.selected,
      useLightSelectedPill: true,
    );
  }

  // Seasonal themes: preserve chrome identity with white selected text,
  // high-contrast inactive text (>= 4.5:1), and checked primaryContainer pill.
  return NavChromeStyle(
    isOceanCoralDark: false,
    isMainLight: false,
    isSeasonalLight: isSeasonalLight,
    backgroundColor: bottomNavGradient != null
        ? Colors.transparent
        : theme.appBarTheme.backgroundColor,
    gradient: bottomNavGradient,
    topBarGradient: bottomNavGradient ?? oceanTopGradient,
    borderColor: Colors.white.withValues(alpha: 0.16),
    selectedLabelColor: Colors.white,
    unselectedColor: isSeasonalLight || bottomNavGradient != null
        ? const Color(0xFFEAF1F4)
        : (theme.bottomNavigationBarTheme.unselectedItemColor ?? Colors.white),
    selectedIconColor: theme.colorScheme.onPrimaryContainer,
    selectedIconPillColor: theme.colorScheme.primaryContainer,
    indicatorColor: theme.colorScheme.primaryContainer,
    useLightSelectedPill: true,
  );
}

/// Persistent full-width desktop top navigation bar shown at >= 900 logical
/// pixels when destinations and brand fit comfortably without crowding.
class DesktopTopNavigationBar extends StatelessWidget {
  const DesktopTopNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
    this.showLeadingBack = false,
    this.onBackPressed,
    this.hasDrawerToggle = false,
    this.onDrawerToggle,
    required this.compactBrand,
    required this.fontSize,
    required this.style,
    this.headerSlot,
    this.slotMode = ShellHeaderLayoutMode.preferred,
    this.showExpandedStrip = false,
  });

  final int selectedIndex;
  final List<NavDestinationSpec> destinations;
  final ValueChanged<int> onDestinationSelected;
  final bool showLeadingBack;
  final VoidCallback? onBackPressed;
  final bool hasDrawerToggle;
  final VoidCallback? onDrawerToggle;
  final bool compactBrand;
  final double fontSize;
  final NavChromeStyle style;
  final ShellHeaderSlotConfig? headerSlot;
  final ShellHeaderLayoutMode slotMode;
  final bool showExpandedStrip;

  @override
  Widget build(BuildContext context) {
    final borderSide = style.borderColor == null
        ? BorderSide.none
        : BorderSide(color: style.borderColor!);

    final leadingButtonStyle = IconButton.styleFrom(
      minimumSize: const Size(48, 48),
      fixedSize: const Size(48, 48),
      foregroundColor: Colors.white,
      hoverColor: Colors.black.withValues(alpha: 0.24),
      focusColor: Colors.black.withValues(alpha: 0.28),
      highlightColor: Colors.black.withValues(alpha: 0.20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );

    final Widget leadingSlot;
    if (showLeadingBack) {
      leadingSlot = BackButton(
        key: const Key('desktopTopNavBackButton'),
        color: Colors.white,
        style: leadingButtonStyle,
        onPressed: onBackPressed,
      );
    } else if (hasDrawerToggle) {
      leadingSlot = IconButton(
        key: const Key('desktopTopNavDrawerButton'),
        tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
        style: leadingButtonStyle,
        icon: const Icon(Icons.menu),
        onPressed: onDrawerToggle,
      );
    } else {
      // Reserve identical leading width on Profile/Home so the brand lockup
      // never shifts horizontally when switching branches.
      leadingSlot = const SizedBox(width: 48, height: 48);
    }

    final Widget brandLockup = Semantics(
      label: "Horse & Rider's Companion",
      child: ExcludeSemantics(
        child: compactBrand
            ? const Image(
                key: Key('desktopTopNavCompactLogo'),
                color: Colors.white,
                fit: BoxFit.contain,
                image: AssetImage('assets/horse_logo.png'),
                height: 32,
                width: 32,
              )
            : const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image(
                    key: Key('desktopTopNavLogo'),
                    color: Colors.white,
                    fit: BoxFit.contain,
                    image: AssetImage('assets/horse_logo.png'),
                    height: 32,
                    width: 32,
                  ),
                  SizedBox(width: 8),
                  Image(
                    key: Key('desktopTopNavWordmark'),
                    color: Colors.white,
                    fit: BoxFit.contain,
                    image: AssetImage('assets/horse_text.png'),
                    height: 22,
                  ),
                ],
              ),
      ),
    );

    final chromeColors = style.toHeaderChromeColors();
    final centerSlot = headerSlot == null
        ? const Spacer()
        : Expanded(
            child: Center(
              heightFactor: 1,
              child: headerSlot!.builder(context, slotMode, chromeColors),
            ),
          );
    final expandedStrip =
        showExpandedStrip && headerSlot?.expandedStripBuilder != null
        ? headerSlot!.expandedStripBuilder!(context, chromeColors)
        : null;
    final motionDuration = AppTokens.motionDuration(context);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: style.topBarGradient,
          color: style.topBarGradient == null ? style.backgroundColor : null,
          border: Border(bottom: borderSide),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            bottom: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: _kUnifiedHeaderMaxWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (headerSlot?.semanticHeading case final String heading
                        when heading.isNotEmpty)
                      Semantics(
                        header: true,
                        label: heading,
                        child: const SizedBox.shrink(),
                      ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 70),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            leadingSlot,
                            const SizedBox(width: 4),
                            brandLockup,
                            const SizedBox(width: 12),
                            centerSlot,
                            const SizedBox(width: 12),
                            FocusTraversalGroup(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (
                                    var i = 0;
                                    i < destinations.length;
                                    i++
                                  ) ...[
                                    if (i > 0) const SizedBox(width: 4),
                                    _DesktopNavDestinationButton(
                                      key: Key('desktopNavDestination_$i'),
                                      spec: destinations[i],
                                      selected: i == selectedIndex,
                                      fontSize: fontSize,
                                      style: style,
                                      onPressed: () => onDestinationSelected(i),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: motionDuration,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: expandedStrip == null
                          ? const SizedBox.shrink()
                          : Semantics(
                              container: true,
                              explicitChildNodes: true,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  10,
                                ),
                                child: expandedStrip,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopNavDestinationButton extends StatefulWidget {
  const _DesktopNavDestinationButton({
    super.key,
    required this.spec,
    required this.selected,
    required this.fontSize,
    required this.style,
    required this.onPressed,
  });

  final NavDestinationSpec spec;
  final bool selected;
  final double fontSize;
  final NavChromeStyle style;
  final VoidCallback onPressed;

  @override
  State<_DesktopNavDestinationButton> createState() =>
      _DesktopNavDestinationButtonState();
}

class _DesktopNavDestinationButtonState
    extends State<_DesktopNavDestinationButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.selected;
    final style = widget.style;
    final labelColor = isSelected
        ? style.selectedLabelColor
        : style.unselectedColor;
    final iconColor = isSelected
        ? (style.useLightSelectedPill
              ? style.selectedIconColor
              : style.selectedLabelColor)
        : style.unselectedColor;

    final iconWidget = NavSvgIcon(
      isSelected ? widget.spec.selectedAsset : widget.spec.deselectedAsset,
      size: 20,
      color: iconColor,
    );

    final Widget iconBox = KeyedSubtree(
      key: widget.spec.tourKey,
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: isSelected && style.selectedIconPillColor != null
            ? BoxDecoration(
                color: style.selectedIconPillColor,
                borderRadius: BorderRadius.circular(14),
              )
            : null,
        child: iconWidget,
      ),
    );

    final indicatorDuration = AppTokens.motionDuration(context);

    // Use darkened scrims instead of semi-opaque white washes so label contrast
    // stays >= 4.5:1 across hovered, focused, and selected states in all
    // themes.
    final backgroundColor = _hovered
        ? Colors.black.withValues(alpha: 0.24)
        : isSelected
        ? Colors.black.withValues(alpha: 0.16)
        : Colors.transparent;

    final theme = Theme.of(context);
    final labelStyle = _desktopNavLabelStyle(
      fontFamily: theme.textTheme.labelLarge?.fontFamily,
      fontFamilyFallback: theme.textTheme.labelLarge?.fontFamilyFallback,
      fontSize: widget.fontSize,
      selected: isSelected,
      color: labelColor,
    );

    return Semantics(
      button: true,
      selected: isSelected,
      label: widget.spec.label,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: InkWell(
          onTap: widget.onPressed,
          onHover: (hovered) {
            if (_hovered != hovered) setState(() => _hovered = hovered);
          },
          borderRadius: BorderRadius.circular(10),
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          highlightColor: Colors.black.withValues(alpha: 0.18),
          splashColor: Colors.black.withValues(alpha: 0.16),
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(10),
              border: _focused
                  ? Border.all(color: Colors.white, width: 2)
                  : Border.all(color: Colors.transparent, width: 2),
            ),
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      iconBox,
                      const SizedBox(width: 6),
                      Text(
                        widget.spec.label,
                        textScaler: TextScaler.noScaling,
                        maxLines: 1,
                        style: labelStyle,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  AnimatedContainer(
                    duration: indicatorDuration,
                    curve: Curves.easeOutCubic,
                    height: 2.5,
                    width: isSelected ? 28 : 0,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? style.indicatorColor
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhoneBottomNavigationBar extends StatelessWidget {
  const _PhoneBottomNavigationBar({
    required this.selectedIndex,
    required this.destinations,
    required this.onTap,
    required this.fontSize,
    required this.style,
  });

  final int selectedIndex;
  final List<NavDestinationSpec> destinations;
  final ValueChanged<int> onTap;
  final double fontSize;
  final NavChromeStyle style;

  Widget _wrapSlot(Widget icon, {required bool active}) {
    if (!style.isMainLight) return icon;
    return Container(
      width: 48,
      height: 28,
      margin: const EdgeInsets.only(bottom: 2),
      decoration: active
          ? BoxDecoration(
              color: ClassicBlueGray.selected,
              borderRadius: BorderRadius.circular(14),
            )
          : null,
      alignment: Alignment.center,
      child: active
          ? IconTheme(
              data: const IconThemeData(
                color: ClassicBlueGray.selectedInk,
                size: 22,
              ),
              child: icon,
            )
          : icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: style.isOceanCoralDark
          ? const BoxDecoration(
              color: ColorConst.mainPrimaryDark,
              border: Border(
                top: BorderSide(color: ColorConst.dividerDarkBlueGrey),
              ),
            )
          : BoxDecoration(gradient: style.gradient),
      child: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        selectedFontSize: fontSize,
        unselectedFontSize: fontSize,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
        currentIndex: selectedIndex,
        onTap: onTap,
        items: [
          for (var i = 0; i < destinations.length; i++)
            BottomNavigationBarItem(
              icon: KeyedSubtree(
                key: selectedIndex != i ? destinations[i].tourKey : null,
                child: _wrapSlot(
                  NavSvgIcon(destinations[i].deselectedAsset),
                  active: false,
                ),
              ),
              activeIcon: KeyedSubtree(
                key: selectedIndex == i ? destinations[i].tourKey : null,
                child: _wrapSlot(
                  NavSvgIcon(destinations[i].selectedAsset),
                  active: true,
                ),
              ),
              label: destinations[i].label,
            ),
        ],
        backgroundColor: style.isOceanCoralDark || style.gradient != null
            ? Colors.transparent
            : theme.appBarTheme.backgroundColor,
        selectedItemColor: style.selectedLabelColor,
        unselectedItemColor: style.isOceanCoralDark
            ? ColorConst.darkMuted
            : style.isMainLight
            ? ClassicBlueGray.bottomNavUnselected
            : style.isSeasonalLight
            ? Colors.white
            : theme.bottomNavigationBarTheme.unselectedItemColor ?? Colors.grey,
        elevation: 0,
      ),
    );
  }
}

class _ShellContentProxy extends InheritedWidget {
  const _ShellContentProxy({
    required this.childContent,
    required super.child,
  });

  final Widget childContent;

  @override
  bool updateShouldNotify(covariant _ShellContentProxy oldWidget) =>
      !identical(oldWidget.childContent, childContent);
}

class _ShellOverlayHost extends StatefulWidget {
  const _ShellOverlayHost({required this.child});

  final Widget child;

  @override
  State<_ShellOverlayHost> createState() => _ShellOverlayHostState();
}

class _ShellOverlayHostState extends State<_ShellOverlayHost> {
  late final OverlayEntry _entry = OverlayEntry(
    builder: (context) => Semantics(
      explicitChildNodes: true,
      child: context
          .dependOnInheritedWidgetOfExactType<_ShellContentProxy>()!
          .childContent,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _ShellContentProxy(
      childContent: widget.child,
      child: Overlay(initialEntries: <OverlayEntry>[_entry]),
    );
  }
}
