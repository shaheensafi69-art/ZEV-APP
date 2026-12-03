import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/zev_theme.dart';
import 'theme_service.dart';

/// Next-Generation Bank-Grade App Lock & Biometrics Security Service for ZEV.
/// Enforces:
/// - Mandatory 4-digit PIN fallback when Biometrics (Face ID/Fingerprint) or App Lock is enabled
/// - Creator Payout and financial transaction protection
/// - Seamless app lifecycle auto-locking
class ZevSecurityLockService {
  ZevSecurityLockService._();
  static final ZevSecurityLockService instance = ZevSecurityLockService._();

  final LocalAuthentication _auth = LocalAuthentication();
  final ValueNotifier<bool> isAppLockedNotifier = ValueNotifier<bool>(false);

  bool _isInitialized = false;
  bool _appLockEnabled = false;
  bool _biometricEnabled = false;
  bool _payoutProtectionEnabled = true;
  String? _pinHash;
  int _autoLockTimeoutSeconds = 0; // 0 = Immediately on pause
  DateTime? _pausedTimestamp;

  static const String _kAppLockKey = 'zev_app_lock_enabled_v2';
  static const String _kBiometricKey = 'zev_biometric_enabled_v2';
  static const String _kPayoutProtectionKey = 'zev_payout_protection_enabled_v2';
  static const String _kPinHashKey = 'zev_security_pin_hash_v2';
  static const String _kAutoLockTimeoutKey = 'zev_auto_lock_timeout_seconds_v2';

  bool get isAppLockEnabled => _appLockEnabled;
  bool get isBiometricEnabled => _biometricEnabled;
  bool get isPayoutProtectionEnabled => _payoutProtectionEnabled;
  bool get hasPin => _pinHash != null && _pinHash!.isNotEmpty;
  int get autoLockTimeoutSeconds => _autoLockTimeoutSeconds;

  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _appLockEnabled = prefs.getBool(_kAppLockKey) ?? false;
      _biometricEnabled = prefs.getBool(_kBiometricKey) ?? false;
      _payoutProtectionEnabled = prefs.getBool(_kPayoutProtectionKey) ?? true;
      _pinHash = prefs.getString(_kPinHashKey);
      _autoLockTimeoutSeconds = prefs.getInt(_kAutoLockTimeoutKey) ?? 0;

