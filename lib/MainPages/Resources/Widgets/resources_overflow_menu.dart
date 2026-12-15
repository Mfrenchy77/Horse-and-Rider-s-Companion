import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/resource_authoring_actions.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/quick_share_resource_page.dart';

extension ResourceSortMenuLabel on ResourcesSortStatus {
  String get menuLabel => switch (this) {
    ResourcesSortStatus.oldest => 'Oldest',
    ResourcesSortStatus.mostRecommended => 'Most Recommended',
    ResourcesSortStatus.leastRecommended => 'Least Recommended',
    ResourcesSortStatus.recent => 'Most Recent',
    ResourcesSortStatus.saved => 'Saved',
  };
}

/// On desktop, group library controls separately from writing and sharing.
/// Phones have their own visible sort control.
class ResourcesOverflowMenu extends StatelessWidget {
  const ResourcesOverflowMenu({
    super.key,
    this.iconColor,
    this.includeSort = false,
  });

  final Color? iconColor;
  final bool includeSort;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        final profile = state.usersProfile;
        final isSignedIn = !state.isGuest && profile != null;

        final current = state.resourcesSortStatus;
        final hasFilter = includeSort && current != ResourcesSortStatus.recent;
        return PopupMenuButton<Object>(
          tooltip: includeSort
              ? 'Resources menu, sort and filter: ${current.menuLabel}'
              : 'Resources menu',
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            fixedSize: const Size(48, 48),
            foregroundColor: iconColor,
            hoverColor: iconColor == null
                ? null
                : Colors.black.withValues(alpha: 0.24),
            focusColor: iconColor == null
                ? null
                : Colors.black.withValues(alpha: 0.28),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          icon: Badge(
            isLabelVisible: hasFilter,
            backgroundColor: iconColor,
            child: Icon(Icons.more_vert_rounded, color: iconColor),
          ),
          itemBuilder: (context) => <PopupMenuEntry<Object>>[
            if (includeSort) ...[
              PopupMenuItem<Object>(
                enabled: false,
                height: 36,
                child: Text(
                  'Sort and filter',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              for (final status in const [
                ResourcesSortStatus.recent,
                ResourcesSortStatus.oldest,
                ResourcesSortStatus.mostRecommended,
                ResourcesSortStatus.leastRecommended,
                ResourcesSortStatus.saved,
              ])
                CheckedPopupMenuItem<Object>(
                  key: ValueKey('resourcesSort_${status.name}'),
                  value: status,
                  checked: status == current,
                  child: Text(status.menuLabel),
                ),
              const PopupMenuDivider(),
            ],
            if (isSignedIn) ...[
              const PopupMenuItem<String>(
                key: Key('resourcesMenuAddResource'),
                value: 'Add',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  leading: Icon(Icons.add_rounded, size: 20),
                  title: Text('Add resource'),
                ),
              ),
              const PopupMenuItem<String>(
                key: Key('resourcesMenuMyDrafts'),
                value: 'Drafts',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  leading: Icon(Icons.edit_note_rounded, size: 20),
                  title: Text('My Drafts'),
                  subtitle: Text('Private drafts & device recovery'),
                ),
              ),
            ] else
              const PopupMenuItem<String>(
                key: Key('resourcesMenuSignInToShare'),
                value: 'SignIn',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  leading: Icon(Icons.login_rounded, size: 20),
                  title: Text('Sign in to share'),
                ),
              ),
          ],
          onSelected: (value) async {
            switch (value) {
              case final ResourcesSortStatus status:
                context.read<AppCubit>().updateResourceSortStatus(status);
              case 'Drafts':
                await context.push('/Resources/Drafts');
              case 'SignIn':
                context.goNamed(
                  AuthPage.name,
                  queryParameters: {'mode': 'login'},
                );
              case 'Add':
                if (!isSignedIn) return;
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
                  profile: profile,
                  skillTreeV2Repository: v2Repo,
                );
            }
          },
        );
      },
    );
  }
}
