import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourcesSearchTitle extends StatefulWidget {
  const ResourcesSearchTitle({
    super.key,
    this.showWordmarkWhenClosed = true,
    this.onEscapeClosed,
  });

  final bool showWordmarkWhenClosed;
  final VoidCallback? onEscapeClosed;

  @override
  State<ResourcesSearchTitle> createState() => _ResourcesSearchTitleState();
}

class _ResourcesSearchTitleState extends State<ResourcesSearchTitle> {
  bool _didSeedAutocomplete = false;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        final cubit = context.read<AppCubit>();

        if (!state.isSearch) {
          _didSeedAutocomplete = false;
          if (!widget.showWordmarkWhenClosed) return const SizedBox.shrink();
          return const AppTitle(key: Key('ResourcesTitle'));
        }

        // Use built-in Autocomplete so we can remove the 'searchfield' package.
        return Autocomplete<String>(
          initialValue: TextEditingValue(
            text: state.resourceSearchQuery,
            selection: TextSelection.collapsed(
              offset: state.resourceSearchQuery.length,
            ),
          ),
          // Filter suggestions based on current text.
          optionsBuilder: (TextEditingValue text) {
            final query = text.text.trim().toLowerCase();
            if (query.isEmpty) return const Iterable<String>.empty();
            final items = state.searchList
                .whereType<String>() // ignore any nulls from state
                .where((e) => e.toLowerCase().contains(query));
            return items;
          },
          // How to display each option as a string.
          displayStringForOption: (option) => option,

          // Shown when user taps a suggestion.
          onSelected: (value) {
            cubit
              ..resourceSearchQueryChanged(searchQuery: value)
              ..toggleSearch();
          },

          // Custom field so we can style cleanly inside both AppBar and
          // ShellPageToolbar.
          fieldViewBuilder:
              (context, textController, focusNode, onFieldSubmitted) {
                if (!_didSeedAutocomplete) {
                  _didSeedAutocomplete = true;
                  if (textController.text.isNotEmpty) {
                    SchedulerBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      focusNode.requestFocus();
                      final current = textController.text;
                      if (current.isNotEmpty) {
                        textController
                          ..selection = const TextSelection.collapsed(offset: 0)
                          ..selection = TextSelection.collapsed(
                            offset: current.length,
                          );
                      }
                    });
                  }
                }

                final theme = Theme.of(context);
                final isDark = theme.brightness == Brightness.dark;
                final fieldTheme = AppTokens.withSelectionFields(theme);
                final fillColor = isDark
                    ? AppTokens.midnightInputFill
                    : theme.colorScheme.surface;

                return CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    const SingleActivator(LogicalKeyboardKey.escape): () {
                      textController.clear();
                      cubit
                        ..resourceSearchQueryChanged(searchQuery: '')
                        ..toggleSearch();
                      widget.onEscapeClosed?.call();
                    },
                  },
                  child: TextField(
                    controller: textController,
                    focusNode: focusNode,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    keyboardType: TextInputType.text,
                    onChanged: (q) =>
                        cubit.resourceSearchQueryChanged(searchQuery: q),
                    onSubmitted: (q) {
                      cubit
                        ..resourceSearchQueryChanged(searchQuery: q)
                        ..toggleSearch();
                    },
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: fillColor,
                      hintText: 'Search Resources',
                      focusedBorder:
                          fieldTheme.inputDecorationTheme.focusedBorder,
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(40)),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Search Dictionary',
                            onPressed: () => context.push(
                              '/Dictionary?q=${Uri.encodeQueryComponent(textController.text)}',
                            ),
                            icon: const Icon(Icons.menu_book_outlined),
                          ),
                          IconButton(
                            onPressed: () {
                              textController.clear();
                              cubit
                                ..resourceSearchQueryChanged(searchQuery: '')
                                ..toggleSearch();
                            },
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear',
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },

          // Custom list to make suggestions look clean across desktop & mobile.
          optionsViewBuilder: (context, onSelected, options) {
            final theme = Theme.of(context);
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 420,
                    maxHeight: 300,
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final opt = options.elementAt(index);
                      return InkWell(
                        onTap: () => onSelected(opt),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Text(opt, style: theme.textTheme.bodyMedium),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