      // If App Lock is enabled and user has PIN, lock app on fresh launch
      if (_appLockEnabled && hasPin) {
        isAppLockedNotifier.value = true;
      }
      _isInitialized = true;
    } catch (e) {
      debugPrint('[ZevSecurityLockService] init error: $e');
    }
  }

  void onAppPaused() {
    if (!_appLockEnabled || !hasPin) return;
    _pausedTimestamp = DateTime.now();
  }

  void onAppResumed() {
    if (!_appLockEnabled || !hasPin) return;
    if (_pausedTimestamp == null) {
      isAppLockedNotifier.value = true;
      return;
    }

    final diff = DateTime.now().difference(_pausedTimestamp!).inSeconds;
    if (diff >= _autoLockTimeoutSeconds) {
      isAppLockedNotifier.value = true;
    }
    _pausedTimestamp = null;
  }

  void lockApp() {
    if (_appLockEnabled && hasPin) {
      isAppLockedNotifier.value = true;
    }
  }

  void unlockApp() {
    isAppLockedNotifier.value = false;
    _pausedTimestamp = null;
  }

  String _hashPin(String pin) {
    return sha256.convert(utf8.encode('zev_secure_salt_$pin')).toString();
  }

  bool verifyPin(String pin) {
    if (_pinHash == null || _pinHash!.isEmpty) return false;
    return _hashPin(pin.trim()) == _pinHash;
  }

  Future<bool> setSecurityPin(String pin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hash = _hashPin(pin.trim());
      await prefs.setString(_kPinHashKey, hash);
      _pinHash = hash;
      return true;
    } catch (e) {
      debugPrint('[ZevSecurityLockService] setSecurityPin error: $e');
      return false;
    }
  }

  Future<bool> setAutoLockTimeout(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kAutoLockTimeoutKey, seconds);
      _autoLockTimeoutSeconds = seconds;
      return true;
    } catch (e) {
      debugPrint('[ZevSecurityLockService] setAutoLockTimeout error: $e');
      return false;
    }
  }

  /// Checks if hardware biometrics (Fingerprint / Face ID) are available on device
  Future<bool> canUseBiometrics() async {
    if (kIsWeb) return false;
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  /// Performs Biometric authentication (Face ID / Fingerprint)
  Future<bool> authenticateBiometric({
    String reason = 'Authenticate to access ZEV',
  }) async {
    if (kIsWeb) return false;
    try {
      final canCheck = await canUseBiometrics();
      if (!canCheck) return false;

      return await _auth.authenticate(
        localizedReason: reason,
      );
    } catch (e) {
      debugPrint('[ZevSecurityLockService] biometric error: $e');
      return false;
    }
  }

  /// Authenticates with Biometrics first; if failed or unavailable, prompts for PIN.
  Future<bool> authenticate(
    BuildContext context, {
    String reason = 'Authenticate to continue',
  }) async {
    await init();

    if (_biometricEnabled && !kIsWeb) {
      final bioSuccess = await authenticateBiometric(reason: reason);
      if (bioSuccess) return true;
    }

    if (!context.mounted) return false;
    return await promptVerifyPinDialog(context, reason: reason);
  }

  /// Enforces mandatory PIN setup when toggling App Lock.
  Future<bool> toggleAppLockWithMandatoryPin(
    BuildContext context,
    bool enable,
  ) async {
    await init();
    if (!context.mounted) return false;
    if (enable) {
      if (!hasPin) {
        final pinCreated = await promptCreateOrChangePin(
          context,
          title: 'Create Security PIN',
          subtitle:
              'A 4-digit PIN is mandatory before enabling App Lock or Biometrics.',
        );
        if (!pinCreated || !hasPin) return false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAppLockKey, true);
      _appLockEnabled = true;
      return true;
    } else {
      // Prompt PIN verification to turn App Lock off
      final verified = await promptVerifyPinDialog(
        context,
        reason: 'Enter your 4-digit PIN to disable App Lock',
      );
      if (!verified) return false;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAppLockKey, false);
      _appLockEnabled = false;
      return true;
    }
  }

  /// Enforces mandatory PIN setup when toggling Biometrics (Face ID / Fingerprint).
  Future<bool> toggleBiometricWithMandatoryPin(
    BuildContext context,
    bool enable,
  ) async {
    await init();
    if (!context.mounted) return false;
    if (enable) {
      // Must have hardware support
      final supported = await canUseBiometrics();
      if (!supported && !kIsWeb) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Biometrics not supported on this device.'),
              backgroundColor: Color(0xFFEF4444),
            ),
          );
        }
        return false;
      }

      // PIN is MANDATORY when enabling Biometrics!
      if (!context.mounted) return false;
      if (!hasPin) {
        final pinCreated = await promptCreateOrChangePin(
          context,
          title: 'Create Mandatory PIN',
          subtitle:
              'A 4-digit PIN fallback is mandatory when enabling Face ID or Fingerprint.',
        );
        if (!pinCreated || !hasPin) return false;
      }

      // Test biometric sensor once
      final bioPassed = await authenticateBiometric(
        reason: 'Verify Face ID or Fingerprint to enable',
      );
      if (!bioPassed) return false;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kBiometricKey, true);
      _biometricEnabled = true;
      return true;
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kBiometricKey, false);
      _biometricEnabled = false;
      return true;
    }
  }

  /// Toggles Payout Protection with mandatory PIN.
  Future<bool> togglePayoutProtectionWithMandatoryPin(
    BuildContext context,
    bool enable,
  ) async {
    await init();
    if (!context.mounted) return false;
    if (enable) {
      if (!hasPin) {
        final pinCreated = await promptCreateOrChangePin(
          context,
          title: 'Create Payout PIN',
          subtitle:
              'A 4-digit PIN is mandatory to protect your Creator earnings.',
        );
        if (!pinCreated || !hasPin) return false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPayoutProtectionKey, true);
      _payoutProtectionEnabled = true;
      return true;
    } else {
      final verified = await authenticate(
        context,
        reason: 'Authenticate to disable Payout Protection',
      );
      if (!verified) return false;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPayoutProtectionKey, false);
      _payoutProtectionEnabled = false;
      return true;
    }
  }

  /// Specifically guards the Creator Payout Screen and withdrawal authorizations.
  Future<bool> authenticateForPayout(BuildContext context) async {
    await init();
    if (!_payoutProtectionEnabled) return true;
    if (!context.mounted) return false;

    // If no PIN is configured yet, guide user to set up a mandatory PIN first!
    if (!hasPin) {
      final pinCreated = await promptCreateOrChangePin(
        context,
        title: 'Set Payout Security PIN',
        subtitle: 'Protect your creator earnings with a mandatory 4-digit PIN.',
      );
      if (!pinCreated || !hasPin) return false;
    }

    if (!context.mounted) return false;

    // Authenticate with Biometric or PIN
    return await authenticate(
      context,
      reason: 'Authorize access to Creator Payouts & Earnings',
    );
  }

  /// Modal dialog to prompt user to verify their 4-digit PIN.
  Future<bool> promptVerifyPinDialog(
    BuildContext context, {
    String reason = 'Enter your 4-digit PIN',
  }) async {
    if (!hasPin) return true;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PinVerificationDialog(reason: reason),
    );
    return result == true;
  }

  /// Modal dialog to create or change the 4-digit PIN with confirmation step.
  Future<bool> promptCreateOrChangePin(
    BuildContext context, {
    String title = 'Create Security PIN',
    String subtitle = 'Enter a 4-digit PIN for App Lock and Payout security.',
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PinSetupDialog(title: title, subtitle: subtitle),
    );
    return result == true;
  }
}

