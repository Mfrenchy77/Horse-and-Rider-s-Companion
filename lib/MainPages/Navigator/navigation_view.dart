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
        (startBranchObs?.hasPopupRouteFor(startSettled.activeBranchNavigator) ??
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
      (AppCubit c) =>
          (c.state.isForRider, c.state.horseId, _accountKeyFor(c.state)),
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
            if (!mounted) return;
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
              ).closed.then((_) {
                if (!cubit.isClosed) cubit.clearErrorMessage();
              });
          });
        }

        // Messages
        if (state.isMessage) {
          SchedulerBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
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
              ).closed.then((_) {
                if (!cubit.isClosed) cubit.clearErrorMessage();
              });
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
          final frameWidth = AppTokens.desktopWorkspaceWidth(availableWidth);
          final tabsWidth =
              availableWidth < NavigationView.desktopTopNavBreakpoint
              ? null
              : _measureTabRow(
                  availableWidth: availableWidth,
                  frameWidth: frameWidth,
                  font: labelStyle,
                  fontSize: topNavFontSize,
                  textDirection: Directionality.of(context),
                );
          final useTopNav = tabsWidth != null;
          final chromeStyle = _resolveChromeStyle(
            theme,
            isOceanCoralDark: isOceanCoralDarkTheme(context),
          );

          final shellContent = NavigationShellScope(
            usesTopNavigation: useTopNav,
            controller: _topBarController,
            activeAccountKey: accountKey,
            shellAvailableWidth: availableWidth,
            child: Column(
              children: [
                if (useTopNav)
                  SafeArea(
                    bottom: false,
                    child: Center(
                      heightFactor: 1,
                      child: Padding(
                        padding: EdgeInsets.only(
                          top:
                              availableWidth >= AppTokens.desktopInsetBreakpoint
                              ? 8
                              : 0,
                        ),
                        child: SizedBox(
                          width: frameWidth,
                          child: ListenableBuilder(
                            listenable: _topBarController,
                            builder: (context, _) => DesktopTopNavigationBar(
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
                              availableWidth: availableWidth,
                              tabsWidth: tabsWidth,
                              fontSize: topNavFontSize,
                              style: chromeStyle,
                              headerSlot: _topBarController.activeHeaderSlot,
                            ),
                          ),
                        ),
                      ),
                    ),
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
          return _ShellOverlayHost(
            child: AppScaffoldBackdrop(child: shellContent),
          );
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

/// Equal-width destinations have their own row. Reserve the widest label in
/// both profile modes so changing branches cannot move the navigation.
double? _measureTabRow({
  required double availableWidth,
  required double frameWidth,
  required TextStyle? font,
  required double fontSize,
  required TextDirection textDirection,
}) {
  final style = _desktopNavLabelStyle(
    fontFamily: font?.fontFamily,
    fontFamilyFallback: font?.fontFamilyFallback,
    fontSize: fontSize,
    selected: true,
  );
  final painter = TextPainter(
    textDirection: textDirection,
    textScaler: TextScaler.noScaling,
    maxLines: 1,
  );
  var widest = 0.0;
  for (final label in const [
    'Profile',
    'Horse',
    'Skill Tree',
    'Resources',
    'Dictionary',
  ]) {
    painter
      ..text = TextSpan(text: label, style: style)
      ..layout();
    widest = math.max(widest, painter.width.ceilToDouble());
  }
  painter.dispose();
  // Each label needs 6px padding and a 2px focus border per side.
  final minimum = 4 * (widest + 16);
  if (minimum > frameWidth) return null;
  return math.max(minimum, (availableWidth * 0.46).clamp(740.0, 920.0));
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

  // Classic's dark icon ink is intended for the phone's pale selection
  // pill. On the desktop gradient use the light coral directly.
  Color get desktopAccent =>
      isMainLight ? ClassicBlueGray.selected : selectedLabelColor;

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
    );
  }

  // Seasonal themes: preserve chrome identity with white selected text,
  // and high-contrast inactive text (>= 4.5:1).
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
  );
}

/// One stationary gradient for contextual tools and the four branch tabs.
/// The router remains the only source of selection and history.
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
    required this.availableWidth,
    required this.tabsWidth,
    required this.fontSize,
    required this.style,
    this.headerSlot,
  });

  final int selectedIndex;
  final List<NavDestinationSpec> destinations;
  final ValueChanged<int> onDestinationSelected;
  final bool showLeadingBack;
  final VoidCallback? onBackPressed;
  final bool hasDrawerToggle;
  final VoidCallback? onDrawerToggle;
  final double availableWidth;
  final double tabsWidth;
  final double fontSize;
  final NavChromeStyle style;
  final ShellHeaderSlotConfig? headerSlot;

  @override
  Widget build(BuildContext context) {
    final inset = availableWidth >= AppTokens.desktopInsetBreakpoint;
    final rise = ((availableWidth - AppTokens.desktopInsetBreakpoint) / 1000)
        .clamp(0.0, 1.0);
    final colors = style.toHeaderChromeColors();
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
      final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;
      leadingSlot = Tooltip(
        message: backTooltip,
        excludeFromSemantics: true,
        child: IconButton(
          key: const Key('desktopTopNavBackButton'),
          style: leadingButtonStyle,
          icon: Semantics(
            label: backTooltip,
            excludeSemantics: true,
            child: Icon(Icons.adaptive.arrow_back),
          ),
          onPressed: onBackPressed == null
              ? null
              : () {
                  Tooltip.dismissAllToolTips();
                  onBackPressed!();
                },
        ),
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

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: style.topBarGradient,
          color: style.topBarGradient == null ? style.backgroundColor : null,
          borderRadius: inset ? BorderRadius.circular(20) : null,
          border: inset
              ? Border.all(color: Colors.white.withValues(alpha: 0.15))
              : Border(
                  bottom: BorderSide(
                    color: style.borderColor ?? Colors.transparent,
                  ),
                ),
        ),
        child: Material(
          type: MaterialType.transparency,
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 62 + rise * 6),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final slot = headerSlot;
                      final search = slot?.searchBuilder;
                      const gap = 12.0;
                      final sideMin = math.max<double>(
                        48,
                        slot?.compactWidth ?? 0,
                      );
                      final centerMax =
                          constraints.maxWidth - 2 * (sideMin + gap);
                      final shield = 32 + rise * 8;
                      final wordmark = 320 + rise * 80;
                      final fullBrandWidth = shield + 8 + wordmark;
                      final compact = centerMax < fullBrandWidth;
                      final centerWidth = search != null
                          ? math.min<double>(centerMax, 560)
                          : compact
                          ? shield
                          : fullBrandWidth;
                      final sideWidth =
                          (constraints.maxWidth - centerWidth) / 2 - gap;
                      final mode = sideWidth >= (slot?.preferredWidth ?? 0)
                          ? ShellHeaderLayoutMode.preferred
                          : ShellHeaderLayoutMode.compact;

                      // Equal sides keep the brand centered independently of
                      // Back, drawer, permissions, and the active page tools.
                      return Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              heightFactor: 1,
                              child: leadingSlot,
                            ),
                          ),
                          const SizedBox(width: gap),
                          SizedBox(
                            width: centerWidth,
                            child:
                                search?.call(context, colors) ??
                                _DesktopBrand(
                                  shield: shield,
                                  wordmark: compact ? null : wordmark,
                                ),
                          ),
                          const SizedBox(width: gap),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              heightFactor: 1,
                              child: slot?.builder(context, mode, colors),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              FocusTraversalGroup(
                child: SizedBox(
                  width: tabsWidth,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < destinations.length; i++)
                            Expanded(
                              child: _DesktopNavDestinationButton(
                                key: Key('desktopNavDestination_$i'),
                                spec: destinations[i],
                                selected: i == selectedIndex,
                                fontSize: fontSize,
                                style: style,
                                onPressed: () => onDestinationSelected(i),
                              ),
                            ),
                        ],
                      ),
                      AnimatedPositionedDirectional(
                        duration: AppTokens.motionDuration(context),
                        curve: Curves.easeOutCubic,
                        start:
                            (selectedIndex + 0.5) *
                                tabsWidth /
                                destinations.length -
                            38,
                        bottom: 0,
                        child: IgnorePointer(
                          child: Container(
                            key: const Key('desktopTabIndicator'),
                            width: 76,
                            height: 3,
                            decoration: BoxDecoration(
                              color: style.desktopAccent,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopBrand extends StatelessWidget {
  const _DesktopBrand({required this.shield, required this.wordmark});

  final double shield;
  final double? wordmark;

  @override
  Widget build(BuildContext context) => Semantics(
    key: const Key('desktopBrand'),
    label: "Horse & Rider's Companion",
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image(
          key: wordmark == null
              ? const Key('desktopTopNavCompactLogo')
              : const Key('desktopTopNavLogo'),
          color: Colors.white,
          image: const AssetImage('assets/horse_logo.png'),
          width: shield,
          height: shield,
        ),
        if (wordmark case final width?) ...[
          const SizedBox(width: 8),
          Image(
            key: const Key('desktopTopNavWordmark'),
            color: Colors.white,
            fit: BoxFit.contain,
            image: const AssetImage('assets/horse_text.png'),
            width: width,
            height: width * 165 / 2240,
          ),
        ],
      ],
    ),
  );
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
    final labelColor = isSelected ? style.desktopAccent : style.unselectedColor;
    final iconBox = KeyedSubtree(
      key: widget.spec.tourKey,
      child: NavSvgIcon(
        isSelected ? widget.spec.selectedAsset : widget.spec.deselectedAsset,
        size: 25,
        color: labelColor,
      ),
    );
    final backgroundColor = _hovered
        ? Colors.black.withValues(alpha: 0.24)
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
            constraints: const BoxConstraints(
              minWidth: AppTokens.minTouchTarget,
              minHeight: AppTokens.desktopTabMinHeight,
            ),
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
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
                  iconBox,
                  const SizedBox(height: 3),
                  Text(
                    widget.spec.label,
                    textScaler: TextScaler.noScaling,
                    maxLines: 1,
                    style: labelStyle,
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
  const _ShellContentProxy({required this.childContent, required super.child});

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
