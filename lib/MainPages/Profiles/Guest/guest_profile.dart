import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/CommonWidgets/profile_search_button.dart';
import 'package:horseandriderscompanion/CommonWidgets/shell_page_toolbar.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/EditProfileDialog/edit_rider_profile_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/ProfileSearchDialog/profile_search_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/horse_and_rider_icons.dart';

class GuestProfile extends StatefulWidget {
  const GuestProfile({super.key});

  @override
  State<GuestProfile> createState() => _GuestProfileState();
}

class _GuestProfileState extends State<GuestProfile> {
  final Object _headerSlotToken = Object();
  ShellTopBarController? _shellController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = NavigationShellScope.controllerOf(context);
    if (!identical(_shellController, nextController)) {
      _shellController?.unregisterHeaderSlot(_headerSlotToken);
      _shellController = nextController;
    }
  }

  @override
  void dispose() {
    _shellController?.unregisterHeaderSlot(_headerSlotToken);
    super.dispose();
  }

  void _openProfileSearch() {
    if (!mounted) return;
    showAppGlassDialog<void>(
      context: context,
      builder: (_) => ProfileSearchDialog(
        homeContext: context,
        key: const Key('ProfileSearchDialog'),
      ),
    );
  }

  void _startGuestTutorial() {
    if (!mounted) return;
    if (GuestSpotlightTour.skillTreeNavKey.currentContext != null) {
      GuestSpotlightTour.start(context);
    } else {
      context.read<AppCubit>().showOnboardingNow();
    }
  }

  double _measureLabelWidth(
    BuildContext context,
    String text,
    TextStyle? style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  void _syncDesktopHeaderSlot(BuildContext context, AppState state) {
    final controller = _shellController;
    if (controller == null) return;

    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final searchPillWidth =
        _measureLabelWidth(context, 'Search profiles', labelStyle) + 64;
    final tourPillWidth =
        _measureLabelWidth(context, 'Take a tour', labelStyle) + 64;
    final preferredWidth = searchPillWidth + 8 + tourPillWidth;
    const compactWidth = 48.0 + 8.0 + 48.0;

    controller.registerHeaderSlot(
      _headerSlotToken,
      ShellHeaderSlotConfig(
        preferredWidth: preferredWidth,
        compactWidth: compactWidth,
        semanticHeading: 'Home',
        revisionKey: (state.isGuest, state.user.isNotEmpty, textScale),
        builder: (headerContext, mode, colors) => LayoutBuilder(
          builder: (layoutContext, constraints) {
            final liveLabelStyle = Theme.of(
              layoutContext,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600);
            final livePreferredWidth =
                _measureLabelWidth(
                  layoutContext,
                  'Search profiles',
                  liveLabelStyle,
                ) +
                _measureLabelWidth(
                  layoutContext,
                  'Take a tour',
                  liveLabelStyle,
                ) +
                128 +
                8;
            final isCompact =
                mode != ShellHeaderLayoutMode.preferred ||
                constraints.maxWidth < livePreferredWidth;
            return ShellHeaderActionGroup(
              children: [
                ShellChromePillButton(
                  key: const Key('GuestSearchButton'),
                  colors: colors,
                  semanticLabel: 'Search For Horse/Rider Profiles',
                  tooltip: 'Search For Horse/Rider Profiles',
                  horizontalPadding: isCompact ? 10 : 12,
                  onPressed: _openProfileSearch,
                  child: isCompact
                      ? Icon(Icons.search, size: 20, color: colors.foreground)
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search, size: 18, color: colors.accent),
                            const SizedBox(width: 8),
                            Text(
                              'Search profiles',
                              maxLines: 1,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: colors.foreground,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ),
                ShellChromePillButton(
                  key: const Key('GuestTutorialButton'),
                  colors: colors,
                  semanticLabel: 'Tutorial',
                  tooltip: 'Tutorial',
                  horizontalPadding: isCompact ? 10 : 12,
                  onPressed: _startGuestTutorial,
                  child: isCompact
                      ? Icon(Icons.school, size: 20, color: colors.foreground)
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.school, size: 18, color: colors.accent),
                            const SizedBox(width: 8),
                            Text(
                              'Take a tour',
                              maxLines: 1,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: colors.foreground,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usesTopNavigation = NavigationShellScope.usesTopNavigationOf(
      context,
    );
    final state = context.watch<AppCubit>().state;
    _syncDesktopHeaderSlot(context, state);

    final needsProfile = !state.isGuest && state.user.isNotEmpty;
    final theme = Theme.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      appBar: usesTopNavigation
          ? null
          : ThemedAppBar(
              title: Semantics(
                label: "Horse & Rider's Companion",
                child: const AppTitle(key: Key('guestAppBarWordmark')),
              ),
              actions: [
                const ProfileSearchButton(key: Key('GuestSearchButton')),
                Semantics(
                  label: 'Tutorial',
                  child: IconButton(
                    key: const Key('GuestTutorialButton'),
                    tooltip: 'Tutorial',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.school),
                    onPressed: _startGuestTutorial,
                  ),
                ),
              ],
            ),
      body: SizedBox.expand(
        child: AppScaffoldBackdrop(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? AppTokens.spaceMd : AppTokens.spaceLg,
              vertical: AppTokens.spaceLg,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppTokens.spaceMd,
                  children: [
                    AppSurfaceCard(
                      key: const Key('guestWelcomeCard'),
                      useDoubleGradient: true,
                      padding: EdgeInsets.all(
                        isCompact ? AppTokens.spaceMd : AppTokens.spaceLg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            needsProfile
                                ? 'Set up your rider profile'
                                : 'Build practical skills with your horse.',
                            style: AppTokens.sectionTitleStyle(
                              context,
                            ).copyWith(fontSize: isCompact ? 22 : 26),
                          ),
                          const SizedBox(height: AppTokens.spaceSm + 2),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Text(
                              needsProfile
                                  ? 'Add your name and tell the community '
                                        'about yourself.'
                                  : 'A practical place to build real skills '
                                        'with your horse — in daily care, on '
                                        'the ground, in the saddle, or in '
                                        'harness. Explore freely, and create '
                                        'a free account whenever you want to '
                                        'save your progress and keep a '
                                        'logbook for your horses.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: AppTokens.secondaryTextColor(context),
                                height: 1.45,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTokens.spaceLg),
                          Wrap(
                            spacing: AppTokens.spaceSm + 4,
                            runSpacing: AppTokens.spaceSm,
                            children: [
                              if (needsProfile)
                                FilledButton(
                                  onPressed: () => showAppGlassDialog<void>(
                                    context: context,
                                    builder: (_) => EditRiderProfileDialog(
                                      user: state.user,
                                      riderProfile: null,
                                      onProfileUpdated: () {},
                                    ),
                                  ),
                                  child: const Text('Set up profile'),
                                )
                              else ...[
                                FilledButton(
                                  key: const Key('guestCreateAccount'),
                                  onPressed: () => context.goNamed(
                                    AuthPage.name,
                                    queryParameters: {'mode': 'register'},
                                  ),
                                  child: const Text('Create account'),
                                ),
                                OutlinedButton(
                                  key: const Key('guestSignIn'),
                                  onPressed: () => context.goNamed(
                                    AuthPage.name,
                                    queryParameters: {'mode': 'login'},
                                  ),
                                  child: const Text('Sign in'),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: AppTokens.spaceXs),
                      child: Text(
                        'Where would you like to start?',
                        style: AppTokens.sectionTitleStyle(
                          context,
                        ).copyWith(fontSize: isCompact ? 18 : 20),
                      ),
                    ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final router = GoRouter.maybeOf(context);
                        final basics = _StartCard(
                          key: const Key('guestStartBasicsCard'),
                          eyebrow: 'New to horses or brushing up',
                          icon: Icons.health_and_safety_outlined,
                          title: 'Start with the basics',
                          description:
                              'Begin with one practical skill — learn what '
                              'normal looks like for your horse, with practice '
                              'tips and guides attached.',
                          ctaLabel: 'Open first skill',
                          onTap: () {
                            if (router != null) {
                              SkillTreePage.openSkill(
                                router,
                                'rider.husbandry.health_monitoring',
                                level: DifficultyState.Introductory,
                              );
                            }
                          },
                        );
                        final skills = _StartCard(
                          key: const Key('guestExploreSkillTreeCard'),
                          eyebrow: 'Already ride, handle, or drive',
                          icon: HorseAndRiderIcons.horseSkillIcon,
                          title: 'Sharpen your horsemanship',
                          description:
                              'Explore Rider & Horse skills across care, '
                              'groundwork, riding, driving, and theory — or '
                              'get a fresh skill to work on.',
                          ctaLabel: 'Explore Skill Tree',
                          onTap: () {
                            if (router != null) {
                              SkillTreePage.openDiscover(router);
                            }
                          },
                        );
                        final dictionary = _StartCard(
                          key: const Key('guestExploreDictionary'),
                          eyebrow: 'Equestrian Dictionary',
                          icon: Icons.menu_book_outlined,
                          title: 'Look up a horse term',
                          description:
                              'Plain-language meanings for barn, lesson, and '
                              'training terms across English, Western, trail, '
                              'ranch, and driving.',
                          ctaLabel: 'Open Dictionary',
                          onTap: () => context.push('/Dictionary'),
                        );
                        final resources = _StartCard(
                          key: const Key('guestExploreResourcesCard'),
                          eyebrow: 'Resources',
                          icon: HorseAndRiderIcons.resourcesIcon,
                          title: 'Watch & read guides',
                          description:
                              'Browse curated videos, articles, and printable '
                              'guides linked directly to the skills they '
                              'support.',
                          ctaLabel: 'Browse Resources',
                          onTap: () => context.goNamed(ResourcesPage.name),
                        );
                        if (constraints.maxWidth >= 640) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: AppTokens.spaceMd,
                            children: [
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: AppTokens.spaceMd,
                                  children: [
                                    Expanded(child: basics),
                                    Expanded(child: skills),
                                  ],
                                ),
                              ),
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: AppTokens.spaceMd,
                                  children: [
                                    Expanded(child: dictionary),
                                    Expanded(child: resources),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppTokens.spaceMd,
                          children: [basics, skills, dictionary, resources],
                        );
                      },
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

class _StartCard extends StatelessWidget {
  const _StartCard({
    super.key,
    required this.eyebrow,
    required this.icon,
    required this.title,
    required this.description,
    required this.ctaLabel,
    required this.onTap,
  });

  final String eyebrow;
  final IconData icon;
  final String title;
  final String description;
  final String ctaLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppTokens.accentColor(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final radius = BorderRadius.circular(AppTokens.radiusLg);

    return AppSurfaceCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: radius,
        hoverColor: AppTokens.hoverOverlay(context),
        highlightColor: AppTokens.pressOverlay(context),
        focusColor: AppTokens.focusOverlay(context),
        splashColor: AppTokens.pressOverlay(context),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppTokens.spaceSm,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.spaceSm + 2,
                                vertical: AppTokens.spaceXs,
                              ),
                              child: Text(
                                eyebrow,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: secondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(AppTokens.spaceSm),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                        ),
                        child: Icon(icon, color: accent, size: 22),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.spaceMd),
                  Text(
                    title,
                    style: AppTokens.sectionTitleStyle(
                      context,
                    ).copyWith(fontSize: 20),
                  ),
                  const SizedBox(height: AppTokens.spaceSm),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: secondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: AppTokens.spaceMd),
                  Divider(
                    height: 1,
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                  const SizedBox(height: AppTokens.spaceSm + 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ctaLabel,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: accent,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
