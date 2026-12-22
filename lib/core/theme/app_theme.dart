import '../widgets/motion.dart';
import 'package:flutter/material.dart';
import 'app_tokens.dart';

abstract final class AppTheme {
  static ThemeData get light =>
      _build(brightness: Brightness.light, ext: QuiZappColors.light);

  static ThemeData get dark =>
      _build(brightness: Brightness.dark, ext: QuiZappColors.dark);

  static ThemeData _build({
    required Brightness brightness,
    required QuiZappColors ext,
  }) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: ext.brand,
      brightness: brightness,
      surface: ext.surface,
      primary: ext.brand,
      secondary: ext.gold,
      onSurface: ext.textPrimary,
      onPrimary: brightness == Brightness.dark
          ? AppTokens.darkBg
          : Colors.white,
      error: AppTokens.wrong,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'DM',
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppTokens.violet,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: 'DM',
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 48),
          foregroundColor: ext.textPrimary,
          side: BorderSide(color: ext.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),

      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: ext.bg,
      extensions: [ext],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SceneTransition(),
          TargetPlatform.fuchsia: SceneTransition(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: SceneTransition(),
          TargetPlatform.windows: SceneTransition(),
          TargetPlatform.linux: SceneTransition(),
        },
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ext.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: ext.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: ext.brand, width: 1.8),
        ),
        floatingLabelStyle: TextStyle(
          color: ext.brand,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: ext.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: ext.bg,
        foregroundColor: ext.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: ext.textPrimary,
          fontSize: 22,
          fontFamily: 'DM',
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: ext.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rLg),
          side: BorderSide(color: ext.border),
        ),
      ),
      dividerTheme: DividerThemeData(color: ext.border, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: brightness == Brightness.light
            ? AppTokens.lightTextPrimary
            : ext.surfaceMuted,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ext.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: ext.brandSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? ext.brand : ext.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: active ? ext.brand : ext.textSecondary,
          );
        }),
      ),
    );
  }
}
