import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service interfacing with native OS secure window flags (FLAG_SECURE on Android).
/// Completely blocks screenshots and screen recordings on hardware/OS level
/// for view-once self-destructing media and sensitive chats.
class ZevSecurityScreenService {
  ZevSecurityScreenService._();
  static final ZevSecurityScreenService instance = ZevSecurityScreenService._();

  static const _channel = MethodChannel('com.zevapp.app/security');

  /// Enables OS-level secure flag so hardware screenshots and screen recordings are blocked.
  static Future<void> enableSecureScreen() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('enableSecureScreen');
    } catch (e) {
      debugPrint('[ZevSecurityScreenService] enableSecureScreen error: $e');
    }
  }

  /// Disables OS-level secure flag when exiting protected screens.
  static Future<void> disableSecureScreen() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('disableSecureScreen');
    } catch (e) {
      debugPrint('[ZevSecurityScreenService] disableSecureScreen error: $e');
    }
  }
}
