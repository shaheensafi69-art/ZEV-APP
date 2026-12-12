import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Helper to ensure the app runs with clean edge-to-edge system bars
/// while keeping the phone's system navigation bar (3-button / gesture bar)
/// and status bar visible and properly styled.
class SystemUiHelper {
  SystemUiHelper._();

  /// Enforce edge-to-edge mode with visible system navigation bar and status bar.
  /// Re-enables the system navigation bar (Android 3-button / gesture bar)
  /// while maintaining modern transparent edge-to-edge styling.
  static Future<void> enableFullScreen({bool isDark = false}) async {
    await enableSystemBars(isDark: isDark);
  }

  /// Re-enables system bars (status bar + navigation bar) in edge-to-edge mode
  static Future<void> enableSystemBars({bool isDark = false}) async {
    try {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
      );

      // Make system bars transparent and dynamically set icon brightness
      updateSystemOverlay(isDark);
    } catch (e) {
      debugPrint("SystemUiHelper enableSystemBars warning: $e");
    }
  }

  /// Dynamically update system status and navigation bar icon contrast
  static void updateSystemOverlay(bool isDark) {
    try {
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
      );
    } catch (e) {
      debugPrint("SystemUiHelper updateSystemOverlay warning: $e");
    }
  }
}
