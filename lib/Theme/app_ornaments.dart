import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative full-perimeter inset border styles matching the app themes.
enum AppCardFrameStyle {
  /// Plain surface card border with no inner ornamental rule.
  none,

  /// B2: Twin-rule ledger border (outer hairline + delicate parallel inner).
  doubleLedger,

  /// B4: Tight perimeter border with concave quarter-circle cove corners and
  /// tiny brass corner pins.
  brassPlate,

  /// B7: Tight perimeter border with the top rule opening cleanly around an
  /// uppercase field-guide label.
  fieldGuide,
}

/// Shared color helpers for ornamental rules and inset borders.
abstract final class AppOrnaments {
  static Color colorOf(BuildContext context, {double opacity = 0.72}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final blended = isDark
        ? Color.lerp(
            theme.colorScheme.primary,
            const Color(0xFFC9A089),
            0.52,
          )!
        : Color.lerp(
            theme.colorScheme.outline,
            const Color(0xFF735A4E),
            0.55,
          )!;
    return blended.withValues(alpha: opacity);
  }
}

/// Horizontal End-Knot + Center Bead divider (D2) with tapered calligraphic
/// clasps at both ends and a single centered open diamond.
class AppOrnamentalDivider extends StatelessWidget {
  const AppOrnamentalDivider({
    super.key,
    this.maxWidth = 380,
    this.height = 22,
    this.color,
    this.padding = const EdgeInsets.symmetric(vertical: 4),
  });

