import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/resource_authoring_actions.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/quick_share_resource_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/resources_sort_dialog.dart';

class ResourcesOverflowMenu extends StatelessWidget {
  const ResourcesOverflowMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        final cubit = context.read<AppCubit>();
        final profile = state.usersProfile;
        return !state.isGuest && profile != null
            ? PopupMenuButton<String>(
                tooltip: 'Add, Edit or Sort Resources',
                itemBuilder: (context) => <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    value: 'Dictionary',
                    child: Text('Dictionary'),
                  ),
                  const PopupMenuItem<String>(value: 'Add', child: Text('Add')),
                  const PopupMenuItem<String>(
                    value: 'Edit',
                    child: Text('Edit'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'Sort',
                    child: Text('Sort'),
                  ),
                ],
                onSelected: (value) async {
                  switch (value) {
                    case 'Dictionary':
                      await context.push('/Dictionary');
                      break;
                    case 'Add':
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
                      break;
                    case 'Edit':
                      cubit.toggleIsEditState();
                      break;
                    case 'Sort':
                      await showAppGlassDialog<void>(
                        context: context,
                        builder: (context) => const ResourcesSortDialog(
                          key: Key('resources_sort_dialog'),
                        ),
                      );
                      break;
                  }
                },
              )
            : PopupMenuButton<String>(
                tooltip: 'Sort Resources',
                itemBuilder: (context) {
                  return <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'Dictionary',
                      child: Text('Dictionary'),
                    ),
                    const PopupMenuItem<String>(
                      value: 'Sort',
                      child: Text('Sort'),
                    ),
                  ];
                },
                onSelected: (value) {
                  if (value == 'Dictionary') {
                    context.push('/Dictionary');
                    return;
                  }
                  showAppGlassDialog<void>(
                    context: context,
                    builder: (context) => const ResourcesSortDialog(
                      key: Key('resources_sort_dialog'),
                    ),
                  );
                },
              );
      },
    );
  }
}
