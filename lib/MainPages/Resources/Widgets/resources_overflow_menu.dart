import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Auth/auth_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/resource_authoring_actions.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/quick_share_resource_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_view.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Consolidated grouped overflow menu for the branded Resources AppBar.
///
/// Groups:
/// - Writing & sharing: Add resource / My Drafts (signed-in) or Sign in to
///   share (guest).
/// - Explore: Dictionary (until the shared navigation shell includes it).
class ResourcesOverflowMenu extends StatelessWidget {
  const ResourcesOverflowMenu({super.key});

  PopupMenuItem<String> _groupHeader(BuildContext context, String label) {
    return PopupMenuItem<String>(
      enabled: false,
      height: 28,
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          letterSpacing: 1,
          fontWeight: FontWeight.w700,
          color: AppTokens.secondaryTextColor(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        final profile = state.usersProfile;
        final isSignedIn = !state.isGuest && profile != null;

        return PopupMenuButton<String>(
          tooltip: 'Resources menu',
          icon: const Icon(Icons.more_vert_rounded),
          itemBuilder: (context) => <PopupMenuEntry<String>>[
            _groupHeader(context, 'Writing & sharing'),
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
            const PopupMenuDivider(),
            _groupHeader(context, 'Explore'),
            const PopupMenuItem<String>(
              key: Key('resourcesMenuDictionary'),
              value: 'Dictionary',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                leading: Icon(Icons.menu_book_rounded, size: 20),
                title: Text('Dictionary'),
              ),
            ),
            PopupMenuItem<String>(
              key: const Key('resourcesMenuToggleVersion'),
              value: 'ToggleVersion',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                leading: Icon(
                  ResourcesView.useClassicV1.value
                      ? Icons.auto_stories_outlined
                      : Icons.view_agenda_outlined,
                  size: 20,
                ),
                title: Text(
                  ResourcesView.useClassicV1.value
                      ? 'Switch to Open Journal (V2)'
                      : 'Switch to Classic (V1)',
                ),
              ),
            ),
          ],
          onSelected: (value) async {
            switch (value) {
              case 'ToggleVersion':
                ResourcesView.useClassicV1.value =
                    !ResourcesView.useClassicV1.value;
              case 'Dictionary':
                await context.push('/Dictionary');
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
