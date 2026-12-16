import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Matches a tapped card to its new heading by curriculum ID. Only the
/// lightweight heading travels. The outgoing page (including any forms,
/// tour keys and progress actions) is removed immediately.
class SkillTreeMotion extends StatefulWidget {
  const SkillTreeMotion({
    super.key,
    required this.path,
    required this.compact,
    required this.child,
  });

  final List<String> path;
  final bool compact;
  final Widget child;

  @override
  State<SkillTreeMotion> createState() => _SkillTreeMotionState();
}

typedef _Flight = ({Widget child, Rect from, Rect to});

class _SkillTreeMotionState extends State<SkillTreeMotion>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(vsync: this, value: 1);
  // Keep the destination in layout for measurement and accessibility.
  // Its label becomes visible as the moving copy hands it back.
  late final _arrival = _animation.drive(
    CurveTween(curve: const Interval(.66, .94, curve: Curves.easeOut)),
  );
  final _anchors = <_AnchorState>{};
  final _flights = <String, _Flight>{};
  bool _returning = false;
  int _revision = 0;

  double get _entryOffset => _returning ? -14 : 18;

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

  @override
  void didUpdateWidget(SkillTreeMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(oldWidget.path, widget.path) &&
        oldWidget.compact == widget.compact) {
      return;
    }
    final revision = ++_revision;
    _flights.clear();
    _animation.value = 1;
    if (oldWidget.compact != widget.compact) return;
    _returning = oldWidget.path.length > widget.path.length;
    final path = _returning ? oldWidget.path : widget.path;
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && widget.compact) {
      for (final anchor in _anchors) {
        final id = anchor.widget.id;
        if (!path.contains(id)) continue;
        final rect = _bounds(anchor);
        if (rect != null) {
          _flights[id] = (child: anchor.widget.child, from: rect, to: rect);
        }
      }
    }
    if (animate) {
      _animation
        ..duration = Duration(milliseconds: widget.compact ? 320 : 210)
        ..value = 0;
    }
    // The new heading is measured after layout and scroll restoration.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      final destinations = {for (final a in _anchors) a.widget.id: a};
      for (final id in _flights.keys.toList()) {
        final destination = destinations[id];
        final bounds = destination == null ? null : _bounds(destination);
        if (bounds == null) {
          _flights.remove(id);
          continue;
        }
        // Measure the resting position, excluding the incoming page's slide.
        final flight = _flights[id]!;
        _flights[id] = (
          child: flight.child,
          from: flight.from,
          to: bounds.translate(0, -_entryOffset),
        );
      }
      if (_returning &&
          path.isNotEmpty &&
          FocusManager.instance.highlightMode ==
              FocusHighlightMode.traditional) {
        destinations[path.last]?.restoreFocus();
      }
      if (!animate) return;
      _animation.forward().whenComplete(() {
        if (mounted && revision == _revision) _flights.clear();
      });
    });
  }

  @override
  void dispose() {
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
        final progress = const Interval(
          0,
          .86,
          curve: Curves.easeInOutCubic,
        ).transform(t);
        final reveal = _flights.isEmpty
            ? Curves.easeOut.transform(t)
            : const Interval(.34, 1, curve: Curves.easeOut).transform(t);
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: Offset(0, _entryOffset * (1 - reveal)),
              child: Opacity(opacity: reveal, child: child),
            ),
            if (t < 1)
              for (final entry in _flights.entries)
                _movingHeading(entry.key, entry.value, progress, t),
          ],
        );
      },
    ),
  );

  Widget _movingHeading(String id, _Flight f, double progress, double t) {
    final center = Offset.lerp(f.from.center, f.to.center, progress)!;
    final scale = (f.to.width / f.from.width).clamp(.52, 1.16);
    return Positioned.fromRect(
      key: ValueKey('moving_$id'),
      rect: Rect.fromCenter(
        center: center,
        width: f.from.width,
        height: f.from.height,
      ),
      child: IgnorePointer(
        child: ExcludeFocus(
          child: ExcludeSemantics(
            child: Opacity(
              opacity: 1 - const Interval(.50, .73).transform(t),
              child: Transform.scale(
                scale: 1 + (scale - 1) * progress,
                child: Material(
                  type: MaterialType.transparency,
                  child: f.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SkillTreeMotionAnchor extends StatefulWidget {
  const SkillTreeMotionAnchor({
    super.key,
    required this.id,
    required this.child,
  });

  final String id;
  final Widget child;

  @override
  State<SkillTreeMotionAnchor> createState() => _AnchorState();
}

class _AnchorState extends State<SkillTreeMotionAnchor> {
  _SkillTreeMotionState? _owner;
  final _focus = FocusNode(canRequestFocus: false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _register();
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
    _register();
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
    final owner = _owner;
    return Focus(
      focusNode: _focus,
      includeSemantics: false,
      child: FadeTransition(
        alwaysIncludeSemantics: true,
        opacity: owner != null && owner._flights.containsKey(widget.id)
            ? owner._arrival
            : kAlwaysCompleteAnimation,
        child: widget.child,
      ),
    );
  }
}
