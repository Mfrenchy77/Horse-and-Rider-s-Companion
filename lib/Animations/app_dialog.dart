import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

Color _glassBarrierColor(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  if (kIsWeb) {
    return isDark
        ? AppTokens.glassBarrierDarkWeb
        : AppTokens.glassBarrierLightWeb;
  }
  return isDark ? AppTokens.glassBarrierDark : AppTokens.glassBarrierLight;
}

/// Opens an app dialog while preserving Material's barrier and focus behavior.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push(
    _AppDialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      useGlassBackdrop: false,
      blurSigma: 0,
      barrierColor: const Color(0x8C000000),
    ),
  );
}

/// Opens a frosted-glass dialog that blurs the underlying page behind it.
Future<T?> showAppGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  double blurSigma = AppTokens.glassBackdropBlurSigma,
  Rect? originRect,
  Rect? Function()? resolveOriginRect,
  Duration? transitionDuration,
  Duration? reverseTransitionDuration,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push(
    _AppDialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      useGlassBackdrop: true,
      blurSigma: blurSigma,
      barrierColor: _glassBarrierColor(context),
      originRect: originRect,
      resolveOriginRect: resolveOriginRect,
      customTransitionDuration: transitionDuration,
      customReverseTransitionDuration: reverseTransitionDuration,
    ),
  );
}

/// Opens a frosted-glass modal bottom sheet that blurs the page behind it.
Future<T?> showAppGlassModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool showDragHandle = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  double blurSigma = AppTokens.glassBackdropBlurSigma,
  AppGlassDensity density = AppGlassDensity.frosted,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push(
    _AppGlassModalBottomSheetRoute<T>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      blurSigma: blurSigma,
      density: density,
      padding: padding,
      barrierColor: _glassBarrierColor(context),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );
}

class _GlassModalBarrier extends StatelessWidget {
  const _GlassModalBarrier({
    required this.animation,
    required this.reduceMotion,
    required this.blurSigma,
    required this.barrier,
  });

  final Animation<double> animation;
  final bool reduceMotion;
  final double blurSigma;
  final Widget barrier;

  @override
  Widget build(BuildContext context) {
    final effectiveSigma = blurSigma.clamp(0.0, 24.0);
    if (effectiveSigma <= 0.01) return barrier;

    final blurredBarrier = ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: effectiveSigma,
          sigmaY: effectiveSigma,
          tileMode: TileMode.clamp,
        ),
        child: barrier,
      ),
    );

    if (reduceMotion) {
      return RepaintBoundary(child: blurredBarrier);
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: animation,
        child: blurredBarrier,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(
            animation.value.clamp(0.0, 1.0),
          );
          if (t <= 0.001) return barrier;
          if (t >= 0.999) return child!;
          return Opacity(opacity: t, child: child);
        },
      ),
    );
  }
}

class _AppGlassModalBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _AppGlassModalBottomSheetRoute({
    required WidgetBuilder builder,
    required super.capturedThemes,
    required super.isScrollControlled,
    required super.useSafeArea,
    required bool showDragHandle,
    required super.isDismissible,
    required super.enableDrag,
    required this.reduceMotion,
    required this.blurSigma,
    required AppGlassDensity density,
    required EdgeInsetsGeometry padding,
    required Color barrierColor,
    required super.barrierLabel,
  }) : super(
         backgroundColor: Colors.transparent,
         elevation: 0,
         modalBarrierColor: barrierColor,
         showDragHandle: false,
         builder: (ctx) {
           return AppGlassSurface(
             customBorderRadius: const BorderRadius.vertical(
               top: Radius.circular(AppTokens.radiusXl),
             ),
             density: density,
             padding: padding,
             child: Column(
               mainAxisSize: MainAxisSize.min,
               children: [
                 if (showDragHandle)
                   Padding(
                     padding: const EdgeInsets.only(top: 10, bottom: 4),
                     child: Container(
                       width: 36,
                       height: 4,
                       decoration: BoxDecoration(
                         color: AppTokens.secondaryTextColor(
                           ctx,
                         ).withValues(alpha: 0.45),
                         borderRadius: BorderRadius.circular(2),
                       ),
                     ),
                   ),
                 Flexible(child: builder(ctx)),
               ],
             ),
           );
         },
       );

  final bool reduceMotion;
  final double blurSigma;

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (kIsWeb || blurSigma <= 0) return barrier;
    return _GlassModalBarrier(
      animation: animation!,
      reduceMotion: reduceMotion,
      blurSigma: blurSigma,
      barrier: barrier,
    );
  }
}

/// A [Page] that presents a frosted-glass dialog route for declarative routers
/// such as GoRouter, matching [showAppGlassDialog].
class AppGlassDialogPage<T> extends Page<T> {
  const AppGlassDialogPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    required this.child,
    this.barrierDismissible = true,
    this.blurSigma = AppTokens.glassBackdropBlurSigma,
  });

  final Widget child;
  final bool barrierDismissible;
  final double blurSigma;

  @override
  Route<T> createRoute(BuildContext context) {
    return _AppDialogRoute<T>(
      context: context,
      settings: this,
      builder: (_) => child,
      barrierDismissible: barrierDismissible,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      themes: InheritedTheme.capture(
        from: context,
        to: Navigator.of(context).context,
      ),
      useGlassBackdrop: true,
      blurSigma: blurSigma,
      barrierColor: _glassBarrierColor(context),
    );
  }
}

