import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/profile_search_button.dart';
import 'package:horseandriderscompanion/CommonWidgets/profile_skills.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/onboarding_prefs.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/profile_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Connections/connection_repository.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Widgets/primary_rider_view.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Widgets/requests_badge_button.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Widgets/rider_drawer.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Widgets/rider_list_of_profiles.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/Widgets/rider_profile_overflow_menu.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/profile_layout.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/profile_scaffold.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/profile_design_tokens.dart';
import 'package:horseandriderscompanion/Utilities/skill_level_audit.dart';

class RiderProfileView extends StatefulWidget {
  const RiderProfileView({required this.profile, super.key});

  final RiderProfile profile;

  static const double mediumBreakpoint = 600;
  static const double largeBreakpoint = ProfileLayout.largeBreakpoint;

  @override
  State<RiderProfileView> createState() => _RiderProfileViewState();
}

class _RiderProfileViewState extends State<RiderProfileView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _iconController;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final MenuController _overflowMenuController = MenuController();
  late final ProfileSpotlightHooks _tourHooks;
  bool _inviteDismissedInSession = false;

  @override
  void initState() {
    super.initState();
    _iconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _tourHooks = ProfileSpotlightHooks(
      openOverflowMenu: () {
        // A retained Rider page can outlive its desktop header while a
        // different profile is visible. Only open an attached tour menu.
        if (mounted &&
            ProfileSpotlightTour.riderSearchButtonKey.currentContext != null &&
            !_overflowMenuController.isOpen) {
          _overflowMenuController.open();
        }
      },
      closeOverflowMenu: () {
        if (mounted && _overflowMenuController.isOpen) {
          _overflowMenuController.close();
        }
      },
      openDrawer: () {
        if (mounted && !(_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
          _scaffoldKey.currentState?.openDrawer();
        }
      },
      closeDrawer: () {
        if (mounted && (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
          _scaffoldKey.currentState?.closeDrawer();
        }
      },
    );
  }

  @override
  void dispose() {
    if (identical(ProfileSpotlightTour.riderHooks, _tourHooks)) {
      ProfileSpotlightTour.riderHooks = null;
    }
    _iconController.dispose();
    super.dispose();
  }

  // drawer open/close are handled by Scaffold.onDrawerChanged now

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final connections = context.watch<ConnectionsCubit?>()?.state;
    final instructor = connections?.instructorFor(profile.email);
    return BlocConsumer<AppCubit, AppState>(
      // The shell stays clickable above the drawer. Don't restore its scrim
      // or its local Back history when the rider comes back to Profile.
      listenWhen: (previous, next) => previous.index == 0 && next.index != 0,
      listener: (_, _) => _scaffoldKey.currentState?.closeDrawer(),
      builder: (context, state) {
        final viewerEmail = state.usersProfile?.email;
        final isOwnProfile =
            !state.isGuest &&
            viewerEmail != null &&
            viewerEmail.toLowerCase() == profile.email.toLowerCase();
        final isCoachViewingStudent =
            !isOwnProfile &&
            !state.isGuest &&
            viewerEmail != null &&
            instructor != null &&
            instructor.coach == viewerEmail.toLowerCase();
        if (isOwnProfile) {
          ProfileSpotlightTour.riderHooks = _tourHooks;
        }
        final userKey = viewerEmail ?? state.user.id;
        String? routePath;
        try {
          routePath = GoRouterState.of(context).uri.path;
        } catch (_) {
          routePath = null;
        }
        final isRootProfileRoute =
            routePath == null || routePath == ProfilePage.path;
        final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
        final showInvitation =
            isOwnProfile &&
            !_inviteDismissedInSession &&
            isRootProfileRoute &&
            isCurrentRoute &&
            OnboardingPrefs.shouldShowProfileInvitation(
              profile: profile,
              userKey: userKey,
            );
        final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
        return ProfileScaffold(
          scaffoldKey: _scaffoldKey,
          profileId: profile.email,
          backgroundColor: isDarkTheme ? ProfileTokens.midnightBase : null,
          leading: isOwnProfile
              ? Builder(
                  builder: (context) => IconButton(
                    icon: AnimatedIcon(
                      icon: AnimatedIcons.menu_close,
                      progress: _iconController,
                    ),
                    key: const Key('HamburgerIcon'),
                    onPressed: () {
                      final scaffold = Scaffold.of(context);
                      // toggle drawer: if open, close it; otherwise open it
                      if (scaffold.isDrawerOpen) {
                        Navigator.pop(context);
                      } else {
                        scaffold.openDrawer();
                      }
                    },
                  ),
                )
              : null,
          title: isOwnProfile ? 'My profile' : 'Rider profile',
          actions: [
            ValueListenableBuilder<bool>(
              valueListenable: ProfileSpotlightTour.isTourActive,
              builder: (context, tourActive, child) => KeyedSubtree(
                key: (isOwnProfile && tourActive)
                    ? ProfileSpotlightTour.riderSearchButtonKey
                    : null,
                child: child!,
              ),
              child: const ProfileSearchButton(key: Key('RiderSearchButton')),
            ),
            if (isOwnProfile) const RequestsBadgeButton(),
            if (isOwnProfile)
              RiderProfileOverFlowMenu(
                key: const Key('RiderProfileOverFlowMenu'),
                menuController: _overflowMenuController,
              ),
          ],
          // synchronize icon animation with drawer open/close (including
          // user drag) via onDrawerChanged
          onDrawerChanged: (isOpen) {
            if (MediaQuery.disableAnimationsOf(context)) {
              _iconController.value = isOpen ? 1.0 : 0.0;
            } else if (isOpen) {
              _iconController.forward();
            } else {
              _iconController.reverse();
            }
          },
          drawer: isOwnProfile ? const UserProfileDrawer() : null,
          body: Builder(
            builder: (context) {
              final skills = ValueListenableBuilder<bool>(
                valueListenable: ProfileSpotlightTour.isTourActive,
                builder: (context, tourActive, child) => KeyedSubtree(
                  key: (isOwnProfile && tourActive)
                      ? ProfileSpotlightTour.riderSkillsSectionKey
                      : null,
                  child: child!,
                ),
                child: ProfileSurfaceCard(
                  key: const Key('riderSkills'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ProfileSectionHeader(
                        title: 'Skills',
                        actionLabel: isCoachViewingStudent
                            ? 'Open student Skill Tree'
                            : 'Explore Skill Tree',
                        showArrow: true,
                        onAction: () {
                          context.read<AppCubit>()
                            ..setSkillSubject(isForRider: true)
                            ..navigateToSkillsList();
                          context.goNamed(SkillTreePage.name);
                        },
                      ),
                      const SizedBox(height: 8),
                      _DeprecatedSkillsCleanupCard(profile: profile),
                      ProfileSkills(
                        skillLevels: profile.skillLevels,
                        subject: SkillSubject.rider,
                        profileDocId: profile.email,
                        key: const Key('ProfileSkills'),
                      ),
                    ],
                  ),
                ),
              );

              final invitationBanner = showInvitation
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _ProfileTourInvitationCard(
                        onStartTour: () {
                          unawaited(
                            OnboardingPrefs.setInviteState(
                              tour: OnboardingTourId.profile,
                              userKey: userKey,
                              state: OnboardingInviteState.accepted,
                            ),
                          );
                          setState(() => _inviteDismissedInSession = true);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            unawaited(ProfileSpotlightTour.start(context));
                          });
                        },
                        onDismiss: () {
                          unawaited(
                            OnboardingPrefs.setInviteState(
                              tour: OnboardingTourId.profile,
                              userKey: userKey,
                              state: OnboardingInviteState.deferred,
                            ),
                          );
                          setState(() => _inviteDismissedInSession = true);
                        },
                      ),
                    )
                  : const SizedBox.shrink();

              final content = LayoutBuilder(
                builder: (context, constraints) {
                  final isWide =
                      constraints.maxWidth >= RiderProfileView.largeBreakpoint;
                  if (isWide) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1320),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              invitationBanner,
                              Row(
                                key: const Key('riderProfileWide'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: PrimaryRiderView(
                                      profile: profile,
                                      key: const Key('ProfileView'),
                                      includeLists: false,
                                    ),
                                  ),
                                  const SizedBox(width: 24),
                                  Expanded(
                                    flex: 6,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        skills,
                                        const SizedBox(height: 16),
                                        RiderListOfProfiles(
                                          profile: profile,
                                          key: const Key('RiderListOfProfiles'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Column(
                      key: const Key('riderProfileCompact'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showInvitation)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                            child: invitationBanner,
                          ),
                        PrimaryRiderView(
                          profile: profile,
                          key: const Key('ProfileView'),
                          edgeToEdgeCover: true,
                        ),
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: skills,
                        ),
                      ],
                    ),
                  );
                },
              );

              return AppScaffoldBackdrop(child: content);
            },
          ),
        );
      },
    );
  }
}

