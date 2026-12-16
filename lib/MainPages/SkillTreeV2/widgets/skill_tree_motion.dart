import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Marks widgets inside an outgoing transition snapshot so anchors, tour keys,
/// and scroll controllers do not collide with the live incoming view.
class SkillTreeMotionScope extends InheritedWidget {
  const SkillTreeMotionScope({
    super.key,
    required this.isSnapshot,
    this.hiddenAnchorIds = const <String>{},
    required super.child,
  });

  final bool isSnapshot;
  final Set<String> hiddenAnchorIds;

  static bool isSnapshotOf(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<SkillTreeMotionScope>()
          ?.isSnapshot ??
      false;

  static bool isHiddenAnchorOf(BuildContext context, String id) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<SkillTreeMotionScope>();
    return scope != null &&
        scope.isSnapshot &&
        scope.hiddenAnchorIds.contains(id);
  }

  @override
  bool updateShouldNotify(covariant SkillTreeMotionScope oldWidget) =>
      isSnapshot != oldWidget.isSnapshot ||
      !setEquals(hiddenAnchorIds, oldWidget.hiddenAnchorIds);
}

/// Coordinates continuous transitions across Skill Tree drill-down levels:
/// - Retains a non-interactive snapshot of the outgoing screen so sibling cards
///   recede gracefully while the incoming screen arrives.
/// - Morphs matched cards via interpolated `Rect` containers so borders,
///   surfaces, illustrations, and titles stay connected through travel.
/// - Respects reduced motion and supports immediate interruption / Back.
class SkillTreeMotion extends StatefulWidget {
  const SkillTreeMotion({
    super.key,
    required this.path,
    required this.compact,
    required this.child,
    this.buildSnapshot,
    this.readScrollOffset,
    this.onFallbackReturnFocus,
  });

  final List<String> path;
  final bool compact;
  final Widget child;
  final Widget Function(ScrollController snapshotController)? buildSnapshot;
  final double Function()? readScrollOffset;
  final VoidCallback? onFallbackReturnFocus;

  @override
  State<SkillTreeMotion> createState() => _SkillTreeMotionState();
}

typedef _Flight = ({
  Widget fromChild,
  Widget toChild,
  Rect from,
  Rect to,
  BorderRadius fromRadius,
  BorderRadius toRadius,
  BoxDecoration? fromDecoration,
  BoxDecoration? toDecoration,
  bool morphContainer,
  bool morphSurfaceOnly,
  bool shrinkWidthCleanly,
  int zOrder,
});