class _AppDialogRoute<T> extends DialogRoute<T> {
  _AppDialogRoute({
    required super.context,
    super.settings,
    required super.builder,
    required super.barrierDismissible,
    required super.themes,
    required this.reduceMotion,
    required this.useGlassBackdrop,
    required this.blurSigma,
    required Color super.barrierColor,
    this.originRect,
    this.resolveOriginRect,
    this.customTransitionDuration,
    this.customReverseTransitionDuration,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  final bool reduceMotion;
  final bool useGlassBackdrop;
  final double blurSigma;
  final Rect? originRect;
  final Rect? Function()? resolveOriginRect;
  final Duration? customTransitionDuration;
  final Duration? customReverseTransitionDuration;

  late final CurvedAnimation _visibility;
  late final CurvedAnimation _scale;
  late final CurvedAnimation _anchoredMotion;
  late final CurvedAnimation _anchoredOpacity;
  Rect? _activeOriginRect;

  bool get _usesAnchoredOrigin =>
      originRect != null || resolveOriginRect != null;

  @override
  Duration get transitionDuration {
    if (reduceMotion) return Duration.zero;
    if (customTransitionDuration != null) return customTransitionDuration!;
    return Duration(
      milliseconds: _usesAnchoredOrigin
          ? 320
          : (useGlassBackdrop ? (kIsWeb ? 180 : 300) : 340),
    );
  }

  @override
  Duration get reverseTransitionDuration {
    if (reduceMotion) return Duration.zero;
    if (customReverseTransitionDuration != null) {
      return customReverseTransitionDuration!;
    }
    return Duration(
      milliseconds: _usesAnchoredOrigin
          ? 240
          : (useGlassBackdrop ? (kIsWeb ? 140 : 220) : 230),
    );
  }

  @override
  Curve get barrierCurve => Curves.linear;

  Rect? _resolveCurrentOriginRect() {
    try {
      return resolveOriginRect?.call() ?? originRect;
    } catch (_) {
      return null;
    }
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse && resolveOriginRect != null) {
      _activeOriginRect = _resolveCurrentOriginRect();
    }
  }

  @override
  void install() {
    super.install();
    // The route value falls from 1 to 0 on exit. Flip the exit curve
    // so elapsed dismissal time still follows easeInCubic.
    _visibility = CurvedAnimation(
      parent: animation!,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic.flipped,
    );
    _scale = CurvedAnimation(
      parent: animation!,
      curve: useGlassBackdrop ? Curves.easeOutCubic : Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic.flipped,
    );
    _anchoredMotion = CurvedAnimation(
      parent: animation!,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInOutCubic.flipped,
    );
    _anchoredOpacity = CurvedAnimation(
      parent: animation!,
      curve: const Interval(0, 0.55, curve: Curves.easeOut),
      reverseCurve: const Interval(0, 0.85, curve: Curves.easeIn).flipped,
    );
    if (_usesAnchoredOrigin) {
      _activeOriginRect = _resolveCurrentOriginRect();
      animation!.addStatusListener(_handleAnimationStatus);
    }
  }

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (kIsWeb || !useGlassBackdrop || blurSigma <= 0) return barrier;

    return _GlassModalBarrier(
      animation: animation!,
      reduceMotion: reduceMotion,
      blurSigma: blurSigma,
      barrier: barrier,
    );
  }

  bool _isValidOriginRect(Rect? rect, Rect viewportRect) {
    if (rect == null || rect.isEmpty) return false;
    if (!rect.left.isFinite ||
        !rect.top.isFinite ||
        !rect.width.isFinite ||
        !rect.height.isFinite) {
      return false;
    }
    return viewportRect.overlaps(rect);
  }

  Widget _buildCenteredFallback(BoxConstraints constraints, Widget child) {
    final slideOffset = useGlassBackdrop ? 16.0 : 20.0;
    final scaleBegin = useGlassBackdrop ? 0.94 : 0.88;

    return SlideTransition(
      position: Tween<Offset>(
        begin: Offset(0, slideOffset / constraints.maxHeight),
        end: Offset.zero,
      ).animate(_visibility),
      child: FadeTransition(
        opacity: _visibility,
        child: ScaleTransition(
          scale: Tween<double>(begin: scaleBegin, end: 1).animate(_scale),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion) return child;

    if (!_usesAnchoredOrigin) {
      return LayoutBuilder(
        builder: (context, constraints) =>
            _buildCenteredFallback(constraints, child),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportRect = Offset.zero & constraints.biggest;
        final viewportCenter = viewportRect.center;
        final restingWidth = (constraints.maxWidth - 48).clamp(240.0, 460.0);

        return AnimatedBuilder(
          animation: animation,
          child: SizedBox.expand(child: child),
          builder: (context, dialogChild) {
            final origin = _activeOriginRect;
            if (!_isValidOriginRect(origin, viewportRect)) {
              return _buildCenteredFallback(constraints, child);
            }
            final delta = origin!.center - viewportCenter;
            final scaleBegin = (origin.width / restingWidth).clamp(0.24, 0.45);
            final moveT = _anchoredMotion.value.clamp(0.0, 1.0);
            final opacityT = _anchoredOpacity.value.clamp(0.0, 1.0);
            final offset = Offset(
              delta.dx * (1.0 - moveT),
              delta.dy * (1.0 - moveT),
            );
            final scale = lerpDouble(scaleBegin, 1.0, moveT)!;

            return Transform.translate(
              key: const Key('appDialogOriginTranslate'),
              offset: offset,
              child: Transform.scale(
                key: const Key('appDialogOriginScale'),
                scale: scale,
                child: Opacity(opacity: opacityT, child: dialogChild),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    if (_usesAnchoredOrigin) {
      animation?.removeStatusListener(_handleAnimationStatus);
    }
    _anchoredMotion.dispose();
    _anchoredOpacity.dispose();
    _visibility.dispose();
    _scale.dispose();
    super.dispose();
  }
}
