import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/zev_sticker_model.dart';
import '../services/zev_dynamic_sticker_service.dart';
import '../../../core/theme/zev_theme.dart';
import 'zev_telegram_animated_sticker.dart';

/// Flagship Telegram-grade Clearmorphic Live Sticker Picker Sheet for ZEV Chat.
/// Displays live animated vector & Cloudflare R2 stickers arranged by curated packs.
class ZevStickerPickerSheet extends StatefulWidget {
  final ValueChanged<ZevSticker> onStickerSelected;

  const ZevStickerPickerSheet({
    super.key,
    required this.onStickerSelected,
  });

  /// Presents the Clearmorphic live sticker picker modal cleanly.
  static Future<void> show(
    BuildContext context, {
    required ValueChanged<ZevSticker> onStickerSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ZevStickerPickerSheet(
        onStickerSelected: onStickerSelected,
      ),
    );
  }

  @override
  State<ZevStickerPickerSheet> createState() => _ZevStickerPickerSheetState();
}

class _ZevStickerPickerSheetState extends State<ZevStickerPickerSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<ZevStickerPack> _packs = [];

  List<ZevStickerPack> _computeEffectivePacks() {
    final basePacks = ZevDynamicStickerService.instance.packs;
    final recents = ZevDynamicStickerService.instance.recentStickers;
    final saved = ZevDynamicStickerService.instance.savedStickers;
    final List<ZevStickerPack> result = [];

    // 1. WhatsApp / Telegram style Recent Stickers pack (up to 30)
    result.add(
      ZevStickerPack(
        id: 'user_recent_stickers_pack',
        title: 'Recent',
        iconEmoji: '🕒',
        stickers: recents,
        isAnimated: true,
      ),
    );

    // 2. Saved / Favorite stickers pack
    if (saved.isNotEmpty) {
      result.add(
        ZevStickerPack(
          id: 'user_saved_stickers_pack',
          title: 'Saved',
          iconEmoji: '⭐',
          stickers: saved,
          isAnimated: true,
        ),
      );
    }

    result.addAll(basePacks);
    return result;
  }

  @override
  void initState() {
    super.initState();
    _packs = _computeEffectivePacks();
    final tabCount = _packs.isEmpty ? 1 : _packs.length;
    final recents = ZevDynamicStickerService.instance.recentStickers;
    // Default to Recent if has items, otherwise start on first sticker pack (index 1)
    final initialIdx = (recents.isNotEmpty || _packs.length <= 1) ? 0 : 1;
    _tabController = TabController(
      length: tabCount,
      vsync: this,
      initialIndex: initialIdx.clamp(0, tabCount - 1),
    );

    ZevDynamicStickerService.instance.addListener(_onServiceUpdated);
    // Silent background load and sync
    ZevDynamicStickerService.instance.init();
    ZevDynamicStickerService.instance.syncRemotePacks().ignore();
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    final updatedPacks = _computeEffectivePacks();
    if (updatedPacks.length != _packs.length ||
        !listEquals(updatedPacks.map((p) => p.id).toList(),
            _packs.map((p) => p.id).toList())) {
      final oldIndex = _tabController.index;
      _tabController.dispose();
      final newCount = updatedPacks.isEmpty ? 1 : updatedPacks.length;
      _tabController = TabController(
        length: newCount,
        vsync: this,
        initialIndex: updatedPacks.isEmpty ? 0 : oldIndex.clamp(0, newCount - 1),
      );
    }
    setState(() {
      _packs = updatedPacks;
    });
  }

  @override
  void dispose() {
    ZevDynamicStickerService.instance.removeListener(_onServiceUpdated);
    _tabController.dispose();
    super.dispose();
  }

  void _selectSticker(ZevSticker sticker) {
    HapticFeedback.mediumImpact();
    // Record into recent history (dedupes, moves to index 0, capped at 30)
    ZevDynamicStickerService.instance.recordUsedSticker(sticker).ignore();
    // 1. Invoke selection callback first so optimistic send begins immediately
    widget.onStickerSelected(sticker);
    // 2. Dismiss picker
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final height = MediaQuery.of(context).size.height * (kIsWeb ? 0.70 : 0.65);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                : Colors.white.withValues(alpha: 0.94),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.95),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.14),
                blurRadius: 36,
                offset: const Offset(0, -10),
              ),
            ],
          ),
          child: Column(
            children: [
              // Top drag pill
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.22)
                      : Colors.black.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 12),

              // Sheet Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: ZevColors.primaryBlue,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Live Animated Stickers',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : ZevColors.deepNavy,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              if (_packs.isEmpty)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: ZevColors.primaryBlue,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Syncing sticker packs...',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                // Clearmorphic Tab Bar capsule for sticker packs
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B).withValues(alpha: 0.60)
                        : const Color(0xFFF1F5F9).withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.04),
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    indicator: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF334155)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    labelColor: isDark ? Colors.white : ZevColors.secondaryBlue,
                    unselectedLabelColor: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    tabs: _packs.map((pack) {
                      return Tab(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildPackTabIcon(pack),
                              const SizedBox(width: 8),
                              Text('${pack.title} (${pack.stickers.length})'),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 4),

                // Tab Views containing sticker grid
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: _packs.map((pack) {
                      if (pack.stickers.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : ZevColors.primaryBlue.withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  pack.id == 'user_recent_stickers_pack'
                                      ? Icons.history_rounded
                                      : Icons.auto_awesome_rounded,
                                  size: 36,
                                  color: isDark ? Colors.white60 : ZevColors.primaryBlue,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                pack.id == 'user_recent_stickers_pack'
                                    ? 'No Recent Stickers'
                                    : 'No stickers yet',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                pack.id == 'user_recent_stickers_pack'
                                    ? 'Stickers you send will appear here (up to 30)'
                                    : 'Check back soon for new additions',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                        physics: const BouncingScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: kIsWeb ? 6 : 4,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.0,
                        ),
                        itemCount: pack.stickers.length,
                        itemBuilder: (context, index) {
                          final sticker = pack.stickers[index];
                          return _StickerGridTile(
                            sticker: sticker,
                            isDark: isDark,
                            onTap: () => _selectSticker(sticker),
                          );
                        },
                      );
                    }).toList(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPackTabIcon(ZevStickerPack pack) {
    if (pack.id == 'user_recent_stickers_pack') {
      return const Icon(
        Icons.history_rounded,
        size: 19,
        color: ZevColors.primaryBlue,
      );
    }
    if (pack.id == 'user_saved_stickers_pack') {
      return const Text('⭐', style: TextStyle(fontSize: 15));
    }
    final cover = pack.effectiveCoverUrl;
    if (cover != null && cover.isNotEmpty) {
      final lower = cover.toLowerCase();
      final isImage = lower.endsWith('.webp') ||
          lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.gif');
      if (isImage) {
        if (cover.startsWith('assets/')) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.asset(
              cover,
              width: 20,
              height: 20,
              fit: BoxFit.contain,
              errorBuilder: (ctx, err, stack) => _buildFallbackEmoji(pack.iconEmoji),
            ),
          );
        } else {
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.network(
              cover,
              width: 20,
              height: 20,
              fit: BoxFit.contain,
              errorBuilder: (ctx, err, stack) => _buildFallbackEmoji(pack.iconEmoji),
            ),
          );
        }
      } else {
        // TGS or Lottie vector
        return SizedBox(
          width: 20,
          height: 20,
          child: ZevTelegramAnimatedSticker(
            localAsset: cover.startsWith('assets/') ? cover : null,
            lottieUrl: !cover.startsWith('assets/') ? cover : null,
            size: 20,
            isInteractive: false,
          ),
        );
      }
    }
    return _buildFallbackEmoji(pack.iconEmoji);
  }

  Widget _buildFallbackEmoji(String emoji) {
    final display = (emoji.isEmpty || emoji == '✨') ? '🎨' : emoji;
    return Text(display, style: const TextStyle(fontSize: 15));
  }
}

class _StickerGridTile extends StatelessWidget {
  final ZevSticker sticker;
  final bool isDark;
  final VoidCallback onTap;

  const _StickerGridTile({
    required this.sticker,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        splashColor: const Color(0xFF6366F1).withValues(alpha: 0.15),
        highlightColor: const Color(0xFF6366F1).withValues(alpha: 0.08),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.70)
                : Colors.white.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          padding: const EdgeInsets.all(6),
          child: Center(
            child: IgnorePointer(
              child: ZevTelegramAnimatedSticker(
                sticker: sticker,
                localAsset: sticker.localAsset,
                size: 64,
                isInteractive: false,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
