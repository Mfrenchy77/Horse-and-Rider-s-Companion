import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/route_observer.dart';
import 'package:horseandriderscompanion/MainPages/About/about_page.dart';
import 'package:horseandriderscompanion/MainPages/Administration/administration_page.dart';
import 'package:horseandriderscompanion/MainPages/Auth/Widgets/email_verification_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Delete/delete_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_moderator_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Invitations/invite_page.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Privacy%20Policy/privacy_policy_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/viewing_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_drafts_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_editor_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/quick_share_resource_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_web_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_view.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

class Routes {
  GoRouter router({
    required SettingsController settingsContoller,
    required AppCubit appCubit,
  }) {
    // Keep browser URLs synchronized with context.push() navigation.
    GoRouter.optionURLReflectsImperativeAPIs = true;

    final routeNavigatorKey = GlobalKey<NavigatorState>();
    final profileNavigatorKey = GlobalKey<NavigatorState>();
    final skillTreeNavigatorKey = GlobalKey<NavigatorState>();
    final resourcesNavigatorKey = GlobalKey<NavigatorState>();
    final dictionaryNavigatorKey = GlobalKey<NavigatorState>();
    final shellNavigationEvents = ShellNavigationNotifier();
    final rootShellObserver = ShellNavigatorObserver(shellNavigationEvents);
    final profileShellObserver = ShellNavigatorObserver(shellNavigationEvents);
    final skillTreeShellObserver = ShellNavigatorObserver(
      shellNavigationEvents,
    );
    final resourcesShellObserver = ShellNavigatorObserver(
      shellNavigationEvents,
    );
    final dictionaryShellObserver = ShellNavigatorObserver(
      shellNavigationEvents,
    );

    // ── Observers (your existing behavior) ───────────────────────────────────
    final routeObserver = RouteObserverWithCallback(
      onPop: (route, previousRoute) {},
      onPush: (route, previousRoute) {
        if (previousRoute?.settings.name == AuthPage.name) {
          appCubit.setProfile();
        }
      },
    );

    final routeObserverProfile = RouteObserverWithCallback(
      onPop: (route, previousRoute) {
        if (route.settings.name == HorseProfilePage.name) {
          if (previousRoute?.settings.name == ViewingProfilePage.name) {
            appCubit
              ..resetFromHorseProfile()
              ..setViewingProfile()
              ..sortForHorse();
          } else if (previousRoute?.settings.name == ProfilePage.name) {
            appCubit
              ..resetFromHorseProfile()
              ..resetFromViewingProfile()
              ..sortForHorse();
          }
        } else if (route.settings.name == ViewingProfilePage.name) {
          if (previousRoute?.settings.name == HorseProfilePage.name) {
            appCubit
              ..resetFromViewingProfile()
              ..setHorseProfile()
              ..sortForHorse();
          } else if (previousRoute?.settings.name == ProfilePage.name) {
            appCubit
              ..resetFromViewingProfile()
              ..resetFromHorseProfile()
              ..sortForHorse();
          }
        }
      },
      onPush: (route, previousRoute) {
        if (route.settings.name == HorseProfilePage.name) {
          if (previousRoute?.settings.name == ProfilePage.name) {
            appCubit.resetFromViewingProfile();
          }
          appCubit
            ..setHorseProfile()
            ..sortForHorse();
        } else if (route.settings.name == ViewingProfilePage.name) {
          if (previousRoute?.settings.name == ProfilePage.name) {
            appCubit.resetFromHorseProfile();
          }
          appCubit
            ..setViewingProfile()
            ..sortForHorse();
        }
      },
    );

    final routeObserverSkillTree = RouteObserverWithCallback(
      onPush: (route, previousRoute) {
        if (route.settings.name == SkillTreePage.name) {
          appCubit.setSkillTree();
        }
      },
      onPop: (_, __) {},
    );

    final routeObserverResources = RouteObserverWithCallback(
      onPop: (route, previousRoute) {
        if ((route.settings.name == ResourceCommentPage.name ||
                route.settings.name == ArticleReaderPage.name) &&
            previousRoute?.settings.name == ResourcesPage.name) {
          appCubit.resetFromResource();
        }
        if (route.settings.name == ResourceWebPage.name &&
            previousRoute?.settings.name == ResourcesPage.name) {
          appCubit.resetFromResource();
        }
      },
      onPush: (route, previousRoute) {
        if (route.settings.name == ResourcesPage.name) {
          appCubit.setResourcesList();
        }
        if ((route.settings.name == ResourceCommentPage.name ||
                route.settings.name == ArticleReaderPage.name) ||
            route.settings.name == ResourceWebPage.name) {
          appCubit.setResource();
        }
      },
    );

    final routeObserverDictionary = RouteObserverWithCallback(
      onPush: (route, previousRoute) {
        if (route.settings.name == DictionaryPage.name) {
          appCubit.setDictionary();
        }
      },
      onPop: (_, __) {},
    );

    return GoRouter(
      observers: [routeObserver, rootShellObserver],
      navigatorKey: routeNavigatorKey,
      initialLocation: ProfilePage.path,
      routes: <RouteBase>[
        GoRoute(
          path: DictionaryModeratorPage.path,
          name: DictionaryModeratorPage.name,
          builder: (context, state) => const DictionaryModeratorPage(),
        ),
        GoRoute(
          path: DictionaryAdminPage.path,
          builder: (context, state) => const DictionaryAdminPage(),
        ),

        GoRoute(
          path: AuthPage.path,
          name: AuthPage.name,
          builder: (context, state) => const AuthPage(),
        ),
        GoRoute(
          path: PrivacyPolicyPage.rootPath,
          pageBuilder: (context, state) => AppGlassDialogPage<void>(
            key: state.pageKey,
            name: PrivacyPolicyPage.name,
            child: const PrivacyPolicyPage(),
          ),
        ),
        GoRoute(
          path: DeletePage.path,
          pageBuilder: (context, state) => AppGlassDialogPage<void>(
            key: state.pageKey,
            name: DeletePage.name,
            child: const DeletePage(),
          ),
        ),
        GoRoute(path: '/invite', redirect: (_, _) => ProfilePage.path),
        GoRoute(
          path: InvitePage.path,
          name: InvitePage.name,
          builder: (context, state) => InvitePage(
            token: state.pathParameters[InvitePage.tokenParam] ?? '',
          ),
        ),

        // ── MAIN SHELL: app chrome + animated branch container ───────────────
        StatefulShellRoute(
          // Your chrome (rail/bottom bar + content)
          builder:
              (
                BuildContext context,
                GoRouterState state,
                StatefulNavigationShell navigationShell,
              ) {
                return NavigationView(
                  rootNavigatorKey: routeNavigatorKey,
                  rootObserver: rootShellObserver,
                  branchNavigatorKeys: [
                    profileNavigatorKey,
                    skillTreeNavigatorKey,
                    resourcesNavigatorKey,
                    dictionaryNavigatorKey,
                  ],
                  branchObservers: [
                    profileShellObserver,
                    skillTreeShellObserver,
                    resourcesShellObserver,
                    dictionaryShellObserver,
                  ],
                  navigationEvents: shellNavigationEvents,
                  child: navigationShell,
                );
              },

          // Our container that slides branch Navigators left/right
          navigatorContainerBuilder:
              (
                BuildContext context,
                StatefulNavigationShell navigationShell,
                List<Widget> children,
              ) {
                return BranchSlideContainer(
                  navigationShell: navigationShell,
                  children: children,
                );
              },

          branches: [
            // ── Branch 0: Profile ────────────────────────────────────────────
            StatefulShellBranch(
              observers: [routeObserverProfile, profileShellObserver],
              navigatorKey: profileNavigatorKey,
              routes: <RouteBase>[
                GoRoute(
                  path: ProfilePage.path,
                  name: ProfilePage.name,
                  builder: (context, state) => const ProfilePage(),
                  routes: [
                    GoRoute(
                      name: SettingsView.name,
                      path: SettingsView.routeName,
                      builder: (context, state) =>
                          SettingsView(controller: settingsContoller),
                    ),
                    GoRoute(
                      path: 'Messages',
                      redirect: (_, _) => ProfilePage.path,
                      routes: [
                        GoRoute(
                          path: 'Message/:messageId',
                          redirect: (_, _) => ProfilePage.path,
                        ),
                      ],
                    ),
                    GoRoute(
                      path: HorseProfilePage.path,
                      name: HorseProfilePage.name,
                      builder: (context, state) => HorseProfilePage(
                        horseId:
                            state.pathParameters[HorseProfilePage.pathParams]!,
                      ),
                    ),
                    GoRoute(
                      path: ViewingProfilePage.path,
                      name: ViewingProfilePage.name,
                      builder: (context, state) => ViewingProfilePage(
                        id: state
                            .pathParameters[ViewingProfilePage.pathParams]!,
                      ),
                    ),
                    GoRoute(
                      name: PrivacyPolicyPage.name,
                      path: PrivacyPolicyPage.path,
                      pageBuilder: (context, state) => AppGlassDialogPage<void>(
                        key: state.pageKey,
                        name: state.name,
                        child: const PrivacyPolicyPage(),
                      ),
                    ),
                    GoRoute(
                      name: AboutPage.name,
                      path: AboutPage.routeName,
                      pageBuilder: (context, state) => AppGlassDialogPage<void>(
                        key: state.pageKey,
                        name: state.name,
                        child: const AboutPage(),
                      ),
                    ),
                    GoRoute(
                      name: EmailVerificationDialog.name,
                      path: EmailVerificationDialog.path,
                      pageBuilder: (context, state) => AppGlassDialogPage<void>(
                        key: state.pageKey,
                        name: state.name,
                        child: EmailVerificationDialog(
                          email:
                              state.pathParameters[EmailVerificationDialog
                                  .pathParms]!,
                        ),
                      ),
                    ),
                    GoRoute(
                      name: DeletePage.name,
                      path: DeletePage.path,
                      pageBuilder: (context, state) => AppGlassDialogPage<void>(
                        key: state.pageKey,
                        name: state.name,
                        child: const DeletePage(),
                      ),
                    ),
                    GoRoute(
                      name: AdministrationPage.name,
                      path: AdministrationPage.path,
                      redirect: (context, state) =>
                          appCubit.state.canAccessAdministration
                          ? null
                          : ProfilePage.path,
                      builder: (context, state) => const AdministrationPage(),
                    ),
                  ],
                ),
              ],
            ),

            // ── Branch 1: Skill Tree ─────────────────────────────────────
            StatefulShellBranch(
              observers: [routeObserverSkillTree, skillTreeShellObserver],
              navigatorKey: skillTreeNavigatorKey,
              routes: <RouteBase>[
                GoRoute(
                  path: SkillTreePage.path,
                  name: SkillTreePage.name,
                  builder: (context, state) {
                    final skillId =
                        state.uri.queryParameters[SkillTreePage.skillPathParam];
                    final levelParam = state.uri.queryParameters['level'];
                    final level = levelParam == null
                        ? null
                        : DifficultyState.values
                              .where((l) => l.name == levelParam)
                              .firstOrNull;
                    final startDiscover =
                        state.uri.queryParameters[SkillTreePage
                            .startQueryParam] ==
                        SkillTreePage.startDiscoverValue;
                    final activityId = state
                        .uri
                        .queryParameters[SkillTreePage.activityQueryParam];
                    return SkillTreePage(
                      initialSkillId: skillId,
                      initialLevel: level,
                      initialStartDiscover: startDiscover,
                      initialActivityId: activityId,
                    );
                  },
                  routes: [
                    // Legacy deep-link compatibility redirects to canonical /SkillTree
                    GoRoute(
                      path: SkillTreePage.legacySkillsListPath,
                      redirect: (_, state) {
                        final id =
                            state.pathParameters[SkillTreePage.skillPathParam];
                        if (id != null && id.isNotEmpty) {
                          return null;
                        }
                        if (state.uri.path.contains(
                          '/${SkillTreePage.legacySkillsListPath}/Skill:',
                        )) {
                          return null;
                        }
                        return SkillTreePage.path;
                      },
                      routes: [
                        GoRoute(
                          path: SkillTreePage.legacySkillLevelPath,
                          redirect: (_, state) {
                            final id = state
                                .pathParameters[SkillTreePage.skillPathParam];
                            if (id == null || id.isEmpty) {
                              return SkillTreePage.path;
                            }
                            return Uri(
                              path: SkillTreePage.path,
                              queryParameters: {
                                SkillTreePage.skillPathParam: id,
                              },
                            ).toString();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),

            // ── Branch 2: Resources (NOW with sliding to comments/web) ───────
            StatefulShellBranch(
              observers: [routeObserverResources, resourcesShellObserver],
              navigatorKey: resourcesNavigatorKey,
              routes: <RouteBase>[
                GoRoute(
                  path: ResourcesPage.path,
                  name: ResourcesPage.name,
                  builder: (context, state) => const ResourcesPage(),
                  routes: <RouteBase>[
                    GoRoute(
                      path: 'Write',
                      parentNavigatorKey: routeNavigatorKey,
                      onExit: ArticleEditorPage.handleRouteExit,
                      builder: (context, state) => ArticleEditorPage(
                        resourceId: state.uri.queryParameters['resourceId'],
                      ),
                    ),
                    GoRoute(
                      path: 'Write/:draftId',
                      parentNavigatorKey: routeNavigatorKey,
                      onExit: ArticleEditorPage.handleRouteExit,
                      builder: (context, state) => ArticleEditorPage(
                        draftId: state.pathParameters['draftId'],
                        autoRestoreRecovery:
                            state.uri.queryParameters['recovered'] == '1',
                      ),
                    ),
                    GoRoute(
                      path: 'Drafts',
                      builder: (context, state) => const ArticleDraftsPage(),
                    ),
                    GoRoute(
                      path: 'Article/:resourceId',
                      name: ArticleReaderPage.name,
                      pageBuilder: (context, state) => _resourceCommentPage(
                        key: state.pageKey,
                        name: state.name,
                        child: ArticleReaderPage(
                          id: state.pathParameters['resourceId']!,
                        ),
                      ),
                    ),
                    // Resource → Comment (slide)
                    GoRoute(
                      name: ResourceCommentPage.name,
                      path: ResourceCommentPage.path,
                      pageBuilder: (context, state) {
                        final id = state
                            .pathParameters[ResourceCommentPage.pathParams]!;
                        return _resourceCommentPage(
                          key: state.pageKey,
                          name: state.name,
                          child: ResourceCommentPage(
                            key: ValueKey(id),
                            id: id,
                            focusCommentId:
                                state.uri.queryParameters['commentId'],
                            focusComments:
                                state.uri.queryParameters['focus'] ==
                                'comments',
                          ),
                        );
                      },
                    ),
                    // Resource → Web (slide)
                    GoRoute(
                      name: ResourceWebPage.name,
                      path: ResourceWebPage.path,
                      pageBuilder: (context, state) {
                        return _horizontalSlidePage(
                          key: state.pageKey,
                          name: state.name,
                          child: ResourceWebPage.fromState(state),
                        );
                      },
                    ),
                    // Resource → Web Share Target / Deep-Link Share
                    GoRoute(
                      name: QuickShareRoutePage.name,
                      path: QuickShareRoutePage.path,
                      pageBuilder: (context, state) {
                        final prefill = extractSharedResourcePrefill(
                          state.uri.queryParameters,
                        );
                        return _horizontalSlidePage(
                          key: state.pageKey,
                          name: state.name,
                          child: QuickShareRoutePage(prefill: prefill),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),

            // ── Branch 3: Dictionary ─────────────────────────────────────────
            StatefulShellBranch(
              observers: [routeObserverDictionary, dictionaryShellObserver],
              navigatorKey: dictionaryNavigatorKey,
              routes: <RouteBase>[
                GoRoute(
                  path: DictionaryPage.path,
                  name: DictionaryPage.name,
                  builder: (context, state) => DictionaryPage(
                    initialQuery: state.uri.queryParameters['q'] ?? '',
                    initialActivityId: state.uri.queryParameters['activity'],
                  ),
                  routes: [
                    GoRoute(
                      path: ':termSlug',
                      builder: (context, state) => DictionaryPage(
                        slug: state.pathParameters['termSlug'],
                        initialActivityId:
                            state.uri.queryParameters['activity'],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // Shared left/right slide for in-branch pushes/pops.
  static CustomTransitionPage<dynamic> _horizontalSlidePage({
    required LocalKey key,
    required Widget child,
    String? name,
  }) {
    return CustomTransitionPage<dynamic>(
      key: key,
      name: name,
      child: child,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final inTween = Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeInOut));
        final outTween = Tween<Offset>(
          begin: Offset.zero,
          end: const Offset(-1, 0),
        ).chain(CurveTween(curve: Curves.easeInOut));
        return SlideTransition(
          position: animation.drive(inTween),
          child: SlideTransition(
            position: secondaryAnimation.drive(outTween),
            child: child,
          ),
        );
      },
    );
  }

  /// The resource summary is the only moving element on this transition.
  /// Keeping the page itself stationary prevents a second lateral motion from
  /// being combined with the Hero's move between the list card and header.
  static CustomTransitionPage<dynamic> _resourceCommentPage({
    required LocalKey key,
    required Widget child,
    String? name,
  }) {
    return CustomTransitionPage<dynamic>(
      key: key,
      name: name,
      child: child,
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    );
  }
}

/// Holds & animates all branch Navigators. Used by navigatorContainerBuilder.
/// Keeps state per branch; only current +
///  outgoing branch are visible during slide.
/// Also clips so the animating page never draws over the navigation rail.
class BranchSlideContainer extends StatefulWidget {
  const BranchSlideContainer({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  @override
  State<BranchSlideContainer> createState() => _BranchSlideContainerState();
}

class _BranchSlideContainerState extends State<BranchSlideContainer> {
  late int _currentIndex;
  final Set<int> _temporarilyVisible = <int>{};
  Timer? _cleanupTimer;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.navigationShell.currentIndex;
    _temporarilyVisible.add(_currentIndex);
  }

  @override
  void dispose() {
    _cleanupTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BranchSlideContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newIndex = widget.navigationShell.currentIndex;
    if (newIndex != _currentIndex) {
      _cleanupTimer?.cancel();
      final prev = _currentIndex;
      _currentIndex = newIndex;
      if (MediaQuery.disableAnimationsOf(context)) {
        _temporarilyVisible
          ..clear()
          ..add(newIndex);
        setState(() {});
        return;
      }
      _temporarilyVisible
        ..add(prev)
        ..add(newIndex);

      _cleanupTimer = Timer(const Duration(milliseconds: 250), () {
        if (!mounted) return;
        setState(
          () => _temporarilyVisible.removeWhere((i) => i != _currentIndex),
        );
      });
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final curr = _currentIndex;
    final duration = AppTokens.motionDuration(
      context,
      const Duration(milliseconds: 240),
    );

    // Clip so slides never cover the navigation shell on larger screens.
    return ClipRect(
      child: Stack(
        children: widget.children.asMap().entries.map((entry) {
          final index = entry.key;
          final navigator = entry.value;
          final isActive = index == curr;

          final targetOffset = isActive
              ? Offset.zero
              : (index < curr ? const Offset(-1, 0) : const Offset(1, 0));

          final show = isActive || _temporarilyVisible.contains(index);

          return AnimatedSlide(
            offset: targetOffset,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: isActive ? 1.0 : 0.88,
              duration: duration,
              curve: Curves.easeOutCubic,
              child: Offstage(
                offstage: !show,
                child: ExcludeFocus(
                  excluding: !isActive,
                  child: ExcludeSemantics(
                    excluding: !isActive,
                    child: IgnorePointer(
                      ignoring: !isActive,
                      child: TickerMode(
                        enabled: isActive,
                        child: NavigationBranchScope(
                          branchIndex: index,
                          child: navigator,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
