import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Bundled monochrome SVG asset paths for top-level navigation destinations.
class NavIconAssets {
  const NavIconAssets._();

  static const String riderSelected =
      'assets/icons/navigation/rider_selected.svg';
  static const String riderDeselected =
      'assets/icons/navigation/rider_deselected.svg';
  static const String horseSelected =
      'assets/icons/navigation/horse_selected.svg';
  static const String horseDeselected =
      'assets/icons/navigation/horse_deselected.svg';
  static const String riderSkillSelected =
      'assets/icons/navigation/rider_skill_selected.svg';
  static const String riderSkillDeselected =
      'assets/icons/navigation/rider_skill_deselected.svg';
  static const String horseSkillSelected =
      'assets/icons/navigation/horse_skill_selected.svg';
  static const String horseSkillDeselected =
      'assets/icons/navigation/horse_skill_deselected.svg';
  static const String resourcesSelected =
      'assets/icons/navigation/resources_selected.svg';
  static const String resourcesDeselected =
      'assets/icons/navigation/resources_deselected.svg';
  static const String dictionarySelected =
      'assets/icons/navigation/dictionary_selected.svg';
  static const String dictionaryDeselected =
      'assets/icons/navigation/dictionary_deselected.svg';
}

/// Renders a monochrome SVG navigation icon tinted by the ambient [IconTheme].
class NavSvgIcon extends StatelessWidget {
  const NavSvgIcon(
    this.assetPath, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final String assetPath;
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
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
