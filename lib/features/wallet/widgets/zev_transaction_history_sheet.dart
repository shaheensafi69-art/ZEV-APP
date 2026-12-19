import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_coin_icon.dart';
import '../models/zev_wallet_models.dart';
import '../services/zev_currency_service.dart';
import '../services/zev_wallet_service.dart';

/// Unified Transaction History Modal displaying actual database records from
/// `coin_purchases`, `gift_transactions`, and `payout_requests`.
class ZevTransactionHistorySheet extends StatefulWidget {
  const ZevTransactionHistorySheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      builder: (_) => const ZevTransactionHistorySheet(),
    );
  }

  @override
  State<ZevTransactionHistorySheet> createState() =>
      _ZevTransactionHistorySheetState();
}

class _ZevTransactionHistorySheetState
    extends State<ZevTransactionHistorySheet> {
  final ZevWalletService _wallet = ZevWalletService.instance;
  ZevTransactionCategory? _selectedFilter;

  @override
  void initState() {
    super.initState();
    _wallet.loadTransactions();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final height = MediaQuery.sizeOf(context).height * 0.82;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0B0F19).withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? ZevColors.darkBorder
                  : Colors.white.withValues(alpha: 0.95),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      const ZevCoinIcon(size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Transaction History',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: isDark
                                ? ZevColors.darkTextPrimary
                                : ZevColors.deepNavy,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(
                          Icons.close_rounded,
                          color: isDark
                              ? ZevColors.darkTextSecondary
                              : ZevColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                // Filter chips
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      _buildFilterChip(isDark, null, 'All'),
                      _buildFilterChip(
                        isDark,
                        ZevTransactionCategory.purchase,
                        'Purchases',
                      ),
                      _buildFilterChip(
                        isDark,
                        ZevTransactionCategory.giftReceived,
                        'Earnings',
                      ),
                      _buildFilterChip(
                        isDark,
                        ZevTransactionCategory.giftSent,
                        'Gifts Sent',
                      ),
                      _buildFilterChip(
                        isDark,
                        ZevTransactionCategory.payout,
                        'Payouts',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListenableBuilder(
                    listenable: _wallet,
                    builder: (context, _) {
                      if (_wallet.isLoadingTransactions &&
                          _wallet.transactions.isEmpty) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: ZevColors.primaryBlue,
                          ),
                        );
                      }

                      final filtered = _selectedFilter == null
                          ? _wallet.transactions
                          : _wallet.transactions
                              .where((t) => t.category == _selectedFilter)
                              .toList();

                      if (filtered.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const ZevCoinIcon(size: 54, showGlow: true),
                                const SizedBox(height: 14),
                                Text(
                                  'No Transactions Yet',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? ZevColors.darkTextPrimary
                                        : ZevColors.deepNavy,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Your coin purchases, creator earnings, and payouts will appear here.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? ZevColors.darkTextSecondary
                                        : ZevColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return RefreshIndicator(
                        color: ZevColors.primaryBlue,
                        onRefresh: () => _wallet.loadTransactions(),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (_, idx) =>
                              _buildTransactionRow(isDark, filtered[idx]),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    bool isDark,
    ZevTransactionCategory? category,
    String label,
  ) {
    final selected = _selectedFilter == category;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = category),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? ZevColors.primaryBlue.withValues(alpha: 0.16)
              : (isDark ? ZevColors.darkCard : ZevColors.softSurface),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? ZevColors.primaryBlue
                : (isDark ? ZevColors.darkBorder : ZevColors.border),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selected
                ? (isDark ? ZevColors.primaryBlue : const Color(0xFF0284C7))
                : (isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted),
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionRow(bool isDark, ZevWalletTransaction tx) {
    final isPositive = tx.coinsAmount >= 0 &&
        tx.category != ZevTransactionCategory.payout;
    final formattedDate = DateFormat('MMM d, HH:mm').format(tx.createdAt.toLocal());

    Color statusColor;
    switch (tx.status.toLowerCase()) {
      case 'completed':
      case 'approved':
      case 'paid':
        statusColor = ZevColors.successGreen;
        break;
      case 'failed':
      case 'rejected':
      case 'cancelled':
        statusColor = ZevColors.errorRed;
        break;
      default:
        statusColor = ZevColors.warningAmber;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? ZevColors.darkCard : ZevColors.softSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? ZevColors.darkBorder : ZevColors.border,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: ZevColors.primaryBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(child: ZevCoinIcon(size: 26)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? ZevColors.darkTextPrimary
                        : ZevColors.deepNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${tx.subtitle} • $formattedDate',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark
                        ? ZevColors.darkTextSecondary
                        : ZevColors.textMuted,
                  ),
                ),
                if (tx.reference != null && tx.reference!.isNotEmpty)
                  Text(
                    'Ref: ${tx.reference}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark
                          ? ZevColors.darkTextMuted
                          : ZevColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                tx.coinsAmount == 0 && tx.monetaryAmount != null
                    ? ZevCurrencyService.instance.formatConvertedPrice(
                        amount: tx.monetaryAmount!,
                        sourceCurrency: tx.currency,
                      )
                    : '${isPositive ? '+' : ''}${tx.coinsAmount} Coins',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: isPositive
                      ? ZevColors.successGreen
                      : (isDark
                          ? ZevColors.darkTextPrimary
                          : ZevColors.deepNavy),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tx.status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
