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
  const NavigationView({super.key, required this.child});

  final StatefulNavigationShell child;

  static const double mediumScreenWidth = 600;
  static const double largeScreenWidth = 1024;
  static const double desktopTopNavBreakpoint = 900;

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

  void _onDestinationSelected(int index) {
    if (index == widget.child.currentIndex) {
      GuestSpotlightTour.notifyNavBranchSelected(index);
      return;
    }
    // Trigger the branch slide immediately on tap. The BlocListener below still
    // handles programmatic index changes (e.g. deep links). Notify any active
    // spotlight tour after the branch frame mounts so target hooks are live
    // even with reduced motion (zero settle delay).
    widget.child.goBranch(index);
    context.read<AppCubit>().changeIndex(index);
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
    final isForRider = context.select((AppCubit c) => c.state.isForRider);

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
              widget.child.goBranch(newIndex);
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
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mq = MediaQuery.of(context);
          final safeHorizontal = mq.padding.left + mq.padding.right;
          final availableWidth = (constraints.maxWidth - safeHorizontal).clamp(
            0.0,
            double.infinity,
          );

          // Apply Matt's 1.5x ceiling on navigation labels at up to 2.0x
          // system text scaling so bar geometry remains clean without shrinking
          // labels.
          final bottomNavFontSize = mq.textScaler.scale(12).clamp(12.0, 18.0);
          final topNavFontSize = mq.textScaler.scale(14).clamp(14.0, 21.0);
          final theme = Theme.of(context);
          final labelStyle = theme.textTheme.labelLarge;
          final destinations = _buildDestinations(isForRider: isForRider);
          final topNavFit = _measureTopNavFit(
            availableWidth: availableWidth,
            topNavFontSize: topNavFontSize,
            fontFamily: labelStyle?.fontFamily,
            fontFamilyFallback: labelStyle?.fontFamilyFallback,
            textDirection: Directionality.of(context),
          );
          final useTopNav = topNavFit.fits;
          final chromeStyle = _resolveChromeStyle(
            theme,
            isOceanCoralDark: isOceanCoralDarkTheme(context),
          );

          return NavigationShellScope(
            usesTopNavigation: useTopNav,
            child: Column(
              children: [
                if (useTopNav)
                  DesktopTopNavigationBar(
                    key: const Key('desktopTopNavigationBar'),
                    selectedIndex: widget.child.currentIndex,
                    destinations: destinations,
                    onDestinationSelected: _onDestinationSelected,
                    compactBrand: topNavFit.compactBrand,
                    fontSize: topNavFontSize,
                    style: chromeStyle,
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
  const _TopNavFitResult({required this.fits, required this.compactBrand});

  final bool fits;
  final bool compactBrand;
}

/// Measures whether horizontal top navigation fits [availableWidth] using the
/// wider of `Profile`/`Horse`, the active capped [topNavFontSize], and bold
/// selected text metrics.
///
/// The decision intentionally ignores the current route, selected tab, account
/// state, and open search so navigation placement stays deterministic.
_TopNavFitResult _measureTopNavFit({
  required double availableWidth,
  required double topNavFontSize,
  required String? fontFamily,
  required List<String>? fontFamilyFallback,
  required TextDirection textDirection,
}) {
  if (availableWidth < NavigationView.desktopTopNavBreakpoint) {
    return const _TopNavFitResult(fits: false, compactBrand: false);
  }

  double measureLabel(String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontSize: topNavFontSize,
          fontWeight: FontWeight.w700,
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

  // 4 destinations: icon slot (34) + gap (6) + horizontal padding (16) +
  // subpixel slack (2) = 58 per item, plus 3 * 4px inter-item gaps.
  const double perItemChrome = 58;
  const double interItemGaps = 12;
  final buttonsWidth = labelsWidth + (4 * perItemChrome) + interItemGaps;

  const double barHorizontalPadding = 32; // 16 left + 16 right
  const double minBrandGap = 12;
  // assets/horse_text.png is 2240x165 -> ~325.8 logical px wide at height 24.
  const double fullWordmarkWidth = 326;
  // assets/horse_logo.png is 512x512 -> 32 logical px wide at height 32.
  const double compactShieldWidth = 34;

  final fullRequired =
      barHorizontalPadding + fullWordmarkWidth + minBrandGap + buttonsWidth;
  if (availableWidth >= fullRequired) {
    return const _TopNavFitResult(fits: true, compactBrand: false);
  }

  final compactRequired =
      barHorizontalPadding + compactShieldWidth + minBrandGap + buttonsWidth;
  if (availableWidth >= compactRequired) {
    return const _TopNavFitResult(fits: true, compactBrand: true);
  }

  return const _TopNavFitResult(fits: false, compactBrand: false);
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
    required this.compactBrand,
    required this.fontSize,
    required this.style,
  });

  final int selectedIndex;
  final List<NavDestinationSpec> destinations;
  final ValueChanged<int> onDestinationSelected;
  final bool compactBrand;
  final double fontSize;
  final NavChromeStyle style;

  @override
  Widget build(BuildContext context) {
    final borderSide = style.borderColor == null
        ? BorderSide.none
        : BorderSide(color: style.borderColor!);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: style.topBarGradient,
        color: style.topBarGradient == null ? style.backgroundColor : null,
        border: Border(bottom: borderSide),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          bottom: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Semantics(
                    label: "Horse & Rider's Companion",
                    child: ExcludeSemantics(
                      child: compactBrand
                          ? const Image(
                              key: Key('desktopTopNavCompactLogo'),
                              color: Colors.white,
                              fit: BoxFit.contain,
                              image: AssetImage('assets/horse_logo.png'),
                              height: 32,
                            )
                          : const Image(
                              key: Key('desktopTopNavWordmark'),
                              color: Colors.white,
                              fit: BoxFit.contain,
                              image: AssetImage('assets/horse_text.png'),
                              height: 24,
                            ),
                    ),
                  ),
                  const Spacer(),
                  FocusTraversalGroup(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < destinations.length; i++) ...[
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
        width: 34,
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

    final backgroundColor = _hovered && !isSelected
        ? Colors.white.withValues(alpha: 0.08)
        : isSelected
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.transparent;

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
          hoverColor: Colors.white.withValues(alpha: 0.08),
          focusColor: Colors.white.withValues(alpha: 0.14),
          splashColor: Colors.white.withValues(alpha: 0.12),
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                        style: TextStyle(
                          fontSize: widget.fontSize,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: labelColor,
                        ),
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
        selectedItemColor: style.isMainLight
            ? ClassicBlueGray.bottomNavSelectedLabel
            : theme.bottomNavigationBarTheme.selectedItemColor ?? Colors.white,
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
