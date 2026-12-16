import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';

/// Only a live in-app link has a caller. Shared URLs and restored browser
/// sessions must never retain another page's navigation stack or route extras.
class _SkillLinkCaller {
  const _SkillLinkCaller(this.restore);

  final VoidCallback restore;

  Object? toJson() => null;
}

class SkillTreePage extends StatelessWidget {
  const SkillTreePage({
    super.key,
    this.initialSkillId,
    this.initialLevel,
    this.initialStartDiscover = false,
    this.initialActivityId,
  });

  final String? initialSkillId;
  final DifficultyState? initialLevel;
  final bool initialStartDiscover;
  final String? initialActivityId;

  static const path = '/SkillTree';
  static const name = 'SkillTree';
  static const skillPathParam = 'skillId';
  static const activityQueryParam = 'activity';
  static const startQueryParam = 'start';
  static const startDiscoverValue = 'discover';
  static const legacySkillsListPath = 'Skills';
  static const legacySkillLevelPath = 'Skill::$skillPathParam';

  /// Opens a canonical Skill Tree skill (resolving legacy skill IDs) via
  /// [GoRouter] at `/SkillTree?skillId=<id>`.
  static void openSkill(
    GoRouter router,
    String id, {
    DifficultyState? level,
  }) {
    final caller = router.routerDelegate.currentConfiguration;
    // The top page may be a pushed Dictionary term above a Skill Tree URL.
    final fromAnotherPage =
        caller.isNotEmpty &&
        !caller.isError &&
        router.state.uri.path != path &&
        !router.state.uri.path.startsWith('$path/');
    router.goNamed(
      name,
      extra: fromAnotherPage
          ? _SkillLinkCaller(() => router.restore(caller))
          : null,
      queryParameters: {
        skillPathParam: id,
        if (level != null && level != DifficultyState.All) 'level': level.name,
      },
    );
  }

  /// Opens the Skill Tree filtered to a curated Explore by Activity lens.
  static void openActivity(GoRouter router, String activityId) {
    router.goNamed(
      name,
      queryParameters: {activityQueryParam: activityId},
    );
  }

  /// Opens the Skill Tree overview with the "Already experienced" discovery
  /// card selected via [GoRouter] at `/SkillTree?start=discover`.
  static void openDiscover(GoRouter router) {
    router.goNamed(
      name,
      queryParameters: const {startQueryParam: startDiscoverValue},
    );
  }

  @override
  Widget build(BuildContext context) {
    SkillTreeV2Repository? repository;
    try {
      repository = context.read<SkillTreeV2Repository?>();
    } on ProviderNotFoundException {
      repository = null;
    }
    final extra = initialSkillId != null && GoRouter.maybeOf(context) != null
        ? GoRouterState.of(context).extra
        : null;
    return SkillTreeV2View(
      key: const Key('skillTreeV2PageView'),
      repository: repository,
      initialSkillId: initialSkillId,
      initialLevel: initialLevel,
      onReturnToSkillCaller: extra is _SkillLinkCaller ? extra.restore : null,
      initialStartDiscover: initialStartDiscover,
      initialActivityId: initialActivityId,
    );
  }
}
