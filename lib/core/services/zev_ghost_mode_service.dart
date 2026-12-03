import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service managing Ghost Mode (Incognito Stealth Mode) in ZEV.
/// When enabled:
/// - Incoming messages are not marked as read (no blue checkmarks sent to peer).
/// - Typing indicators are suppressed (peer cannot see when you are typing).
/// - Presence and active status remain completely discreet.
class ZevGhostModeService {
  ZevGhostModeService._() {
    _loadState();
  }
  static final ZevGhostModeService instance = ZevGhostModeService._();

  static const String _prefKey = 'zev_ghost_mode_active';

  final ValueNotifier<bool> ghostModeNotifier = ValueNotifier<bool>(false);

  bool get isGhostModeEnabled => ghostModeNotifier.value;

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      ghostModeNotifier.value = prefs.getBool(_prefKey) ?? false;
    } catch (_) {}
  }

  Future<bool> toggleGhostMode() async {
    final next = !ghostModeNotifier.value;
    await setGhostMode(next);
    return next;
  }

  Future<void> setGhostMode(bool enabled) async {
    ghostModeNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, enabled);
    } catch (_) {}
  }
}
