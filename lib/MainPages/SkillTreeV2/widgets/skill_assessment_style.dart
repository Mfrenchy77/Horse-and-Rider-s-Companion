import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/classic_blue_gray.dart';

/// Visual classification for a skill difficulty level or assessment control.
enum SkillAssessmentVisualKind { notStarted, learning, proficient, verified }

/// Shared contrast-checked styling for Skill Tree 2.0 assessment buttons,
/// detail status indicators, and family-row difficulty pills across Dark and
/// Light themes.
class SkillAssessmentStyle {
  const SkillAssessmentStyle({
    required this.kind,
    required this.pillBackground,
    this.pillGradient,
    required this.pillBorder,
    required this.pillForeground,
    required this.pillIconColor,
    required this.pillShadows,
    this.prominentShadows = const [],
    required this.pillIcon,
    required this.chipBackground,
    required this.chipSelectedBackground,
    required this.chipBorder,
    required this.chipSelectedBorder,
    required this.chipBorderWidth,
    required this.chipForeground,
    required this.chipSelectedForeground,
    required this.chipIcon,
    required this.chipSelectedIcon,
  });

  factory SkillAssessmentStyle.forLevel(
    BuildContext context, {
    required LevelState? selfState,
    bool verified = false,
  }) => SkillAssessmentStyle.of(
    context,
    classify(selfState: selfState, verified: verified),
  );

