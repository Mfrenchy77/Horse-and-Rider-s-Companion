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
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Theme/classic_blue_gray.dart';
import 'package:horseandriderscompanion/Theme/ocean_coral.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Utilities/Constants/color_constants.dart';

/// App "chrome" (rail/bottom bar + banner) that wraps the StatefulNavigationShell.
/// The actual branch slide animation is provided by the shell's
/// navigatorContainerBuilder (see Routes).
class NavigationView extends StatefulWidget {
  const NavigationView({super.key, required this.child});

  final StatefulNavigationShell child;

  static const double mediumScreenWidth = 600;
  static const double largeScreenWidth = 1024;

  @override
  State<NavigationView> createState() => _NavigationViewState();
}

class _NavigationViewState extends State<NavigationView> {
  String? _promptedVerificationEmail;
  final bool _onboardingDialogOpen = false;
  late int _lastHandledHomeReturnNonce;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<AppCubit>();
    _lastHandledHomeReturnNonce = cubit.state.homeReturnNonce;
    _showEmailVerificationIfNeeded(cubit);
    _restorePendingInvitationIfReady(cubit);
  }

  @override
  void didUpdateWidget(covariant NavigationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.child.currentIndex;
    if (index != oldWidget.child.currentIndex) {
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
    }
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

    return BlocListener<AppCubit, AppState>(
      listenWhen: (previous, current) =>
          previous.index != current.index ||
          previous.homeReturnNonce != current.homeReturnNonce ||
          previous.status != current.status ||
          previous.isGuest != current.isGuest ||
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
        } else {
          // Switch shell branch when AppCubit index changes
          final newIndex = state.index;
          final currentIndex = widget.child.currentIndex;
          if (newIndex != currentIndex) {
            // If the router has already moved to the requested branch (deep
            // links, programmatic navigation), don't override the URL by
            // calling goBranch, which would jump to the branch's last known
            // location.
            //
            // If the router is still on the old branch (e.g. programmatic
            // switches that only update AppCubit state), goBranch now so the
            // slide starts immediately.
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
              widget.child.goBranch(newIndex);
            }
          }
        }

        // Manual onboarding presentation (guest vs signed-in)
        if (state.showOnboarding && !_onboardingDialogOpen) {
          //   _onboardingDialogOpen = true;
          //   SchedulerBinding.instance.addPostFrameCallback((_) async {
          //     if (!mounted) return;
          //     final dialogContext = context;
          //     if (state.status == AppStatus.authenticated) {
          //       final result = await showDialog<String?>(
          //         context: dialogContext,
          //         barrierDismissible: false,
          //         builder: (ctx) => UserOnboardingDialog(
          //           onSkip: cubit.completeOnboarding,
          //         ),
          //       );
          //       if (!dialogContext.mounted) return;
          //       cubit.completeOnboarding();
          //       if (result == 'finish') {
          //         if (!dialogContext.mounted) return;
          //         await showDialog<EditRiderProfileDialog>(
          //           context: dialogContext,
          //           builder: (ctx) => EditRiderProfileDialog(
          //             onProfileUpdated: () {},
          //             riderProfile: state.usersProfile,
          //             user: state.user,
          //           ),
          //         );
          //       }
          //     } else {
          //       await showDialog<void>(
          //         context: dialogContext,
          //         barrierDismissible: false,
          //         builder: (ctx) => GuestOnboardingDialog(
          //           onSkip: cubit.completeOnboarding,
          //         ),
          //       );
          //       if (!dialogContext.mounted) return;
          //       cubit.completeOnboarding();
          //     }
          //     if (!mounted) return;
          //     setState(() => _onboardingDialogOpen = false);
          //   });
          // } else if (!state.showOnboarding && _onboardingDialogOpen) {
          //   // Close dialog if onboarding flag turned off
          //   SchedulerBinding.instance.addPostFrameCallback((_) {
          //     if (Navigator.of(context).canPop()) {
          //       Navigator.of(context).pop();
          //     }
          //     if (mounted) setState(() => _onboardingDialogOpen = false);
          //   });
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
      },
      child: Builder(
        builder: (context) {
          final isForRider = context.select((AppCubit c) => c.state.isForRider);
          final screenWidth = MediaQuery.sizeOf(context).width;

          final isMedium = screenWidth >= NavigationView.mediumScreenWidth;
          final isLarge = screenWidth >= NavigationView.largeScreenWidth;
          // Flutter's BottomNavigationBar internally clamps labels to 1.0x
          // text scale; apply a deliberate 1.5x ceiling to font size directly
          // so accessibility text scaling actually grows nav labels up to 1.5x
          // without overflowing 390px phone widths.
          final navLabelFontSize = MediaQuery.textScalerOf(
            context,
          ).scale(12).clamp(12.0, 18.0);

          final theme = Theme.of(context);
          final isOceanCoralDark = isOceanCoralDarkTheme(context);
          final gradients = theme.extension<SurfaceGradients>();
          final railGradient = gradients?.rail;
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
          final Widget navigation = isMedium
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: railGradient,
                    border: isOceanCoralDark
                        ? const Border(
                            right: BorderSide(
                              color: ColorConst.dividerDarkBlueGrey,
                            ),
                          )
                        : null,
                  ),
                  child: NavigationRail(
                    selectedIndex: widget.child.currentIndex,
                    onDestinationSelected: (index) {
                      GuestSpotlightTour.notifyNavBranchSelected(index);
                      if (index == widget.child.currentIndex) return;
                      // Trigger the branch slide immediately on tap.
                      // The BlocListener below still handles programmatic
                      // index changes (e.g. deep links) with extra safety.
                      widget.child.goBranch(index);
                      context.read<AppCubit>().changeIndex(index);
                    },
                    extended: isLarge,
                    leading: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Image(
                        color: Colors.white,
                        fit: BoxFit.contain,
                        image: AssetImage('assets/horse_logo.png'),
                        height: 40,
                      ),
                    ),
                    destinations: _buildNavigationRailDestinations(
                      isForRider: isForRider,
                      selectedIndex: widget.child.currentIndex,
                    ),
                    backgroundColor: railGradient != null
                        ? Colors.transparent
                        : theme.appBarTheme.backgroundColor,
                  ),
                )
              : DecoratedBox(
                  decoration: isOceanCoralDark
                      ? const BoxDecoration(
                          color: ColorConst.mainPrimaryDark,
                          border: Border(
                            top: BorderSide(
                              color: ColorConst.dividerDarkBlueGrey,
                            ),
                          ),
                        )
                      : BoxDecoration(gradient: bottomNavGradient),
                  child: BottomNavigationBar(
                    type: BottomNavigationBarType.fixed,
                    showSelectedLabels: true,
                    showUnselectedLabels: true,
                    selectedFontSize: navLabelFontSize,
                    unselectedFontSize: navLabelFontSize,
                    selectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                    currentIndex: widget.child.currentIndex,
                    onTap: (index) {
                      GuestSpotlightTour.notifyNavBranchSelected(index);
                      if (index == widget.child.currentIndex) return;
                      widget.child.goBranch(index);
                      context.read<AppCubit>().changeIndex(index);
                    },
                    items: _buildBottomNavigationBarItems(
                      isForRider: isForRider,
                      selectedIndex: widget.child.currentIndex,
                      useLightSelectedPill: isMainLight,
                    ),
                    backgroundColor:
                        isOceanCoralDark || bottomNavGradient != null
                        ? Colors.transparent
                        : theme.appBarTheme.backgroundColor,
                    selectedItemColor: isMainLight
                        ? ClassicBlueGray.bottomNavSelectedLabel
                        : theme.bottomNavigationBarTheme.selectedItemColor ??
                              Colors.white,
                    unselectedItemColor: isOceanCoralDark
                        ? ColorConst.darkMuted
                        : isMainLight
                        ? ClassicBlueGray.bottomNavUnselected
                        : isSeasonalLight
                        ? Colors.white
                        : theme.bottomNavigationBarTheme.unselectedItemColor ??
                              Colors.grey,
                    elevation: 0,
                  ),
                );

          return Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    if (isMedium) navigation,
                    // This renders the active branch content; the sliding
                    // between branches is handled by the shell container.
                    Expanded(child: ClipRect(child: widget.child)),
                  ],
                ),
              ),
              if (!isMedium) navigation,
              const BannerAdView(key: Key('BannerAdView')),
            ],
          );
        },
      ),
    );
  }
}

