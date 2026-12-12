import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/zev_theme.dart';
import '../../profile/screens/zev_payout_screen.dart';
import '../services/zev_gift_service.dart';

/// Bottom sheet showcasing received virtual gifts for a user profile,
/// with summary counters and a direct Cash Out / Payout button.
class ZevProfileGiftsSheet extends StatefulWidget {
  final String userId;
  final String username;
  final String fullName;
  final bool isMe;

  const ZevProfileGiftsSheet({
    super.key,
    required this.userId,
    required this.username,
    required this.fullName,
    required this.isMe,
  });

  static Future<void> show(
    BuildContext context, {
    required String userId,
    required String username,
    required String fullName,
    required bool isMe,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => ZevProfileGiftsSheet(
        userId: userId,
        username: username,
        fullName: fullName,
        isMe: isMe,
      ),
    );
  }

  @override
  State<ZevProfileGiftsSheet> createState() => _ZevProfileGiftsSheetState();
}

class _ZevProfileGiftsSheetState extends State<ZevProfileGiftsSheet> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _receivedGifts = [];
  Map<String, dynamic> _summary = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final gifts = await ZevGiftService.instance.fetchUserReceivedGifts(
      userId: widget.userId,
    );
    final sum = await ZevGiftService.instance.fetchGiftsSummary(
      userId: widget.userId,
    );

    if (mounted) {
      setState(() {
        _receivedGifts = gifts;
        _summary = sum;
        _isLoading = false;
      });
    }
  }

  void _openPayout() {
    HapticFeedback.lightImpact();
    final earningsUsd = (_summary['earnings_usd'] as num?)?.toDouble() ?? 0.0;
    final totalCoins = (_summary['total_earned_coins'] as num?)?.toInt() ?? 0;

    ZevPayoutScreen.open(
      context,
      currentEarningsUsd: earningsUsd,
      totalEarningsCoins: totalCoins,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.of(context).size.height;
    final totalGifts = (_summary['total_gifts'] as num?)?.toInt() ?? _receivedGifts.length;
    final earnedCoins = (_summary['total_earned_coins'] as num?)?.toInt() ?? 0;
    final earnedUsd = (_summary['earnings_usd'] as num?)?.toDouble() ?? 0.0;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: (screenHeight * 0.78).clamp(460.0, 700.0),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.97),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : Colors.white.withValues(alpha: 0.8),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Drag Handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.20)
                        : Colors.black.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // 2. Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    const Text('🎁', style: TextStyle(fontSize: 24)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isMe
                                ? 'Your Received Gifts'
                                : 'Gift Showcase of ${widget.fullName.isNotEmpty ? widget.fullName : "@${widget.username}"}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : ZevColors.deepNavy,
                            ),
                          ),
                          Text(
                            '$totalGifts gifts received so far',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 22),
                      color: isDark ? Colors.white70 : ZevColors.textMuted,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // 3. Stats Card
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [
                            const Color(0xFF1E293B),
                            const Color(0xFF0F172A),
                          ]
                        : [
                            const Color(0xFFFFF1F2),
                            const Color(0xFFFEF2F2),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFFFF2D55).withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          const Text('🪙', style: TextStyle(fontSize: 20)),
                          const SizedBox(height: 2),
                          Text(
                            '$earnedCoins',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                          Text(
                            'Coins Earned',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          const Text('💎', style: TextStyle(fontSize: 20)),
                          const SizedBox(height: 2),
                          Text(
                            '\$${earnedUsd.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF10B981),
                            ),
                          ),
                          Text(
                            'Cashable Value (USD)',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 4. Gifts List
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: ZevColors.primaryBlue,
                        ),
                      )
                    : _receivedGifts.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text('🎁', style: TextStyle(fontSize: 48)),
                                  const SizedBox(height: 12),
                                  Text(
                                    widget.isMe
                                        ? 'No gifts received yet'
                                        : 'No gifts yet',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? Colors.white
                                          : ZevColors.deepNavy,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Receive virtual gifts from friends in chats and live rooms.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? const Color(0xFF94A3B8)
                                          : ZevColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            itemCount: _receivedGifts.length,
                            separatorBuilder: (_, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, idx) {
                              final item = _receivedGifts[idx];
                              final sender = item['sender'] as Map<String, dynamic>?;
                              final senderName = sender?['username'] ??
                                  sender?['first_name'] ??
                                  'Friend';
                              final giftName = item['gift_name'] ?? 'Special Gift';
                              final emoji = item['gift_emoji'] ?? '🎁';
                              final coins = item['coins_amount'] ?? 0;
                              final receiverCoins =
                                  item['receiver_coins'] ?? (coins * 0.4).floor();

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Text(emoji, style: const TextStyle(fontSize: 28)),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            giftName,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: isDark
                                                  ? Colors.white
                                                  : ZevColors.deepNavy,
                                            ),
                                          ),
                                          Text(
                                            'From @$senderName',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark
                                                  ? const Color(0xFF94A3B8)
                                                  : ZevColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '+$receiverCoins 🪙',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF10B981),
                                          ),
                                        ),
                                        Text(
                                          'Value: $coins Coins',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            color: isDark
                                                ? const Color(0xFF64748B)
                                                : ZevColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),

              // 5. Cash Out Action Button (for owner)
              if (widget.isMe)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _openPayout,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        elevation: 4,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.account_balance_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Cash Out & Withdraw Earnings',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
