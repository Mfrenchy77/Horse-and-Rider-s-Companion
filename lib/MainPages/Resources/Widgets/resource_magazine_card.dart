import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/app.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_info_bar.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/Constants/color_constants.dart';

/// Editorial presentation density for desktop and wide-tablet resource feeds.
enum ResourceMagazineCardVariant { lead, supporting }

/// Editorial card for wide Resources layouts (`>= 900px`):
/// - Tapping the primary content opens the resource directly via
///   [openResourceDirect].
/// - A separate `Details` button selects or toggles the details pane.
class ResourceMagazineCard extends StatefulWidget {
  const ResourceMagazineCard({
    super.key,
    required this.resource,
    required this.variant,
    required this.selected,
    required this.onToggleDetails,
    this.detailsFocusNode,
    this.anchorKey,
    this.surfaceColor,
    this.surfaceGradient,
  });

  final Resource resource;
  final ResourceMagazineCardVariant variant;
  final bool selected;
  final VoidCallback onToggleDetails;
  final FocusNode? detailsFocusNode;
  final GlobalKey? anchorKey;
  final Color? surfaceColor;
  final Gradient? surfaceGradient;

  @override
  State<ResourceMagazineCard> createState() => _ResourceMagazineCardState();
}

class _ResourceMagazineCardState extends State<ResourceMagazineCard> {
  String? _failedImageUrl;

