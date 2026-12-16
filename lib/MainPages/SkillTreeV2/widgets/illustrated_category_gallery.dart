import 'dart:math' as math;

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_category_illustration.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/classic_blue_gray.dart';

/// Atmospheric palette and plain-language subtitle for each category.
class _CategoryVisualSpec {
  const _CategoryVisualSpec({
    required this.glow,
    required this.mist,
    required this.riderHint,
    required this.horseHint,
    required this.figureAlignX,
  });

  final Color glow;
  final Color mist;
  final String riderHint;
  final String horseHint;
  final double figureAlignX;

  String hintFor(SkillSubject subject) =>
      subject == SkillSubject.horse ? horseHint : riderHint;
}

_CategoryVisualSpec _visualSpecFor(SkillCategory realm) {
  switch (realm) {
    case SkillCategory.Husbandry:
      return const _CategoryVisualSpec(
        glow: Color(0xFFE1D69B),
        mist: Color(0xFF809673),
        riderHint: 'Care, health and feeding',
        horseHint: 'Care, health and handling',
        figureAlignX: 0.72,
      );
    case SkillCategory.In_Hand:
      return const _CategoryVisualSpec(
        glow: Color(0xFFBBDED8),
        mist: Color(0xFF548C92),
        riderHint: 'Leading and groundwork',
        horseHint: 'Handling and ground cues',
        figureAlignX: 0.74,
      );
    case SkillCategory.Mounted:
      return const _CategoryVisualSpec(
        glow: Color(0xFFFFBB82),
        mist: Color(0xFFAF6B5B),
        riderHint: 'Balance, rhythm and turns',
        horseHint: 'Balance and response',
        figureAlignX: 0.72,
      );
    case SkillCategory.Driving:
      return const _CategoryVisualSpec(
        glow: Color(0xFFF3D49F),
        mist: Color(0xFFA48861),
        riderHint: 'Harness and carriage',
        horseHint: 'Harness and vehicle confidence',
        figureAlignX: 0.70,
      );
    case SkillCategory.Other:
      return const _CategoryVisualSpec(
        glow: Color(0xFFB4D4DF),
        mist: Color(0xFF637895),
        riderHint: 'Behavior and horsemanship',
        horseHint: 'Behavior and horsemanship',
        figureAlignX: 0.72,
      );
  }
}

// The hill behind a wrapped subtitle gets stronger on hover and focus.
// Keep the smaller text legible even over the brightest part of that artwork.
Color _categoryHintColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? const Color(0xFFDCE6E8)
    : Color.lerp(
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.onSurface,
        0.4,
      )!;

/// Final Direction D illustrated category gallery:
/// - `< 700px`: single column of full-width banners
/// - `>= 700px` landing: two columns capped at 1000px with an odd last card
///   centered at half row width
/// - [singleColumn] `true`: single-column list (e.g. desktop Category workspace
///   left column `>= 1180px`).
class IllustratedCategoryGallery extends StatelessWidget {
  const IllustratedCategoryGallery({
    super.key,
    required this.subject,
    required this.realms,
    required this.selectedRealm,
    required this.onSelectRealm,
    this.singleColumn = false,
    this.dense = false,
  });

  final SkillSubject subject;
  final List<SkillCategory> realms;
  final SkillCategory? selectedRealm;
  final ValueChanged<SkillCategory> onSelectRealm;
  final bool singleColumn;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (realms.isEmpty) return const SizedBox.shrink();

