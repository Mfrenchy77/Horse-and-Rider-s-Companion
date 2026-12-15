import 'dart:math' as math;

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

class _SearchDropdownState {
  const _SearchDropdownState({
    required this.options,
    required this.highlightedIndex,
    required this.hasDeliberatelyHighlighted,
  });

  static const empty = _SearchDropdownState(
    options: <Resource>[],
    highlightedIndex: 0,
    hasDeliberatelyHighlighted: false,
  );

  final List<Resource> options;
  final int highlightedIndex;
  final bool hasDeliberatelyHighlighted;
}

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
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'resourcesSearchInput');
  final OverlayPortalController _overlayController = OverlayPortalController(
    debugLabel: 'resourcesSearchSuggestions',
  );
  final ScrollController _optionsScrollController = ScrollController();
  final ValueNotifier<_SearchDropdownState> _dropdownNotifier = ValueNotifier(
    _SearchDropdownState.empty,
  );
  final Map<int, GlobalKey> _optionKeys = <int, GlobalKey>{};

  bool _wasSearchOpen = false;
  bool _hasDeliberatelyHighlighted = false;
  int _highlightedIndex = 0;
  String? _highlightedResourceId;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<AppCubit>();
    final state = cubit.state;
    _wasSearchOpen = state.isSearch;
    if (state.resourceSearchQuery.isNotEmpty) {
      _textController.value = TextEditingValue(
        text: state.resourceSearchQuery,
        selection: TextSelection.collapsed(
          offset: state.resourceSearchQuery.length,
        ),
      );
    }
    _focusNode.addListener(_onFocusChanged);
    if (state.isSearch) {
      final initialMatches = _computeOrderedMatches(cubit);
      if (initialMatches.isNotEmpty) {
        _dropdownNotifier.value = _SearchDropdownState(
          options: initialMatches,
          highlightedIndex: 0,
          hasDeliberatelyHighlighted: false,
        );
      }
      _focusOnOpen();
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.canRequestFocus = false;
    _focusNode.dispose();
    _textController.dispose();
    _optionsScrollController.dispose();
    _dropdownNotifier.dispose();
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

  List<Resource> _computeOrderedMatches(AppCubit cubit, [String? rawQuery]) {
    final query = (rawQuery ?? _textController.text).trim();
    if (query.isEmpty) return const <Resource>[];
    final ordered = cubit.sortResources(cubit.state.resources);
    return cubit.filterResourcesByQuery(ordered, query);
  }

  void _focusOnOpen() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cubit = context.read<AppCubit>();
      if (!cubit.state.isSearch) return;
      _focusNode.requestFocus();
      final current = _textController.text;
      if (current.isNotEmpty) {
        _textController.selection = TextSelection.collapsed(
          offset: current.length,
        );
      }
      _refreshDropdown(cubit);
    });
  }

  void _onFocusChanged() {
    if (!mounted) return;
    _refreshDropdown(context.read<AppCubit>());
  }

  void _refreshDropdown(AppCubit cubit) {
    if (!mounted) return;
    final state = cubit.state;
    if (!state.isSearch || !_focusNode.hasFocus) {
      _dropdownNotifier.value = _SearchDropdownState.empty;
      _scheduleOverlaySync(shouldShow: false);
      return;
    }

    final matches = _computeOrderedMatches(cubit);
    if (matches.isEmpty) {
      _hasDeliberatelyHighlighted = false;
      _highlightedIndex = 0;
      _highlightedResourceId = null;
      _dropdownNotifier.value = _SearchDropdownState.empty;
      _scheduleOverlaySync(shouldShow: false);
      return;
    }

    if (_hasDeliberatelyHighlighted) {
      var nextIndex = _highlightedResourceId == null
          ? -1
          : matches.indexWhere((r) => r.id == _highlightedResourceId);
      if (nextIndex < 0) {
        nextIndex = _highlightedIndex.clamp(0, matches.length - 1);
      }
      _highlightedIndex = nextIndex;
      _highlightedResourceId = matches[nextIndex].id;
    } else {
      _highlightedIndex = 0;
      _highlightedResourceId = null;
    }

    _dropdownNotifier.value = _SearchDropdownState(
      options: matches,
      highlightedIndex: _highlightedIndex,
      hasDeliberatelyHighlighted: _hasDeliberatelyHighlighted,
    );
    _scheduleOverlaySync(shouldShow: true);
  }

  void _applyOverlaySync({required bool shouldShow}) {
    if (!mounted) return;
    final state = context.read<AppCubit>().state;
    final canShow =
        state.isSearch &&
        _focusNode.hasFocus &&
        _dropdownNotifier.value.options.isNotEmpty;
    if (shouldShow && canShow) {
      if (!_overlayController.isShowing) {
        _overlayController.show();
      }
    } else if (_overlayController.isShowing) {
      _overlayController.hide();
    }
  }

  void _scheduleOverlaySync({required bool shouldShow}) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase != SchedulerPhase.persistentCallbacks &&
        phase != SchedulerPhase.midFrameMicrotasks) {
      _applyOverlaySync(shouldShow: shouldShow);
      return;
    }
    if (_syncScheduled) return;
    _syncScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _applyOverlaySync(shouldShow: shouldShow);
    });
  }

  void _revealHighlightedOption({required bool movingDown}) {
    final targetIndex = _highlightedIndex;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasDeliberatelyHighlighted) return;
      final key = _optionKeys[targetIndex];
      final optionContext = key?.currentContext;
      if (optionContext == null || !optionContext.mounted) return;
      Scrollable.ensureVisible(
        optionContext,
        alignmentPolicy: movingDown
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final options = _dropdownNotifier.value.options;
    if (options.isEmpty) {
      if (key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.arrowUp ||
          key == LogicalKeyboardKey.pageDown ||
          key == LogicalKeyboardKey.pageUp) {
        _hasDeliberatelyHighlighted = false;
        _highlightedIndex = 0;
        _highlightedResourceId = null;
        return KeyEventResult.ignored;
      }
      return KeyEventResult.ignored;
    }

    final lastIndex = options.length - 1;
    var nextIndex = _highlightedIndex;
    var movingDown = true;

    if (key == LogicalKeyboardKey.arrowDown) {
      nextIndex = (_highlightedIndex + 1).clamp(0, lastIndex);
      movingDown = true;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      nextIndex = (_highlightedIndex - 1).clamp(0, lastIndex);
      movingDown = false;
    } else if (key == LogicalKeyboardKey.pageDown) {
      nextIndex = (_highlightedIndex + 5).clamp(0, lastIndex);
      movingDown = true;
    } else if (key == LogicalKeyboardKey.pageUp) {
      nextIndex = (_highlightedIndex - 5).clamp(0, lastIndex);
      movingDown = false;
    } else {
      return KeyEventResult.ignored;
    }

    _hasDeliberatelyHighlighted = true;
    _highlightedIndex = nextIndex;
    _highlightedResourceId = options[nextIndex].id;
    _dropdownNotifier.value = _SearchDropdownState(
      options: options,
      highlightedIndex: nextIndex,
      hasDeliberatelyHighlighted: true,
    );
    _revealHighlightedOption(movingDown: movingDown);
    return KeyEventResult.handled;
  }

  void _selectOption(AppCubit cubit, Resource option) {
    final currentMatches = _computeOrderedMatches(cubit);
    final validated = currentMatches
        .where((candidate) => candidate.id == option.id)
        .firstOrNull;
    if (validated == null) {
      _refreshDropdown(cubit);
      return;
    }

    _hasDeliberatelyHighlighted = false;
    _highlightedIndex = 0;
    _highlightedResourceId = null;
    if (_overlayController.isShowing) {
      _overlayController.hide();
    }
    final selectedTitle = validated.name ?? '';
    _textController.value = TextEditingValue(
      text: selectedTitle,
      selection: TextSelection.collapsed(offset: selectedTitle.length),
    );
    cubit
      ..resourceSearchQueryChanged(searchQuery: selectedTitle)
      ..closeResourceSearchInput();
    openResourceFromFeed(context, validated);
  }

  void _submitFreeText(AppCubit cubit, String query) {
    _hasDeliberatelyHighlighted = false;
    _highlightedIndex = 0;
    _highlightedResourceId = null;
    if (_overlayController.isShowing) {
      _overlayController.hide();
    }
    cubit
      ..resourceSearchQueryChanged(searchQuery: query)
      ..closeResourceSearchInput();
  }

  Widget _buildOptionsOverlay(
    BuildContext context,
    OverlayChildLayoutInfo layoutInfo,
  ) {
    if (layoutInfo.childPaintTransform.determinant() == 0.0) {
      return const SizedBox.shrink();
    }
    final fieldSize = layoutInfo.childSize;
    final invertTransform = layoutInfo.childPaintTransform.clone()..invert();
    final mediaQueryPadding = MediaQuery.paddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final overlayRect = mediaQueryPadding.deflateRect(
      viewInsets.deflateRect(Offset.zero & layoutInfo.overlaySize),
    );
    final overlayRectInField = MatrixUtils.transformRect(
      invertTransform,
      overlayRect,
    );
    final spaceBelow = overlayRectInField.bottom - fieldSize.height;
    final maxDropdownHeight = math.max(
      48,
      math.min(300, spaceBelow - 6),
    ).toDouble();
    final transform = layoutInfo.childPaintTransform.clone()
      ..translateByDouble(0, fieldSize.height + 6, 0, 1);

    return Transform(
      transform: transform,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: math.max(fieldSize.width, math.min(420, overlayRect.width)),
          child: TextFieldTapRegion(
            child: ExcludeFocus(
              child: ValueListenableBuilder<_SearchDropdownState>(
                valueListenable: _dropdownNotifier,
                builder: (context, dropdown, _) {
                  final optionList = dropdown.options;
                  if (optionList.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  final theme = Theme.of(context);
                  final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
                    color: AppTokens.secondaryTextColor(context),
                  );
                  final titleCounts = <String, int>{};
                  for (final item in optionList) {
                    final titleKey = (item.name ?? 'Untitled resource')
                        .trim()
                        .toLowerCase();
                    titleCounts[titleKey] = (titleCounts[titleKey] ?? 0) + 1;
                  }
                  final cubit = context.read<AppCubit>();

                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 420,
                          maxHeight: maxDropdownHeight,
                        ),
                        child: SingleChildScrollView(
                          controller: _optionsScrollController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var index = 0;
                                  index < optionList.length;
                                  index++) ...[
                                if (index > 0) const Divider(height: 1),
                                Builder(
                                  builder: (context) {
                                    final opt = optionList[index];
                                    final title =
                                        opt.name ?? 'Untitled resource';
                                    final isDuplicate =
                                        (titleCounts[title
                                                .trim()
                                                .toLowerCase()] ??
                                            0) >
                                        1;
                                    final isHighlighted =
                                        dropdown.hasDeliberatelyHighlighted &&
                                        dropdown.highlightedIndex == index;
                                    final subtitleParts = <String>[
                                      _typeLabel(opt.type),
                                      if (opt.sourceName != null &&
                                          opt.sourceName!.trim().isNotEmpty)
                                        opt.sourceName!.trim()
                                      else
                                        opt.publicContributorLabel,
                                    ];
                                    final itemKey = _optionKeys.putIfAbsent(
                                      index,
                                      GlobalKey.new,
                                    );

                                    return KeyedSubtree(
                                      key: itemKey,
                                      child: InkWell(
                                        key: Key(
                                          'resourceSearchOption_'
                                          '${opt.id ?? index}',
                                        ),
                                        onTap: () => _selectOption(cubit, opt),
                                        child: ColoredBox(
                                          color: isHighlighted
                                              ? theme.colorScheme.primary
                                                    .withValues(alpha: 0.12)
                                              : Colors.transparent,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 10,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  title,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                                if (isDuplicate)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 2,
                                                        ),
                                                    child: Text(
                                                      subtitleParts.join(' · '),
                                                      style: subtitleStyle,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AppCubit, AppState>(
      listenWhen: (previous, current) =>
          previous.resourceSearchQuery != current.resourceSearchQuery ||
          previous.resources != current.resources ||
          previous.resourcesSortStatus != current.resourcesSortStatus ||
          previous.usersProfile?.savedResourcesList !=
              current.usersProfile?.savedResourcesList ||
          previous.isSearch != current.isSearch,
      listener: (context, state) {
        final cubit = context.read<AppCubit>();
        if (state.resourceSearchQuery.isEmpty &&
            _textController.text.isNotEmpty) {
          _textController.clear();
          _hasDeliberatelyHighlighted = false;
          _highlightedIndex = 0;
          _highlightedResourceId = null;
        } else if (state.isSearch && !_wasSearchOpen) {
          if (_textController.text != state.resourceSearchQuery) {
            _textController.value = TextEditingValue(
              text: state.resourceSearchQuery,
              selection: TextSelection.collapsed(
                offset: state.resourceSearchQuery.length,
              ),
            );
          }
          _focusOnOpen();
        }
        _wasSearchOpen = state.isSearch;
        _refreshDropdown(cubit);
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
            _hasDeliberatelyHighlighted = false;
            _highlightedIndex = 0;
            _highlightedResourceId = null;
            _dropdownNotifier.value = _SearchDropdownState.empty;
            _scheduleOverlaySync(shouldShow: false);
            if (!widget.showWordmarkWhenClosed) return const SizedBox.shrink();
            return const AppTitle(key: Key('ResourcesTitle'));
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
                  borderRadius: const BorderRadius.all(Radius.circular(40)),
                  borderSide: BorderSide(color: chrome.focusBorder, width: 2),
                )
              : fieldTheme.inputDecorationTheme.focusedBorder;

          return OverlayPortal.overlayChildLayoutBuilder(
            controller: _overlayController,
            overlayChildBuilder: _buildOptionsOverlay,
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  _hasDeliberatelyHighlighted = false;
                  _highlightedIndex = 0;
                  _highlightedResourceId = null;
                  if (_overlayController.isShowing) {
                    _overlayController.hide();
                  }
                  _textController.clear();
                  cubit.clearResourceSearch();
                  widget.onEscapeClosed?.call();
                },
              },
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _handleKeyEvent,
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  autofocus: true,
                  style: chrome == null
                      ? null
                      : theme.textTheme.bodyMedium?.copyWith(
                          color: chrome.foreground,
                        ),
                  cursorColor: chrome?.focusBorder,
                  textInputAction: TextInputAction.search,
                  keyboardType: TextInputType.text,
                  onTap: () => _refreshDropdown(cubit),
                  onChanged: (q) {
                    _hasDeliberatelyHighlighted = false;
                    _highlightedIndex = 0;
                    _highlightedResourceId = null;
                    cubit.resourceSearchQueryChanged(searchQuery: q);
                    _refreshDropdown(cubit);
                  },
                  onSubmitted: (q) {
                    final options = _computeOrderedMatches(cubit, q);
                    if (_hasDeliberatelyHighlighted &&
                        options.isNotEmpty &&
                        _highlightedIndex >= 0 &&
                        _highlightedIndex < options.length) {
                      _selectOption(cubit, options[_highlightedIndex]);
                      return;
                    }
                    _submitFreeText(cubit, q);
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
                          onPressed: () {
                            final q = Uri.encodeQueryComponent(
                              _textController.text,
                            );
                            context.push('/Dictionary?q=$q');
                          },
                          icon: const Icon(Icons.menu_book_outlined),
                        ),
                        IconButton(
                          color: chrome?.foreground,
                          onPressed: () {
                            _hasDeliberatelyHighlighted = false;
                            _highlightedIndex = 0;
                            _highlightedResourceId = null;
                            _textController.clear();
                            cubit.clearResourceSearch();
                            _refreshDropdown(cubit);
                          },
                          icon: const Icon(Icons.clear),
                          tooltip: 'Clear',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