class _ProfileTourInvitationCard extends StatelessWidget {
  const _ProfileTourInvitationCard({
    required this.onStartTour,
    required this.onDismiss,
  });

  final VoidCallback onStartTour;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppTokens.accentColor(context);

    return AppSurfaceCard(
      key: const Key('profileTourInvitationCard'),
      useDoubleGradient: true,
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppTokens.spaceSm,
        children: [
          Row(
            children: [
              Icon(Icons.explore_outlined, size: 20, color: accent),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: Text(
                  'Make the most of your profile',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppTokens.primaryTextColor(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Text(
            'Your profile brings your riding progress, horses, training '
            'records, and connections together. Want a quick guided tour?',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTokens.secondaryTextColor(context),
            ),
          ),
          Wrap(
            spacing: AppTokens.spaceSm,
            runSpacing: AppTokens.spaceSm,
            children: [
              FilledButton(
                key: const Key('profileTourInviteAccept'),
                onPressed: onStartTour,
                child: const Text('Show me around'),
              ),
              AppOutlinedButton(
                key: const Key('profileTourInviteDismiss'),
                label: 'Not now',
                onPressed: onDismiss,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeprecatedSkillsCleanupCard extends StatefulWidget {
  const _DeprecatedSkillsCleanupCard({required this.profile});

  final RiderProfile profile;

  @override
  State<_DeprecatedSkillsCleanupCard> createState() =>
      _DeprecatedSkillsCleanupCardState();
}

class _DeprecatedSkillsCleanupCardState
    extends State<_DeprecatedSkillsCleanupCard> {
  bool _busy = false;
  Future<List<CurriculumSkill>>? _skills;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppCubit>().state;
    final profile = state.usersProfile;
    final curriculum = context.read<SkillTreeV2Repository?>();
    if (!state.isSignedInUser ||
        state.isViewing ||
        profile == null ||
        profile.id != widget.profile.id ||
        profile.email.toLowerCase() != widget.profile.email.toLowerCase() ||
        profile.email.toLowerCase() != state.user.email.toLowerCase() ||
        curriculum == null) {
      return const SizedBox.shrink();
    }
    final audit = SkillLevelAudit.evaluate(
      profileSkillLevels: profile.skillLevels,
      allSkills: state.allSkills,
    );
    if (audit.deprecatedLevels.isEmpty) return const SizedBox.shrink();

    return FutureBuilder<List<CurriculumSkill>>(
      future: _skills ??= curriculum.fetchSkills(),
      builder: (context, snapshot) {
        final skills = snapshot.data;
        if (skills == null || skills.isEmpty) return const SizedBox.shrink();
        final protected = {
          for (final skill in skills) ...[skill.id, ...skill.legacyIds],
        };
        final levels = audit.deprecatedLevels
            .where((level) => !protected.contains(level.skillId))
            .toList();
        if (levels.isEmpty) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonal(
            key: const Key('reviewLegacySkillLevels'),
            onPressed: _busy
                ? null
                : () => _review(profile, levels, curriculum),
            child: Text(
              'Review ${levels.length} old skill '
              '${levels.length == 1 ? 'record' : 'records'}',
            ),
          ),
        );
      },
    );
  }

  Future<void> _review(
    RiderProfile profile,
    List<SkillLevel> levels,
    SkillTreeV2Repository curriculum,
  ) async {
    if (_busy) return;
    final cubit = context.read<AppCubit>();
    final uid = cubit.state.user.id;
    final messenger = ScaffoldMessenger.of(context);
    // SkillLevel is mutable. Freeze exactly what this rider reviews.
    final confirmed = [
      for (final level in levels) SkillLevel.fromMap(level.toMap()),
    ];
    final count =
        '${levels.length} old skill '
        '${levels.length == 1 ? 'record' : 'records'}';
    setState(() => _busy = true);
    try {
      final remove = await showAppGlassDialog<bool>(
        context: context,
        builder: (context) => AppGlassDialog(
          title: Text('Remove $count?'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              const Text(
                'These records no longer match a skill. Removing them leaves '
                'your Skill Tree 2.0 progress and verifications unchanged.',
              ),
              for (final level in confirmed) Text(_recordLabel(level)),
              const Text('You can’t undo this.'),
            ],
          ),
          actions: [
            AppOutlinedButton(
              label: 'Cancel',
              onPressed: () => Navigator.pop(context, false),
            ),
            AppDestructiveButton(
              label: 'Remove',
              key: const Key('confirmLegacySkillRemoval'),
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      );
      if (!mounted ||
          remove != true ||
          cubit.isClosed ||
          cubit.state.user.id != uid) {
        return;
      }
      String message;
      try {
        await cubit.removeDeprecatedSkillLevels(
          profile: profile,
          deprecatedLevels: confirmed,
          curriculum: curriculum,
        );
        message = 'Removed $count.';
      } on Object catch (error) {
        if (error is StateError) {
          message = 'Your profile or skills changed. Review the records again.';
          _skills = null;
        } else {
          message = 'Couldn’t remove the records. Please try again.';
        }
      }
      if (messenger.mounted && !cubit.isClosed && cubit.state.user.id == uid) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _recordLabel(SkillLevel level) {
    final status = switch (level.levelState) {
      LevelState.NO_PROGRESS => 'Not started',
      LevelState.LEARNING => 'Learning',
      LevelState.PROFICIENT => 'Proficient',
      LevelState.VERIFIED => 'Verified',
    };
    final name = level.skillName.trim();
    final verified = level.verified && level.levelState != LevelState.VERIFIED;
    return '${name.isEmpty ? 'Unnamed skill' : name} · $status'
        '${verified ? ' · Verified' : ''}\nID ${level.skillId}';
  }
}