    Widget card(int index) {
      final realm = realms[index];
      return Semantics(
        sortKey: OrdinalSortKey(index.toDouble()),
        child: IllustratedCategoryCard(
          key: Key('skillTreeV2Realm_${realm.name}'),
          subject: subject,
          realm: realm,
          selected: realm == selectedRealm,
          dense: dense,
          onTap: () => onSelectRealm(realm),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final useTwoColumn =
            !singleColumn &&
            viewportWidth >= 700 &&
            constraints.maxWidth >= 600;
        const gap = 10.0;

        if (!useTwoColumn) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: dense ? 8.0 : gap,
            children: [for (var i = 0; i < realms.length; i++) card(i)],
          );
        }

        final cappedWidth = math.min<double>(constraints.maxWidth, 1000);
        final cardWidth = (cappedWidth - gap) / 2;
        final pairCount = realms.length ~/ 2;
        final hasOddTrailing = realms.length.isOdd;

        return Center(
          child: SizedBox(
            width: cappedWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (var i = 0; i < pairCount; i++)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: card(i * 2)),
                      const SizedBox(width: gap),
                      Expanded(child: card(i * 2 + 1)),
                    ],
                  ),
                if (hasOddTrailing)
                  Center(
                    child: SizedBox(
                      width: cardWidth,
                      child: card(realms.length - 1),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Atmospheric illustrated banner card for a single Skill Tree category.
class IllustratedCategoryCard extends StatefulWidget {
  const IllustratedCategoryCard({
    super.key,
    required this.subject,
    required this.realm,
    required this.selected,
    required this.onTap,
    this.dense = false,
  });

  final SkillSubject subject;
  final SkillCategory realm;
  final bool selected;
  final VoidCallback onTap;
  final bool dense;

  @override
  State<IllustratedCategoryCard> createState() =>
      _IllustratedCategoryCardState();
}

class _IllustratedCategoryCardState extends State<IllustratedCategoryCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final spec = _visualSpecFor(widget.realm);
    final label = realmDisplayLabel(widget.realm);
    final hint = spec.hintFor(widget.subject);
    final radius = BorderRadius.circular(AppTokens.radiusLg);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final active = widget.selected || _hovered || _focused;
    final bannerDecoration = categoryBannerDecoration(
      context,
      widget.realm,
      active: active,
      focused: widget.selected || _focused,
      hovered: _hovered,
    );
    final borderColor =
        bannerDecoration.border?.top.color ?? AppTokens.cardBorderDark;
    final borderWidth = widget.selected || _focused ? 1.8 : 1.0;

    final titleColor = isDark
        ? const Color(0xFFF3F6F7)
        : theme.colorScheme.onSurface;
    final subtitleColor = _categoryHintColor(theme);
    final artworkTint = isDark
        ? Color.lerp(const Color(0xFFF7F1EB), spec.glow, 0.20)!
        : Color.lerp(ClassicBlueGray.ink, const Color(0xFF0E2328), 0.35)!;

    final minHeight = widget.dense ? 84.0 : 106.0;
    final artSize = widget.dense ? 76.0 : 96.0;

    final card = Semantics(
      button: true,
      selected: widget.selected,
      child: Material(
        color: bannerDecoration.color,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (value) {
            if (_hovered != value) setState(() => _hovered = value);
          },
          onFocusChange: (value) {
            if (_focused != value) setState(() => _focused = value);
          },
          borderRadius: radius,
          child: AnimatedContainer(
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            constraints: BoxConstraints(minHeight: minHeight),
            decoration: BoxDecoration(gradient: bannerDecoration.gradient),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _HorizonContourPainter(
                      glow: spec.glow,
                      mist: spec.mist,
                      isDark: isDark,
                      active: active,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.dense
                        ? AppTokens.spaceMd
                        : AppTokens.spaceLg,
                    vertical: widget.dense
                        ? AppTokens.spaceSm
                        : AppTokens.spaceMd,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  (widget.dense
                                          ? theme.textTheme.titleSmall
                                          : theme.textTheme.titleMedium)
                                      ?.copyWith(
                                        fontSize: widget.dense ? 16 : 18,
                                        color: titleColor,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.15,
                                      ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              hint,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: widget.dense ? 13.5 : 14,
                                height: 1.3,
                                color: subtitleColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppTokens.spaceSm),
                      ExcludeSemantics(
                        child: SizedBox(
                          width: artSize,
                          height: widget.dense ? 64 : 80,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: artSize * 0.9,
                                height: artSize * 0.72,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      spec.glow.withValues(
                                        alpha: isDark
                                            ? (active ? 0.34 : 0.24)
                                            : (active ? 0.42 : 0.28),
                                      ),
                                      spec.mist.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                              SkillCategoryIllustration(
                                subject: widget.subject,
                                realm: widget.realm,
                                color: artworkTint,
                                width: artSize,
                                height: widget.dense ? 62 : 76,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return SkillTreeMotionAnchor(
      id: 'category:${widget.realm.name}',
      morphContainer: true,
      borderRadius: radius,
      decorationBuilder: (ctx) => categoryBannerDecoration(
        ctx,
        widget.realm,
        active: active,
        focused: widget.selected || _focused,
        hovered: _hovered,
      ),
      child: card,
    );
  }
}

/// Shared surface decoration for illustrated category cards and banners so
/// container-morph transitions preserve gradient, surface tint, and border.
BoxDecoration categoryBannerDecoration(
  BuildContext context,
  SkillCategory realm, {
  bool active = true,
  bool focused = false,
  bool hovered = false,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final spec = _visualSpecFor(realm);
  final baseSurface = isDark
      ? AppTokens.midnightCardTop
      : theme.colorScheme.surfaceContainerLow;
  final borderColor = focused
      ? (isDark ? AppTokens.coralAccent : theme.colorScheme.primary)
      : hovered
      ? (isDark
            ? AppTokens.coralAccent.withValues(alpha: 0.45)
            : theme.colorScheme.primary.withValues(alpha: 0.45))
      : (isDark ? AppTokens.cardBorderDark : theme.colorScheme.outlineVariant);
  return BoxDecoration(
    color: baseSurface,
    borderRadius: BorderRadius.circular(AppTokens.radiusLg),
    border: Border.all(color: borderColor, width: focused ? 1.8 : 1.0),
    gradient: LinearGradient(
      colors: [
        baseSurface,
        Color.lerp(
          baseSurface,
          spec.mist,
          isDark ? (active ? 0.32 : 0.22) : (active ? 0.22 : 0.14),
        )!,
        Color.lerp(
          baseSurface,
          spec.glow,
          isDark ? (active ? 0.20 : 0.13) : (active ? 0.26 : 0.16),
        )!,
      ],
      stops: const [0.0, 0.56, 1.0],
    ),
  );
}

/// Compact parent-category return link shown above an open Family (L3) and
/// as the leading segment of the Skill reader breadcrumb (L4). Retains a
/// crisp monochrome category silhouette alongside the category name.
class CompactCategoryParentLink extends StatelessWidget {
  const CompactCategoryParentLink({
    super.key,
    required this.subject,
    required this.realm,
    required this.onPressed,
    this.showBackChevron = true,
    this.dense = false,
  });

  final SkillSubject subject;
  final SkillCategory realm;
  final VoidCallback? onPressed;
  final bool showBackChevron;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSnapshot = SkillTreeMotionScope.isSnapshotOf(context);
    final isDark = theme.brightness == Brightness.dark;
    final foreground = isDark
        ? AppTokens.coralAccent
        : theme.colorScheme.onPrimaryContainer;
    final iconSize = dense ? 18.0 : 24.0;
    final iconHeight = dense ? 14.0 : 18.0;
    return TextButton(
      key: isSnapshot ? null : const Key('skillTreeV2BackToCategory'),
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: foreground,
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 6 : 8,
          vertical: dense ? 6 : 8,
        ),
        minimumSize: Size(dense ? 44 : 48, dense ? 44 : 48),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.compact,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showBackChevron) ...[
            const Icon(Icons.chevron_left, size: 18),
            const SizedBox(width: 4),
          ],
          ExcludeSemantics(
            child: SkillCategoryIllustration(
              subject: subject,
              realm: realm,
              color: foreground,
              width: iconSize,
              height: iconHeight,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              realmDisplayLabel(realm),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                fontSize: dense ? 14 : 15.5,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact selected-category header used below 1180px in the Category step.
/// Shows the category illustration, `< All categories` return action, and the
/// active category title without duplicating Landing subject/My skills rows.
class CompactSelectedCategoryBanner extends StatelessWidget {
  const CompactSelectedCategoryBanner({
    super.key,
    required this.subject,
    required this.realm,
    required this.onAllCategories,
  });

  final SkillSubject subject;
  final SkillCategory realm;
  final VoidCallback onAllCategories;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSnapshot = SkillTreeMotionScope.isSnapshotOf(context);
    final isDark = theme.brightness == Brightness.dark;
    final spec = _visualSpecFor(realm);
    final label = realmDisplayLabel(realm);
    final hint = spec.hintFor(subject);
    final titleColor = isDark
        ? const Color(0xFFF3F6F7)
        : theme.colorScheme.onSurface;
    final subtitleColor = _categoryHintColor(theme);
    final accent = isDark
        ? AppTokens.coralAccent
        : theme.colorScheme.onPrimaryContainer;
    final artworkTint = isDark
        ? Color.lerp(const Color(0xFFF7F1EB), spec.glow, 0.22)!
        : Color.lerp(ClassicBlueGray.ink, const Color(0xFF0E2328), 0.35)!;

    final banner = Container(
      key: isSnapshot ? null : Key('skillTreeV2Realm_${realm.name}'),
      decoration: categoryBannerDecoration(context, realm),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _HorizonContourPainter(
                glow: spec.glow,
                mist: spec.mist,
                isDark: isDark,
                active: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        key: isSnapshot
                            ? null
                            : const Key('skillTreeV2AllCategories'),
                        onPressed: onAllCategories,
                        style: TextButton.styleFrom(
                          foregroundColor: accent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          minimumSize: const Size(48, 48),
                          tapTargetSize: MaterialTapTargetSize.padded,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.chevron_left, size: 18),
                        label: Text(
                          'All categories',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          label,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 24,
                            color: titleColor,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 4),
                        child: Text(
                          hint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14,
                            color: subtitleColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                ExcludeSemantics(
                  child: SizedBox(
                    width: 84,
                    height: 70,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 72,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                spec.glow.withValues(
                                  alpha: isDark ? 0.32 : 0.38,
                                ),
                                spec.mist.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                        SkillCategoryIllustration(
                          subject: subject,
                          realm: realm,
                          color: artworkTint,
                          width: 78,
                          height: 64,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return SkillTreeMotionAnchor(
      id: 'category:${realm.name}',
      morphContainer: true,
      zOrder: 2,
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      decorationBuilder: (ctx) => categoryBannerDecoration(ctx, realm),
      child: banner,
    );
  }
}

/// Compact desktop category strip shown inside the left workspace pane when
/// reading a category-entered skill (`>= 1180px`), kept off `< 1180px`.
class DesktopCategorySwitchStrip extends StatelessWidget {
  const DesktopCategorySwitchStrip({
    super.key,
    required this.subject,
    required this.realms,
    required this.selectedRealm,
    required this.openSkillRealm,
    required this.onSelectRealm,
    required this.onAllCategories,
  });

  final SkillSubject subject;
  final List<SkillCategory> realms;
  final SkillCategory selectedRealm;
  final SkillCategory? openSkillRealm;
  final ValueChanged<SkillCategory> onSelectRealm;
  final VoidCallback onAllCategories;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark
        ? AppTokens.coralAccent
        : theme.colorScheme.onPrimaryContainer;
    final surface = isDark
        ? AppTokens.midnightCardTop
        : theme.colorScheme.surfaceContainerLow;
    final border = isDark
        ? AppTokens.cardBorderDark
        : theme.colorScheme.outlineVariant;
    final activeOpenSkillRealm = openSkillRealm;
    final drifted =
        activeOpenSkillRealm != null && activeOpenSkillRealm != selectedRealm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppTokens.spaceSm,
      children: [
        Row(
          children: [
            TextButton.icon(
              key: const Key('skillTreeV2AllCategories'),
              onPressed: onAllCategories,
              style: TextButton.styleFrom(
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.chevron_left, size: 18),
              label: const Text('All categories'),
            ),
            const Spacer(),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < realms.length; i++)
              Semantics(
                sortKey: OrdinalSortKey(i.toDouble()),
                child: _DesktopCategoryChip(
                  key: Key('skillTreeV2Realm_${realms[i].name}'),
                  subject: subject,
                  realm: realms[i],
                  selected: realms[i] == selectedRealm,
                  accent: accent,
                  surface: surface,
                  border: border,
                  onTap: () => onSelectRealm(realms[i]),
                ),
              ),
          ],
        ),
        if (drifted)
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              key: const Key('skillTreeV2ReturnToSkillCategory'),
              avatar: Icon(Icons.arrow_back, size: 16, color: accent),
              label: Text(
                'Return to ${realmDisplayLabel(activeOpenSkillRealm)}',
                style: TextStyle(color: accent, fontWeight: FontWeight.w600),
              ),
              onPressed: () => onSelectRealm(activeOpenSkillRealm),
            ),
          ),
      ],
    );
  }
}

class _DesktopCategoryChip extends StatelessWidget {
  const _DesktopCategoryChip({
    super.key,
    required this.subject,
    required this.realm,
    required this.selected,
    required this.accent,
    required this.surface,
    required this.border,
    required this.onTap,
  });

  final SkillSubject subject;
  final SkillCategory realm;
  final bool selected;
  final Color accent;
  final Color surface;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = realmDisplayLabel(realm);
    final fg = selected ? accent : theme.colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? Color.alphaBlend(accent.withValues(alpha: 0.14), surface)
            : surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? accent : border,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: SkillCategoryIllustration(
                      subject: subject,
                      realm: realm,
                      color: fg,
                      width: 22,
                      height: 20,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HorizonContourPainter extends CustomPainter {
  const _HorizonContourPainter({
    required this.glow,
    required this.mist,
    required this.isDark,
    required this.active,
  });

  final Color glow;
  final Color mist;
  final bool isDark;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final backHill = Path()
      ..moveTo(0, size.height * 0.80)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.60,
        size.width * 0.58,
        size.height * 0.72,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.80,
        size.width,
        size.height * 0.58,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final frontHill = Path()
      ..moveTo(0, size.height * 0.88)
      ..quadraticBezierTo(
        size.width * 0.34,
        size.height * 0.72,
        size.width * 0.68,
        size.height * 0.82,
      )
      ..quadraticBezierTo(
        size.width * 0.88,
        size.height * 0.87,
        size.width,
        size.height * 0.75,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas
      ..drawPath(
        backHill,
        Paint()
          ..color = mist.withValues(
            alpha: isDark ? (active ? 0.18 : 0.12) : (active ? 0.16 : 0.10),
          ),
      )
      ..drawPath(
        frontHill,
        Paint()
          ..color = glow.withValues(
            alpha: isDark ? (active ? 0.12 : 0.08) : (active ? 0.14 : 0.08),
          ),
      );
  }

  @override
  bool shouldRepaint(covariant _HorizonContourPainter oldDelegate) =>
      oldDelegate.glow != glow ||
      oldDelegate.mist != mist ||
      oldDelegate.isDark != isDark ||
      oldDelegate.active != active;
}
