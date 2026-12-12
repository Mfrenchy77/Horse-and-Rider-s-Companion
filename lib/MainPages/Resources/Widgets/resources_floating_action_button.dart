import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/resource_authoring_actions.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/quick_share_resource_page.dart';

class ResourcesFloatingActionButton extends StatelessWidget {
  const ResourcesFloatingActionButton({super.key});

  static const double _extendedBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= _extendedBreakpoint;
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        if (state.isGuest) {
          void onSignIn() => context.goNamed(
            AuthPage.name,
            queryParameters: {'mode': 'login'},
          );
          if (!isWide) {
            return FloatingActionButton(
              key: const Key('signInToShareResource'),
              tooltip: 'Sign in to share',
              onPressed: onSignIn,
              child: const Icon(Icons.login),
            );
          }
          return FloatingActionButton.extended(
            key: const Key('signInToShareResource'),
            icon: const Icon(Icons.login),
            label: const Text('Sign in to share'),
            onPressed: onSignIn,
          );
        }
        final user = state.usersProfile;
        if (user == null) return const SizedBox.shrink();

        Future<void> onAdd() async {
          final action = await chooseResourceAction(context);
          if (!context.mounted || action == null) return;
          if (action == 'write') {
            await context.push('/Resources/Write');
            return;
          }
          if (action == 'drafts') {
            await context.push('/Resources/Drafts');
            return;
          }
          SkillTreeV2Repository? v2Repo;
          try {
            v2Repo = context.read<SkillTreeV2Repository?>();
          } on ProviderNotFoundException {
            v2Repo = null;
          }
          await QuickShareResourcePage.open(
            context,
            skills: state.allSkills,
            profile: user,
            skillTreeV2Repository: v2Repo,
          );
        }

        if (!isWide) {
          return FloatingActionButton(
            key: const Key('addResourceButton'),
            tooltip: 'Add resource',
            onPressed: onAdd,
            child: const Icon(Icons.add),
          );
        }

        return FloatingActionButton.extended(
          key: const Key('addResourceButton'),
          icon: const Icon(Icons.add),
          label: const Text('Add resource'),
          tooltip: 'Write an article, share a link, or upload a PDF',
          onPressed: onAdd,
        );
      },
    );
  }
}
