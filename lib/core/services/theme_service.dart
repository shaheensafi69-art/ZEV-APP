import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/system_ui_helper.dart';

/// Flagship Theme Service for ZEV Social Network.
/// Provides real-time reactive theme control with 3 modes:
/// 1. System Default (Auto-detects phone's dark/light sensor & platform brightness)
/// 2. Always Dark Mode (High-contrast OLED deep dark theme)
/// 3. Always Light Mode (Official ZEV white & soft-surface aesthetic)
///
/// Automatically synchronizes system UI overlays, status bar icons, and navigation bars.
class ThemeService extends ChangeNotifier with WidgetsBindingObserver {
  ThemeService._();
  static final ThemeService instance = ThemeService._();

  static const String _prefKey = 'zev_theme_mode';

  ThemeMode _themeMode = ThemeMode.system;
  bool _initialized = false;

  ThemeMode get themeMode => _themeMode;

  /// Whether the app is currently rendering in dark mode.
  /// If themeMode == system, it dynamically queries the phone's hardware/OS sensor.
  bool get isDarkMode {
    if (_themeMode == ThemeMode.dark) return true;
    if (_themeMode == ThemeMode.light) return false;
    // Follow phone system brightness
    final platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return platformBrightness == Brightness.dark;
  }

  /// Initialize theme mode from SharedPreferences and register platform brightness observer.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    WidgetsBinding.instance.addObserver(this);

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (saved == 'light') {
        _themeMode = ThemeMode.light;
      } else {
        _themeMode = ThemeMode.system;
      }
    } catch (e) {
      debugPrint('ThemeService init error: $e');
      _themeMode = ThemeMode.system;
    }

    _applySystemOverlay();
    notifyListeners();
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    // When the phone switches between light and dark in system mode, react immediately
    if (_themeMode == ThemeMode.system) {
      _applySystemOverlay();
      notifyListeners();
    }
  }

  /// Set user's desired theme mode and persist to storage.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;

    _applySystemOverlay();
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final String value;
      switch (mode) {
        case ThemeMode.dark:
          value = 'dark';
          break;
        case ThemeMode.light:
          value = 'light';
          break;
        case ThemeMode.system:
          value = 'system';
          break;
      }
      await prefs.setString(_prefKey, value);
    } catch (e) {
      debugPrint('ThemeService save error: $e');
    }
  }

  /// Toggle between dark and light modes directly (or cycle through).
  Future<void> toggleTheme() async {
    if (isDarkMode) {
      await setThemeMode(ThemeMode.light);
    } else {
      await setThemeMode(ThemeMode.dark);
    }
  }

  void _applySystemOverlay() {
    SystemUiHelper.updateSystemOverlay(isDarkMode);
  }

  /// Helper string for UI display.
  String get modeTitle {
    switch (_themeMode) {
      case ThemeMode.system:
        return 'System Default (Auto-detect)';
      case ThemeMode.dark:
        return 'Dark Mode';
      case ThemeMode.light:
        return 'Light Mode';
    }
  }

  String get modeSubtitle {
    switch (_themeMode) {
      case ThemeMode.system:
        return 'Automatically matches your device settings and sensor';
      case ThemeMode.dark:
        return 'Always dark, easy on eyes and saves battery';
      case ThemeMode.light:
        return 'Classic crisp and bright ZEV appearance';
    }
  }
}
