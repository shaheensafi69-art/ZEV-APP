import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/zev_security_lock_service.dart';

/// Full-Screen Glassmorphic App Lock & Biometrics Overlay.
/// Sits at the top of the MaterialApp widget hierarchy and guarantees that the
/// entire app is locked until biometric verification or the 4-digit PIN succeeds.
class ZevAppLockOverlay extends StatefulWidget {
  const ZevAppLockOverlay({super.key});

  @override
  State<ZevAppLockOverlay> createState() => _ZevAppLockOverlayState();
}

class _ZevAppLockOverlayState extends State<ZevAppLockOverlay>
    with SingleTickerProviderStateMixin {
  String _enteredPin = '';
  bool _hasError = false;
  bool _isCheckingBio = false;
  late AnimationController _shakeCtrl;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    // Listen to lock state changes
    ZevSecurityLockService.instance.isAppLockedNotifier.addListener(_onLockStateChanged);

    // If already locked on mount, attempt biometric unlock once
    if (ZevSecurityLockService.instance.isAppLockedNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometricAuto());
    }
  }

  @override
  void dispose() {
    ZevSecurityLockService.instance.isAppLockedNotifier.removeListener(_onLockStateChanged);
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _onLockStateChanged() {
    if (mounted) {
      final locked = ZevSecurityLockService.instance.isAppLockedNotifier.value;
      if (locked) {
        setState(() {
          _enteredPin = '';
          _hasError = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometricAuto());
      } else {
        setState(() {
          _enteredPin = '';
          _hasError = false;
        });
      }
    }
  }

  Future<void> _tryBiometricAuto() async {
    if (kIsWeb || _isCheckingBio) return;
    final lockService = ZevSecurityLockService.instance;
    if (!lockService.isBiometricEnabled) return;

    _isCheckingBio = true;
    try {
      final success = await lockService.authenticateBiometric(
        reason: 'Unlock ZEV with Face ID / Fingerprint',
      );
      if (success && mounted) {
        HapticFeedback.mediumImpact();
        lockService.unlockApp();
      }
    } catch (_) {
    } finally {
      if (mounted) _isCheckingBio = false;
    }
  }

  void _onKeyTap(String digit) {
    if (_enteredPin.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _enteredPin += digit;
      _hasError = false;
    });

    if (_enteredPin.length == 4) {
      _verifyPin();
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

  Future<void> _verifyPin() async {
    final valid = ZevSecurityLockService.instance.verifyPin(_enteredPin);
    if (valid) {
      HapticFeedback.mediumImpact();
      ZevSecurityLockService.instance.unlockApp();
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _hasError = true;
        _enteredPin = '';
      });
      _shakeCtrl.forward(from: 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ZevSecurityLockService.instance.isAppLockedNotifier,
      builder: (context, isLocked, _) {
        if (!isLocked) return const SizedBox.shrink();

        return PopScope(
          canPop: false, // Prevent physical back navigation
          child: Material(
            color: Colors.transparent,
            child: Stack(
              children: [
                // Deep luxury blur barrier
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xFF0F172A).withValues(alpha: 0.96),
                            const Color(0xFF020617).withValues(alpha: 0.98),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Lock Content
                SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 20),

                          // Shield Badge
                          Container(
                            width: 86,
                            height: 86,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.45),
                                  blurRadius: 28,
                                  spreadRadius: 4,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.lock_outline_rounded,
                              color: Colors.white,
                              size: 44,
                            ),
                          ),
                          const SizedBox(height: 22),

                          const Text(
                            'ZEV App Lock',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            ZevSecurityLockService.instance.isBiometricEnabled && !kIsWeb
                                ? 'Use Biometrics or enter your 4-digit PIN'
                                : 'Enter your 4-digit Security PIN to continue',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 32),

                          // 4-Dot Indicator with Shake Animation
                          AnimatedBuilder(
                            animation: _shakeCtrl,
                            builder: (ctx, child) {
                              final offset = _hasError
                                  ? (14 *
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
                                      margin: const EdgeInsets.symmetric(horizontal: 10),
                                      width: 18,
                                      height: 18,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _hasError
                                            ? const Color(0xFFEF4444)
                                            : (filled
                                                ? const Color(0xFF38BDF8)
                                                : Colors.white.withValues(alpha: 0.15)),
                                        border: Border.all(
                                          color: _hasError
                                              ? const Color(0xFFEF4444)
                                              : (filled
                                                  ? const Color(0xFF38BDF8)
                                                  : Colors.white.withValues(alpha: 0.35)),
                                          width: 2,
                                        ),
                                        boxShadow: filled && !_hasError
                                            ? [
                                                BoxShadow(
                                                  color: const Color(0xFF38BDF8)
                                                      .withValues(alpha: 0.6),
                                                  blurRadius: 10,
                                                  spreadRadius: 1,
                                                )
                                              ]
                                            : null,
                                      ),
                                    );
                                  }),
                                ),
                              );
                            },
                          ),

                          if (_hasError) ...[
                            const SizedBox(height: 16),
                            const Text(
                              'Incorrect Passcode. Try again.',
                              style: TextStyle(
                                color: Color(0xFFEF4444),
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],

                          const SizedBox(height: 38),

                          // Glass Keypad
                          _buildKeypad(),

                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildKeypad() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        children: [
          _buildRow(['1', '2', '3']),
          const SizedBox(height: 14),
          _buildRow(['4', '5', '6']),
          const SizedBox(height: 14),
          _buildRow(['7', '8', '9']),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Biometric Trigger
              !kIsWeb && ZevSecurityLockService.instance.isBiometricEnabled
                  ? _buildIconButton(
                      icon: Icons.fingerprint_rounded,
                      onTap: _tryBiometricAuto,
                    )
                  : const SizedBox(width: 72, height: 72),
              _buildDigitButton('0'),
              _buildIconButton(
                icon: Icons.backspace_outlined,
                onTap: _onBackspace,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: keys.map((k) => _buildDigitButton(k)).toList(),
    );
  }

  Widget _buildDigitButton(String digit) {
    return InkWell(
      onTap: () => _onKeyTap(digit),
      borderRadius: BorderRadius.circular(36),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.08),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1.2,
          ),
        ),
        child: Text(
          digit,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(36),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.05),
        ),
        child: Icon(icon, color: const Color(0xFF38BDF8), size: 28),
      ),
    );
  }
}
