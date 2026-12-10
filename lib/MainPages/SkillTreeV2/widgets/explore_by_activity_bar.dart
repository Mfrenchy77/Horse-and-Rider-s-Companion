import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Shared public "Explore by Activity" filter bar for Skill Tree V2 and the
/// Equestrian Dictionary. Requires zero profile reads.
class ExploreByActivityBar extends StatelessWidget {
  const ExploreByActivityBar({
    super.key,
    required this.activities,
    required this.selectedActivityId,
    required this.onSelectActivity,
    this.crossLinkLabel,
    this.onCrossLinkTap,
    this.keyPrefix = 'activityFilter',
  });

  final List<SportLensActivity> activities;
  final String? selectedActivityId;
  final ValueChanged<String?> onSelectActivity;
  final String? crossLinkLabel;
  final VoidCallback? onCrossLinkTap;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    if (activities.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final selected = activities
        .where((a) => a.id == selectedActivityId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppTokens.spaceXs,
      children: [
        Row(
          children: [
            Icon(
              Icons.explore_outlined,
              size: 16,
              color: AppTokens.accentColor(context),
            ),
            const SizedBox(width: 6),
            Text(
              'Explore by Activity',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTokens.secondaryTextColor(context),
              ),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: Key('${keyPrefix}_all'),
                  label: const Text('All Activities'),
                  selected: selectedActivityId == null,
                  onSelected: (_) => onSelectActivity(null),
                ),
              ),
              for (final activity in activities)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    key: Key('${keyPrefix}_${activity.id}'),
                    label: Text(activity.label),
                    selected: selectedActivityId == activity.id,
                    onSelected: (isSelected) =>
                        onSelectActivity(isSelected ? activity.id : null),
                  ),
                ),
            ],
          ),
        ),
        if (selected != null)
          Container(
            key: Key('${keyPrefix}_banner'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceSm,
              vertical: AppTokens.spaceXs,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.42 : 0.72,
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(
                color: AppTokens.accentColor(context).withValues(alpha: 0.28),
              ),
            ),
            child: Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Text(
                    '${selected.label}: ${selected.coverageNote}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTokens.secondaryTextColor(context),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (crossLinkLabel != null && onCrossLinkTap != null)
                      TextButton.icon(
                        key: Key('${keyPrefix}_crossLink'),
                        onPressed: onCrossLinkTap,
                        icon: const Icon(Icons.open_in_new, size: 15),
                        label: Text(crossLinkLabel!),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    TextButton(
                      key: Key('${keyPrefix}_clear'),
                      onPressed: () => onSelectActivity(null),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('All Activities'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
