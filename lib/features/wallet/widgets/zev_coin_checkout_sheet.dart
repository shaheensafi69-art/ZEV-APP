import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_coin_icon.dart';
import '../models/zev_wallet_models.dart';
import '../services/zev_wallet_service.dart';

/// Custom ZEV-branded Native Checkout Bottom Sheet.
/// Inherits ZEV's full light/dark design system, supports store-native sheets
/// (Apple App Store / Google Play) and server-validated ZEV Pay flows on Web.
class ZevCoinCheckoutSheet extends StatefulWidget {
  final ZevCoinPackage package;
  final VoidCallback onViewTransactions;

  const ZevCoinCheckoutSheet({
    super.key,
    required this.package,
    required this.onViewTransactions,
  });

  static Future<void> show(
    BuildContext context, {
    required ZevCoinPackage package,
    required VoidCallback onViewTransactions,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => ZevCoinCheckoutSheet(
        package: package,
        onViewTransactions: onViewTransactions,
      ),
    );
  }

  @override
  State<ZevCoinCheckoutSheet> createState() => _ZevCoinCheckoutSheetState();
}

class _ZevCoinCheckoutSheetState extends State<ZevCoinCheckoutSheet> {
  final ZevWalletService _wallet = ZevWalletService.instance;
  late List<ZevAvailablePaymentMethod> _methods;
  late ZevAvailablePaymentMethod _selectedMethod;

  StreamSubscription<ZevCheckoutResult>? _sub;
  ZevCheckoutPhase _phase = ZevCheckoutPhase.idle;
  String? _statusMessage;
  ZevCheckoutResult? _finalResult;
  CardFieldInputDetails? _cardDetails;

