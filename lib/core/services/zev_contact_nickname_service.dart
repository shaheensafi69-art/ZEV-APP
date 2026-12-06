import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service to store and retrieve custom contact nicknames locally.
/// Allows users to give peers custom aliases that show up across Chat, Details, and Inbox.
class ZevContactNicknameService {
  static final ZevContactNicknameService instance =
      ZevContactNicknameService._internal();

  ZevContactNicknameService._internal();

  static const String _prefKey = 'zev_custom_contact_nicknames';

  final Map<String, String> _nicknames = {};
  bool _isLoaded = false;

  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);

  Future<void> init() async {
    if (_isLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((key, val) {
          if (val is String && val.trim().isNotEmpty) {
            _nicknames[key] = val.trim();
          }
        });
      }
      _isLoaded = true;
    } catch (e) {
      debugPrint('[ZevContactNicknameService] init error: $e');
    }
  }

  String? getNickname(String userId) {
    if (userId.isEmpty) return null;
    return _nicknames[userId];
  }

  Future<void> setNickname(String userId, String? nickname) async {
    if (userId.isEmpty) return;
    await init();

    final clean = nickname?.trim() ?? '';
    if (clean.isEmpty) {
      _nicknames.remove(userId);
    } else {
      _nicknames[userId] = clean;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(_nicknames));
    } catch (e) {
      debugPrint('[ZevContactNicknameService] setNickname error: $e');
    }

    changeNotifier.value++;
  }
}
