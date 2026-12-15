import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/app.dart';

class AppBarSearchButton extends StatelessWidget {
  const AppBarSearchButton({super.key, this.focusNode});

  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final searching = context.select((AppCubit cubit) => cubit.state.isSearch);
    const label = 'Search Resources';
    return Visibility(
      visible: !searching,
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
          icon: const Icon(Icons.search, semanticLabel: label),
          onPressed: context.read<AppCubit>().search,
        ),
      ),
    );
  }
}
