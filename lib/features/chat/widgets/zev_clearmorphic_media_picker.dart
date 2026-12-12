import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum ZevMediaAction {
  gallery,
  camera,
  location,
  contact,
  document,
  audio,
  poll,
  event,
  gift,
  coins,
}

/// WhatsApp-grade Media Action Sheet matching the authentic design.
/// Features exactly 8 actions in a 4-column grid with vibrant custom-tinted
/// icons, rounded squircle containers, and smooth touch feedback.
class ZevClearmorphicMediaPicker extends StatelessWidget {
  final Function(ZevMediaAction action) onActionSelected;

  const ZevClearmorphicMediaPicker({
    super.key,
    required this.onActionSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required Function(ZevMediaAction action) onActionSelected,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      isScrollControlled: true,
      builder: (ctx) => ZevClearmorphicMediaPicker(
        onActionSelected: (act) {
          Navigator.pop(ctx);
          onActionSelected(act);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0E161E).withValues(alpha: 0.96)
                : Colors.white.withValues(alpha: 0.97),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 30,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Drag Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.28)
                            : Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // 8 Actions Grid: 4 columns x 2 rows
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 20,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.88,
                    children: [
                      // Row 1
                      _buildActionItem(
                        title: 'Gallery',
                        icon: Icons.photo_library_rounded,
                        color: const Color(0xFF3B82F6), // Vibrant Blue
                        action: ZevMediaAction.gallery,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Camera',
                        icon: Icons.camera_alt_rounded,
                        color: const Color(0xFFEC4899), // Vibrant Pink/Rose
                        action: ZevMediaAction.camera,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Location',
                        icon: Icons.location_on_rounded,
                        color: const Color(0xFF10B981), // Vibrant Green
                        action: ZevMediaAction.location,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Contact',
                        icon: Icons.person_rounded,
                        color: const Color(0xFF06B6D4), // Vibrant Cyan
                        action: ZevMediaAction.contact,
                        isDark: isDark,
                      ),

                      // Row 2
                      _buildActionItem(
                        title: 'Document',
                        icon: Icons.insert_drive_file_rounded,
                        color: const Color(0xFF8B5CF6), // Vibrant Purple
                        action: ZevMediaAction.document,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Audio',
                        icon: Icons.headphones_rounded,
                        color: const Color(0xFFF97316), // Vibrant Orange
                        action: ZevMediaAction.audio,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Poll',
                        icon: Icons.bar_chart_rounded,
                        color: const Color(0xFFFBBF24), // Vibrant Amber
                        action: ZevMediaAction.poll,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Event',
                        icon: Icons.calendar_month_rounded,
                        color: const Color(0xFFF43F5E), // Vibrant Rose
                        action: ZevMediaAction.event,
                        isDark: isDark,
                      ),

                      // Row 3: Virtual Gift & Romance / Coins Economy
                      _buildActionItem(
                        title: 'Gift 💝',
                        icon: Icons.card_giftcard_rounded,
                        color: const Color(0xFFFF2D55), // Radiant Rose
                        action: ZevMediaAction.gift,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        title: 'Coins 🪙',
                        icon: Icons.monetization_on_rounded,
                        color: const Color(0xFFF59E0B), // Radiant Gold
                        action: ZevMediaAction.coins,
                        isDark: isDark,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionItem({
    required String title,
    required IconData icon,
    required Color color,
    required ZevMediaAction action,
    required bool isDark,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onActionSelected(action);
      },
      borderRadius: BorderRadius.circular(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF16202A)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: isDark ? 0.15 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: color,
              size: 27,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              color: isDark
                  ? const Color(0xFFE2E8F0)
                  : const Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }
}
