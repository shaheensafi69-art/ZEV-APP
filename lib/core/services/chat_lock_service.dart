import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'zev_security_lock_service.dart';

class ChatLockService {
  ChatLockService._();
  static final ChatLockService instance = ChatLockService._();

  final Set<String> _lockedThreadKeys = <String>{};
  bool _isInitialized = false;

  static const String _kLockedChatsKey = 'zev_locked_chat_threads';

  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_kLockedChatsKey) ?? [];
      _lockedThreadKeys.clear();
      _lockedThreadKeys.addAll(list);
      _isInitialized = true;
    } catch (e) {
      debugPrint('[ChatLockService] init error: $e');
    }
  }

  bool isChatLocked(String threadKey) {
    return _lockedThreadKeys.contains(threadKey);
  }

  Set<String> get lockedThreadKeys => Set.unmodifiable(_lockedThreadKeys);

  bool get hasPin => ZevSecurityLockService.instance.hasPin;

  Future<bool> setChatLock(String threadKey, bool locked, [BuildContext? context]) async {
    await init();
    try {
      if (locked) {
        if (context != null && !ZevSecurityLockService.instance.hasPin && context.mounted) {
          final created = await ZevSecurityLockService.instance.promptCreateOrChangePin(
            context,
            title: 'Create Security PIN',
            subtitle: 'A 4-digit PIN is mandatory before locking chats or using Biometrics.',
          );
          if (!created || !ZevSecurityLockService.instance.hasPin) return false;
        }
        _lockedThreadKeys.add(threadKey);
      } else {
        _lockedThreadKeys.remove(threadKey);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kLockedChatsKey, _lockedThreadKeys.toList());
      return true;
    } catch (e) {
      debugPrint('[ChatLockService] setChatLock error: $e');
      return false;
    }
  }

  /// Prompt biometrics (Face ID / Fingerprint) or PIN authentication
  Future<bool> authenticate(
    BuildContext context, {
    String reason = 'Authenticate with Face ID, Fingerprint, or PIN to access this chat',
  }) async {
    await init();
    if (!context.mounted) return false;

    // Enforce mandatory PIN if not set
    if (!ZevSecurityLockService.instance.hasPin) {
      final created = await ZevSecurityLockService.instance.promptCreateOrChangePin(
        context,
        title: 'Create Security PIN',
        subtitle: 'A 4-digit PIN is mandatory before accessing locked chats or using Biometrics.',
      );
      if (!created || !ZevSecurityLockService.instance.hasPin) {
        return false;
      }
    }

    if (!context.mounted) return false;
    return await ZevSecurityLockService.instance.authenticate(
      context,
      reason: reason,
    );
  }
}
