import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/zev_sticker_model.dart';
import '../services/zev_dynamic_sticker_service.dart';
import '../../../core/theme/zev_theme.dart';
import 'zev_telegram_animated_sticker.dart';

/// Flagship Telegram-grade Clearmorphic Live Sticker Picker Sheet for ZEV Chat.
/// Displays live animated vector stickers arranged by curated packs (50+ stickers per section).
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
      barrierColor: Colors.black.withValues(alpha: 0.35),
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
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _packs = ZevDynamicStickerService.instance.packs;
    final tabCount = _packs.isEmpty ? 1 : _packs.length;
    _tabController = TabController(length: tabCount, vsync: this);

    ZevDynamicStickerService.instance.addListener(_onServiceUpdated);
    ZevDynamicStickerService.instance.init();
  }

  Future<void> _syncPacks() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    HapticFeedback.lightImpact();
    await ZevDynamicStickerService.instance.syncRemotePacks();
    if (mounted) {
      setState(() => _isSyncing = false);
      final totalStickers =
          _packs.fold<int>(0, (sum, p) => sum + p.stickers.length);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_packs.length} بسته استیکر لایو فعال است ($totalStickers استیکر متحرک)',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    final updatedPacks = ZevDynamicStickerService.instance.packs;
    if (updatedPacks.length != _packs.length ||
        !listEquals(updatedPacks.map((p) => p.id).toList(), _packs.map((p) => p.id).toList())) {
      final oldIndex = _tabController.index;
      _tabController.dispose();
      final newCount = updatedPacks.isEmpty ? 1 : updatedPacks.length;
      _tabController = TabController(
        length: newCount,
        vsync: this,
        initialIndex: oldIndex.clamp(0, newCount - 1),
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
    Navigator.pop(context);
    widget.onStickerSelected(sticker);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * (kIsWeb ? 0.68 : 0.62);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.8),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: ZevColors.deepNavy.withValues(alpha: 0.15),
                blurRadius: 30,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            children: [
              // Top drag pill
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 10),

              // Sheet Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: ZevColors.primaryBlue,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Live Animated Stickers',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: ZevColors.deepNavy,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'بروزرسانی از کلودفلر',
                      icon: _isSyncing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ZevColors.primaryBlue,
                              ),
                            )
                          : const Icon(
                              Icons.cloud_sync_rounded,
                              size: 22,
                              color: ZevColors.primaryBlue,
                            ),
                      onPressed: _isSyncing ? null : _syncPacks,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: const Color(0xFF64748B),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Tab Bar for sticker packs (50+ stickers per section)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  labelColor: ZevColors.secondaryBlue,
                  unselectedLabelColor: const Color(0xFF64748B),
                  labelStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: _packs.map((pack) {
                    return Tab(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(pack.iconEmoji, style: const TextStyle(fontSize: 14)),
                            const SizedBox(width: 5),
                            Text('${pack.title} (${pack.stickers.length})'),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const Divider(height: 1, color: Color(0xFFE2E8F0)),

              // Tab Views containing sticker grid (50+ items each)
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: _packs.map((pack) {
                    return GridView.builder(
                      padding: const EdgeInsets.all(14),
                      physics: const BouncingScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: kIsWeb ? 6 : 4,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: pack.stickers.length,
                      itemBuilder: (context, index) {
                        final sticker = pack.stickers[index];
                        return _StickerGridTile(
                          sticker: sticker,
                          onTap: () => _selectSticker(sticker),
                        );
                      },
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StickerGridTile extends StatelessWidget {
  final ZevSticker sticker;
  final VoidCallback onTap;

  const _StickerGridTile({
    required this.sticker,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(4),
        child: Center(
          child: ZevTelegramAnimatedSticker(
            sticker: sticker,
            localAsset: sticker.localAsset,
            size: 62,
            isInteractive: false, // Handled by tile's InkWell
          ),
        ),
      ),
    );
  }
}
