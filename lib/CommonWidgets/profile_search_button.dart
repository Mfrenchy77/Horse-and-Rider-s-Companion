import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Dialogs/ProfileSearchDialog/profile_search_dialog.dart';

/// {@template profile_search_button}
/// ProfileSearchButton widget displays the search button
/// {@endtemplate}
///
class ProfileSearchButton extends StatelessWidget {
  /// {@macro profile_search_button}
  /// Displays the search button for searching Rider/Horse profiles
  /// {@macro key}
  const ProfileSearchButton({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        return Semantics(
          container: true,
          label: 'Search profiles',
          child: Tooltip(
            message: 'Search profiles',
            excludeFromSemantics: true,
            child: IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              onPressed: () {
                showAppGlassDialog<void>(
                  context: context,
                  builder: (dialogContext) => ProfileSearchDialog(
                    homeContext: context,
                    key: const Key('ProfileSearchDialog'),
                  ),
                );
              },
              icon: const Icon(Icons.search),
            ),
          ),
        );
      },
    );
  }
}
