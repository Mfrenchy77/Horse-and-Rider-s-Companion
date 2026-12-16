import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/ratings_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_info_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_rating_buttons.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Shared details view shown either as a sticky right side pane (`>= 1440px`)
/// or inline directly beneath the selected magazine band.
///
/// Never duplicates Edit, Delete, or Report controls: per-item actions stay in
/// each card's single [ResourceOverflowActionButton].
class ResourceDetailsPane extends StatelessWidget {
  const ResourceDetailsPane({
    super.key,
    required this.resource,
    required this.isSidePane,
    required this.onClose,
  });

  final Resource resource;
  final bool isSidePane;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final rowId = resource.id ?? '';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final secondaryText = AppTokens.secondaryTextColor(context);
    final isVideo = resourceIsVideo(resource);
    final isArticle = resource.type == ResourceType.article;
    final typeIcon = resourceIconForType(resource, isVideo: isVideo);
    final title = resourceTitleOrUntitled(resource);
    final source = resourceSourceLabel(resource);
    final description = resourceDisplayDescription(resource);
    final isNew =
        resource.lastEditDate != null &&
        context.select((AppCubit c) => c.isNewResource(resource));
    final resourceForUi = resource.usersWhoRated == null
        ? resource.copyWith(usersWhoRated: <BaseListItem>[])
        : resource;
    final canOpen = isArticle || (resource.url?.trim().isNotEmpty ?? false);
    final openLabel = isArticle
        ? 'Read article'
        : isVideo
        ? 'Watch video'
        : resource.type == ResourceType.pdf
        ? 'Open PDF'
        : 'Open link';
    final typeLabel = isArticle
        ? 'Article'
        : isVideo
        ? 'Video'
        : resource.type == ResourceType.pdf
        ? 'PDF Guide'
        : 'Web Link';

    final accentBorder = isDark
        ? AppTokens.coralAccent.withValues(alpha: 0.72)
        : const Color(0xFFC95B3C);
    final panelColor = isDark
        ? const Color(0xFF0E2930)
        : const Color(0xFFF7F3EA);

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: FocusScope(
        child: Semantics(
          container: true,
          label: 'Details for $title',
          child: Container(
            key: Key('resourceDetailsPanel_$rowId'),
            padding: const EdgeInsets.all(AppTokens.spaceMd),
            decoration: BoxDecoration(
              color: panelColor,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              border: Border.all(color: accentBorder, width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      typeIcon,
                      size: 16,
                      color: isDark ? AppTokens.coralAccent : colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        source.isNotEmpty ? '$typeLabel · $source' : typeLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: secondaryText,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      key: Key('resourceDetailsClose_$rowId'),
                      tooltip: 'Close details',
                      constraints: const BoxConstraints(
                        minWidth: AppTokens.minTouchTarget,
                        minHeight: AppTokens.minTouchTarget,
                      ),
                      onPressed: onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      title,
                      style: AppTokens.sectionTitleStyle(context).copyWith(
                        fontSize: isSidePane ? 20 : 19,
                        height: 1.24,
                      ),
                    ),
                    if (isNew)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppTokens.coralAccent.withValues(alpha: 0.18)
                              : colors.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isDark
                                ? AppTokens.coralAccent.withValues(alpha: 0.45)
                                : colors.primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Text(
                            'New',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: isDark
                                      ? AppTokens.coralAccent
                                      : colors.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.spaceSm),
                  ContextualDictionaryText(
                    text: description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTokens.primaryTextColor(context),
                      height: 1.45,
                    ),
                  ),
                ],
                ResourceSkillChips(resource: resource),
                const SizedBox(height: AppTokens.spaceMd),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: Key('resourceDetailsOpen_$rowId'),
                    onPressed: canOpen
                        ? () => openResourceDirect(context, resource)
                        : null,
                    icon: Icon(typeIcon, size: 18),
                    label: Text(openLabel),
                  ),
                ),
                const Divider(height: AppTokens.spaceLg),
                RatingsBar(isNew: isNew, resource: resourceForUi),
                ResourceRatingButtons(
                  key: const Key('ResourceRatingButtons'),
                  resource: resourceForUi,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
