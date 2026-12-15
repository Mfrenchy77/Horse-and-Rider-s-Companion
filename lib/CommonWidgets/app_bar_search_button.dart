import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/app.dart';

class AppBarSearchButton extends StatelessWidget {
  const AppBarSearchButton({super.key, this.focusNode});

  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      buildWhen: (previous, current) =>
          previous.isSearch != current.isSearch ||
          previous.pageStatus != current.pageStatus ||
          previous.skillTreeNavigation != current.skillTreeNavigation,
      builder: (context, state) {
        final cubit = context.read<AppCubit>();
        final label = _searchText(state);
        return Visibility(
          visible: !state.isSearch,
          child: Semantics(
            container: true,
            label: label,
            child: Tooltip(
              message: label,
              excludeFromSemantics: true,
              child: IconButton(
                focusNode: focusNode,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                icon: const Icon(Icons.search),
                onPressed: cubit.search,
              ),
            ),
          ),
        );
      },
    );
  }
}

String _searchText(AppState state) {
  return state.index == 2 ||
          state.pageStatus == AppPageStatus.resource ||
          state.pageStatus == AppPageStatus.resourceList
      ? 'Search Resources'
      : state.skillTreeNavigation == SkillTreeNavigation.SkillList
      ? 'Search Skills'
      : 'Search Resources';
}
