import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/CommonWidgets/nav_svg_icon.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/skill_tree_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/classic_blue_gray.dart';

/// Minimal top context header for Skill Tree 2.0:
/// - Subject & profile label (`Rider Skills` / `Horse Skills`) + `My Skills`
/// - Read-only Horse browsing notice (`Back to Rider skills`)
/// - Dismissible active Activity filter pill (only when selected)
class SkillTreeV2Header extends StatelessWidget {
  const SkillTreeV2Header({
    super.key,
    required this.state,
    required this.hasHorseProfile,
    required this.profileLabel,
    required this.onSelectRealm,
    required this.onSelectViewMode,
    required this.onSearchChanged,
    this.showCategoryNavigation = true,
    this.showSubjectHeader = true,
    this.onClearRealm,
    this.onSelectActivity,
    this.isBrowsingHorseSkills = false,
    this.onReturnToRiderSkills,
  });

  final SkillTreeV2State state;
  final bool hasHorseProfile;
  final String? profileLabel;
  final ValueChanged<SkillCategory> onSelectRealm;
  final ValueChanged<SkillTreeV2ViewMode> onSelectViewMode;
  final ValueChanged<String> onSearchChanged;
  final bool showCategoryNavigation;
  final bool showSubjectHeader;
  final VoidCallback? onClearRealm;
  final ValueChanged<String?>? onSelectActivity;
  final bool isBrowsingHorseSkills;
  final VoidCallback? onReturnToRiderSkills;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isRider = state.subject == SkillSubject.rider;
    final isBrowseMode = state.viewMode == SkillTreeV2ViewMode.browse;
    final baseSubjectTitle = isRider ? 'Rider Skills' : 'Horse Skills';
    final contextTitle = profileLabel != null && profileLabel!.trim().isNotEmpty
        ? '$baseSubjectTitle · ${profileLabel!.trim()}'
        : baseSubjectTitle;
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
    final subtleBorder = isDark
        ? theme.colorScheme.outline.withValues(alpha: 0.4)
        : ClassicBlueGray.outline;

    final selectedActivity = state.selectedActivity;
    final showActivityPill =
        selectedActivity != null &&
        isBrowseMode &&
        state.browseStep != SkillTreeV2BrowseStep.skill &&
        state.searchQuery.isEmpty;

    if (!showSubjectHeader && !isBrowsingHorseSkills && !showActivityPill) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppTokens.spaceXs,
      children: [
        if (isBrowsingHorseSkills)
          Container(
            key: const Key('skillTreeV2HorseBrowseNotice'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceSm,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.35,
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.4),
              ),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceXs,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Browsing Horse Skills',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      "You're browsing the Horse skill tree from a Rider "
                      "profile. Open a horse's profile to record progress or "
                      'log practice.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                if (onReturnToRiderSkills != null)
                  TextButton.icon(
                    key: const Key('skillTreeV2ReturnToRiderSkills'),
                    onPressed: onReturnToRiderSkills,
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Back to Rider skills'),
                  ),
              ],
            ),
          ),
        if (showSubjectHeader)
          ValueListenableBuilder<bool>(
            valueListenable: SkillTreeSpotlightTour.isTourActive,
            builder: (context, tourActive, child) => KeyedSubtree(
              key: tourActive && !SkillTreeMotionScope.isSnapshotOf(context)
                  ? SkillTreeSpotlightTour.subjectKey
                  : null,
              child: child!,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final secondary = AppTokens.secondaryTextColor(context);
                final title = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NavSvgIcon(
                      isRider
                          ? NavIconAssets.riderSelected
                          : NavIconAssets.horseSelected,
                      size: 16,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            contextTitle,
                            key: const Key('skillTreeV2ContextTitle'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 13.5,
                              color: secondary,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.1,
                            ),
                          ),
                          if (!isRider &&
                              !hasHorseProfile &&
                              !isBrowsingHorseSkills)
                            Text(
                              'No horse profile selected · Browse freely',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 13,
                                color: secondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );

                final modeAction = KeyedSubtree(
                  key: const Key('skillTreeV2ViewModeSelector'),
                  child: isBrowseMode
                      ? OutlinedButton.icon(
                          key: const Key('skillTreeV2MySkillsButton'),
                          onPressed: () =>
                              onSelectViewMode(SkillTreeV2ViewMode.summary),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark
                                ? const Color(0xFFF3F6F7)
                                : ClassicBlueGray.ink,
                            side: BorderSide(color: subtleBorder),
                            minimumSize: const Size(44, 34),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            visualDensity: VisualDensity.compact,
                            textStyle: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                          icon: Icon(
                            Icons.checklist_rounded,
                            size: 15,
                            color: accent,
                          ),
                          label: const Text('My Skills'),
                        )
                      : _ModeSwitchSegmentedButton(
                          viewMode: state.viewMode,
                          onSelectViewMode: onSelectViewMode,
                        ),
                );

                final largeScale =
                    MediaQuery.textScalerOf(context).scale(14) > 19.5;
                if (constraints.maxWidth < 300 ||
                    (!isBrowseMode && constraints.maxWidth < 520) ||
                    largeScale) {
                  return Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppTokens.spaceSm,
                    runSpacing: AppTokens.spaceXs,
                    children: [title, modeAction],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: AppTokens.spaceSm),
                    modeAction,
                  ],
                );
              },
            ),
          ),
        if (showActivityPill)
          _ActiveActivityPill(
            activity: selectedActivity,
            matchCount: state.activitySkills.length,
            onClear: onSelectActivity == null
                ? null
                : () => onSelectActivity!(null),
          ),
      ],
    );
  }
}

