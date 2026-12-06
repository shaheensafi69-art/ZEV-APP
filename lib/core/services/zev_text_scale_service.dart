import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Font scale mode for targeted readable content (Chat, Comments, Captions).
enum ZevTextScaleMode {
  small,
  standard,
  large,
}

/// Dedicated Content Text Scale Service for ZEV.
/// Specifically adjusts text readability for Chat, Comments, and Captions:
/// - Small: 0.88x compact size
/// - Standard: 1.0x baseline default size
/// - Large: 1.25x high-legibility size for elders & weak eyesight
class ZevTextScaleService extends ChangeNotifier {
  ZevTextScaleService._();
  static final ZevTextScaleService instance = ZevTextScaleService._();

  static const String _prefKey = 'zev_content_text_scale';

  ZevTextScaleMode _mode = ZevTextScaleMode.standard;
  bool _initialized = false;

  ZevTextScaleMode get mode => _mode;

  /// Font scaling multiplier
  double get scaleFactor {
    switch (_mode) {
      case ZevTextScaleMode.small:
        return 0.88;
      case ZevTextScaleMode.standard:
        return 1.0;
      case ZevTextScaleMode.large:
        return 1.25;
    }
  }

  String get modeTitle {
    switch (_mode) {
      case ZevTextScaleMode.small:
        return 'Small';
      case ZevTextScaleMode.standard:
        return 'Standard';
      case ZevTextScaleMode.large:
        return 'Large';
    }
  }

  String get modeSubtitle {
    switch (_mode) {
      case ZevTextScaleMode.small:
        return 'Compact font size';
      case ZevTextScaleMode.standard:
        return 'Default standard size';
      case ZevTextScaleMode.large:
        return 'Large font for easy reading';
    }
  }

  /// Scale a base font size according to the current mode
  double scale(double baseSize) {
    return (baseSize * scaleFactor).clamp(9.0, 36.0);
  }

  /// Initialize scale mode from SharedPreferences
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'small') {
        _mode = ZevTextScaleMode.small;
      } else if (saved == 'large') {
        _mode = ZevTextScaleMode.large;
      } else {
        _mode = ZevTextScaleMode.standard;
      }
    } catch (e) {
      debugPrint('ZevTextScaleService init error: $e');
      _mode = ZevTextScaleMode.standard;
    }
    notifyListeners();
  }

  /// Change mode and persist to SharedPreferences
  Future<void> setMode(ZevTextScaleMode newMode) async {
    if (_mode == newMode) return;
    _mode = newMode;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final String val;
      switch (newMode) {
        case ZevTextScaleMode.small:
          val = 'small';
          break;
        case ZevTextScaleMode.standard:
          val = 'standard';
          break;
        case ZevTextScaleMode.large:
          val = 'large';
          break;
      }
      await prefs.setString(_prefKey, val);
    } catch (e) {
      debugPrint('ZevTextScaleService persist error: $e');
    }
  }
}
