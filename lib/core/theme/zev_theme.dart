import 'package:flutter/material.dart';
import '../services/theme_service.dart';

/// Official ZEV Design System & Color Palette.
/// Designed and specified by ZEV Brand Identity:
/// - Primary Blue: #00D4FF (Brand Primary Color - Glowing Cyan)
/// - Deep Navy: #080D1A (Text & Important Elements in Light Mode / Adaptive Crisp Light in Dark Mode)
/// - White: #FFFFFF (Light Surface / Adaptive Dark Slate in Dark Mode)
/// - Soft Surface: #F5F8FC (Light Card Surface / Deep Dark Canvas in Dark Mode)
/// - Border: #E7EDF5 (Light Border / Slate Border in Dark Mode)
/// - Secondary Blue: #536DFE (Links & Special Interactions)
class ZevColors {
  ZevColors._();

  // ---------------------------------------------------------
  // Official ZEV Light Palette Constants (Maintained for full const compatibility)
  // ---------------------------------------------------------
  static const Color primaryBlue = Color(0xFF00D4FF);
  static const Color deepNavy = Color(0xFF080D1A);
  static const Color white = Color(0xFFFFFFFF);
  static const Color softSurface = Color(0xFFF5F8FC);
  static const Color border = Color(0xFFE7EDF5);
  static const Color secondaryBlue = Color(0xFF536DFE);

  // Semantic mappings
  static const Color primary = primaryBlue;
  static const Color background = white;
  static const Color surface = white;
  static const Color cardSurface = softSurface;
  static const Color textPrimary = deepNavy;
  static const Color textSecondary = Color(0xFF4A5568);
  static const Color textMuted = Color(0xFF718096);
  static const Color errorRed = Color(0xFFDC2626);
  static const Color successGreen = Color(0xFF10B981);
  static const Color warningAmber = Color(0xFFF59E0B);

  // Constant Raw Colors
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color pureBlack = Color(0xFF000000);
  static const Color constantNavy = Color(0xFF080D1A);

  // ---------------------------------------------------------
  // High-End OLED Dark Palette Constants
  // ---------------------------------------------------------
  static const Color darkCanvas = Color(0xFF0B0F19);
  static const Color darkCard = Color(0xFF131927);
  static const Color darkElevated = Color(0xFF1A2234);
  static const Color darkBorder = Color(0xFF1E293B);
  static const Color darkBorderHighlight = Color(0xFF28354D);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkTextMuted = Color(0xFF64748B);
  static const Color darkSecondaryBlue = Color(0xFF38BDF8);

  // ---------------------------------------------------------
  // Context-free State & Context-Aware Adaptive Helpers
  // ---------------------------------------------------------
  /// Whether the app is currently in dark mode (synchronous singleton check)
  static bool get isDark => ThemeService.instance.isDarkMode;

  /// Check whether context is dark mode
  static bool isThemeDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark || isDark;

  /// Adaptive text & icon primary color
  static Color getAdaptiveText(BuildContext context) =>
      isThemeDark(context) ? darkTextPrimary : deepNavy;

  /// Adaptive secondary text color
  static Color getAdaptiveSecondary(BuildContext context) =>
      isThemeDark(context) ? darkTextSecondary : textSecondary;

  /// Adaptive muted text color
  static Color getAdaptiveMuted(BuildContext context) =>
      isThemeDark(context) ? darkTextMuted : textMuted;

  /// Adaptive card / container background
  static Color getAdaptiveCard(BuildContext context) =>
      isThemeDark(context) ? darkCard : white;

  /// Adaptive scaffold canvas background
  static Color getAdaptiveCanvas(BuildContext context) =>
      isThemeDark(context) ? darkCanvas : const Color(0xFFF1F5F9);

  /// Adaptive subtle border
  static Color getAdaptiveBorder(BuildContext context) =>
      isThemeDark(context) ? darkBorder : border;

  // ---------------------------------------------------------
  // Brand Gradients
  // ---------------------------------------------------------
  static const LinearGradient brandGradient = LinearGradient(
    colors: [primaryBlue, secondaryBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient brandGradientHorizontal = LinearGradient(
    colors: [primaryBlue, secondaryBlue],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static LinearGradient adaptiveBrandGradient(BuildContext context) =>
      LinearGradient(
        colors: isThemeDark(context)
            ? const [primaryBlue, darkSecondaryBlue]
            : const [primaryBlue, secondaryBlue],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  // ---------------------------------------------------------
  // Claymorphic Shadows (Light & Dark)
  // ---------------------------------------------------------
  static List<BoxShadow> getAdaptiveShadow(BuildContext context) =>
      isThemeDark(context)
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.50),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: const Color(0xFF1E293B).withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, -1),
              ),
            ]
          : [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                blurRadius: 20,
                offset: const Offset(0, 6),
                spreadRadius: -1,
              ),
              const BoxShadow(
                color: Colors.white,
                blurRadius: 8,
                offset: Offset(0, -2),
              ),
            ];

  // ---------------------------------------------------------
  // Light Theme Configuration
  // ---------------------------------------------------------
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      primaryColor: primaryBlue,
      colorScheme: const ColorScheme.light(
        primary: primaryBlue,
        secondary: secondaryBlue,
        surface: white,
        onPrimary: deepNavy,
        onSecondary: Colors.white,
        onSurface: deepNavy,
        outline: border,
        error: errorRed,
        onError: Colors.white,
      ),
      fontFamily: 'Inter',
      fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Arial', 'sans-serif'],
      appBarTheme: const AppBarTheme(
        backgroundColor: white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: deepNavy),
        titleTextStyle: TextStyle(
          color: deepNavy,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: white,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: border),
        ),
        titleTextStyle: const TextStyle(
          color: deepNavy,
          fontSize: 18,
          fontWeight: FontWeight.w900,
        ),
        contentTextStyle: const TextStyle(
          color: textSecondary,
          fontSize: 13.5,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: deepNavy,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xF20F172A),
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: primaryBlue.withValues(alpha: 0.35),
            width: 1.2,
          ),
        ),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // Dark Theme Configuration
  // ---------------------------------------------------------
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkCanvas,
      primaryColor: primaryBlue,
      colorScheme: const ColorScheme.dark(
        primary: primaryBlue,
        secondary: darkSecondaryBlue,
        surface: darkCard,
        onPrimary: deepNavy,
        onSecondary: Colors.white,
        onSurface: darkTextPrimary,
        outline: darkBorder,
        error: errorRed,
        onError: Colors.white,
      ),
      fontFamily: 'Inter',
      fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Arial', 'sans-serif'],
      appBarTheme: const AppBarTheme(
        backgroundColor: darkCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: darkTextPrimary),
        titleTextStyle: TextStyle(
          color: darkTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkCard,
        surfaceTintColor: Colors.transparent,
        elevation: 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: darkBorder),
        ),
        titleTextStyle: const TextStyle(
          color: darkTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w900,
        ),
        contentTextStyle: const TextStyle(
          color: darkTextSecondary,
          fontSize: 13.5,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: deepNavy,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: darkBorder,
        thickness: 1,
      ),
      iconTheme: const IconThemeData(
        color: darkTextPrimary,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xF20F172A),
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: primaryBlue.withValues(alpha: 0.40),
            width: 1.2,
          ),
        ),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}
