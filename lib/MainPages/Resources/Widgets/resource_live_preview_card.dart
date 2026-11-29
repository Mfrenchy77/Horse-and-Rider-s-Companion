import 'dart:typed_data';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_skill_label.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/resource_urls.dart';

/// Shared live Resource preview card rendered alongside Quick Share and
/// Edit Resource forms using [AppSurfaceCard].
class ResourceLivePreviewCard extends StatelessWidget {
  const ResourceLivePreviewCard({
    super.key,
    required this.resource,
    this.pickedThumbnailBytes,
    required this.skills,
    required this.isFetchingMetadata,
    this.headerTitle = 'Community preview',
  });

  final Resource resource;
  final Uint8List? pickedThumbnailBytes;
  final Iterable<Skill> skills;
  final bool isFetchingMetadata;
  final String headerTitle;

  static String typeLabel(ResourceType? type) => switch (type) {
    ResourceType.externalArticle || ResourceType.article => 'Article',
    ResourceType.video => 'Video',
    ResourceType.pdf => 'PDF',
    _ => 'Website',
  };

  static IconData iconForType(ResourceType? type) => switch (type) {
    ResourceType.video => Icons.ondemand_video_outlined,
    ResourceType.externalArticle ||
    ResourceType.article => Icons.article_outlined,
    ResourceType.pdf => Icons.picture_as_pdf_outlined,
    _ => Icons.language_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondary = AppTokens.secondaryTextColor(context);
    final description = resource.description?.trim() ?? '';
    final sourceLabel = (resource.sourceName?.trim().isNotEmpty ?? false)
        ? resource.sourceName!.trim()
        : cleanResourceHost(resource.url);
    final hostLabel = cleanResourceHost(resource.url);
    final attributionText =
        sourceLabel.isNotEmpty &&
            hostLabel.isNotEmpty &&
            sourceLabel.toLowerCase() != hostLabel.toLowerCase()
        ? '$sourceLabel · $hostLabel'
        : sourceLabel.isNotEmpty
        ? sourceLabel
        : hostLabel;
    final hasImagePreview =
        isFetchingMetadata ||
        pickedThumbnailBytes != null ||
        imageSourceUrl(resource.thumbnail) != null;

    return AppSurfaceCard(
      key: const Key('communityResourcePreview'),
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(headerTitle, style: theme.textTheme.titleLarge),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  typeLabel(resource.type),
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasImagePreview) ...[
            _ResourcePreviewThumbnail(
              thumbnailUrl: resource.thumbnail ?? '',
              pickedThumbnailBytes: pickedThumbnailBytes,
              pageUrl: resource.url ?? '',
              resourceType: resource.type ?? ResourceType.link,
              sourceLabel: sourceLabel,
              isFetching: isFetchingMetadata,
            ),
            const SizedBox(height: 10),
            Text(
              (resource.name?.trim().isEmpty ?? true)
                  ? 'Resource title'
                  : resource.name!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (attributionText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(iconForType(resource.type), size: 14, color: secondary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      attributionText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  key: const Key('previewCompactTypeBadge'),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTokens.midnightButtonFill
                        : colors.surfaceContainerHighest.withValues(
                            alpha: 0.85,
                          ),
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(
                      color: isDark
                          ? AppTokens.midnightButtonBorder
                          : colors.outlineVariant,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      iconForType(resource.type),
                      size: 20,
                      color: AppTokens.accentColor(context),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (resource.name?.trim().isEmpty ?? true)
                            ? 'Resource title'
                            : resource.name!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (attributionText.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          attributionText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: secondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              description,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: secondary,
                height: 1.4,
              ),
            ),
          ],
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final skill in skills)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: ResourceSkillLabel(skill: skill),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Submitted by: ${resource.publicContributorLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: secondary),
          ),
        ],
      ),
    );
  }
}

class _ResourcePreviewThumbnail extends StatelessWidget {
  const _ResourcePreviewThumbnail({
    required this.thumbnailUrl,
    this.pickedThumbnailBytes,
    required this.pageUrl,
    required this.resourceType,
    required this.sourceLabel,
    required this.isFetching,
  });

  final String thumbnailUrl;
  final Uint8List? pickedThumbnailBytes;
  final String pageUrl;
  final ResourceType resourceType;
  final String sourceLabel;
  final bool isFetching;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final secondary = AppTokens.secondaryTextColor(context);
    final stageColor = isDark
        ? AppTokens.midnightDeep.withValues(alpha: 0.65)
        : colors.surfaceContainerHighest.withValues(alpha: 0.55);

    final fallback = ColoredBox(
      color: stageColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                ResourceLivePreviewCard.iconForType(resourceType),
                size: 32,
                color: secondary,
              ),
              if (sourceLabel.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  sourceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: secondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final loading = ColoredBox(
      color: stageColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_outlined,
              size: 28,
              color: secondary.withValues(alpha: 0.6),
            ),
            if (isFetching) ...[
              const SizedBox(height: 8),
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
      ),
    );

    final Widget imageContent;
    if (pickedThumbnailBytes != null) {
      imageContent = Image.memory(
        pickedThumbnailBytes!,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
      );
    } else if (thumbnailUrl.trim().isEmpty) {
      imageContent = isFetching ? loading : fallback;
    } else {
      imageContent = SmartImage(
        thumbnailUrl,
        resourceUrl: pageUrl,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
        fallback: fallback,
        loadingPlaceholder: loading,
        maxLogicalWidth: 480,
      );
    }

    return RepaintBoundary(
      child: ClipRRect(
        key: const Key('resourcePreviewThumbnail'),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(color: stageColor, child: imageContent),
        ),
      ),
    );
  }
}
