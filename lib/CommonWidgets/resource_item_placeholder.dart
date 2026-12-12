import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Lightweight shimmering skeleton for resources while initial data loads.
class ResourceItemPlaceholder extends StatelessWidget {
  const ResourceItemPlaceholder({
    super.key,
    this.fullBleed = false,
    this.bandColor,
    this.horizontalPadding = AppTokens.spaceMd,
    this.showMedia = true,
  });

  final bool fullBleed;
  final Color? bandColor;
  final double horizontalPadding;
  final bool showMedia;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = isDark
        ? const Color(0x22A2C6CA)
        : const Color(0x1F17373C);

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showMedia)
          const ShimmerSkeletonBox(
            height: 168,
            radius: 0,
            subtle: true,
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            AppTokens.spaceMd,
            horizontalPadding,
            AppTokens.spaceMd,
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerSkeletonBox(height: 20, width: double.infinity),
              SizedBox(height: 8),
              ShimmerSkeletonBox(height: 20, width: 210),
              SizedBox(height: 10),
              ShimmerSkeletonBox(height: 14, width: double.infinity),
              SizedBox(height: 6),
              ShimmerSkeletonBox(height: 14, width: 240),
              SizedBox(height: 14),
              ShimmerSkeletonBox(height: 14, width: 76),
            ],
          ),
        ),
      ],
    );

    if (fullBleed) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: bandColor,
          border: Border(bottom: BorderSide(color: hairline)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: body,
          ),
        ),
      );
    }

    return ShimmerSkeletonScope(
      child: AppSurfaceCard(padding: EdgeInsets.zero, child: body),
    );
  }
}