List<NavigationRailDestination> _buildNavigationRailDestinations({
  required bool isForRider,
  required int selectedIndex,
}) => [
  NavigationRailDestination(
    icon: KeyedSubtree(
      key: selectedIndex != 0 ? GuestSpotlightTour.profileNavKey : null,
      child: isForRider
          ? const NavSvgIcon(NavIconAssets.riderDeselected)
          : const NavSvgIcon(NavIconAssets.horseDeselected),
    ),
    selectedIcon: KeyedSubtree(
      key: selectedIndex == 0 ? GuestSpotlightTour.profileNavKey : null,
      child: isForRider
          ? const NavSvgIcon(NavIconAssets.riderSelected)
          : const NavSvgIcon(NavIconAssets.horseSelected),
    ),
    label: Text(isForRider ? 'Profile' : 'Horse'),
  ),
  NavigationRailDestination(
    icon: KeyedSubtree(
      key: selectedIndex != 1 ? GuestSpotlightTour.skillTreeNavKey : null,
      child: isForRider
          ? const NavSvgIcon(NavIconAssets.riderSkillDeselected)
          : const NavSvgIcon(NavIconAssets.horseSkillDeselected),
    ),
    selectedIcon: KeyedSubtree(
      key: selectedIndex == 1 ? GuestSpotlightTour.skillTreeNavKey : null,
      child: isForRider
          ? const NavSvgIcon(NavIconAssets.riderSkillSelected)
          : const NavSvgIcon(NavIconAssets.horseSkillSelected),
    ),
    label: const Text('Skill Tree'),
  ),
  NavigationRailDestination(
    icon: KeyedSubtree(
      key: selectedIndex != 2 ? GuestSpotlightTour.resourcesNavKey : null,
      child: const NavSvgIcon(NavIconAssets.resourcesDeselected),
    ),
    selectedIcon: KeyedSubtree(
      key: selectedIndex == 2 ? GuestSpotlightTour.resourcesNavKey : null,
      child: const NavSvgIcon(NavIconAssets.resourcesSelected),
    ),
    label: const Text('Resources'),
  ),
  const NavigationRailDestination(
    icon: NavSvgIcon(NavIconAssets.dictionaryDeselected),
    selectedIcon: NavSvgIcon(NavIconAssets.dictionarySelected),
    label: Text('Dictionary'),
  ),
];

