import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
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
  bool _hasDeliberatelyHighlighted = false;
  FocusNode? _activeFocusNode;
  TextEditingController? _activeTextController;

  @override
  void dispose() {
    _activeFocusNode?.canRequestFocus = false;
    _activeFocusNode = null;
    _activeTextController = null;
    super.dispose();
  }

  String _typeLabel(ResourceType? type) => switch (type) {
    ResourceType.article => 'Article',
    ResourceType.externalArticle => 'Web Article',
    ResourceType.pdf => 'PDF',
    ResourceType.video => 'Video',
    ResourceType.link => 'Website',
    ResourceType.other || null => 'Resource',
  };

  @override
  Widget build(BuildContext context) {
    return BlocListener<AppCubit, AppState>(
      listenWhen: (previous, current) =>
          previous.resourceSearchQuery != current.resourceSearchQuery,
      listener: (context, state) {
        final controller = _activeTextController;
        if (controller != null &&
            state.resourceSearchQuery.isEmpty &&
            controller.text.isNotEmpty) {
          controller.clear();
          _hasDeliberatelyHighlighted = false;
        }
      },
      child: BlocBuilder<AppCubit, AppState>(
        buildWhen: (previous, current) =>
            previous.isSearch != current.isSearch ||
            previous.resources != current.resources ||
            previous.resourcesSortStatus != current.resourcesSortStatus ||
            previous.usersProfile?.savedResourcesList !=
                current.usersProfile?.savedResourcesList,
        builder: (context, state) {
          final cubit = context.read<AppCubit>();

          if (!state.isSearch) {
            _didSeedAutocomplete = false;
            _hasDeliberatelyHighlighted = false;
            _activeFocusNode = null;
            _activeTextController = null;
            if (!widget.showWordmarkWhenClosed) return const SizedBox.shrink();
            return const AppTitle(key: Key('ResourcesTitle'));
          }

          return Autocomplete<Resource>(
            initialValue: TextEditingValue(
              text: state.resourceSearchQuery,
              selection: TextSelection.collapsed(
                offset: state.resourceSearchQuery.length,
              ),
            ),
            // Recalculate suggestions directly from the ordered, Saved-aware
            // live catalogue so stale lists, pasted queries, shortening, and
            // identical titles work reliably.
            optionsBuilder: (TextEditingValue text) {
              final query = text.text.trim();
              if (query.isEmpty) return const Iterable<Resource>.empty();
              final ordered = cubit.sortResources(cubit.state.resources);
              return cubit.filterResourcesByQuery(ordered, query);
            },
            displayStringForOption: (option) =>
                option.name ?? 'Untitled resource',
            onSelected: (option) {
              _hasDeliberatelyHighlighted = false;
              cubit
                ..resourceSearchQueryChanged(searchQuery: option.name ?? '')
                ..closeResourceSearchInput();
              openResourceFromFeed(context, option);
            },
            fieldViewBuilder:
                (context, textController, focusNode, onFieldSubmitted) {
                  _activeFocusNode = focusNode;
                  _activeTextController = textController;
                  if (!_didSeedAutocomplete) {
                    _didSeedAutocomplete = true;
                    SchedulerBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      focusNode.requestFocus();
                      final current = textController.text;
                      if (current.isNotEmpty) {
                        textController
                          ..selection = const TextSelection.collapsed(
                            offset: 0,
                          )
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
                        _hasDeliberatelyHighlighted = false;
                        textController.clear();
                        cubit.clearResourceSearch();
                        widget.onEscapeClosed?.call();
                      },
                    },
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: (_, event) {
                        if (event is KeyDownEvent &&
                            (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                                event.logicalKey ==
                                    LogicalKeyboardKey.arrowUp)) {
                          _hasDeliberatelyHighlighted = true;
                        }
                        return KeyEventResult.ignored;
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
                        onChanged: (q) {
                          _hasDeliberatelyHighlighted = false;
                          cubit.resourceSearchQueryChanged(searchQuery: q);
                        },
                        onSubmitted: (q) {
                          if (_hasDeliberatelyHighlighted) {
                            _hasDeliberatelyHighlighted = false;
                            onFieldSubmitted();
                            return;
                          }
                          cubit
                            ..resourceSearchQueryChanged(searchQuery: q)
                            ..closeResourceSearchInput();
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
                            borderRadius: BorderRadius.all(
                              Radius.circular(40),
                            ),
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
                              onPressed: () {
                                final q = Uri.encodeQueryComponent(
                                  textController.text,
                                );
                                context.push('/Dictionary?q=$q');
                              },
                                icon: const Icon(Icons.menu_book_outlined),
                              ),
                              IconButton(
                                color: chrome?.foreground,
                                onPressed: () {
                                  _hasDeliberatelyHighlighted = false;
                                  textController.clear();
                                  cubit.clearResourceSearch();
                                },
                                icon: const Icon(Icons.clear),
                                tooltip: 'Clear',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
            optionsViewBuilder: (context, onSelected, options) {
              final theme = Theme.of(context);
              final optionList = options.toList(growable: false);
              final titleCounts = <String, int>{};
              for (final item in optionList) {
                final titleKey = (item.name ?? 'Untitled resource')
                    .trim()
                    .toLowerCase();
                titleCounts[titleKey] = (titleCounts[titleKey] ?? 0) + 1;
              }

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
                      itemCount: optionList.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final opt = optionList[index];
                        final title = opt.name ?? 'Untitled resource';
                        final isDuplicate =
                            (titleCounts[title.trim().toLowerCase()] ?? 0) > 1;
                        final highlightedIndex =
                            AutocompleteHighlightedOption.of(context);
                        final isHighlighted =
                            _hasDeliberatelyHighlighted &&
                            highlightedIndex == index;
                        final subtitleParts = <String>[
                          _typeLabel(opt.type),
                          if (opt.sourceName != null &&
                              opt.sourceName!.trim().isNotEmpty)
                            opt.sourceName!.trim()
                          else
                            opt.publicContributorLabel,
                        ];

                        return InkWell(
                          key: Key('resourceSearchOption_${opt.id ?? index}'),
                          onTap: () => onSelected(opt),
                          child: ColoredBox(
                            color: isHighlighted
                                ? theme.colorScheme.primary.withValues(
                                    alpha: 0.12,
                                  )
                                : Colors.transparent,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                  if (isDuplicate)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        subtitleParts.join(' · '),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color:
                                                  AppTokens.secondaryTextColor(
                                                    context,
                                                  ),
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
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
      ),
    );
  }
}
