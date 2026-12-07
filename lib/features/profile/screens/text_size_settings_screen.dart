import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/services/zev_text_scale_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/utils/web_url_helper.dart';
import '../../main_navigation/screens/zev_main_layout.dart';

/// Flagship Text Size & Readability Settings Screen for ZEV.
/// Provides dedicated text scaling specifically for:
/// 1. Chat Messages
/// 2. Comments (Feed & Reels)
/// 3. Captions (Posts & Reels)
///
/// Tailored for all age groups, especially elders and users with weaker eyesight.
class TextSizeSettingsScreen extends StatefulWidget {
  const TextSizeSettingsScreen({super.key});

  static Future<void> open(BuildContext context) {
    if (kIsWeb) setBrowserUrl('/settings/text-size');
    if (ZevMainLayout.desktopContentNavKey.currentState != null) {
      return ZevMainLayout.desktopContentNavKey.currentState!.push(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/settings/text-size'),
          builder: (_) => const TextSizeSettingsScreen(),
        ),
      );
    }
    return Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/settings/text-size'),
        builder: (_) => const TextSizeSettingsScreen(),
      ),
    );
  }

  @override
  State<TextSizeSettingsScreen> createState() => _TextSizeSettingsScreenState();
}

class _TextSizeSettingsScreenState extends State<TextSizeSettingsScreen> {
  final ZevTextScaleService _scaleService = ZevTextScaleService.instance;

  @override
  void initState() {
    super.initState();
    _scaleService.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _scaleService.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode = _scaleService.mode;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Text Size & Readability",
          style: TextStyle(
            color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            fontWeight: FontWeight.w900,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Live Interactive Preview Card
              _buildLivePreviewCard(isDark: isDark),
              const SizedBox(height: 24),

              // 2. Section Title
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  "SELECT TEXT SIZE",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),

              // Option 1: Small (Compact)
              _buildSizeOptionCard(
                mode: ZevTextScaleMode.small,
                title: "Small",
                badgeText: "Compact (0.88x)",
                badgeColor: const Color(0xFF6366F1),
                subtitle: "Compact text size for viewing more content on screen.",
                sampleFontSize: 13.0,
                isSelected: currentMode == ZevTextScaleMode.small,
                isDark: isDark,
              ),
              const SizedBox(height: 12),

              // Option 2: Standard (Default baseline)
              _buildSizeOptionCard(
                mode: ZevTextScaleMode.standard,
                title: "Standard",
                badgeText: "Default (1.0x)",
                badgeColor: const Color(0xFF10B981),
                subtitle: "The original baseline text size for daily usage.",
                sampleFontSize: 15.0,
                isSelected: currentMode == ZevTextScaleMode.standard,
                isDark: isDark,
              ),
              const SizedBox(height: 12),

              // Option 3: Large (Elder & Weak Eyesight Friendly)
              _buildSizeOptionCard(
                mode: ZevTextScaleMode.large,
                title: "Large",
                badgeText: "High Legibility (1.25x)",
                badgeColor: const Color(0xFFF59E0B),
                subtitle: "Comfortable larger text for easy reading and weaker eyesight.",
                sampleFontSize: 18.0,
                isSelected: currentMode == ZevTextScaleMode.large,
                isDark: isDark,
              ),
              const SizedBox(height: 24),

              // 3. Information Scope Banner
              _buildScopeBanner(isDark: isDark),
            ],
          ),
        ),
      ),
    );
  }

  /// Interactive Live Preview Card showcasing Chat, Comment, and Caption
  Widget _buildLivePreviewCard({required bool isDark}) {
    final scale = _scaleService.scaleFactor;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.visibility_rounded,
                      size: 15,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "LIVE PREVIEW",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "${(scale * 100).round()}% Size",
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: ZevColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // --- Chat Message Bubble Preview ---
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2F6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 13,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "Chat Message",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 260),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0284C7), Color(0xFF0072B8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          "سلام! حال شما چطور است؟",
                          style: TextStyle(
                            fontSize: _scaleService.scale(14.5),
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "10:45 AM",
                              style: TextStyle(
                                fontSize: 9.5,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.done_all_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // --- Comment Preview ---
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2F6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.forum_outlined,
                      size: 13,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "Comment",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: ZevColors.primaryBlue.withValues(alpha: 0.2),
                      child: const Text(
                        "S",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: ZevColors.primaryBlue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                "shirin_ahmadi",
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                "2h ago",
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "بسیار عالی و باکیفیت! موفق باشید 👏",
                            style: TextStyle(
                              fontSize: _scaleService.scale(13.5),
                              fontWeight: FontWeight.w500,
                              color: isDark ? const Color(0xFFE2E8F0) : ZevColors.deepNavy,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // --- Caption Preview ---
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2F6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.subtitles_outlined,
                      size: 13,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "Post & Reel Caption",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                RichText(
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: _scaleService.scale(13.5),
                      color: isDark ? const Color(0xFFE2E8F0) : ZevColors.deepNavy,
                      height: 1.35,
                    ),
                    children: [
                      TextSpan(
                        text: "shaheen_safi ",
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : ZevColors.deepNavy,
                        ),
                      ),
                      const TextSpan(
                        text: "لحظات زیبا و خاطره‌انگیز امروز در کابل #افغانستان #خاطره",
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Option Card with visual preview and haptic feedback
  Widget _buildSizeOptionCard({
    required ZevTextScaleMode mode,
    required String title,
    required String badgeText,
    required Color badgeColor,
    required String subtitle,
    required double sampleFontSize,
    required bool isSelected,
    required bool isDark,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.mediumImpact();
        _scaleService.setMode(mode);
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? ZevColors.primaryBlue
                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.2),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            // Visual "Aa" icon badge
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isSelected
                    ? ZevColors.primaryBlue.withValues(alpha: 0.12)
                    : (isDark
                        ? const Color(0xFF1A2234)
                        : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Text(
                "Aa",
                style: TextStyle(
                  fontSize: sampleFontSize,
                  fontWeight: FontWeight.w800,
                  color: isSelected
                      ? ZevColors.primaryBlue
                      : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                ),
              ),
            ),
            const SizedBox(width: 14),

            // Texts & badge
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Radio Indicator
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? ZevColors.primaryBlue
                      : (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: ZevColors.primaryBlue,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  /// Explanatory Scope Banner
  Widget _buildScopeBanner({required bool isDark}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.45)
            : const Color(0xFFE2E8F0).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          width: 0.8,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "This setting exclusively adjusts the reading text size in Chat messages, Feed & Reel comments, and Captions. Navigation bars, menus, and system controls remain standard to preserve full layout integrity.",
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
