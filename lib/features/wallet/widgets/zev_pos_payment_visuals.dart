import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_coin_icon.dart';

/// Animated ZEV Bank Card with ZEV Coin Emblem and a moving Magnifying Glass scanner.
/// Displayed while verifying card/wallet payments so there is never an empty spinner.
class ZevScanningCardVisual extends StatefulWidget {
  final String label;
  final String? last4;

  const ZevScanningCardVisual({
    super.key,
    this.label = 'Verifying your card securely...',
    this.last4,
  });

  @override
  State<ZevScanningCardVisual> createState() => _ZevScanningCardVisualState();
}

class _ZevScanningCardVisualState extends State<ZevScanningCardVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final digits = (widget.last4 != null && widget.last4!.isNotEmpty)
        ? '••••  ••••  ••••  ${widget.last4}'
        : '••••  ••••  ••••  ZEV';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 300,
          height: 186,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Luxury ZEV Bank Card
              Container(
                width: 300,
                height: 176,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF080D1A),
                      Color(0xFF122645),
                      Color(0xFF0A192F),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.45),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: ZevColors.primaryBlue.withValues(alpha: 0.24),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            // EMV Metallic Chip
                            Container(
                              width: 36,
                              height: 26,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFDE68A), Color(0xFFD97706)],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(
                              Icons.wifi_rounded,
                              color: Colors.white.withValues(alpha: 0.65),
                              size: 20,
                            ),
                          ],
                        ),
                        const ZevCoinIcon(size: 38, showGlow: true),
                      ],
                    ),
                    Text(
                      digits,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Text(
                          'ZEV CARD CHECKOUT',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        Text(
                          'ENCRYPTED',
                          style: TextStyle(
                            color: ZevColors.primaryBlue,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Animated Magnifying Glass Scanning Over Card
              AnimatedBuilder(
                animation: _ctrl,
                builder: (context, child) {
                  final t = _ctrl.value;
                  final dx = 22 + (t * 210);
                  final dy = 42 + math.sin(t * math.pi * 2) * 26;
                  return Positioned(
                    left: dx,
                    top: dy,
                    child: child!,
                  );
                },
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ZevColors.primaryBlue.withValues(alpha: 0.18),
                    border: Border.all(
                      color: ZevColors.primaryBlue,
                      width: 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.45),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.search_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          widget.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
          ),
        ),
      ],
    );
  }
}

/// Animated POS Terminal printing a ZEV Coin Receipt on successful payment.
class ZevPosSuccessReceiptVisual extends StatefulWidget {
  final int coins;
  final int bonus;
  final int balance;
  final String? orderId;

  const ZevPosSuccessReceiptVisual({
    super.key,
    required this.coins,
    required this.bonus,
    required this.balance,
    this.orderId,
  });

  @override
  State<ZevPosSuccessReceiptVisual> createState() =>
      _ZevPosSuccessReceiptVisualState();
}

class _ZevPosSuccessReceiptVisualState extends State<ZevPosSuccessReceiptVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _printCtrl;

  @override
  void initState() {
    super.initState();
    _printCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _printCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Receipt sliding out of POS printer slot
        SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.35),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(parent: _printCtrl, curve: Curves.easeOutBack),
          ),
          child: FadeTransition(
            opacity: _printCtrl,
            child: Container(
              width: 240,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: ZevColors.successGreen.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      ZevCoinIcon(size: 24),
                      SizedBox(width: 6),
                      Text(
                        'ZEV RECEIPT',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF080D1A),
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 14, color: Color(0xFFE2E8F0)),
                  Text(
                    '+${widget.coins} ZEV Coins',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: ZevColors.successGreen,
                    ),
                  ),
                  if (widget.bonus > 0)
                    Text(
                      '+${widget.bonus} Bonus Coins',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: ZevColors.successGreen,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Balance: ${widget.balance} Coins',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  if (widget.orderId != null && widget.orderId!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      widget.orderId!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        // POS Machine Body
        Container(
          width: 264,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1A2234) : const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: ZevColors.successGreen.withValues(alpha: 0.55),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: ZevColors.successGreen.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              // Printer slot line
              Container(
                height: 4,
                width: 180,
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 10),
              // POS Green Screen
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF064E3B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ZevColors.successGreen, width: 1.2),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF34D399),
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'APPROVED • PRINTED',
                      style: TextStyle(
                        color: Color(0xFFD1FAE5),
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Mini POS keypad dots
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(
                  4,
                  (_) => Container(
                    width: 40,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// POS Terminal with glowing Red Screen and bold Red Cross (X) when payment is declined/failed.
class ZevPosFailedTerminalVisual extends StatelessWidget {
  final String errorMessage;

  const ZevPosFailedTerminalVisual({
    super.key,
    required this.errorMessage,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 256,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1A2234) : const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: ZevColors.errorRed.withValues(alpha: 0.7),
              width: 1.8,
            ),
            boxShadow: [
              BoxShadow(
                color: ZevColors.errorRed.withValues(alpha: 0.28),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              // Red POS Screen with huge X
              Container(
                width: double.infinity,
                height: 120,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF991B1B), Color(0xFFDC2626)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFFCA5A5).withValues(alpha: 0.6),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 62,
                    ),
                    Text(
                      'PAYMENT DECLINED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(
                  4,
                  (_) => Container(
                    width: 38,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          errorMessage,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFFFCA5A5) : ZevColors.errorRed,
          ),
        ),
      ],
    );
  }
}