List<BottomNavigationBarItem> _buildBottomNavigationBarItems({
  required bool isForRider,
  required int selectedIndex,
  required bool useLightSelectedPill,
}) {
  Widget wrapSlot(Widget icon, {required bool active}) {
    if (!useLightSelectedPill) return icon;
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

  return [
    BottomNavigationBarItem(
      icon: KeyedSubtree(
        key: selectedIndex != 0 ? GuestSpotlightTour.profileNavKey : null,
        child: wrapSlot(
          isForRider
              ? const NavSvgIcon(NavIconAssets.riderDeselected)
              : const NavSvgIcon(NavIconAssets.horseDeselected),
          active: false,
        ),
      ),
      activeIcon: KeyedSubtree(
        key: selectedIndex == 0 ? GuestSpotlightTour.profileNavKey : null,
        child: wrapSlot(
          isForRider
              ? const NavSvgIcon(NavIconAssets.riderSelected)
              : const NavSvgIcon(NavIconAssets.horseSelected),
          active: true,
        ),
      ),
      label: isForRider ? 'Profile' : 'Horse',
    ),
    BottomNavigationBarItem(
      icon: KeyedSubtree(
        key: selectedIndex != 1 ? GuestSpotlightTour.skillTreeNavKey : null,
        child: wrapSlot(
          isForRider
              ? const NavSvgIcon(NavIconAssets.riderSkillDeselected)
              : const NavSvgIcon(NavIconAssets.horseSkillDeselected),
          active: false,
        ),
      ),
      activeIcon: KeyedSubtree(
        key: selectedIndex == 1 ? GuestSpotlightTour.skillTreeNavKey : null,
        child: wrapSlot(
          isForRider
              ? const NavSvgIcon(NavIconAssets.riderSkillSelected)
              : const NavSvgIcon(NavIconAssets.horseSkillSelected),
          active: true,
        ),
      ),
      label: 'Skill Tree',
    ),
    BottomNavigationBarItem(
      icon: KeyedSubtree(
        key: selectedIndex != 2 ? GuestSpotlightTour.resourcesNavKey : null,
        child: wrapSlot(
          const NavSvgIcon(NavIconAssets.resourcesDeselected),
          active: false,
        ),
      ),
      activeIcon: KeyedSubtree(
        key: selectedIndex == 2 ? GuestSpotlightTour.resourcesNavKey : null,
        child: wrapSlot(
          const NavSvgIcon(NavIconAssets.resourcesSelected),
          active: true,
        ),
      ),
      label: 'Resources',
    ),
    BottomNavigationBarItem(
      icon: wrapSlot(
        const NavSvgIcon(NavIconAssets.dictionaryDeselected),
        active: false,
      ),
      activeIcon: wrapSlot(
        const NavSvgIcon(NavIconAssets.dictionarySelected),
        active: true,
      ),
      label: 'Dictionary',
    ),
  ];
}
