import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/share_helper.dart';
import 'package:horseandriderscompanion/Utilities/share_helper_stub.dart'
    if (dart.library.js_interop) 'package:horseandriderscompanion/Utilities/share_helper_web.dart';

/// Guest-readable Term of the Week card shown on the Dictionary landing view.
///
/// Uses the existing App Dark/light surface card, quiet diamond divider
/// (`AppOrnamentalDivider`, excluded from semantics), selectable copy, an
/// **Explore the term** canonical link, and explicit share / copy text & link
/// controls.
class TermOfTheWeekCard extends StatelessWidget {
  const TermOfTheWeekCard({super.key, required this.edition, this.onExplore});

  final TermOfTheWeekEdition edition;
  final VoidCallback? onExplore;

  String _resolveCanonicalUrl() {
    final origin = resolveShareOrigin();
    final path = edition.canonicalPath.startsWith('/')
        ? edition.canonicalPath
        : '/${edition.canonicalPath}';
    return '$origin$path';
  }

  String _shareTextWithUrl(String url) {
    final caption = edition.shareCaption.trim();
    if (caption.contains(url) ||
        caption.contains('horseandriderscompanion.com/Dictionary/')) {
      return caption;
    }
    return '$caption\n$url';
  }

  Future<void> _shareEdition(BuildContext context) async {
    final url = _resolveCanonicalUrl();
    final copyText = _shareTextWithUrl(url);
    final nativeHandler = debugNativeShareOverride ?? tryNativeWebShare;
    final shared = await nativeHandler(
      title: 'Term of the Week: ${edition.term}',
      url: url,
      text: copyText,
    );
    if (shared || !context.mounted) return;

    await showAppGlassDialog<void>(
      context: context,
      builder: (dialogContext) => AppGlassDialog(
        key: const Key('termOfTheWeekShareDialog'),
        title: const Text('Share Term of the Week'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTokens.spaceSm,
            children: [
              Text(
                'Copy the text and canonical Dictionary link to share.',
                style: Theme.of(dialogContext).textTheme.bodyMedium,
              ),
              Container(
                padding: const EdgeInsets.all(AppTokens.spaceSm),
                decoration: BoxDecoration(
                  color: Theme.of(
                    dialogContext,
                  ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  border: Border.all(
                    color: Theme.of(dialogContext).dividerColor,
                  ),
                ),
                child: SelectableText(
                  copyText,
                  key: const Key('termOfTheWeekShareCaptionText'),
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            key: const Key('termOfTheWeekCopyTextAndLinkButton'),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy text and link'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: copyText));
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Term text and link copied to clipboard'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = AppTokens.primaryTextColor(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final eyebrowColor = isDark
        ? AppTokens.warningDark
        : theme.colorScheme.primary;
    final aka = edition.alsoKnownAs?.trim();

    return AppSurfaceCard(
      key: const Key('termOfTheWeekCard'),
      frameStyle: AppCardFrameStyle.doubleLedger,
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'TERM OF THE WEEK',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: eyebrowColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceXs),
            Text(
              edition.term,
              key: const Key('termOfTheWeekTitle'),
              style: AppTokens.sectionTitleStyle(
                context,
              ).copyWith(fontSize: 26, height: 1.18),
            ),
            if (aka != null && aka.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Also known as $aka',
                key: const Key('termOfTheWeekAka'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              edition.definition,
              key: const Key('termOfTheWeekDefinition'),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: primary,
                height: 1.5,
              ),
            ),
            const AppOrnamentalDivider(
              padding: EdgeInsets.symmetric(vertical: AppTokens.spaceSm),
            ),
            Text(
              'Notice this',
              style: theme.textTheme.labelMedium?.copyWith(
                color: eyebrowColor,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              edition.noticeThis,
              key: const Key('termOfTheWeekNoticeThis'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: primary,
                height: 1.48,
              ),
            ),
            const SizedBox(height: AppTokens.spaceMd),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceXs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('termOfTheWeekExploreButton'),
                  onPressed:
                      onExplore ?? () => context.go(edition.canonicalPath),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text('Explore the term'),
                ),
                OutlinedButton.icon(
                  key: const Key('termOfTheWeekShareButton'),
                  onPressed: () => _shareEdition(context),
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: const Text('Share'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
