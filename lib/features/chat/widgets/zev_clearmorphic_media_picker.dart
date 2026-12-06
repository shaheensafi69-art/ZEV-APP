import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/zev_theme.dart';

enum ZevMediaAction {
  camera,
  gallery,
  roundVideoNote,
  viewOnce,
  document,
  location,
  contact,
  coins,
  poll,
}

/// WhatsApp/Telegram-grade Clearmorphic Media Action Sheet.
/// Features a frosted glass container, fluid grid actions with vibrant gradients,
/// and smooth micro-interactions.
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
      barrierColor: Colors.black.withValues(alpha: 0.55),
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
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                : Colors.white.withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 36,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Drag Handle
                  Center(
                    child: Container(
                      width: 38,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Header Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Share Content',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Encrypted',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: ZevColors.primaryBlue,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Actions Grid - 4 Columns for flawless fit
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.74,
                    children: [
                      _buildActionItem(
                        context,
                        title: 'Camera',
                        subtitle: 'Photo/Video',
                        icon: Icons.camera_alt_rounded,
                        gradient: const [Color(0xFFF59E0B), Color(0xFFEF4444)],
                        action: ZevMediaAction.camera,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Gallery',
                        subtitle: 'Media',
                        icon: Icons.photo_library_rounded,
                        gradient: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                        action: ZevMediaAction.gallery,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Video Note',
                        subtitle: '60s Selfie',
                        icon: Icons.radio_button_checked_rounded,
                        gradient: const [Color(0xFF00C6FF), Color(0xFF0072FF)],
                        action: ZevMediaAction.roundVideoNote,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'View-Once',
                        subtitle: 'Disappear',
                        icon: Icons.looks_one_rounded,
                        gradient: const [Color(0xFF10B981), Color(0xFF059669)],
                        action: ZevMediaAction.viewOnce,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Document',
                        subtitle: 'Files/PDF',
                        icon: Icons.description_rounded,
                        gradient: const [Color(0xFF8B5CF6), Color(0xFFD946EF)],
                        action: ZevMediaAction.document,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Location',
                        subtitle: 'Map & Pin',
                        icon: Icons.location_on_rounded,
                        gradient: const [Color(0xFF06B6D4), Color(0xFF0284C7)],
                        action: ZevMediaAction.location,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Contact',
                        subtitle: 'Share Card',
                        icon: Icons.contact_phone_rounded,
                        gradient: const [Color(0xFFEC4899), Color(0xFFBE185D)],
                        action: ZevMediaAction.contact,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Poll',
                        subtitle: 'Vote & Quiz',
                        icon: Icons.poll_rounded,
                        gradient: const [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                        action: ZevMediaAction.poll,
                        isDark: isDark,
                      ),
                      _buildActionItem(
                        context,
                        title: 'Send Coins',
                        subtitle: 'Tip Creator',
                        icon: Icons.monetization_on_rounded,
                        gradient: const [Color(0xFFFBBF24), Color(0xFFD97706)],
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

  Widget _buildActionItem(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradient,
    required ZevMediaAction action,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onActionSelected(action);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: gradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: gradient.first.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: Colors.white,
              size: 25,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}
