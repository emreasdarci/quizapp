import 'package:flutter/material.dart';

/// Warm paper, ink, violet and brass.
abstract final class AppTokens {
  // Brand & Semantic accents (shared across Light & Dark)
  static const Color violet = Color(0xFF6743DF);
  static const Color violetDark = Color(0xFF4934C1);
  static const Color violetSoft = Color(0xFFEAE7FF);

  static const Color gold = Color(0xFF935900);
  static const Color goldDark = Color(0xFF704400);
  static const Color goldSoft = Color(0xFFFFF0D3);

  static const Color streakFlame = Color(0xFF955900);
  static const Color streakSoft = Color(0xFFFFF0D3);

  static const Color correct = Color(0xFF19715D);
  static const Color correctDark = Color(0xFF105044);
  static const Color correctSoft = Color(0xFFD4EBDF);

  static const Color wrong = Color(0xFFB5333A);
  static const Color wrongDark = Color(0xFF84202B);
  static const Color wrongSoft = Color(0xFFF9DCDC);

  // Light palette (default — bright, breathable, crisp)
  static const Color lightBg = Color(0xFFF6F5FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceMuted = Color(0xFFEBEBF0);
  static const Color lightTextPrimary = Color(0xFF17171C);
  static const Color lightTextSecondary = Color(0xFF565665);
  static const Color lightBorder = Color(0xFFDCDCE5);
  static const Color lightLip = Color(0xFFCBCBD6);

  // Soft Dark palette (balanced — charcoal and warm paper)
  static const Color darkBg = Color(0xFF10101C);
  static const Color darkSurface = Color(0xFF1D1D30);
  static const Color darkSurfaceMuted = Color(0xFF28283D);
  static const Color darkTextPrimary = Color(0xFFF6F5FB);
  static const Color darkTextSecondary = Color(0xFFBCBBD2);
  static const Color darkBorder = Color(0xFF34344B);
  static const Color darkLip = Color(0xFF0D0D10);

  // Spacing & Radii
  static const double rSm = 10;
  static const double rMd = 16;
  static const double rLg = 20;
  static const double rXl = 26;
  static const double rPill = 999;
}

@immutable
class QuiZappColors extends ThemeExtension<QuiZappColors> {
  const QuiZappColors({
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.lip,
    required this.brand,
    required this.brandDark,
    required this.brandSoft,
    required this.gold,
    required this.goldSoft,
    required this.streak,
    required this.streakSoft,
    required this.correct,
    required this.correctDark,
    required this.wrong,
    required this.wrongDark,
  });

  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color lip;
  final Color brand;
  final Color brandDark;
  final Color brandSoft;
  final Color gold;
  final Color goldSoft;
  final Color streak;
  final Color streakSoft;
  final Color correct;
  final Color correctDark;
  final Color wrong;
  final Color wrongDark;

  static const light = QuiZappColors(
    bg: AppTokens.lightBg,
    surface: AppTokens.lightSurface,
    surfaceMuted: AppTokens.lightSurfaceMuted,
    textPrimary: AppTokens.lightTextPrimary,
    textSecondary: AppTokens.lightTextSecondary,
    border: AppTokens.lightBorder,
    lip: AppTokens.lightLip,
    brand: AppTokens.violet,
    brandDark: AppTokens.violetDark,
    brandSoft: AppTokens.violetSoft,
    gold: AppTokens.gold,
    goldSoft: AppTokens.goldSoft,
    streak: AppTokens.streakFlame,
    streakSoft: AppTokens.streakSoft,
    correct: AppTokens.correct,
    correctDark: AppTokens.correctDark,
    wrong: AppTokens.wrong,
    wrongDark: AppTokens.wrongDark,
  );

  static const dark = QuiZappColors(
    bg: AppTokens.darkBg,
    surface: AppTokens.darkSurface,
    surfaceMuted: AppTokens.darkSurfaceMuted,
    textPrimary: AppTokens.darkTextPrimary,
    textSecondary: AppTokens.darkTextSecondary,
    border: AppTokens.darkBorder,
    lip: AppTokens.darkLip,
    brand: Color(0xFFAD9BFF),
    brandDark: AppTokens.violetDark,
    brandSoft: Color(0xFF33295C),
    gold: Color(0xFFFFCA62),
    goldSoft: Color(0xFF392C19),
    streak: Color(0xFFFFCA62),
    streakSoft: Color(0xFF392C19),
    correct: AppTokens.correct,
    correctDark: AppTokens.correctDark,
    wrong: AppTokens.wrong,
    wrongDark: AppTokens.wrongDark,
  );

  static QuiZappColors of(BuildContext context) {
    return Theme.of(context).extension<QuiZappColors>() ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  @override
  QuiZappColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceMuted,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? lip,
    Color? brand,
    Color? brandDark,
    Color? brandSoft,
    Color? gold,
    Color? goldSoft,
    Color? streak,
    Color? streakSoft,
    Color? correct,
    Color? correctDark,
    Color? wrong,
    Color? wrongDark,
  }) {
    return QuiZappColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      lip: lip ?? this.lip,
      brand: brand ?? this.brand,
      brandDark: brandDark ?? this.brandDark,
      brandSoft: brandSoft ?? this.brandSoft,
      gold: gold ?? this.gold,
      goldSoft: goldSoft ?? this.goldSoft,
      streak: streak ?? this.streak,
      streakSoft: streakSoft ?? this.streakSoft,
      correct: correct ?? this.correct,
      correctDark: correctDark ?? this.correctDark,
      wrong: wrong ?? this.wrong,
      wrongDark: wrongDark ?? this.wrongDark,
    );
  }

  @override
  QuiZappColors lerp(ThemeExtension<QuiZappColors>? other, double t) {
    if (other is! QuiZappColors) return this;
    return QuiZappColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      lip: Color.lerp(lip, other.lip, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandDark: Color.lerp(brandDark, other.brandDark, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      streak: Color.lerp(streak, other.streak, t)!,
      streakSoft: Color.lerp(streakSoft, other.streakSoft, t)!,
      correct: Color.lerp(correct, other.correct, t)!,
      correctDark: Color.lerp(correctDark, other.correctDark, t)!,
      wrong: Color.lerp(wrong, other.wrong, t)!,
      wrongDark: Color.lerp(wrongDark, other.wrongDark, t)!,
    );
  }
}
