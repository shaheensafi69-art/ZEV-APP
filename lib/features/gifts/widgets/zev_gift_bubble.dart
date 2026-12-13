import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/zev_theme.dart';
import '../../chat/widgets/zev_telegram_animated_sticker.dart';
import '../../profile/screens/zev_coins_screen.dart';
import '../models/zev_gift_model.dart';

/// In-Chat minimalist luxury card bubble for sent & received virtual gifts.
/// Compact, sleek, borderless/minimal-outline design that fits naturally into chat.
class ZevGiftBubble extends StatefulWidget {
  final Map<String, dynamic> giftData;
  final bool isMine;
  final DateTime createdAt;
  final String status;
  final VoidCallback? onReplayAnimation;

  const ZevGiftBubble({
    super.key,
    required this.giftData,
    required this.isMine,
    required this.createdAt,
    required this.status,
    this.onReplayAnimation,
  });

  @override
  State<ZevGiftBubble> createState() => _ZevGiftBubbleState();
}

class _ZevGiftBubbleState extends State<ZevGiftBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _openWallet() {
    HapticFeedback.lightImpact();
    ZevCoinsScreen.open(context, initialTab: 1);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final data = widget.giftData;

    final giftId = data['gift_id']?.toString() ?? '';
    final giftModel = ZevGiftCatalog.findById(giftId);

    final giftNameEn =
        data['gift_name']?.toString() ?? giftModel?.name ?? 'Special Gift';
    final emoji = data['icon_emoji']?.toString() ??
        giftModel?.iconEmoji ??
        data['gift_emoji']?.toString() ??
        '🎁';
    final coins = (data['coins'] as num?)?.toInt() ??
        (data['coins_amount'] as num?)?.toInt() ??
        giftModel?.coinPrice ??
        10;
    final earnedCoins = (data['receiver_coins'] as num?)?.toInt() ??
        (data['creator_earned_coins'] as num?)?.toInt() ??
        (coins * 0.40).floor();
    final loveNote = data['love_note']?.toString();

    final gradientColors = giftModel?.gradientColors ??
        const [Color(0xFFFF2D55), Color(0xFFFF8E53)];

    final timeStr =
        "${widget.createdAt.hour.toString().padLeft(2, '0')}:${widget.createdAt.minute.toString().padLeft(2, '0')}";

    return Container(
      constraints: const BoxConstraints(maxWidth: 195),
      margin: const EdgeInsets.symmetric(vertical: 2.5),
      child: ClipRRect(
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(widget.isMine ? 18 : 6),
          bottomRight: Radius.circular(widget.isMine ? 6 : 18),
        ),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1E2638).withValues(alpha: 0.92)
                  : Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(widget.isMine ? 18 : 6),
                bottomRight: Radius.circular(widget.isMine ? 6 : 18),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Minimal header ribbon (gradient accent bar)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: gradientColors,
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.card_giftcard_rounded,
                        color: Colors.white,
                        size: 13,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.isMine ? 'Gift Sent' : 'Gift Received',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const Spacer(),
                      if (widget.onReplayAnimation != null)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onReplayAnimation?.call();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 11,
                                ),
                                SizedBox(width: 2),
                                Text(
                                  'Play',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Compact Content Body
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Sticker / Animated emoji (clean, compact ~52px)
                      ScaleTransition(
                        scale: _scaleAnimation,
                        child: (giftModel?.hasStickerAsset == true ||
                                giftModel?.animStyle != null)
                            ? ZevTelegramAnimatedSticker(
                                localAsset: giftModel?.stickerAsset,
                                emoji: emoji,
                                animStyle: giftModel?.animStyle,
                                size: 44,
                              )
                            : Text(
                                emoji,
                                style: const TextStyle(fontSize: 34),
                              ),
                      ),
                      const SizedBox(height: 4),

                      // Gift Name
                      Text(
                        giftNameEn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : ZevColors.deepNavy,
                        ),
                      ),

                      const SizedBox(height: 6),

                      // Single-row Minimalist Stats: Coins & Earnings
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '🪙 $coins',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? const Color(0xFFFCD34D)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '•',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white30 : Colors.black26,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '💎 +$earnedCoins',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFF059669),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Optional Secret Love Note (Minimalist Quote)
                      if (loveNote != null && loveNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF2D55).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.favorite_rounded,
                                  size: 11,
                                  color: Color(0xFFFF2D55),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  '«$loveNote»',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontStyle: FontStyle.italic,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? const Color(0xFFFDA4AF)
                                        : const Color(0xFFE11D48),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 6),

                      // Minimal Wallet Link
                      GestureDetector(
                        onTap: _openWallet,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 12,
                                color: ZevColors.primaryBlue,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Wallet & Cash Out ↗',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: ZevColors.primaryBlue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom Timestamp & Status
                Padding(
                  padding: const EdgeInsets.only(right: 8, left: 8, bottom: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: isDark
                              ? const Color(0xFF64748B)
                              : ZevColors.textMuted,
                        ),
                      ),
                      if (widget.isMine) ...[
                        const SizedBox(width: 3),
                        Icon(
                          widget.status == 'read'
                              ? Icons.done_all_rounded
                              : (widget.status == 'delivered'
                                  ? Icons.done_all_rounded
                                  : Icons.done_rounded),
                          size: 13,
                          color: widget.status == 'read'
                              ? ZevColors.primaryBlue
                              : (isDark ? Colors.white38 : Colors.black26),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
