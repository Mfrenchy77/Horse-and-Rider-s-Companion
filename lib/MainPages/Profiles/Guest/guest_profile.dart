import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/CommonWidgets/profile_search_button.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/EditProfileDialog/edit_rider_profile_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/horse_and_rider_icons.dart';

class GuestProfile extends StatelessWidget {
  const GuestProfile({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppCubit>().state;
    final needsProfile = !state.isGuest && state.user.isNotEmpty;
    final theme = Theme.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      appBar: ThemedAppBar(
        title: Semantics(
          label: "Horse & Rider's Companion",
          child: const AppTitle(key: Key('guestAppBarWordmark')),
        ),
        actions: [
          const ProfileSearchButton(key: Key('GuestSearchButton')),
          IconButton(
            key: const Key('GuestTutorialButton'),
            tooltip: 'Tutorial',
            icon: const Icon(Icons.school),
            onPressed: () {
              if (GuestSpotlightTour.skillTreeNavKey.currentContext != null) {
                GuestSpotlightTour.start(context);
              } else {
                context.read<AppCubit>().showOnboardingNow();
              }
            },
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
                      frameStyle: AppCardFrameStyle.fieldGuide,
                      frameLabel: 'HORSEMANSHIP COMPANION',
                      padding: EdgeInsets.all(
                        isCompact ? AppTokens.spaceMd : AppTokens.spaceLg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            needsProfile
                                ? 'Set up your rider profile'
                                : 'Welcome to Horse & Rider’s Companion.',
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
