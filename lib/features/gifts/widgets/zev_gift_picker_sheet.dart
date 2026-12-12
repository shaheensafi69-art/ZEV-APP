import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_toast.dart';
import '../../chat/widgets/zev_telegram_animated_sticker.dart';
import '../../profile/screens/zev_coins_screen.dart';
import '../models/zev_gift_model.dart';
import '../services/zev_gift_service.dart';

/// Luxury bottom sheet for selecting and sending virtual gifts in ZEV chat.
class ZevGiftPickerSheet extends StatefulWidget {
  final String peerId;
  final String peerUsername;
  final String peerFullName;
  final String peerAvatar;
  final String conversationId;
  final Function(ZevGiftModel gift, String? loveNote) onGiftSent;

  const ZevGiftPickerSheet({
    super.key,
    required this.peerId,
    required this.peerUsername,
    required this.peerFullName,
    required this.peerAvatar,
    required this.conversationId,
    required this.onGiftSent,
  });

  static Future<void> show(
    BuildContext context, {
    required String peerId,
    required String peerUsername,
    required String peerFullName,
    required String peerAvatar,
    required String conversationId,
    required Function(ZevGiftModel gift, String? loveNote) onGiftSent,
  }) {
    HapticFeedback.mediumImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      builder: (ctx) => ZevGiftPickerSheet(
        peerId: peerId,
        peerUsername: peerUsername,
        peerFullName: peerFullName,
        peerAvatar: peerAvatar,
        conversationId: conversationId,
        onGiftSent: onGiftSent,
      ),
    );
  }

  @override
  State<ZevGiftPickerSheet> createState() => _ZevGiftPickerSheetState();
}

class _ZevGiftPickerSheetState extends State<ZevGiftPickerSheet> {
  ZevGiftCategory _selectedCategory = ZevGiftCategory.all;
  ZevGiftModel _selectedGift = ZevGiftCatalog.gifts.first;
  final TextEditingController _noteController = TextEditingController();
  bool _showNoteInput = false;

  int _myBalance = 0;
  bool _isLoadingBalance = true;
  bool _isSending = false;

  static const List<String> _quickNotes = [
    'I love you ❤️',
    'Always in my heart ✨',
    'With all my love 🌹',
    'Thinking of you 💖',
    'Only for you 👑',
    'You are amazing 💫',
  ];

