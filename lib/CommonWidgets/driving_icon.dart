import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Compact harness-and-vehicle artwork for Driving skill contexts.
class DrivingIcon extends StatelessWidget {
  const DrivingIcon({super.key, this.size, this.color, this.semanticLabel});

  static const assetPath = 'assets/icons/skill_categories/driving.svg';

  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final tint = color ?? iconTheme.color;
    final dimension = size ?? iconTheme.size ?? 24;
    return SvgPicture.asset(
      assetPath,
      width: dimension,
      height: dimension,
      colorFilter: tint == null
          ? null
          : ColorFilter.mode(tint, BlendMode.srcIn),
      semanticsLabel: semanticLabel ?? 'Driving',
    );
  }
}
