import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/services/theme_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_web_shell.dart';
import '../../../core/navigation/zev_web_router.dart';

/// Flagship Theme & Appearance Screen for ZEV.
/// Provides 3 modes:
/// 1. System Default (Follows phone's OS dark/light sensor)
/// 2. Dark Mode (Ultra-sleek OLED deep dark)
/// 3. Light Mode (Crisp flagship ZEV white)
class ThemeSettingsScreen extends StatefulWidget {
  const ThemeSettingsScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/settings/theme'),
        builder: (_) => const ThemeSettingsScreen(),
      ),
    );
  }

  static Future<void> showAsSheet(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ThemeSettingsSheetContent(),
    );
  }

  @override
  State<ThemeSettingsScreen> createState() => _ThemeSettingsScreenState();
}

class _ThemeSettingsScreenState extends State<ThemeSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode = ThemeService.instance.themeMode;
    final isPlatformDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;

    return ZevWebShell(
      activeIndex: 11,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF1F5F9),
        appBar: AppBar(
          backgroundColor:
              isDark ? const Color(0xFF0B0F19) : Colors.white.withValues(alpha: 0.94),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              size: 20,
            ),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                ZevWebRouter.navigateToTab(context, 11);
              }
            },
          ),
        title: Text(
          "Theme & Appearance",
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
              _buildLivePreviewCard(isDark: isDark, isPlatformDark: isPlatformDark),
              const SizedBox(height: 24),

              // 2. Section Title
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  "SELECT THEME PREFERENCE",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),

              // Mode 1: System Default (Auto-detect)
              _buildThemeOptionCard(
                title: "System Default",
                badgeText: "Recommended Sensor",
                badgeColor: const Color(0xFF00D4FF),
                subtitle:
                    "Automatically detects your phone's dark or light sensor in real-time.",
                icon: Icons.brightness_auto_rounded,
                iconColor: const Color(0xFF00D4FF),
                isSelected: currentMode == ThemeMode.system,
                isDarkContext: isDark,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await ThemeService.instance.setThemeMode(ThemeMode.system);
                  setState(() {});
                },
              ),
              const SizedBox(height: 12),

              // Mode 2: Dark Mode
              _buildThemeOptionCard(
                title: "Dark Mode",
                badgeText: "OLED Pitch Dark",
                badgeColor: const Color(0xFF38BDF8),
                subtitle:
                    "Deep slate & black contrast palette. Easy on eyes in low light and saves battery.",
                icon: Icons.dark_mode_rounded,
                iconColor: const Color(0xFF38BDF8),
                isSelected: currentMode == ThemeMode.dark,
                isDarkContext: isDark,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await ThemeService.instance.setThemeMode(ThemeMode.dark);
                  setState(() {});
                },
              ),
              const SizedBox(height: 12),

              // Mode 3: Light Mode
              _buildThemeOptionCard(
                title: "Light Mode",
                badgeText: "Crisp Bright",
                badgeColor: const Color(0xFFF59E0B),
                subtitle:
                    "Classic, bright, high-contrast ZEV design with optimal outdoor visibility.",
                icon: Icons.light_mode_rounded,
                iconColor: const Color(0xFFF59E0B),
                isSelected: currentMode == ThemeMode.light,
                isDarkContext: isDark,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await ThemeService.instance.setThemeMode(ThemeMode.light);
                  setState(() {});
                },
              ),
              const SizedBox(height: 28),

              // 3. Information Banner
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF131927).withValues(alpha: 0.8)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFE2E8F0),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00D4FF).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.sensors_rounded,
                        color: Color(0xFF00D4FF),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Smart Hardware Sensor Integration",
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? const Color(0xFFF8FAFC)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "When 'System Default' is enabled, ZEV automatically synchronizes with your device's ambient light settings and OS schedule without requiring an app restart.",
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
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

  Widget _buildLivePreviewCard({
    required bool isDark,
    required bool isPlatformDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? const Color(0xFF1E293B)
              : Colors.white.withValues(alpha: 0.95),
          width: 1.5,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF00D4FF), Color(0xFF38BDF8)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.palette_rounded,
                  color: Color(0xFF080D1A),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Live Preview",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: isDark
                            ? const Color(0xFFF8FAFC)
                            : const Color(0xFF080D1A),
                      ),
                    ),
                    Text(
                      isDark
                          ? "Active: Dark Mode (High contrast)"
                          : "Active: Light Mode (Crisp white)",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isDark ? "DARK" : "LIGHT",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0369A1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Mini Mockup Post Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF28354D)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: Color(0xFF00D4FF),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          "Z",
                          style: TextStyle(
                            color: Color(0xFF080D1A),
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "ZEV Social Network",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? const Color(0xFFF8FAFC)
                                  : const Color(0xFF080D1A),
                            ),
                          ),
                          Text(
                            "Official verified preview",
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.more_horiz_rounded,
                      size: 16,
                      color: isDark ? Colors.white60 : Colors.black45,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  "Discover the next-generation social experience with adaptive 120 FPS theming and zero latency.",
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? const Color(0xFFE2E8F0)
                        : const Color(0xFF334155),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.favorite_rounded,
                      size: 16,
                      color: const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "2.4k",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 15,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "380",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeOptionCard({
    required String title,
    required String badgeText,
    required Color badgeColor,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool isSelected,
    required bool isDarkContext,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDarkContext
              ? (isSelected ? const Color(0xFF162032) : const Color(0xFF131927))
              : (isSelected ? const Color(0xFFF0FDF4) : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF00D4FF)
                : (isDarkContext
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFE2E8F0)),
            width: isSelected ? 2.0 : 1.2,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF00D4FF).withValues(alpha: 0.22),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : (isDarkContext
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isDarkContext
                              ? const Color(0xFFF8FAFC)
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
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
                      color: isDarkContext
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? const Color(0xFF00D4FF)
                    : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF00D4FF)
                      : (isDarkContext
                          ? const Color(0xFF475569)
                          : const Color(0xFFCBD5E1)),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check_rounded,
                      color: Color(0xFF080D1A),
                      size: 15,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeSettingsSheetContent extends StatefulWidget {
  const _ThemeSettingsSheetContent();

  @override
  State<_ThemeSettingsSheetContent> createState() =>
      _ThemeSettingsSheetContentState();
}

class _ThemeSettingsSheetContentState
    extends State<_ThemeSettingsSheetContent> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode = ThemeService.instance.themeMode;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF131927).withValues(alpha: 0.96)
                : Colors.white.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : Colors.white.withValues(alpha: 0.95),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00D4FF).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.palette_rounded,
                      color: Color(0xFF00D4FF),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    "Appearance & Theme",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: isDark
                          ? const Color(0xFFF8FAFC)
                          : const Color(0xFF080D1A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              _buildSheetRow(
                title: "System Default (Auto Sensor)",
                subtitle: "Matches phone dark/light mode dynamically",
                icon: Icons.brightness_auto_rounded,
                isSelected: currentMode == ThemeMode.system,
                isDark: isDark,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await ThemeService.instance.setThemeMode(ThemeMode.system);
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),

              _buildSheetRow(
                title: "Dark Mode",
                subtitle: "Always deep OLED slate dark",
                icon: Icons.dark_mode_rounded,
                isSelected: currentMode == ThemeMode.dark,
                isDark: isDark,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await ThemeService.instance.setThemeMode(ThemeMode.dark);
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),

              _buildSheetRow(
                title: "Light Mode",
                subtitle: "Always classic bright white",
                icon: Icons.light_mode_rounded,
                isSelected: currentMode == ThemeMode.light,
                isDark: isDark,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await ThemeService.instance.setThemeMode(ThemeMode.light);
                  setState(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSheetRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? (isSelected ? const Color(0xFF1E293B) : const Color(0xFF0B0F19))
              : (isSelected ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF00D4FF)
                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected
                  ? const Color(0xFF00D4FF)
                  : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? const Color(0xFFF8FAFC)
                          : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF00D4FF),
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}
