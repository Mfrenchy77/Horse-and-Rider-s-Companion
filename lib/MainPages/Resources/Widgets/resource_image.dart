import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/CommonWidgets/shimmer_skeleton.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class ResourceImage extends StatelessWidget {
  const ResourceImage({
    super.key,
    required this.url,
    this.resourceUrl,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
    this.fit = BoxFit.cover,
    this.fallbackIcon = Icons.language_rounded,
    this.onLoadFailed,
  });

  final String url;
  final String? resourceUrl;
  final BorderRadius borderRadius;
  final BoxFit fit;
  final IconData fallbackIcon;
  final VoidCallback? onLoadFailed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary = AppTokens.secondaryTextColor(context);
    final stageColor = isDark
        ? AppTokens.midnightDeep.withValues(alpha: 0.72)
        : Theme.of(
            context,
          ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.7);

    final fallback = Semantics(
      label: 'Preview unavailable',
      child: ColoredBox(
        color: stageColor,
        child: Center(
          child: Icon(
            fallbackIcon,
            size: 32,
            color: secondary.withValues(alpha: 0.75),
          ),
        ),
      ),
    );

    return SizedBox(
      width: 200,
      height: 150,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: url.trim().isEmpty
            ? fallback
            : SmartImage(
                url,
                resourceUrl: resourceUrl,
                fit: fit,
                fallback: fallback,
                loadingPlaceholder: const ShimmerSkeletonScope(
                  child: ShimmerSkeletonBox(
                    width: double.infinity,
                    height: double.infinity,
                    radius: 0,
                    subtle: true,
                  ),
                ),
                onLoadFailed: onLoadFailed,
                maxLogicalWidth: 480,
                config: const SmartImageConfig(forceWebP: true),
              ),
      ),
    );
  }
}
