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
import 'zev_pos_payment_visuals.dart';

/// Custom ZEV-branded Native Checkout Bottom Sheet.
/// Features:
/// - Saved tokenized cards (PCI-compliant Stripe PaymentMethods) + Save Card checkbox
/// - Animated ZEV Bank Card + Magnifying Glass verification scanner
/// - Animated POS Terminal printing a receipt on success / glowing Red X on failure
/// - Official Apple Pay & Google Pay PlatformPayButton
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
  bool _saveCard = true;
  ZevSavedCard? _selectedSavedCard;

  @override
  void initState() {
    super.initState();
    _methods = _wallet.availablePaymentMethodsFor(widget.package);
    _selectedMethod = _methods.first;
    _wallet.loadSavedCards();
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
      saveCard: _saveCard,
      savedCard: _selectedSavedCard,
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
                child: _buildBodyForPhase(isDark, pkg),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBodyForPhase(bool isDark, ZevCoinPackage pkg) {
    if (_phase == ZevCheckoutPhase.processing ||
        _phase == ZevCheckoutPhase.awaitingVerification) {
      return _buildScanningView(isDark);
    }
    if (_phase == ZevCheckoutPhase.succeeded) {
      return _buildSuccessView(isDark);
    }
    if (_phase == ZevCheckoutPhase.failed) {
      return _buildFailedView(isDark);
    }
    return _buildCheckoutForm(isDark, pkg);
  }

  Widget _buildScanningView(bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
        const SizedBox(height: 24),
        ZevScanningCardVisual(
          label: _statusMessage ?? 'Verifying your card securely...',
          last4: _selectedSavedCard?.last4,
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: ZevColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Please do not close this screen',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildFailedView(bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
        const SizedBox(height: 20),
        ZevPosFailedTerminalVisual(
          errorMessage: _statusMessage ?? 'Payment was declined. Please try another card.',
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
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
                  'Cancel',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: () => setState(() {
                  _phase = ZevCheckoutPhase.idle;
                  _statusMessage = null;
                }),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ZevColors.primaryBlue,
                  foregroundColor: ZevColors.constantNavy,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Try Again',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCheckoutForm(bool isDark, ZevCoinPackage pkg) {
    final savedCards = _wallet.savedCards;
    final canPayWithCard = _selectedSavedCard != null || (_cardDetails?.complete ?? false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              onPressed: () => Navigator.pop(context),
              icon: Icon(
                Icons.close_rounded,
                color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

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
              const ZevCoinIcon(size: 44, showGlow: true),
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
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedMethod = method;
                if (method.type != ZevPaymentMethodType.stripeCard) {
                  _selectedSavedCard = null;
                }
              });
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

        // Saved Cards & Custom Card Input
        if (!kIsWeb && _selectedMethod.type == ZevPaymentMethodType.stripeCard) ...[
          if (savedCards.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Saved Cards',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            ...savedCards.map((card) {
              final active = _selectedSavedCard?.id == card.id;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedSavedCard = active ? null : card);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? ZevColors.darkCard : ZevColors.softSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active
                          ? ZevColors.primaryBlue
                          : (isDark ? ZevColors.darkBorder : ZevColors.border),
                      width: active ? 1.6 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.credit_card_rounded,
                        color: ZevColors.primaryBlue,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${card.displayBrand} •••• ${card.last4}  (${card.expiryFormatted})',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? ZevColors.darkTextPrimary
                                : ZevColors.deepNavy,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: isDark
                              ? ZevColors.darkTextMuted
                              : ZevColors.textMuted,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () async {
                          await _wallet.deleteSavedCard(card.id);
                          if (_selectedSavedCard?.id == card.id && mounted) {
                            setState(() => _selectedSavedCard = null);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],

          if (_selectedSavedCard == null) ...[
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
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _saveCard = !_saveCard);
              },
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _saveCard,
                      activeColor: ZevColors.primaryBlue,
                      checkColor: ZevColors.constantNavy,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      onChanged: (v) => setState(() => _saveCard = v ?? false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Save this card securely for future ZEV payments',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? ZevColors.darkTextSecondary
                            : ZevColors.deepNavy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],

        if (_phase == ZevCheckoutPhase.pending && _statusMessage != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ZevColors.primaryBlue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: ZevColors.primaryBlue.withValues(alpha: 0.30),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: ZevColors.primaryBlue,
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

        if (!kIsWeb &&
            (_selectedMethod.type == ZevPaymentMethodType.stripeApplePay ||
                _selectedMethod.type == ZevPaymentMethodType.stripeGooglePay))
          SizedBox(
            height: 54,
            width: double.infinity,
            child: PlatformPayButton(
              type: PlatformButtonType.pay,
              appearance:
                  isDark ? PlatformButtonStyle.white : PlatformButtonStyle.black,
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
                onTap: (!kIsWeb &&
                        _selectedMethod.type == ZevPaymentMethodType.stripeCard &&
                        !canPayWithCard)
                    ? null
                    : _confirmPurchase,
                child: Center(
                  child: Text(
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
        ZevPosSuccessReceiptVisual(
          coins: coins,
          bonus: bonus,
          balance: balance,
          orderId: _finalResult?.orderId,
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