  @override
  void initState() {
    super.initState();
    _loadBalance();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadBalance() async {
    final bal = await ZevGiftService.instance.fetchMyCoinBalance();
    if (mounted) {
      setState(() {
        _myBalance = bal;
        _isLoadingBalance = false;
      });
    }
  }

  Future<void> _openRechargeScreen() async {
    HapticFeedback.lightImpact();
    await ZevCoinsScreen.open(context, initialTab: 0);
    _loadBalance();
  }

  Future<void> _handleSendGift() async {
    if (_isSending) return;

    if (_myBalance < _selectedGift.coinPrice) {
      HapticFeedback.vibrate();
      _openRechargeScreen();
      return;
    }

    setState(() => _isSending = true);
    HapticFeedback.mediumImpact();

    final note = _noteController.text.trim();
    final result = await ZevGiftService.instance.sendChatGift(
      receiverId: widget.peerId,
      conversationId: widget.conversationId,
      gift: _selectedGift,
      loveNote: note.isNotEmpty ? note : null,
    );

    if (!mounted) return;

    if (result.success) {
      HapticFeedback.heavyImpact();
      Navigator.of(context).pop();
      widget.onGiftSent(_selectedGift, note.isNotEmpty ? note : null);
    } else {
      setState(() => _isSending = false);
      HapticFeedback.vibrate();
      ZevToast.showError(
        context,
        result.errorMessage ?? 'Failed to send gift. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final displayedGifts = ZevGiftCatalog.getByCategory(_selectedCategory);
    final hasEnoughCoins = _myBalance >= _selectedGift.coinPrice;
    final recipientDisplayName = widget.peerFullName.isNotEmpty
        ? widget.peerFullName
        : '@${widget.peerUsername}';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: (screenHeight * 0.82).clamp(480.0, 720.0),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.94)
                : Colors.white.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : Colors.white.withValues(alpha: 0.8),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 28,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          padding: EdgeInsets.only(
            bottom: bottomInset > 0 ? bottomInset : 16,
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

              // 2. Header: Title, Recipient, and Balance Pill
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                child: Row(
                  children: [
                    // Recipient Avatar
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE2E8F0),
                      backgroundImage: widget.peerAvatar.isNotEmpty
                          ? NetworkImage(widget.peerAvatar)
                          : null,
                      child: widget.peerAvatar.isEmpty
                          ? Text(
                              widget.peerUsername.isNotEmpty
                                  ? widget.peerUsername[0].toUpperCase()
                                  : '👤',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : ZevColors.deepNavy,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Send Virtual Gift 💝',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: isDark ? Colors.white : ZevColors.deepNavy,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'For $recipientDisplayName',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Balance & Recharge Pill
                    GestureDetector(
                      onTap: _openRechargeScreen,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? [
                                    const Color(0xFF1E293B),
                                    const Color(0xFF0F172A),
                                  ]
                                : [
                                    const Color(0xFFFEF3C7),
                                    const Color(0xFFFDE68A),
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.5),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('🪙', style: TextStyle(fontSize: 14)),
                            const SizedBox(width: 4),
                            Text(
                              _isLoadingBalance ? '...' : '$_myBalance',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: isDark
                                    ? const Color(0xFFFCD34D)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFFF59E0B),
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                size: 12,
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

              const SizedBox(height: 6),

              // 3. Category Filter Chips
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: ZevGiftCategory.values.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = ZevGiftCategory.values[index];
                    final isSelected = _selectedCategory == cat;
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedCategory = cat);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? ZevColors.primaryBlue
                              : (isDark
                                  ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                                  : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? ZevColors.primaryBlue
                                : (isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0)),
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            cat.labelEn,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isSelected
                                  ? FontWeight.w900
                                  : FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : (isDark
                                      ? const Color(0xFFCBD5E1)
                                      : ZevColors.deepNavy),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 8),

              // 4. Gift Cards Grid
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: displayedGifts.length,
                  itemBuilder: (context, index) {
                    final gift = displayedGifts[index];
                    final isSelected = _selectedGift.id == gift.id;

                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        setState(() => _selectedGift = gift);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          gradient: isSelected
                              ? LinearGradient(
                                  colors: gift.gradientColors
                                      .map((c) => c.withValues(alpha: 0.22))
                                      .toList(),
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          color: isSelected
                              ? null
                              : (isDark
                                  ? const Color(0xFF1E293B).withValues(alpha: 0.5)
                                  : Colors.white),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isSelected
                                ? gift.gradientColors.first
                                : (isDark
                                    ? const Color(0xFF334155).withValues(alpha: 0.5)
                                    : const Color(0xFFE2E8F0)),
                            width: isSelected ? 2.0 : 1.0,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: gift.gradientColors.first
                                        .withValues(alpha: 0.35),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : null,
                        ),
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Gift Emoji / Animated Sticker
                                  Center(
                                    child: AnimatedScale(
                                      scale: isSelected ? 1.15 : 1.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: SizedBox(
                                        width: 42,
                                        height: 42,
                                        child: Center(
                                          child: (gift.hasStickerAsset || gift.animStyle != null)
                                              ? ZevTelegramAnimatedSticker(
                                                  localAsset: gift.stickerAsset,
                                                  emoji: gift.iconEmoji,
                                                  animStyle: gift.animStyle,
                                                  size: 38,
                                                  isInteractive: false,
                                                )
                                              : Text(
                                                  gift.iconEmoji,
                                                  style: const TextStyle(fontSize: 32),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),

                                  // Gift Title
                                  Text(
                                    gift.name,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                      color: isDark
                                          ? Colors.white
                                          : ZevColors.deepNavy,
                                    ),
                                  ),
                                  const SizedBox(height: 2),

                                  // Price Pill
                                  Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF0F172A)
                                            : const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            '🪙',
                                            style: TextStyle(fontSize: 9.5),
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            '${gift.coinPrice}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFF59E0B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Popular Ribbon
                            if (gift.isPopular)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEF4444),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'POPULAR',
                                    style: TextStyle(
                                      fontSize: 7.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

              // 5. Secret Love Note Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Toggle love note bar
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showNoteInput = !_showNoteInput);
                      },
                      child: Row(
                        children: [
                          Icon(
                            _showNoteInput
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 16,
                            color: const Color(0xFFFF2D55),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _showNoteInput
                                ? 'Secret love note:'
                                : '+ Add a secret love note',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? const Color(0xFFF43F5E)
                                  : const Color(0xFFE11D48),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _showNoteInput ? 'Close' : '',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_showNoteInput) ...[
                      const SizedBox(height: 6),
                      // Text field for love note
                      Container(
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E293B).withValues(alpha: 0.7)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: TextField(
                          controller: _noteController,
                          maxLength: 80,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white : ZevColors.deepNavy,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Write a sweet message or secret note...',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF94A3B8),
                            ),
                            counterText: '',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Quick phrase pills
                      SizedBox(
                        height: 26,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _quickNotes.length,
                          separatorBuilder: (_, index) => const SizedBox(width: 6),
                          itemBuilder: (context, idx) {
                            final phrase = _quickNotes[idx];
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                _noteController.text = phrase;
                                setState(() {});
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF334155).withValues(alpha: 0.5)
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  phrase,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: isDark
                                        ? const Color(0xFFE2E8F0)
                                        : ZevColors.deepNavy,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // 6. Action Button: Send Gift or Recharge
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isSending
                        ? null
                        : (hasEnoughCoins ? _handleSendGift : _openRechargeScreen),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      elevation: 4,
                      shadowColor: hasEnoughCoins
                          ? _selectedGift.gradientColors.first
                              .withValues(alpha: 0.45)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.35),
                    ),
                    child: Ink(
                      decoration: BoxDecoration(
                        gradient: hasEnoughCoins
                            ? LinearGradient(
                                colors: _selectedGift.gradientColors,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : const LinearGradient(
                                colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Center(
                        child: _isSending
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (hasEnoughCoins) ...[
                                    Text(
                                      _selectedGift.iconEmoji,
                                      style: const TextStyle(fontSize: 20),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Send ${_selectedGift.name} (${_selectedGift.coinPrice} Coins)',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  ] else ...[
                                    const Icon(
                                      Icons.bolt_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Top Up Coins (Need ${_selectedGift.coinPrice - _myBalance} more)',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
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
