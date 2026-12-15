import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Translucent pill button rendered on top of dark chrome surfaces inside the
/// unified desktop header with >= 48px height and high-contrast colors.
class ShellChromePillButton extends StatefulWidget {
  const ShellChromePillButton({
    super.key,
    required this.colors,
    required this.onPressed,
    required this.semanticLabel,
    required this.child,
    this.focusNode,
    this.tooltip,
    this.minWidth = AppTokens.minTouchTarget,
    this.horizontalPadding = 12,
    this.borderRadius = AppTokens.radiusMd,
  });

  final ShellHeaderChromeColors colors;
  final VoidCallback onPressed;
  final String semanticLabel;
  final Widget child;
  final FocusNode? focusNode;
  final String? tooltip;
  final double minWidth;
  final double horizontalPadding;
  final double borderRadius;

  @override
  State<ShellChromePillButton> createState() => _ShellChromePillButtonState();
}

class _ShellChromePillButtonState extends State<ShellChromePillButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);
    final fillColor = _hovered
        ? widget.colors.hoverFill
        : widget.colors.pillFill;

    final interactiveButton = Material(
      type: MaterialType.transparency,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: InkWell(
          focusNode: widget.focusNode,
          onTap: widget.onPressed,
          onHover: (hovered) {
            if (_hovered != hovered) setState(() => _hovered = hovered);
          },
          borderRadius: radius,
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          highlightColor: widget.colors.hoverFill,
          splashColor: widget.colors.hoverFill,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: widget.minWidth,
              minHeight: AppTokens.minTouchTarget,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: radius,
                border: Border.all(
                  color: _focused
                      ? widget.colors.focusBorder
                      : widget.colors.pillBorder,
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalPadding,
                  vertical: 8,
                ),
                child: ExcludeSemantics(
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final tooltipOrButton =
        (widget.tooltip == null || widget.tooltip!.isEmpty)
        ? interactiveButton
        : Tooltip(
            message: widget.tooltip,
            excludeFromSemantics: true,
            child: interactiveButton,
          );

    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: tooltipOrButton,
    );
  }
}

/// Reusable horizontal group for contextual page controls inside either the
/// unified desktop header or standalone sub-bars.
class ShellHeaderActionGroup extends StatelessWidget {
  const ShellHeaderActionGroup({
    super.key,
    required this.children,
    this.spacing = 8,
  });

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: spacing),
          children[i],
        ],
      ],
    );
  }
}

/// Quiet, content-colored local page toolbar with explicit primary, secondary,
/// and pinned trailing action slots for standalone/sub-route desktop views.
class ShellPageToolbar extends StatelessWidget {
  const ShellPageToolbar({
    super.key,
    this.leading,
    required this.middle,
    this.trailing = const <Widget>[],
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

    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final leadingSlot = leading == null
            ? null
            : ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(child: leading),
              );

        return Row(
          children: [
            if (leadingSlot != null) ...[
              leadingSlot,
              const SizedBox(width: 8),
            ],
            Expanded(child: middle),
            if (trailing.isNotEmpty || pinnedTrailing != null)
              const SizedBox(width: 12),
            if (trailing.isNotEmpty)
              Flexible(
                flex: 0,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: trailing,
                ),
              ),
            if (pinnedTrailing != null) ...[
              if (trailing.isNotEmpty) const SizedBox(width: 8),
              pinnedTrailing!,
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
