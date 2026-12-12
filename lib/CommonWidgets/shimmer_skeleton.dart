import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Drives a lightweight, shared horizontal shimmer sweep for descendant
/// [ShimmerSkeletonBox] placeholders without `ShaderMask` / `saveLayer`
/// overhead. Automatically stays static when reduced motion is enabled.
class ShimmerSkeletonScope extends StatefulWidget {
  const ShimmerSkeletonScope({
    super.key,
    required this.child,
    this.semanticsLabel,
  });

  final Widget child;
  final String? semanticsLabel;

  @override
  State<ShimmerSkeletonScope> createState() => _ShimmerSkeletonScopeState();
}

class _ShimmerSkeletonScopeState extends State<ShimmerSkeletonScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      if (_controller.isAnimating) {
        _controller
          ..stop()
          ..value = 0.5;
      }
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = _ShimmerAnimationScope(
      notifier: _controller,
      child: ExcludeSemantics(child: widget.child),
    );
    if (widget.semanticsLabel == null) return child;
    return Semantics(
      label: widget.semanticsLabel,
      liveRegion: true,
      child: child,
    );
  }
}

class _ShimmerAnimationScope extends InheritedNotifier<Animation<double>> {
  const _ShimmerAnimationScope({
    required super.notifier,
    required super.child,
  });

  static double progressOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_ShimmerAnimationScope>();
    return scope?.notifier?.value ?? 0.5;
  }
}

/// A single shimmering rectangular/pill placeholder bar or media block.
///
/// Works inside a [ShimmerSkeletonScope] (sharing one animation controller) or
/// standalone as a static placeholder.
class ShimmerSkeletonBox extends StatelessWidget {
  const ShimmerSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = AppTokens.radiusSm,
    this.subtle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final progress = _ShimmerAnimationScope.progressOf(context);

    final base = isDark
        ? (subtle
              ? const Color(0xFF102A32)
              : const Color(0xFF163640))
        : (subtle
              ? const Color(0x14203B42)
              : const Color(0x1F203B42));
    final highlight = isDark
        ? (subtle
              ? const Color(0xFF1C434F)
              : const Color(0xFF255462))
        : (subtle
              ? const Color(0x26203B42)
              : const Color(0x36203B42));

    final slide = (progress * 3.0) - 1.5; // Sweeps cleanly from -1.5 to +1.5.

    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius > 0 ? BorderRadius.circular(radius) : null,
          color: reducedMotion ? base : null,
          gradient: reducedMotion
              ? null
              : LinearGradient(
                  begin: Alignment(slide - 0.8, -0.2),
                  end: Alignment(slide + 0.8, 0.2),
                  colors: [base, highlight, base],
                  stops: const [0.1, 0.5, 0.9],
                ),
        ),
      ),
    );
  }
}
