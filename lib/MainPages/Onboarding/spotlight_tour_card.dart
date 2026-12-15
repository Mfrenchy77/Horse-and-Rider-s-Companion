import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:overmark/overmark.dart';

/// Shared Overmark explanation card used by all guided tours.
///
/// Constrains height to the available viewport, keeps the header and
/// Back/Next/Finish footer pinned so navigation controls are never clipped on
/// narrow or short mobile screens, and triggers a coalesced post-layout
/// refresh on [overlayContext] whenever viewport metrics change so spotlight
/// cutouts follow relocated targets in both debug and minified release builds.
class SpotlightTourCard extends StatefulWidget {
  const SpotlightTourCard({
    super.key,
    required this.badgeLabel,
    required this.details,
    this.overlayContext,
    this.onPrimaryPressed,
    this.cardKey,
    this.skipKey,
    this.backKey,
    this.nextKey,
  });

  final String badgeLabel;
  final OvermarkStepDetails details;
  final BuildContext? overlayContext;
  final VoidCallback? onPrimaryPressed;
  final Key? cardKey;
  final Key? skipKey;
  final Key? backKey;
  final Key? nextKey;

  /// Computes a safe [OvermarkTheme.cardMargin] that respects `SafeArea` and
  /// avoids overlapping the mobile bottom navigation bar.
  static EdgeInsets themeCardMargin(BuildContext context) {
    final media = MediaQuery.of(context);
    final isCompact = media.size.width < 600;
    return EdgeInsets.fromLTRB(
      AppTokens.spaceMd,
      AppTokens.spaceMd,
      AppTokens.spaceMd,
      isCompact ? 88 : AppTokens.spaceLg,
    );
  }

  @override
  State<SpotlightTourCard> createState() => _SpotlightTourCardState();
}

class _SpotlightTourCardState extends State<SpotlightTourCard>
    with WidgetsBindingObserver {
  Size? _lastSize;
  EdgeInsets? _lastPadding;
  TextScaler? _lastTextScaler;
  bool _refreshScheduled = false;
  int _settleFollowupCount = 0;
  int _nullAnchorWaitCount = 0;

  static const int _maxSettleFollowups = 2;
  static const int _maxNullAnchorWaits = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final changed =
        (_lastSize != null && _lastSize != size) ||
        (_lastPadding != null && _lastPadding != padding) ||
        (_lastTextScaler != null && _lastTextScaler != textScaler);
    _lastSize = size;
    _lastPadding = padding;
    _lastTextScaler = textScaler;
    if (changed) {
      _settleFollowupCount = 0;
      _nullAnchorWaitCount = 0;
      _scheduleOverlayRefresh();
    }
  }

  @override
  void didUpdateWidget(covariant SpotlightTourCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.details.index != oldWidget.details.index) {
      _settleFollowupCount = 0;
      _nullAnchorWaitCount = 0;
    }
  }

  @override
  void didChangeMetrics() {
    _settleFollowupCount = 0;
    _nullAnchorWaitCount = 0;
    _scheduleOverlayRefresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _markOverlayNeedsBuild() {
    final overlayCtx = widget.overlayContext;
    if (overlayCtx is Element && overlayCtx.mounted) {
      overlayCtx.markNeedsBuild();
    }
  }

  bool _anchorMovedFromShownRect() {
    final liveRect = widget.details.step.resolveRect();
    if (liveRect == null) return false;
    return (liveRect.center - widget.details.anchorRect.center).distance > 1.5;
  }

  void _scheduleOverlayRefresh() {
    if (_refreshScheduled || !mounted) return;
    _refreshScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted) return;
      if (widget.details.step.anchorKey.currentContext == null &&
          _nullAnchorWaitCount < _maxNullAnchorWaits) {
        _nullAnchorWaitCount++;
        _scheduleOverlayRefresh();
        return;
      }
      _nullAnchorWaitCount = 0;
      _markOverlayNeedsBuild();
      if (_settleFollowupCount < _maxSettleFollowups &&
          _anchorMovedFromShownRect()) {
        _settleFollowupCount++;
        _scheduleOverlayRefresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppTokens.accentColor(context);
    final media = MediaQuery.of(context);
    final availableHeight =
        media.size.height -
        media.padding.vertical -
        (media.size.width < 600 ? 112 : 48);
    final maxCardHeight = availableHeight.clamp(190.0, 340.0);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 360,
        maxHeight: maxCardHeight,
      ),
      child: AppSurfaceCard(
        key: widget.cardKey,
        useDoubleGradient: true,
        padding: const EdgeInsets.all(AppTokens.spaceMd),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.spaceSm,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.badgeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.spaceXs),
                if (!widget.details.isLast)
                  TextButton(
                    key: widget.skipKey,
                    onPressed: widget.details.skip,
                    style: TextButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Skip'),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.details.step.title ?? '',
                      style: AppTokens.sectionTitleStyle(
                        context,
                      ).copyWith(fontSize: 18),
                    ),
                    const SizedBox(height: AppTokens.spaceXs),
                    Text(
                      widget.details.step.message ?? '',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTokens.secondaryTextColor(context),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppTokens.spaceMd),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: AppTokens.spaceSm,
              children: [
                if (!widget.details.isFirst)
                  OutlinedButton(
                    key: widget.backKey,
                    onPressed: widget.details.previous,
                    child: const Text('Back'),
                  ),
                FilledButton(
                  key: widget.nextKey,
                  onPressed: widget.onPrimaryPressed ?? widget.details.next,
                  child: Text(widget.details.isLast ? 'Finish' : 'Next'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
