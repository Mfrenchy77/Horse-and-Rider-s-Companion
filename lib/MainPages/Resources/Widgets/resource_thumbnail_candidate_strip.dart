import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

/// Shared horizontal thumbnail-candidate chooser used by Quick Share and
/// Edit Resource.
class ResourceThumbnailCandidateStrip extends StatelessWidget {
  const ResourceThumbnailCandidateStrip({
    super.key,
    required this.candidates,
    required this.selectedImageUrl,
    required this.canonicalUrl,
    required this.enabled,
    required this.onSelect,
  });

  final List<String> candidates;
  final String selectedImageUrl;
  final String canonicalUrl;
  final bool enabled;
  final ValueChanged<String> onSelect;

  /// Returns whether any alternative thumbnail candidate is worth displaying.
  static bool shouldShow({
    required List<String> candidates,
    required String selectedImageUrl,
    required bool hasPickedUpload,
  }) {
    if (hasPickedUpload || candidates.isEmpty) return false;
    if (candidates.length > 1) return true;
    final selectedNormalized = imageSourceUrl(selectedImageUrl)?.toString();
    return candidates.any((candidate) => candidate != selectedNormalized);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final secondary = AppTokens.secondaryTextColor(context);
    final selectedNormalized = imageSourceUrl(selectedImageUrl)?.toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Choose thumbnail',
          style: theme.textTheme.labelMedium?.copyWith(color: secondary),
        ),
        const SizedBox(height: 6),
        SizedBox(
          key: const Key('chooseThumbnailGallery'),
          height: 60,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: candidates.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final candidate = candidates[index];
              final isSelected = selectedNormalized == candidate;
              return InkWell(
                key: Key('candidateThumbnail_$index'),
                onTap: enabled ? () => onSelect(candidate) : null,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                child: Container(
                  width: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    border: Border.all(
                      color: isSelected
                          ? AppTokens.accentColor(context)
                          : colors.outlineVariant,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SmartImage(
                    candidate,
                    resourceUrl: canonicalUrl,
                    width: 96,
                    height: 60,
                    fit: BoxFit.contain,
                    maxLogicalWidth: 160,
                    fallback: ColoredBox(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: 0.4,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          size: 20,
                          color: secondary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
