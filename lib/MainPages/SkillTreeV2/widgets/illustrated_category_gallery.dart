import 'dart:math' as math;

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_category_illustration.dart';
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final useTwoColumn =
            !singleColumn &&
            viewportWidth >= 700 &&
            constraints.maxWidth >= 600;
        const gap = 12.0;

        if (!useTwoColumn) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: dense ? 8.0 : gap,
            children: [
              for (var i = 0; i < realms.length; i++)
                Semantics(
                  sortKey: OrdinalSortKey(i.toDouble()),
                  child: IllustratedCategoryCard(
                    key: Key('skillTreeV2Realm_${realms[i].name}'),
                    subject: subject,
                    realm: realms[i],
                    selected: realms[i] == selectedRealm,
                    dense: dense,
                    onTap: () => onSelectRealm(realms[i]),
                  ),
                ),
            ],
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
                      Expanded(
                        child: IllustratedCategoryCard(
                          key: Key('skillTreeV2Realm_${realms[i * 2].name}'),
                          subject: subject,
                          realm: realms[i * 2],
                          selected: realms[i * 2] == selectedRealm,
                          dense: dense,
                          onTap: () => onSelectRealm(realms[i * 2]),
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: IllustratedCategoryCard(
                          key: Key(
                            'skillTreeV2Realm_${realms[i * 2 + 1].name}',
                          ),
                          subject: subject,
                          realm: realms[i * 2 + 1],
                          selected: realms[i * 2 + 1] == selectedRealm,
                          dense: dense,
                          onTap: () => onSelectRealm(realms[i * 2 + 1]),
                        ),
                      ),
                    ],
                  ),
                if (hasOddTrailing)
                  Center(
                    child: SizedBox(
                      width: cardWidth,
                      child: IllustratedCategoryCard(
                        key: Key('skillTreeV2Realm_${realms.last.name}'),
                        subject: subject,
                        realm: realms.last,
                        selected: realms.last == selectedRealm,
                        dense: dense,
                        onTap: () => onSelectRealm(realms.last),
                      ),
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

    final baseSurface = isDark
        ? AppTokens.midnightCardTop
        : theme.colorScheme.surfaceContainerLow;
    final borderColor = widget.selected
        ? (isDark ? AppTokens.coralAccent : theme.colorScheme.primary)
        : _focused
        ? (isDark ? AppTokens.coralAccent : theme.colorScheme.primary)
        : _hovered
        ? (isDark
              ? AppTokens.coralAccent.withValues(alpha: 0.45)
              : theme.colorScheme.primary.withValues(alpha: 0.45))
        : (isDark
              ? AppTokens.cardBorderDark
              : theme.colorScheme.outlineVariant);

    final titleColor = isDark
        ? const Color(0xFFF3F6F7)
        : theme.colorScheme.onSurface;
    final subtitleColor = isDark
        ? const Color(0xFFC2D0D3)
        : theme.colorScheme.onSurfaceVariant;
    final artworkTint = isDark
        ? Color.lerp(const Color(0xFFF7F1EB), spec.glow, 0.20)!
        : Color.lerp(ClassicBlueGray.ink, const Color(0xFF0E2328), 0.35)!;

    final minHeight = widget.dense ? 84.0 : 106.0;
    final artSize = widget.dense ? 76.0 : 96.0;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: '$label. $hint',
      child: Material(
        color: baseSurface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: borderColor,
            width: widget.selected || _focused ? 1.8 : 1.0,
          ),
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
            decoration: BoxDecoration(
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
            ),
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
                              style: theme.textTheme.bodySmall?.copyWith(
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
    final isDark = theme.brightness == Brightness.dark;
    final spec = _visualSpecFor(realm);
    final label = realmDisplayLabel(realm);
    final hint = spec.hintFor(subject);
    final baseSurface = isDark
        ? AppTokens.midnightCardTop
        : theme.colorScheme.surfaceContainerLow;
    final borderColor = isDark
        ? AppTokens.cardBorderDark
        : theme.colorScheme.outlineVariant;
    final titleColor = isDark
        ? const Color(0xFFF3F6F7)
        : theme.colorScheme.onSurface;
    final subtitleColor = isDark
        ? const Color(0xFFC2D0D3)
        : theme.colorScheme.onSurfaceVariant;
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
    final artworkTint = isDark
        ? Color.lerp(const Color(0xFFF7F1EB), spec.glow, 0.22)!
        : Color.lerp(ClassicBlueGray.ink, const Color(0xFF0E2328), 0.35)!;

    return Container(
      key: Key('skillTreeV2Realm_${realm.name}'),
      decoration: BoxDecoration(
        color: baseSurface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: borderColor),
        gradient: LinearGradient(
          colors: [
            baseSurface,
            Color.lerp(baseSurface, spec.mist, isDark ? 0.26 : 0.16)!,
            Color.lerp(baseSurface, spec.glow, isDark ? 0.16 : 0.20)!,
          ],
          stops: const [0.0, 0.56, 1.0],
        ),
      ),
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
                        key: const Key('skillTreeV2AllCategories'),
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
                        label: const Text('All categories'),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          label,
                          style: theme.textTheme.titleLarge?.copyWith(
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
                          style: theme.textTheme.bodySmall?.copyWith(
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
    final accent = isDark ? AppTokens.coralAccent : theme.colorScheme.primary;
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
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
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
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
      label: label,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.14) : surface,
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
            constraints: const BoxConstraints(minHeight: 40),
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
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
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