class _PinVerificationDialog extends StatefulWidget {
  final String reason;
  const _PinVerificationDialog({required this.reason});

  @override
  State<_PinVerificationDialog> createState() => _PinVerificationDialogState();
}

class _PinVerificationDialogState extends State<_PinVerificationDialog>
    with SingleTickerProviderStateMixin {
  String _enteredPin = '';
  bool _hasError = false;
  bool _canUseBiometrics = false;
  late AnimationController _shakeCtrl;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _initBiometrics();
  }

  Future<void> _initBiometrics() async {
    if (kIsWeb) return;
    final supported = await ZevSecurityLockService.instance.canUseBiometrics();
    if (mounted) {
      setState(() => _canUseBiometrics = supported);
      if (supported && ZevSecurityLockService.instance.isBiometricEnabled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryBiometric();
        });
      }
    }
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _onKeyTap(String digit) {
    if (_enteredPin.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _enteredPin += digit;
      _hasError = false;
    });

    if (_enteredPin.length == 4) {
      _verify();
    }
  }

  void _onBackspace() {
    if (_enteredPin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _hasError = false;
    });
  }

  Future<void> _verify() async {
    final valid = ZevSecurityLockService.instance.verifyPin(_enteredPin);
    if (valid) {
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.pop(context, true);
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _hasError = true;
        _enteredPin = '';
      });
      _shakeCtrl.forward(from: 0.0);
    }
  }

  Future<void> _tryBiometric() async {
    HapticFeedback.selectionClick();
    final success = await ZevSecurityLockService.instance.authenticateBiometric(
      reason: widget.reason,
    );
    if (success && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: isDark
              ? Border.all(color: const Color(0xFF1E293B), width: 1.5)
              : null,
          boxShadow: isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 32,
                    offset: const Offset(0, 8),
                  ),
                ]
              : [
                  BoxShadow(
                    color: ZevColors.deepNavy.withValues(alpha: 0.18),
                    blurRadius: 32,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_rounded,
                color: Color(0xFF0284C7),
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Security Verification',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.reason,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 22),

            // PIN Dots Indicator with Shake Animation
            AnimatedBuilder(
              animation: _shakeCtrl,
              builder: (ctx, child) {
                final offset = _hasError
                    ? (12 *
                        (1 - _shakeCtrl.value) *
                        ((_shakeCtrl.value * 6).round().isEven ? 1 : -1))
                    : 0.0;
                return Transform.translate(
                  offset: Offset(offset, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (i) {
                      final filled = i < _enteredPin.length;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _hasError
                              ? const Color(0xFFEF4444)
                              : (filled
                                  ? const Color(0xFF0284C7)
                                  : (isDark
                                      ? const Color(0xFF1E293B)
                                      : const Color(0xFFE2E8F0))),
                          border: Border.all(
                            color: _hasError
                                ? const Color(0xFFEF4444)
                                : (filled
                                    ? const Color(0xFF0284C7)
                                    : (isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFCBD5E1))),
                            width: 1.5,
                          ),
                        ),
                      );
                    }),
                  ),
                );
              },
            ),

            if (_hasError) ...[
              const SizedBox(height: 12),
              const Text(
                'Incorrect PIN. Please try again.',
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Compact Numeric Keypad
            _buildKeypad(isDark),

            const SizedBox(height: 14),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypad(bool isDark) {
    return Column(
      children: [
        _buildKeyRow(['1', '2', '3'], isDark),
        const SizedBox(height: 10),
        _buildKeyRow(['4', '5', '6'], isDark),
        const SizedBox(height: 10),
        _buildKeyRow(['7', '8', '9'], isDark),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            !kIsWeb &&
                    (_canUseBiometrics ||
                        ZevSecurityLockService.instance.isBiometricEnabled)
                ? _buildIconKey(
                    icon: Icons.fingerprint_rounded,
                    onTap: _tryBiometric,
                  )
                : const SizedBox(width: 64, height: 50),
            _buildKey('0', isDark),
            _buildIconKey(
              icon: Icons.backspace_outlined,
              onTap: _onBackspace,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeyRow(List<String> keys, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: keys.map((k) => _buildKey(k, isDark)).toList(),
    );
  }

  Widget _buildKey(String digit, bool isDark) {
    return InkWell(
      onTap: () => _onKeyTap(digit),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 64,
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          digit,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
          ),
        ),
      ),
    );
  }

  Widget _buildIconKey({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 64,
        height: 50,
        alignment: Alignment.center,
        child: Icon(icon, color: const Color(0xFF0284C7), size: 24),
      ),
    );
  }
}