class _ModeSwitchSegmentedButton extends StatelessWidget {
  const _ModeSwitchSegmentedButton({
    required this.viewMode,
    required this.onSelectViewMode,
  });

  final SkillTreeV2ViewMode viewMode;
  final ValueChanged<SkillTreeV2ViewMode> onSelectViewMode;

  @override
  Widget build(BuildContext context) => SegmentedButton<SkillTreeV2ViewMode>(
    segments: const [
      ButtonSegment<SkillTreeV2ViewMode>(
        value: SkillTreeV2ViewMode.browse,
        icon: Icon(Icons.explore_outlined, size: 16),
        label: Text('Explore Skills'),
      ),
      ButtonSegment<SkillTreeV2ViewMode>(
        value: SkillTreeV2ViewMode.summary,
        icon: Icon(Icons.checklist_rounded, size: 16),
        label: Text('My Skills'),
      ),
    ],
    selected: {
      if (viewMode == SkillTreeV2ViewMode.matrix)
        SkillTreeV2ViewMode.summary
      else
        viewMode,
    },
    onSelectionChanged: (selection) => onSelectViewMode(selection.first),
  );
}

class _ActiveActivityPill extends StatelessWidget {
  const _ActiveActivityPill({
    required this.activity,
    required this.matchCount,
    this.onClear,
  });

  final SportLensActivity activity;
  final int matchCount;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
    final matchLabel = matchCount == 1
        ? '$matchCount matching skill'
        : '$matchCount matching skills';

    return Wrap(
      key: const Key('skillTreeV2ActiveActivityPill'),
      spacing: AppTokens.spaceSm,
      runSpacing: AppTokens.spaceXs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InputChip(
          key: const Key('skillTreeV2ClearActivityButton'),
          selected: true,
          selectedColor: accent.withValues(alpha: 0.16),
          label: Text('${activity.label} · $matchLabel'),
          deleteIcon: const Icon(Icons.close, size: 16),
          deleteButtonTooltipMessage: 'Clear activity filter',
          onPressed: onClear,
          onDeleted: onClear,
        ),
        TextButton.icon(
          key: const Key('skillTreeV2ActivityDictionaryLink'),
          onPressed: () => context.push('/Dictionary?activity=${activity.id}'),
          icon: const Icon(Icons.menu_book_outlined, size: 16),
          label: const Text('Related terms'),
        ),
      ],
    );
  }
}

/// Compact AppBar search field shared across the phone and desktop headers.
class SkillTreeAppBarSearchField extends StatefulWidget {
  const SkillTreeAppBarSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClose,
    this.foregroundColor = Colors.white,
    this.mutedForegroundColor,
    this.fillColor,
    this.borderColor,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;
  final Color foregroundColor;
  final Color? mutedForegroundColor;
  final Color? fillColor;
  final Color? borderColor;
  final bool autofocus;

  @override
  State<SkillTreeAppBarSearchField> createState() =>
      _SkillTreeAppBarSearchFieldState();
}

class _SkillTreeAppBarSearchFieldState
    extends State<SkillTreeAppBarSearchField> {
  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.focusNode.canRequestFocus) {
          widget.focusNode.requestFocus();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted =
        widget.mutedForegroundColor ??
        widget.foregroundColor.withValues(alpha: 0.72);
    final fill = widget.fillColor ?? Colors.white.withValues(alpha: 0.14);
    final border = widget.borderColor ?? Colors.white.withValues(alpha: 0.28);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: TextField(
        key: const Key('skillTreeV2SearchField'),
        controller: widget.controller,
        focusNode: widget.focusNode,
        textInputAction: TextInputAction.search,
        style: TextStyle(color: widget.foregroundColor),
        cursorColor: widget.foregroundColor,
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: fill,
          hintText: 'Search skills or aliases',
          hintStyle: TextStyle(color: muted),
          prefixIcon: Icon(Icons.search, size: 18, color: muted),
          suffixIcon: IconButton(
            key: const Key('skillTreeV2ClearSearchButton'),
            tooltip: 'Close search',
            icon: Icon(Icons.close, size: 18, color: widget.foregroundColor),
            onPressed: widget.onClose,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: widget.foregroundColor, width: 1.4),
          ),
        ),
      ),
    );
  }
}