  @override
  void didUpdateWidget(covariant ResourceMagazineCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldUrl = resourcePrimaryImageUrl(oldWidget.resource);
    final nextUrl = resourcePrimaryImageUrl(widget.resource);
    if (oldUrl != nextUrl && _failedImageUrl != null) {
      _failedImageUrl = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final resource = widget.resource;
    final rowId = resource.id ?? '';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final primaryText = AppTokens.primaryTextColor(context);
    final secondaryText = AppTokens.secondaryTextColor(context);
    final isVideo = resourceIsVideo(resource);
    final typeIcon = resourceIconForType(resource, isVideo: isVideo);
    final title = resourceTitleOrUntitled(resource);
    final description = resourceDisplayDescription(resource);
    final source = resourceSourceLabel(resource);
    final isNew =
        resource.lastEditDate != null &&
        context.select((AppCubit c) => c.isNewResource(resource));
    final imageUrl = resourcePrimaryImageUrl(resource);
    final hasImage =
        imageUrl != null &&
        _failedImageUrl != imageUrl &&
        !ResourceInfoBar.hasFailedImageUrl(imageUrl);
    final canOpen = canOpenResourceDirect(resource);
    final openActionLabel = resourceOpenActionLabel(resource);
    final typePillLabel = resourceTypeLabel(resource);

    final selectedBorderColor = isDark
        ? AppTokens.coralAccent
        : const Color(0xFFC95B3C);
    final selectedTextColor = isDark
        ? AppTokens.coralAccent
        : const Color(0xFFA23E24);
    final selectedWashColor = isDark
        ? AppTokens.coralAccent.withValues(alpha: 0.11)
        : ColorConst.mainAccentDark.withValues(alpha: 0.13);
    final baseSurfaceColor =
        widget.surfaceColor ??
        (isDark ? const Color(0xFF0E2930) : const Color(0xFFF6F2E8));
    final selectedPillBg = isDark
        ? AppTokens.coralAccent
        : const Color(0xFFA23E24);
    final selectedPillFg = isDark ? AppTokens.coralText : Colors.white;
    final restingBorderColor = isDark
        ? const Color(0x3D628388)
        : const Color(0x2B17373C);

    final isLead = widget.variant == ResourceMagazineCardVariant.lead;
    final titleStyle = AppTokens.sectionTitleStyle(
      context,
    ).copyWith(fontSize: isLead ? 21 : 17.5, height: 1.24, color: primaryText);
    final descStyle = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: secondaryText, height: 1.4);

    Widget buildImageWidget({
      required BorderRadius radius,
      required double height,
      double? width,
    }) {
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          width: width ?? double.infinity,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ResourceImage(
                url: imageUrl!,
                resourceUrl: resource.url,
                borderRadius: radius,
                alignment: const Alignment(0, -0.45),
                fallbackIcon: typeIcon,
                onLoadFailed: () {
                  ResourceInfoBar.rememberFailedImageUrl(imageUrl);
                  if (mounted && _failedImageUrl != imageUrl) {
                    setState(() => _failedImageUrl = imageUrl);
                  }
                },
              ),
              if (isVideo)
                const Center(
                  child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                    child: Icon(Icons.play_arrow),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final metadataRow = Row(
      children: [
        Icon(
          typeIcon,
          size: 15,
          color: isDark ? AppTokens.coralAccent : colors.primary,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            source.isNotEmpty ? '$typePillLabel · $source' : typePillLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: secondaryText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );

    final titleBlock = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          title,
          maxLines: isLead ? 3 : 2,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        ),
        if (isNew)
          DecoratedBox(
            key: Key('resourceNewBadge_$rowId'),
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                'New',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isDark
                      ? AppTokens.coralAccent
                      : colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );

    final Widget primaryBody;
    if (isLead) {
      primaryBody = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasImage) ...[
            LayoutBuilder(
              builder: (context, constraints) => buildImageWidget(
                radius: BorderRadius.circular(AppTokens.radiusMd),
                height: (constraints.maxWidth * 0.46).clamp(200.0, 310.0),
              ),
            ),
            const SizedBox(height: 14),
          ],
          metadataRow,
          const SizedBox(height: 8),
          titleBlock,
          if (description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              description,
              maxLines: hasImage ? 3 : 4,
              overflow: TextOverflow.ellipsis,
              style: descStyle,
            ),
          ],
        ],
      );
    } else if (hasImage) {
      primaryBody = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                metadataRow,
                const SizedBox(height: 6),
                titleBlock,
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: descStyle,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          buildImageWidget(
            radius: BorderRadius.circular(AppTokens.radiusSm),
            width: 112,
            height: 84,
          ),
        ],
      );
    } else {
      primaryBody = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          metadataRow,
          const SizedBox(height: 6),
          titleBlock,
          if (description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: descStyle,
            ),
          ],
        ],
      );
    }

    final detailsButton = TextButton(
      key: Key('resourceDetailsToggle_$rowId'),
      focusNode: widget.detailsFocusNode,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        foregroundColor: widget.selected ? selectedTextColor : secondaryText,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        alignment: Alignment.centerLeft,
      ),
      onPressed: widget.onToggleDetails,
      child: Semantics(
        selected: widget.selected,
        expanded: widget.selected,
        label: widget.selected
            ? 'Hide details for $title'
            : 'Show details for $title',
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.selected ? 'Hide details' : 'Details',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: widget.selected ? selectedTextColor : secondaryText,
                  fontWeight:
                      widget.selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                widget.selected
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: widget.selected ? selectedTextColor : secondaryText,
              ),
            ],
          ),
        ),
      ),
    );

    final selectedBadge = DecoratedBox(
      key: Key('resourceSelectedBadge_$rowId'),
      decoration: BoxDecoration(
        color: selectedPillBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check, size: 14, color: selectedPillFg),
            const SizedBox(width: 4),
            Text(
              'Selected',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selectedPillFg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );

    final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

    return AnimatedContainer(
      key: widget.anchorKey,
      duration: AppTokens.motionDuration(context),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: widget.selected
            ? Color.alphaBlend(selectedWashColor, baseSurfaceColor)
            : (widget.surfaceGradient == null ? baseSurfaceColor : null),
        gradient: widget.selected ? null : widget.surfaceGradient,
        borderRadius: cardRadius,
        border: Border.all(
          color: widget.selected ? selectedBorderColor : restingBorderColor,
          width: widget.selected ? 2 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              button: canOpen,
              enabled: canOpen,
              excludeSemantics: true,
              onTap: canOpen
                  ? () => openResourceDirect(context, resource)
                  : null,
              label: isNew
                  ? '$title. New. $openActionLabel'
                  : '$title. $openActionLabel',
              child: InkWell(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppTokens.radiusLg - 1),
                ),
                hoverColor: AppTokens.hoverOverlay(context),
                highlightColor: AppTokens.pressOverlay(context),
                focusColor: AppTokens.focusOverlay(context),
                splashColor: AppTokens.pressOverlay(context),
                onTap: () => openResourceDirect(context, resource),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isLead ? 18 : 16,
                    isLead ? 18 : 14,
                    isLead ? 18 : 16,
                    8,
                  ),
                  child: primaryBody,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isLead ? 8 : 6,
                0,
                isLead ? 10 : 8,
                8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        detailsButton,
                        if (widget.selected) selectedBadge,
                      ],
                    ),
                  ),
                  ResourceOverflowActionButton(resource: resource),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