class _PinSetupDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  const _PinSetupDialog({required this.title, required this.subtitle});

  @override
  State<_PinSetupDialog> createState() => _PinSetupDialogState();
}

class _PinSetupDialogState extends State<_PinSetupDialog> {
  int _step = 1; // 1 = enter pin, 2 = confirm pin
  String _firstPin = '';
  String _secondPin = '';
  String _errorMessage = '';

  void _onKeyTap(String digit) {
    HapticFeedback.lightImpact();
    setState(() {
      _errorMessage = '';
      if (_step == 1) {
        if (_firstPin.length < 4) {
          _firstPin += digit;
          if (_firstPin.length == 4) {
            _step = 2;
          }
        }
      } else {
        if (_secondPin.length < 4) {
          _secondPin += digit;
          if (_secondPin.length == 4) {
            _validateAndSave();
          }
        }
      }
    });
  }

  void _onBackspace() {
    HapticFeedback.selectionClick();
    setState(() {
      _errorMessage = '';
      if (_step == 1) {
        if (_firstPin.isNotEmpty) {
          _firstPin = _firstPin.substring(0, _firstPin.length - 1);
        }
      } else {
        if (_secondPin.isNotEmpty) {
          _secondPin = _secondPin.substring(0, _secondPin.length - 1);
        } else {
          _step = 1;
        }
      }
    });
  }

  Future<void> _validateAndSave() async {
    if (_firstPin != _secondPin) {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = 'PINs did not match. Please try again.';
        _firstPin = '';
        _secondPin = '';
        _step = 1;
      });
      return;
    }

    final success =
        await ZevSecurityLockService.instance.setSecurityPin(_firstPin);
    if (success) {
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.pop(context, true);
    } else {
      setState(() {
        _errorMessage = 'Failed to save PIN. Please retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;
    final currentPin = _step == 1 ? _firstPin : _secondPin;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: isDark
              ? Border.all(color: const Color(0xFF1E293B), width: 1.5)
              : null,
          boxShadow: isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 32,
                    offset: const Offset(0, 8),
                  ),
                ]
              : [
                  BoxShadow(
                    color: ZevColors.deepNavy.withValues(alpha: 0.18),
                    blurRadius: 32,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shield_rounded,
                color: Color(0xFF0284C7),
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _step == 1 ? widget.title : 'Confirm Your PIN',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _step == 1
                  ? widget.subtitle
                  : 'Re-enter your 4-digit PIN to confirm.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 22),

            // PIN Dots Indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (i) {
                final filled = i < currentPin.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled
                        ? const Color(0xFF0284C7)
                        : (isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFE2E8F0)),
                    border: Border.all(
                      color: filled
                          ? const Color(0xFF0284C7)
                          : (isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFCBD5E1)),
                      width: 1.5,
                    ),
                  ),
                );
              }),
            ),

            if (_errorMessage.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage,
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],

            const SizedBox(height: 24),
            _buildKeypad(isDark),
            const SizedBox(height: 14),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypad(bool isDark) {
    return Column(
      children: [
        _buildKeyRow(['1', '2', '3'], isDark),
        const SizedBox(height: 10),
        _buildKeyRow(['4', '5', '6'], isDark),
        const SizedBox(height: 10),
        _buildKeyRow(['7', '8', '9'], isDark),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            const SizedBox(width: 64, height: 50),
            _buildKey('0', isDark),
            InkWell(
              onTap: _onBackspace,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: 64,
                height: 50,
                alignment: Alignment.center,
                child: const Icon(Icons.backspace_outlined,
                    color: Color(0xFF0284C7), size: 24),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeyRow(List<String> keys, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: keys.map((k) => _buildKey(k, isDark)).toList(),
    );
  }

  Widget _buildKey(String digit, bool isDark) {
    return InkWell(
      onTap: () => _onKeyTap(digit),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 64,
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          digit,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
          ),
        ),
      ),
    );
  }
}
