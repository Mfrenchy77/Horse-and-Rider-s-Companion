import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Lifecycle states for inline Dictionary submission forms and confirmation.
enum DictionarySubmissionPhase { editing, submitting, submitted }

/// Waits until Flutter finishes painting the current frame before running
/// synchronous Web JS interop or heavy submission work.
Future<void> yieldForPaintedFrame() async {
  await WidgetsBinding.instance.endOfFrame;
  if (kIsWeb) {
    // Allow the browser compositor one macrotask turn to present the frame.
    await Future<void>.delayed(Duration.zero);
  }
}

/// Schedules [callback] after the enclosing route entrance transition finishes
/// so background work (such as reCAPTCHA warm-up) does not compete with
/// opening animation frames.
void runAfterRouteTransition(BuildContext context, VoidCallback callback) {
  final routeAnimation = ModalRoute.of(context)?.animation;
  if (routeAnimation != null &&
      routeAnimation.status != AnimationStatus.completed &&
      routeAnimation.status != AnimationStatus.dismissed) {
    late final AnimationStatusListener listener;
    listener = (status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        routeAnimation.removeStatusListener(listener);
        callback();
      }
    };
    routeAnimation.addStatusListener(listener);
    return;
  }
  WidgetsBinding.instance.addPostFrameCallback((_) => callback());
}

/// Primary submission button whose inner box reserves the maximum width and
/// height across idle, uploading, and submitting states so adjacent controls
/// never shift when a spinner appears.
class DictionaryStableSubmitButton extends StatelessWidget {
  const DictionaryStableSubmitButton({
    super.key,
    this.buttonKey,
    required this.idleLabel,
    this.uploadingLabel = 'Uploading…',
    this.submittingLabel = 'Submitting…',
    required this.isUploading,
    required this.isSubmitting,
    required this.onPressed,
  });

  final Key? buttonKey;
  final String idleLabel;
  final String uploadingLabel;
  final String submittingLabel;
  final bool isUploading;
  final bool isSubmitting;
  final VoidCallback onPressed;

  static const double _spinnerSize = 14;
  static const double _spinnerSpacing = 8;

  TextStyle _resolveLabelStyle(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle =
        theme.textTheme.labelLarge ??
        const TextStyle(fontSize: 14, fontWeight: FontWeight.w500);
    final buttonTextStyle = theme.filledButtonTheme.style?.textStyle?.resolve(
      const <WidgetState>{},
    );
    return baseStyle.merge(buttonTextStyle);
  }

  Size _measureText(
    String text, {
    required TextStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textScaler: textScaler,
      textDirection: textDirection,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    final style = _resolveLabelStyle(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);

    final idleSize = _measureText(
      idleLabel,
      style: style,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final uploadingSize = _measureText(
      uploadingLabel,
      style: style,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final submittingTextSize = _measureText(
      submittingLabel,
      style: style,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final submittingWidth =
        _spinnerSize + _spinnerSpacing + submittingTextSize.width;

    // Reserve integer-ceiled dimensions across all three states with a tiny
    // rounding buffer so subpixel glyph differences never wrap or shift.
    final stableWidth = [
      idleSize.width,
      uploadingSize.width,
      submittingWidth,
    ].reduce((a, b) => a > b ? a : b).ceilToDouble() + 2;
    final stableHeight = [
      idleSize.height,
      uploadingSize.height,
      submittingTextSize.height,
      _spinnerSize,
    ].reduce((a, b) => a > b ? a : b).ceilToDouble();

    final disabled = isUploading || isSubmitting;
    final colorScheme = Theme.of(context).colorScheme;
    final baseStyle = Theme.of(context).filledButtonTheme.style;
    final enabledBg =
        baseStyle?.backgroundColor?.resolve(const <WidgetState>{}) ??
        colorScheme.primary;
    final enabledFg =
        baseStyle?.foregroundColor?.resolve(const <WidgetState>{}) ??
        colorScheme.onPrimary;
    final disabledBg = enabledBg.withValues(alpha: isSubmitting ? 0.85 : 0.45);
    final disabledFg = enabledFg.withValues(alpha: isSubmitting ? 1.0 : 0.80);

    return RepaintBoundary(
      child: FilledButton(
        key: buttonKey,
        onPressed: disabled ? null : onPressed,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: disabledBg,
          disabledForegroundColor: disabledFg,
        ),
        child: SizedBox(
          width: stableWidth,
          height: stableHeight,
          child: Center(
            child: Semantics(
              liveRegion: isSubmitting,
              child: isSubmitting
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: _spinnerSpacing,
                      children: [
                        SizedBox(
                          width: _spinnerSize,
                          height: _spinnerSize,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: disabledFg,
                          ),
                        ),
                        Text(
                          submittingLabel,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ],
                    )
                  : Text(
                      isUploading ? uploadingLabel : idleLabel,
                      maxLines: 1,
                      softWrap: false,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