  factory SkillAssessmentStyle.of(
    BuildContext context,
    SkillAssessmentVisualKind kind,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    switch (kind) {
      case SkillAssessmentVisualKind.notStarted:
        return SkillAssessmentStyle(
          kind: kind,
          pillBackground: isDark
              ? theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                )
              : ClassicBlueGray.surfaceHigh.withValues(alpha: 0.72),
          pillBorder: isDark
              ? AppTokens.cardBorderDark
              : ClassicBlueGray.outline,
          pillForeground: isDark
              ? AppTokens.secondaryTextDark
              : ClassicBlueGray.muted,
          pillIconColor: isDark
              ? AppTokens.secondaryTextDark
              : ClassicBlueGray.muted,
          pillShadows: const [],
          pillIcon: null,
          chipBackground: isDark
              ? AppTokens.midnightButtonFill
              : ClassicBlueGray.surface,
          chipSelectedBackground: isDark
              ? AppTokens.midnightButtonFill
              : ClassicBlueGray.surface,
          chipBorder: isDark
              ? AppTokens.midnightButtonBorder
              : ClassicBlueGray.outline,
          chipSelectedBorder: isDark
              ? AppTokens.midnightButtonBorder
              : ClassicBlueGray.outline,
          chipBorderWidth: 1,
          chipForeground: isDark
              ? AppTokens.primaryTextDark
              : ClassicBlueGray.ink,
          chipSelectedForeground: isDark
              ? AppTokens.primaryTextDark
              : ClassicBlueGray.ink,
          chipIcon: Icons.radio_button_unchecked_rounded,
          chipSelectedIcon: Icons.radio_button_unchecked_rounded,
        );

      case SkillAssessmentVisualKind.learning:
        final learningFg = isDark
            ? const Color(0xFF9CD8E8)
            : const Color(0xFF154954);
        return SkillAssessmentStyle(
          kind: kind,
          pillBackground: isDark
              ? AppTokens.infoDark.withValues(alpha: 0.20)
              : const Color(0xFFD6ECEF),
          pillBorder: isDark
              ? AppTokens.infoDark.withValues(alpha: 0.65)
              : const Color(0xFF2B6B77).withValues(alpha: 0.60),
          pillForeground: learningFg,
          pillIconColor: learningFg,
          pillShadows: const [],
          pillIcon: Icons.school_rounded,
          chipBackground: isDark
              ? AppTokens.midnightButtonFill
              : ClassicBlueGray.surface,
          chipSelectedBackground: isDark
              ? const Color(0xFF1B5B68)
              : const Color(0xFF1F5D6A),
          chipBorder: isDark
              ? AppTokens.infoDark.withValues(alpha: 0.42)
              : const Color(0xFF2B6B77).withValues(alpha: 0.45),
          chipSelectedBorder: isDark
              ? AppTokens.infoDark
              : const Color(0xFF123F49),
          chipBorderWidth: 1.6,
          chipForeground: isDark
              ? AppTokens.primaryTextDark
              : ClassicBlueGray.ink,
          chipSelectedForeground: isDark
              ? AppTokens.primaryTextDark
              : Colors.white,
          chipIcon: Icons.school_outlined,
          chipSelectedIcon: Icons.check_rounded,
        );

      case SkillAssessmentVisualKind.proficient:
        final proficientFg = isDark
            ? const Color(0xFFFFC2B0)
            : ClassicBlueGray.selectedInk;
        return SkillAssessmentStyle(
          kind: kind,
          pillBackground: isDark
              ? AppTokens.coralAccent.withValues(alpha: 0.20)
              : ClassicBlueGray.selected,
          pillBorder: isDark
              ? AppTokens.coralAccent.withValues(alpha: 0.68)
              : ClassicBlueGray.coral.withValues(alpha: 0.58),
          pillForeground: proficientFg,
          pillIconColor: proficientFg,
          pillShadows: const [],
          pillIcon: Icons.check_circle_rounded,
          chipBackground: isDark
              ? AppTokens.midnightButtonFill
              : ClassicBlueGray.surface,
          chipSelectedBackground: isDark
              ? AppTokens.coralAccent
              : ClassicBlueGray.coral,
          chipBorder: isDark
              ? AppTokens.coralAccent.withValues(alpha: 0.42)
              : ClassicBlueGray.coral.withValues(alpha: 0.45),
          chipSelectedBorder: isDark
              ? const Color(0xFFFFCFC0)
              : const Color(0xFF7A3025),
          chipBorderWidth: 1.8,
          chipForeground: isDark
              ? AppTokens.primaryTextDark
              : ClassicBlueGray.ink,
          chipSelectedForeground: isDark ? AppTokens.coralText : Colors.white,
          chipIcon: Icons.check_circle_outline_rounded,
          chipSelectedIcon: Icons.check_circle_rounded,
        );

      case SkillAssessmentVisualKind.verified:
        final verifiedBg = isDark
            ? const Color(0x47F4C44E)
            : const Color(0xFFFBE6A2);
        final verifiedGradient = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0x59FFD86B), Color(0x36D4961E)]
              : const [Color(0xFFFFF5CC), Color(0xFFF5D46B)],
        );
        final verifiedBorder = isDark
            ? const Color(0xFFFFD86B)
            : const Color(0xFFC4880E);
        const verifiedFgDark = Color(0xFFFFF4CC);
        const verifiedFgLight = Color(0xFF3D2800);
        final verifiedFg = isDark ? verifiedFgDark : verifiedFgLight;
        final verifiedIcon = isDark
            ? const Color(0xFFFFD95A)
            : const Color(0xFFAD6E00);
        return SkillAssessmentStyle(
          kind: kind,
          pillBackground: verifiedBg,
          pillGradient: verifiedGradient,
          pillBorder: verifiedBorder,
          pillForeground: verifiedFg,
          pillIconColor: verifiedIcon,
          pillShadows: [
            BoxShadow(
              color:
                  (isDark ? const Color(0xFFFFD454) : const Color(0xFFD99B1E))
                      .withValues(alpha: isDark ? 0.42 : 0.34),
              blurRadius: isDark ? 10 : 8,
              spreadRadius: 0.5,
            ),
            BoxShadow(
              color:
                  (isDark ? const Color(0xFFF2B830) : const Color(0xFFE0A82E))
                      .withValues(alpha: isDark ? 0.22 : 0.18),
              blurRadius: isDark ? 16 : 14,
              spreadRadius: 0.5,
            ),
          ],
          prominentShadows: [
            BoxShadow(
              color:
                  (isDark ? const Color(0xFFFFD454) : const Color(0xFFD49415))
                      .withValues(alpha: isDark ? 0.50 : 0.40),
              blurRadius: isDark ? 12 : 10,
              spreadRadius: isDark ? 1 : 0.5,
            ),
            BoxShadow(
              color:
                  (isDark ? const Color(0xFFE8A825) : const Color(0xFFE0A82E))
                      .withValues(alpha: isDark ? 0.28 : 0.24),
              blurRadius: isDark ? 22 : 18,
              spreadRadius: 1,
            ),
          ],
          pillIcon: Icons.verified,
          chipBackground: isDark
              ? AppTokens.midnightButtonFill
              : ClassicBlueGray.surface,
          chipSelectedBackground: isDark
              ? const Color(0x54F4C44E)
              : const Color(0xFFF8DC7C),
          chipBorder: verifiedBorder,
          chipSelectedBorder: isDark
              ? const Color(0xFFFFE28A)
              : const Color(0xFFA86F00),
          chipBorderWidth: 1.85,
          chipForeground: verifiedFg,
          chipSelectedForeground: verifiedFg,
          chipIcon: Icons.verified,
          chipSelectedIcon: Icons.verified,
        );
    }
  }

  final SkillAssessmentVisualKind kind;
  final Color pillBackground;
  final Gradient? pillGradient;
  final Color pillBorder;
  final Color pillForeground;
  final Color pillIconColor;
  final List<BoxShadow> pillShadows;
  final List<BoxShadow> prominentShadows;
  final IconData? pillIcon;
  final Color chipBackground;
  final Color chipSelectedBackground;
  final Color chipBorder;
  final Color chipSelectedBorder;
  final double chipBorderWidth;
  final Color chipForeground;
  final Color chipSelectedForeground;
  final IconData chipIcon;
  final IconData chipSelectedIcon;

  static SkillAssessmentVisualKind classify({
    required LevelState? selfState,
    required bool verified,
  }) {
    if (verified) return SkillAssessmentVisualKind.verified;
    if (selfState == LevelState.PROFICIENT) {
      return SkillAssessmentVisualKind.proficient;
    }
    if (selfState == LevelState.LEARNING) {
      return SkillAssessmentVisualKind.learning;
    }
    return SkillAssessmentVisualKind.notStarted;
  }
}