  @override
  void initState() {
    super.initState();
    _methods = _wallet.availablePaymentMethodsFor(widget.package);
    _selectedMethod = _methods.first;
    _sub = _wallet.checkoutEvents.listen(_onCheckoutEvent);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onCheckoutEvent(ZevCheckoutResult event) {
    if (!mounted) return;
    if (event.phase == ZevCheckoutPhase.succeeded) {
      HapticFeedback.heavyImpact();
    } else if (event.phase == ZevCheckoutPhase.failed) {
      HapticFeedback.vibrate();
    }
    setState(() {
      _phase = event.phase;
      _statusMessage = event.message;
      if (event.phase == ZevCheckoutPhase.succeeded) {
        _finalResult = event;
      }
    });
  }

  Future<void> _confirmPurchase() async {
    HapticFeedback.mediumImpact();
    await _wallet.startPurchase(
      pkg: widget.package,
      method: _selectedMethod,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pkg = widget.package;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0B0F19).withValues(alpha: 0.94)
                : Colors.white.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : Colors.white.withValues(alpha: 0.95),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 36,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: _phase == ZevCheckoutPhase.succeeded
                    ? _buildSuccessView(isDark)
                    : _buildCheckoutForm(isDark, pkg),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCheckoutForm(bool isDark, ZevCoinPackage pkg) {
    final isBusy = _phase == ZevCheckoutPhase.processing ||
        _phase == ZevCheckoutPhase.awaitingVerification;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Drag handle
        Center(
          child: Container(
            width: 40,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Header
        Row(
          children: [
            const ZevCoinIcon(size: 34, showGlow: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Checkout',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    'Instant delivery to your ZEV Wallet',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: isBusy ? null : () => Navigator.pop(context),
              icon: Icon(
                Icons.close_rounded,
                color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Package Summary Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? ZevColors.darkCard : ZevColors.softSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: ZevColors.primaryBlue.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              const ZevCoinIcon(size: 46, showGlow: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${pkg.coins} ZEV Coins',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                      ),
                    ),
                    if (pkg.bonusCoins > 0)
                      Text(
                        '+${pkg.bonusCoins} Bonus Coins (${pkg.totalCreditedCoins} Total)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ZevColors.successGreen,
                        ),
                      )
                    else
                      Text(
                        'Digital Goods • ${pkg.displayCurrency}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                pkg.displayPrice,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: isDark ? ZevColors.primaryBlue : ZevColors.deepNavy,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Available Payment Methods
        Text(
          'Payment Method',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        ..._methods.map((method) {
          final isSelected = method.type == _selectedMethod.type;
          return GestureDetector(
            onTap: isBusy
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedMethod = method);
                  },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: isDark ? ZevColors.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected
                      ? ZevColors.primaryBlue
                      : (isDark ? ZevColors.darkBorder : ZevColors.border),
                  width: isSelected ? 1.8 : 1.1,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: ZevColors.primaryBlue.withValues(alpha: 0.14),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _iconForMethod(method.type),
                      color: isDark ? ZevColors.primaryBlue : const Color(0xFF0284C7),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          method.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                          ),
                        ),
                        Text(
                          method.subtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: isSelected ? ZevColors.primaryBlue : ZevColors.textMuted,
                    size: 22,
                  ),
                ],
              ),
            ),
          );
        }),

        // Custom ZEV-styled Stripe Card Input (when Credit/Debit Card is selected on mobile)
        if (!kIsWeb && _selectedMethod.type == ZevPaymentMethodType.stripeCard) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? ZevColors.darkCard : ZevColors.softSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (_cardDetails?.complete ?? false)
                    ? ZevColors.primaryBlue
                    : (isDark ? ZevColors.darkBorder : ZevColors.border),
                width: 1.4,
              ),
            ),
            child: CardField(
              onCardChanged: (card) {
                setState(() => _cardDetails = card);
              },
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Status Banner (Pending / Failed / Cancelled / Verifying)
        if (_phase != ZevCheckoutPhase.idle && _statusMessage != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _phase == ZevCheckoutPhase.failed
                  ? ZevColors.errorRed.withValues(alpha: 0.12)
                  : ZevColors.primaryBlue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _phase == ZevCheckoutPhase.failed
                    ? ZevColors.errorRed.withValues(alpha: 0.35)
                    : ZevColors.primaryBlue.withValues(alpha: 0.30),
              ),
            ),
            child: Row(
              children: [
                if (isBusy)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ZevColors.primaryBlue,
                    ),
                  )
                else
                  Icon(
                    _phase == ZevCheckoutPhase.failed
                        ? Icons.error_outline_rounded
                        : Icons.info_outline_rounded,
                    size: 18,
                    color: _phase == ZevCheckoutPhase.failed
                        ? ZevColors.errorRed
                        : ZevColors.primaryBlue,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _statusMessage!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),

        // Confirm & Pay CTA:
        // Use official Apple Pay / Google Pay PlatformPayButton when selected on mobile,
        // and ZEV's custom CTA for Card / Web methods.
        if (!kIsWeb &&
            (_selectedMethod.type == ZevPaymentMethodType.stripeApplePay ||
                _selectedMethod.type == ZevPaymentMethodType.stripeGooglePay))
          SizedBox(
            height: 54,
            width: double.infinity,
            child: isBusy
                ? Container(
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white : Colors.black,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: isDark ? Colors.black : Colors.white,
                        ),
                      ),
                    ),
                  )
                : PlatformPayButton(
                    type: PlatformButtonType.pay,
                    appearance: isDark
                        ? PlatformButtonStyle.white
                        : PlatformButtonStyle.black,
                    borderRadius: 16,
                    onPressed: _confirmPurchase,
                  ),
          )
        else
          Container(
            height: 54,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [ZevColors.primaryBlue, ZevColors.secondaryBlue],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: ZevColors.primaryBlue.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: (isBusy ||
                        (!kIsWeb &&
                            _selectedMethod.type ==
                                ZevPaymentMethodType.stripeCard &&
                            !(_cardDetails?.complete ?? false)))
                    ? null
                    : _confirmPurchase,
                child: Center(
                  child: isBusy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Pay ${pkg.displayPrice}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.2,
                          ),
                        ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),

        // Security & Terms Note
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_rounded,
              size: 13,
              color: isDark ? ZevColors.darkTextMuted : ZevColors.textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Secure payments by ZEV • Virtual coins are non-refundable once credited.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? ZevColors.darkTextMuted : ZevColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSuccessView(bool isDark) {
    final coins = _finalResult?.coinsCredited ?? widget.package.coins;
    final bonus = _finalResult?.bonusCoins ?? widget.package.bonusCoins;
    final balance = _finalResult?.newBalance ?? _wallet.summary.coinsBalance;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ZevColors.successGreen.withValues(alpha: 0.14),
            border: Border.all(
              color: ZevColors.successGreen.withValues(alpha: 0.4),
              width: 2,
            ),
          ),
          child: const Center(child: ZevCoinIcon(size: 56, showGlow: true)),
        ),
        const SizedBox(height: 16),
        Text(
          'Coins Added!',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '+$coins ZEV Coins${bonus > 0 ? ' (+$bonus Bonus)' : ''}',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: ZevColors.successGreen,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? ZevColors.darkCard : ZevColors.softSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? ZevColors.darkBorder : ZevColors.border,
            ),
          ),
          child: Column(
            children: [
              Text(
                'Updated Wallet Balance: $balance Coins',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                ),
              ),
              if (_finalResult?.orderId != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Ref: ${_finalResult!.orderId}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? ZevColors.darkTextMuted : ZevColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onViewTransactions();
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: BorderSide(
                    color: isDark ? ZevColors.darkBorder : ZevColors.border,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'View Transaction',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ZevColors.primaryBlue,
                  foregroundColor: ZevColors.constantNavy,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Continue',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  IconData _iconForMethod(ZevPaymentMethodType type) {
    switch (type) {
      case ZevPaymentMethodType.stripeApplePay:
        return Icons.apple_rounded;
      case ZevPaymentMethodType.stripeGooglePay:
        return Icons.g_mobiledata_rounded;
      case ZevPaymentMethodType.stripeCard:
        return Icons.credit_card_rounded;
      case ZevPaymentMethodType.paypal:
        return Icons.account_balance_wallet_rounded;
      case ZevPaymentMethodType.nowpaymentsCrypto:
        return Icons.currency_bitcoin_rounded;
    }
  }
}