class _SkillTreeMotionState extends State<SkillTreeMotion>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(vsync: this, value: 1);
  // Destination anchors remain mounted for layout and accessibility; their live
  // pixels fade in smoothly once the traveling container hands off cleanly.
  late final _arrival = _animation.drive(
    CurveTween(curve: const Interval(.74, .98, curve: Curves.easeOut)),
  );
  final _anchors = <_AnchorState>{};
  final _flights = <String, _Flight>{};
  Widget? _outgoingSnapshot;
  ScrollController? _snapshotScrollController;
  bool _returning = false;
  int _revision = 0;

  double get _entryOffset => _returning ? -10 : 14;

  Rect? _bounds(_AnchorState anchor) {
    final box = anchor.context.findRenderObject();
    final root = context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        root is! RenderBox ||
        !root.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final rect = box.localToGlobal(Offset.zero, ancestor: root) & box.size;
    return rect.overlaps(Offset.zero & root.size) ? rect : null;
  }

  _AnchorState? _resolveReturnAnchor(
    List<String> previousPath,
    Map<String, _AnchorState> destinations,
  ) {
    for (final rawId in previousPath.reversed) {
      final direct = destinations[rawId];
      if (direct != null) return direct;
      if (rawId.startsWith('family:')) {
        final cardId = rawId.replaceFirst('family:', 'familyCard:');
        final familyCard = destinations[cardId];
        if (familyCard != null) return familyCard;
      } else if (rawId.startsWith('skill:')) {
        final cardId = rawId.replaceFirst('skill:', 'skillCard:');
        final skillCard = destinations[cardId];
        if (skillCard != null) return skillCard;
      }
    }
    return null;
  }

  @override
  void didUpdateWidget(SkillTreeMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(oldWidget.path, widget.path) &&
        oldWidget.compact == widget.compact) {
      return;
    }
    final revision = ++_revision;
    _flights.clear();
    _outgoingSnapshot = null;
    _snapshotScrollController?.dispose();
    _snapshotScrollController = null;
    _animation.value = 1;
    if (oldWidget.compact != widget.compact) return;

    _returning = oldWidget.path.length > widget.path.length;
    final path = _returning ? oldWidget.path : widget.path;
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && widget.compact) {
      final capturedOffset = oldWidget.readScrollOffset?.call() ?? 0.0;
      if (oldWidget.buildSnapshot != null) {
        final controller = ScrollController(
          initialScrollOffset: capturedOffset,
        );
        _snapshotScrollController = controller;
        _outgoingSnapshot = oldWidget.buildSnapshot!(controller);
      }
      for (final anchor in _anchors) {
        if (!anchor.mounted) continue;
        final id = anchor.widget.id;
        if (!path.contains(id)) continue;
        final rect = _bounds(anchor);
        if (rect != null) {
          _flights[id] = (
            fromChild: anchor.widget.child,
            toChild: anchor.widget.child,
            from: rect,
            to: rect,
            fromRadius:
                anchor.widget.borderRadius ??
                BorderRadius.circular(AppTokens.radiusLg),
            toRadius:
                anchor.widget.borderRadius ??
                BorderRadius.circular(AppTokens.radiusLg),
            fromDecoration: anchor.resolvedDecoration,
            toDecoration: anchor.resolvedDecoration,
            morphContainer: anchor.widget.morphContainer,
            morphSurfaceOnly: anchor.widget.morphSurfaceOnly,
            shrinkWidthCleanly: false,
            zOrder: anchor.widget.zOrder,
          );
        }
      }
    }
    if (animate) {
      final durationMs = widget.compact ? (_returning ? 250 : 300) : 190;
      _animation
        ..duration = Duration(milliseconds: durationMs)
        ..value = 0;
    }
    // Measure resting destinations after layout & PageStorage scroll restore.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      final destinations = {
        for (final a in _anchors)
          if (a.mounted) a.widget.id: a,
      };
      for (final id in _flights.keys.toList()) {
        final destination = destinations[id];
        final bounds = destination == null ? null : _bounds(destination);
        if (destination == null || bounds == null) {
          _flights.remove(id);
          continue;
        }
        final flight = _flights[id]!;
        final restTo = bounds.translate(0, -_entryOffset);
        _flights[id] = (
          fromChild: flight.fromChild,
          toChild: destination.widget.child,
          from: flight.from,
          to: restTo,
          fromRadius: flight.fromRadius,
          toRadius:
              destination.widget.borderRadius ??
              BorderRadius.circular(AppTokens.radiusLg),
          fromDecoration: flight.fromDecoration,
          toDecoration: destination.resolvedDecoration,
          morphContainer:
              flight.morphContainer || destination.widget.morphContainer,
          morphSurfaceOnly:
              flight.morphSurfaceOnly && destination.widget.morphSurfaceOnly,
          shrinkWidthCleanly:
              restTo.width < flight.from.width * 0.72 ||
              flight.from.width < restTo.width * 0.72,
          zOrder: destination.widget.zOrder > flight.zOrder
              ? destination.widget.zOrder
              : flight.zOrder,
        );
      }
      if (_returning &&
          FocusManager.instance.highlightMode ==
              FocusHighlightMode.traditional) {
        final target = _resolveReturnAnchor(oldWidget.path, destinations);
        if (target != null) {
          target.restoreFocus();
        } else {
          widget.onFallbackReturnFocus?.call();
        }
      }
      if (!animate) return;
      _animation.forward().whenComplete(() {
        if (mounted && revision == _revision) {
          setState(() {
            _flights.clear();
            _outgoingSnapshot = null;
            _snapshotScrollController?.dispose();
            _snapshotScrollController = null;
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _snapshotScrollController?.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final t = _animation.value;
        final isRunning = t < 1;
        final outFade = isRunning && _outgoingSnapshot != null
            ? 1 -
                  const Interval(
                    0,
                    0.44,
                    curve: Curves.easeOut,
                  ).transform(t)
            : 0.0;
        final reveal = _flights.isEmpty && _outgoingSnapshot == null
            ? Curves.easeOut.transform(t)
            : const Interval(0.24, 0.94, curve: Curves.easeOutCubic).transform(
                t,
              );
        final travel = const Interval(
          0,
          0.78,
          curve: Curves.easeOutCubic,
        ).transform(t);
        final orderedFlights = _flights.entries.toList()
          ..sort((a, b) => a.value.zOrder.compareTo(b.value.zOrder));
        final surfaceFlights = [
          for (final entry in orderedFlights)
            if (entry.value.morphSurfaceOnly) entry,
        ];
        final foregroundFlights = [
          for (final entry in orderedFlights)
            if (!entry.value.morphSurfaceOnly) entry,
        ];
        final hiddenSnapshotAnchors = {
          for (final entry in _flights.entries)
            if (!entry.value.morphSurfaceOnly) entry.key,
        };

        return Stack(
          fit: StackFit.expand,
          children: [
            if (isRunning && _outgoingSnapshot != null && outFade > 0)
              IgnorePointer(
                child: ExcludeFocus(
                  child: ExcludeSemantics(
                    child: TickerMode(
                      enabled: false,
                      child: Opacity(
                        opacity: outFade,
                        child: Transform.scale(
                          scale: 1.0 - 0.024 * (1.0 - outFade),
                          child: SkillTreeMotionScope(
                            isSnapshot: true,
                            hiddenAnchorIds: hiddenSnapshotAnchors,
                            child: _outgoingSnapshot!,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (isRunning)
              for (final entry in surfaceFlights)
                _movingSurfaceContainer(entry.key, entry.value, travel, t),
            Transform.translate(
              offset: Offset(0, _entryOffset * (1 - reveal)),
              child: Opacity(opacity: reveal, child: child),
            ),
            if (isRunning)
              for (final entry in foregroundFlights)
                _movingContainer(entry.key, entry.value, travel, t),
          ],
        );
      },
    ),
  );

  Widget _movingSurfaceContainer(
    String id,
    _Flight f,
    double travel,
    double t,
  ) {
    final rect = Rect.lerp(f.from, f.to, travel)!;
    final radius = BorderRadius.lerp(f.fromRadius, f.toRadius, travel)!;
    final decoration =
        BoxDecoration.lerp(f.fromDecoration, f.toDecoration, travel) ??
        f.toDecoration ??
        f.fromDecoration ??
        BoxDecoration(borderRadius: radius);
    final handoffFade =
        1 - const Interval(0.72, 1, curve: Curves.easeOut).transform(t);
    if (handoffFade <= 0.01) return const SizedBox.shrink();
    return Positioned.fromRect(
      key: ValueKey('moving_$id'),
      rect: rect,
      child: IgnorePointer(
        child: ExcludeFocus(
          child: ExcludeSemantics(
            child: Opacity(
              opacity: handoffFade,
              child: ClipRRect(
                borderRadius: radius,
                child: DecoratedBox(decoration: decoration),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _movingContainer(String id, _Flight f, double travel, double t) {
    final rect = Rect.lerp(f.from, f.to, travel)!;
    final radius = BorderRadius.lerp(f.fromRadius, f.toRadius, travel)!;
    final outOpacity =
        1.0 - const Interval(0.04, 0.46, curve: Curves.easeOut).transform(t);
    final inOpacity = const Interval(
      0.18,
      0.76,
      curve: Curves.easeOutCubic,
    ).transform(t);
    final surfaceDecoration =
        BoxDecoration.lerp(f.fromDecoration, f.toDecoration, travel) ??
        f.toDecoration ??
        f.fromDecoration;

    Widget wrapSlice(Widget content, Size naturalSize, double opacity) {
      if (opacity <= 0.01) return const SizedBox.shrink();
      final fitted = f.shrinkWidthCleanly
          ? FittedBox(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: naturalSize.width,
                height: naturalSize.height,
                child: content,
              ),
            )
          : OverflowBox(
              minWidth: naturalSize.width,
              maxWidth: naturalSize.width,
              minHeight: 0,
              maxHeight: double.infinity,
              alignment: Alignment.topLeft,
              child: content,
            );
      return Positioned.fill(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: fitted,
        ),
      );
    }

    final inner = SkillTreeMotionScope(
      isSnapshot: true,
      hiddenAnchorIds: _flights.keys.where((k) => k != id).toSet(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          wrapSlice(f.fromChild, f.from.size, outOpacity),
          wrapSlice(f.toChild, f.to.size, inOpacity),
        ],
      ),
    );

    final body = f.morphContainer || surfaceDecoration != null
        ? ClipRRect(
            borderRadius: radius,
            child: DecoratedBox(
              decoration:
                  surfaceDecoration ?? BoxDecoration(borderRadius: radius),
              child: Material(type: MaterialType.transparency, child: inner),
            ),
          )
        : Material(type: MaterialType.transparency, child: inner);

    return Positioned.fromRect(
      key: ValueKey('moving_$id'),
      rect: rect,
      child: IgnorePointer(
        child: ExcludeFocus(child: ExcludeSemantics(child: body)),
      ),
    );
  }
}

class SkillTreeMotionAnchor extends StatefulWidget {
  const SkillTreeMotionAnchor({
    super.key,
    required this.id,
    required this.child,
    this.morphContainer = false,
    this.morphSurfaceOnly = false,
    this.borderRadius,
    this.decorationBuilder,
    this.zOrder = 0,
  });

  final String id;
  final Widget child;
  final bool morphContainer;
  final bool morphSurfaceOnly;
  final BorderRadius? borderRadius;
  final BoxDecoration? Function(BuildContext context)? decorationBuilder;
  final int zOrder;

  @override
  State<SkillTreeMotionAnchor> createState() => _AnchorState();
}

class _AnchorState extends State<SkillTreeMotionAnchor> {
  _SkillTreeMotionState? _owner;
  final _focus = FocusNode(canRequestFocus: false);
  BoxDecoration? resolvedDecoration;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!SkillTreeMotionScope.isSnapshotOf(context)) {
      resolvedDecoration = widget.decorationBuilder?.call(context);
      _register();
    }
  }

  void _register() {
    _owner = context.findAncestorStateOfType<_SkillTreeMotionState>();
    _owner?._anchors.add(this);
  }

  @override
  void deactivate() {
    _owner?._anchors.remove(this);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    if (!SkillTreeMotionScope.isSnapshotOf(context)) {
      _register();
    }
  }

  void restoreFocus() =>
      _focus.traversalDescendants.firstOrNull?.requestFocus();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (SkillTreeMotionScope.isHiddenAnchorOf(context, widget.id)) {
      return Opacity(opacity: 0, child: widget.child);
    }
    if (SkillTreeMotionScope.isSnapshotOf(context)) {
      return widget.child;
    }
    final owner = _owner;
    final hideDuringFlight =
        !widget.morphSurfaceOnly &&
        owner != null &&
        owner._flights.containsKey(widget.id);
    return Focus(
      focusNode: _focus,
      includeSemantics: false,
      child: FadeTransition(
        alwaysIncludeSemantics: true,
        opacity: hideDuringFlight
            ? owner._arrival
            : kAlwaysCompleteAnimation,
        child: widget.child,
      ),
    );
  }
}
