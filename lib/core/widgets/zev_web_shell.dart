import 'package:flutter/material.dart';

import '../../features/main_navigation/screens/zev_main_layout.dart';
import '../../features/main_navigation/widgets/zev_desktop_sidebar.dart';
import '../navigation/zev_web_router.dart';
import 'zev_global_voice_mini_player.dart';

/// Universal Web & Desktop Shell for ZEV Social Network.
/// Guarantees that EVERY screen on Web / Tablet / Desktop (width >= 720px)
/// displays the flagship adaptive ZEV left navigation sidebar with zero exceptions.
/// On mobile phones (< 720px), renders the screen directly with native fluid touch layout.
class ZevWebShell extends StatelessWidget {
  final Widget child;
  final int activeIndex;
  final bool isReels;
  final Color? backgroundColor;

  const ZevWebShell({
    super.key,
    required this.child,
    this.activeIndex = -1,
    this.isReels = false,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth >= 720;

    final isInsideMainLayout =
        context.findAncestorStateOfType<State<ZevMainLayout>>() != null;
    final isInsideWebShell =
        context.findAncestorWidgetOfExactType<ZevWebShell>() != null;

    // Mobile phones or already inside a sidebar shell: render child directly
    if (!isDesktop || isInsideMainLayout || isInsideWebShell) {
      return child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = isReels
        ? Colors.black
        : (isDark ? const Color(0xFF0B0F19) : const Color(0xFFF1F5F9));

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: backgroundColor ?? defaultBg,
      body: Row(
        children: [
          // Left persistent desktop sidebar
          ZevDesktopSidebar(
            activeIndex: activeIndex,
            isExpanded: screenWidth >= 960,
            isReels: isReels,
            onTabSelected: (index) {
              ZevWebRouter.navigateToTab(context, index);
            },
          ),
          // Main content area with persistent voice mini-player
          Expanded(
            child: Stack(
              children: [
                child,
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ZevGlobalVoiceMiniPlayer(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