  final double maxWidth;
  final double height;
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? AppOrnaments.colorOf(context, opacity: 0.86);
    return ExcludeSemantics(
      child: Padding(
        padding: padding,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: SizedBox(
              width: double.infinity,
              height: height,
              child: CustomPaint(
                painter: _EndKnotDividerPainter(color: effectiveColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EndKnotDividerPainter extends CustomPainter {
  const _EndKnotDividerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final cx = size.width / 2;

    if (size.width < 100) {
      final simplePaint = Paint()
        ..color = color.withValues(alpha: color.a * 0.65)
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(8, cy), Offset(size.width - 8, cy), simplePaint);
      return;
    }

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.08
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final railPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Left and right clasps sit cleanly inset from the divider ends.
    const claspCenterOffset = 20.0;
    const railInnerGapFromClasp = 10.0;
    const centerGap = 13.0;

    const leftRailStart = claspCenterOffset + railInnerGapFromClasp;
    final leftRailEnd = cx - centerGap;
    if (leftRailEnd > leftRailStart + 6) {
      canvas.drawLine(
        Offset(leftRailStart, cy),
        Offset(leftRailEnd, cy),
        railPaint,
      );
    }

    final rightRailStart = cx + centerGap;
    final rightRailEnd = size.width - claspCenterOffset - railInnerGapFromClasp;
    if (rightRailEnd > rightRailStart + 6) {
      canvas.drawLine(
        Offset(rightRailStart, cy),
        Offset(rightRailEnd, cy),
        railPaint,
      );
    }

    // Center bead: open diamond + micro center dot + flanking dots.
    const centerRadius = 4.2;
    final centerDiamond = Path()
      ..moveTo(cx, cy - centerRadius)
      ..lineTo(cx + centerRadius, cy)
      ..lineTo(cx, cy + centerRadius)
      ..lineTo(cx - centerRadius, cy)
      ..close();
    canvas
      ..drawPath(centerDiamond, strokePaint)
      ..drawCircle(Offset(cx, cy), 1.25, fillPaint);

    final microDotPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.68)
      ..style = PaintingStyle.fill;
    canvas
      ..drawCircle(Offset(cx - 9, cy), 1.1, microDotPaint)
      ..drawCircle(Offset(cx + 9, cy), 1.1, microDotPaint);

    _drawEndClasp(
      canvas: canvas,
      center: Offset(claspCenterOffset, cy),
      direction: 1,
      strokePaint: strokePaint,
      fillPaint: fillPaint,
    );
    _drawEndClasp(
      canvas: canvas,
      center: Offset(size.width - claspCenterOffset, cy),
      direction: -1,
      strokePaint: strokePaint,
      fillPaint: fillPaint,
    );
  }

  void _drawEndClasp({
    required Canvas canvas,
    required Offset center,
    required double direction,
    required Paint strokePaint,
    required Paint fillPaint,
  }) {
    final cx = center.dx;
    final cy = center.dy;

    // Clasp open diamond (+/-6.5 horizontally, +/-4.2 vertically).
    final diamond = Path()
      ..moveTo(cx - 6.5 * direction, cy)
      ..lineTo(cx, cy - 4.2)
      ..lineTo(cx + 6.5 * direction, cy)
      ..lineTo(cx, cy + 4.2)
      ..close();
    canvas
      ..drawPath(diamond, strokePaint)
      ..drawCircle(Offset(cx, cy), 1.35, fillPaint);

    // Outer teardrop petal pointing away from the center line.
    final tipX = cx - 14.0 * direction;
    final baseX = cx - 6.5 * direction;
    final petal = Path()
      ..moveTo(tipX, cy)
      ..cubicTo(
        cx - 11.2 * direction,
        cy - 3.2,
        cx - 8.4 * direction,
        cy - 3.2,
        baseX,
        cy,
      )
      ..cubicTo(
        cx - 8.4 * direction,
        cy + 3.2,
        cx - 11.2 * direction,
        cy + 3.2,
        tipX,
        cy,
      )
      ..close();
    canvas.drawPath(
      petal,
      Paint()
        ..color = fillPaint.color.withValues(alpha: fillPaint.color.a * 0.88)
        ..style = PaintingStyle.fill,
    );

    // Inner curved embrace arc on the rail-facing side of the diamond.
    final embrace = Path()
      ..moveTo(cx + 3.5 * direction, cy - 3.0)
      ..cubicTo(
        cx + 7.2 * direction,
        cy - 4.8,
        cx + 10.0 * direction,
        cy - 2.8,
        cx + 11.5 * direction,
        cy,
      )
      ..cubicTo(
        cx + 10.0 * direction,
        cy + 2.8,
        cx + 7.2 * direction,
        cy + 4.8,
        cx + 3.5 * direction,
        cy + 3.0,
      );
    canvas.drawPath(embrace, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _EndKnotDividerPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Overlay painting full-perimeter inset borders without intercepting input or
/// altering layout geometry.
class AppCardFrameOverlay extends StatelessWidget {
  const AppCardFrameOverlay({
    super.key,
    required this.child,
    required this.style,
    this.label,
    this.inset = 6.5,
    this.borderRadius = 16,
    this.color,
  });

  final Widget child;
  final AppCardFrameStyle style;
  final String? label;
  final double inset;
  final double borderRadius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (style == AppCardFrameStyle.none) return child;
    final effectiveColor = color ?? AppOrnaments.colorOf(context);
    return CustomPaint(
      foregroundPainter: _CardFramePainter(
        style: style,
        label: label,
        inset: inset,
        borderRadius: borderRadius,
        color: effectiveColor,
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      ),
      child: child,
    );
  }
}

class _CardFramePainter extends CustomPainter {
  const _CardFramePainter({
    required this.style,
    required this.label,
    required this.inset,
    required this.borderRadius,
    required this.color,
    required this.textScaler,
    required this.textDirection,
  });

  final AppCardFrameStyle style;
  final String? label;
  final double inset;
  final double borderRadius;
  final Color color;
  final TextScaler textScaler;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= inset * 2 + 12 || size.height <= inset * 2 + 12) return;

    switch (style) {
      case AppCardFrameStyle.none:
        return;
      case AppCardFrameStyle.doubleLedger:
        _paintDoubleLedger(canvas, size);
      case AppCardFrameStyle.brassPlate:
        _paintBrassPlate(canvas, size);
      case AppCardFrameStyle.fieldGuide:
        _paintFieldGuide(canvas, size);
    }
  }

  void _paintDoubleLedger(Canvas canvas, Size size) {
    final outerRect = Rect.fromLTWH(
      inset,
      inset,
      size.width - inset * 2,
      size.height - inset * 2,
    );
    final outerRadius = Radius.circular(math.max(4, borderRadius - inset));
    final innerInset = inset + 3.0;
    final innerRect = Rect.fromLTWH(
      innerInset,
      innerInset,
      size.width - innerInset * 2,
      size.height - innerInset * 2,
    );
    final innerRadius = Radius.circular(
      math.max(2, borderRadius - innerInset),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(outerRect, outerRadius),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    if (innerRect.width > 8 && innerRect.height > 8) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(innerRect, innerRadius),
        Paint()
          ..color = color.withValues(alpha: color.a * 0.56)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
  }

  void _paintBrassPlate(Canvas canvas, Size size) {
    final left = inset;
    final top = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    final maxCove = math.min(right - left, bottom - top) / 4;
    final cove = math.min(11, maxCove).toDouble();

    final path = Path()
      ..moveTo(left + cove, top)
      ..lineTo(right - cove, top)
      ..arcToPoint(
        Offset(right, top + cove),
        radius: Radius.circular(cove),
        clockwise: false,
      )
      ..lineTo(right, bottom - cove)
      ..arcToPoint(
        Offset(right - cove, bottom),
        radius: Radius.circular(cove),
        clockwise: false,
      )
      ..lineTo(left + cove, bottom)
      ..arcToPoint(
        Offset(left, bottom - cove),
        radius: Radius.circular(cove),
        clockwise: false,
      )
      ..lineTo(left, top + cove)
      ..arcToPoint(
        Offset(left + cove, top),
        radius: Radius.circular(cove),
        clockwise: false,
      )
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: math.min(1, color.a * 1.08))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeJoin = StrokeJoin.round,
    );

    final pinOffset = math.min(3.2, cove * 0.45);
    final pinPaint = Paint()
      ..color = color.withValues(alpha: math.min(1, color.a * 1.12))
      ..style = PaintingStyle.fill;
    const pinRadius = 1.3;
    canvas
      ..drawCircle(
        Offset(left + pinOffset, top + pinOffset),
        pinRadius,
        pinPaint,
      )
      ..drawCircle(
        Offset(right - pinOffset, top + pinOffset),
        pinRadius,
        pinPaint,
      )
      ..drawCircle(
        Offset(right - pinOffset, bottom - pinOffset),
        pinRadius,
        pinPaint,
      )
      ..drawCircle(
        Offset(left + pinOffset, bottom - pinOffset),
        pinRadius,
        pinPaint,
      );
  }

  void _paintFieldGuide(Canvas canvas, Size size) {
    final left = inset;
    final top = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    final r = math.max(4, math.min(borderRadius - inset, (right - left) / 4))
        .toDouble();
    final trimmedLabel = (label ?? '').trim().toUpperCase();

    if (trimmedLabel.isEmpty || size.width < inset * 2 + 80) {
      final rect = Rect.fromLTRB(left, top, right, bottom);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.05,
      );
      return;
    }

    final textPainter = TextPainter(
      text: TextSpan(
        text: trimmedLabel,
        style: TextStyle(
          color: color.withValues(alpha: math.min(1, color.a * 1.18)),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.05,
          height: 1,
        ),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
      ellipsis: '…',
    );

    final maxLabelWidth = math.max<double>(0, (right - left) - r * 2 - 26);
    textPainter.layout(maxWidth: maxLabelWidth);

    final gapStart = left + r + 8.0;
    final gapEnd = math.min(
      right - r - 6.0,
      gapStart + textPainter.width + 12.0,
    );
    final labelCenterY = top - textPainter.height / 2;

    final framePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(gapEnd, top)
      ..lineTo(right - r, top)
      ..arcToPoint(Offset(right, top + r), radius: Radius.circular(r))
      ..lineTo(right, bottom - r)
      ..arcToPoint(Offset(right - r, bottom), radius: Radius.circular(r))
      ..lineTo(left + r, bottom)
      ..arcToPoint(Offset(left, bottom - r), radius: Radius.circular(r))
      ..lineTo(left, top + r)
      ..arcToPoint(Offset(left + r, top), radius: Radius.circular(r))
      ..lineTo(gapStart, top);

    canvas.drawPath(path, framePaint);
    textPainter
      ..paint(canvas, Offset(gapStart + 6.0, labelCenterY))
      ..dispose();
  }

  @override
  bool shouldRepaint(covariant _CardFramePainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.label != label ||
      oldDelegate.inset != inset ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.color != color ||
      oldDelegate.textScaler != textScaler ||
      oldDelegate.textDirection != textDirection;
}
