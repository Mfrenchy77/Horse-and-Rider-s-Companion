import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourcesSearchTitle extends StatefulWidget {
  const ResourcesSearchTitle({
    super.key,
    this.showWordmarkWhenClosed = true,
    this.onEscapeClosed,
    this.chromeColors,
  });

  final bool showWordmarkWhenClosed;
  final VoidCallback? onEscapeClosed;
  final ShellHeaderChromeColors? chromeColors;

  @override
  State<ResourcesSearchTitle> createState() => _ResourcesSearchTitleState();
}

class _ResourcesSearchTitleState extends State<ResourcesSearchTitle> {
  bool _didSeedAutocomplete = false;
  FocusNode? _activeFocusNode;

  @override
  void deactivate() {
    _activeFocusNode?.canRequestFocus = false;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _activeFocusNode?.canRequestFocus = true;
  }

  @override
  void dispose() {
    _activeFocusNode = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      builder: (context, state) {
        final cubit = context.read<AppCubit>();

        if (!state.isSearch) {
          _didSeedAutocomplete = false;
          _activeFocusNode = null;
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
                _activeFocusNode = focusNode;
                if (!_didSeedAutocomplete) {
                  _didSeedAutocomplete = true;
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

                final theme = Theme.of(context);
                final isDark = theme.brightness == Brightness.dark;
                final fieldTheme = AppTokens.withSelectionFields(theme);
                final chrome = widget.chromeColors;
                final fillColor = chrome?.inputFill ??
                    (isDark
                        ? AppTokens.midnightInputFill
                        : theme.colorScheme.surface);
                final borderSide = BorderSide(
                  color: chrome?.inputBorder ?? Colors.transparent,
                );
                final focusedBorder = chrome != null
                    ? OutlineInputBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(40),
                        ),
                        borderSide: BorderSide(
                          color: chrome.focusBorder,
                          width: 2,
                        ),
                      )
                    : fieldTheme.inputDecorationTheme.focusedBorder;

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
                    style: chrome == null
                        ? null
                        : theme.textTheme.bodyMedium?.copyWith(
                            color: chrome.foreground,
                          ),
                    cursorColor: chrome?.focusBorder,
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
                      hintStyle: chrome == null
                          ? null
                          : TextStyle(color: chrome.mutedForeground),
                      enabledBorder: chrome == null
                          ? null
                          : OutlineInputBorder(
                              borderRadius: const BorderRadius.all(
                                Radius.circular(40),
                              ),
                              borderSide: borderSide,
                            ),
                      focusedBorder: focusedBorder,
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
                            color: chrome?.foreground,
                            onPressed: () => context.push(
                              '/Dictionary?q=${Uri.encodeQueryComponent(textController.text)}',
                            ),
                            icon: const Icon(Icons.menu_book_outlined),
                          ),
                          IconButton(
                            color: chrome?.foreground,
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
