import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Quiet, content-colored local page toolbar used on wide screens when the
/// surrounding navigation shell renders the persistent top navigation bar.
///
/// Standalone pages outside `NavigationView` keep their own `ThemedAppBar`.
class ShellPageToolbar extends StatelessWidget {
  const ShellPageToolbar({
    super.key,
    this.leading,
    required this.middle,
    required this.trailing,
    this.pinnedTrailing,
    this.semanticHeading,
    this.backgroundColor,
    this.horizontalPadding = 24,
    this.maxContentWidth = 1120,
  });

  final Widget? leading;
  final Widget middle;
  final List<Widget> trailing;
  final Widget? pinnedTrailing;
  final String? semanticHeading;
  final Color? backgroundColor;
  final double horizontalPadding;
  final double maxContentWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor =
        backgroundColor ??
        (isDark ? const Color(0xFF0A1D23) : const Color(0xFFF3EFE4));
    final borderColor = isDark
        ? AppTokens.cardBorderDark
        : theme.colorScheme.outlineVariant;
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final wrapSortSecondRow =
            trailing.length > 1 &&
            ((textScale >= 1.65 && constraints.maxWidth < 1040) ||
                constraints.maxWidth < 680);

        final leadingSlot = leading == null
            ? null
            : ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(child: leading),
              );

        if (!wrapSortSecondRow) {
          return Row(
            children: [
              if (leadingSlot != null) ...[
                leadingSlot,
                const SizedBox(width: 8),
              ],
              Expanded(child: middle),
              const SizedBox(width: 12),
              for (var i = 0; i < trailing.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                trailing[i],
              ],
            ],
          );
        }

        final primaryAction = pinnedTrailing ?? trailing.last;
        final secondaryActions = pinnedTrailing == null
            ? trailing.sublist(0, trailing.length - 1)
            : trailing.where((w) => !identical(w, pinnedTrailing)).toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (leadingSlot != null) ...[
                  leadingSlot,
                  const SizedBox(width: 8),
                ],
                Expanded(child: middle),
                const SizedBox(width: 8),
                primaryAction,
              ],
            ),
            if (secondaryActions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: secondaryActions,
                ),
              ),
            ],
          ],
        );
      },
    );

    if (semanticHeading != null && semanticHeading!.isNotEmpty) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            label: semanticHeading,
            child: const SizedBox.shrink(),
          ),
          content,
        ],
      );
    }

    return IconTheme.merge(
      data: IconThemeData(color: AppTokens.primaryTextColor(context)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bgColor,
          border: Border(bottom: BorderSide(color: borderColor)),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContentWidth),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 10,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
