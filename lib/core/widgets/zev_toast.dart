import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/zev_theme.dart';

/// Universal clearmorphic / glassmorphic toast notification for ZEV.
/// Replaces stock black snackbars with a sleek, floating frosted-glass pill.
class ZevToast {
  ZevToast._();

  static void show(
    BuildContext context, {
    required String message,
    IconData icon = Icons.info_outline_rounded,
    Color? iconColor,
    Color? accentColor,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();

    final effectiveAccent = accentColor ?? ZevColors.primaryBlue;
    final effectiveIconColor = iconColor ?? effectiveAccent;

    messenger.showSnackBar(
      SnackBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        behavior: SnackBarBehavior.floating,
        duration: duration,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        padding: EdgeInsets.zero,
        content: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: effectiveAccent.withValues(alpha: 0.38),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: effectiveAccent.withValues(alpha: 0.22),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.40),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: effectiveIconColor.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: effectiveIconColor.withValues(alpha: 0.35),
                          width: 1.0,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          color: effectiveIconColor,
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Success Toast with green/cyan accent
  static void showSuccess(
    BuildContext context,
    String message, {
    IconData icon = Icons.check_circle_rounded,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    show(
      context,
      message: message,
      icon: icon,
      accentColor: const Color(0xFF10B981),
      iconColor: const Color(0xFF34D399),
      duration: duration,
    );
  }

  /// Error Toast with red/rose accent
  static void showError(
    BuildContext context,
    String message, {
    IconData icon = Icons.error_outline_rounded,
    Duration duration = const Duration(milliseconds: 3000),
  }) {
    show(
      context,
      message: message,
      icon: icon,
      accentColor: const Color(0xFFEF4444),
      iconColor: const Color(0xFFF87171),
      duration: duration,
    );
  }

  /// Themed Info / Custom Toast
  static void showInfo(
    BuildContext context,
    String message, {
    IconData icon = Icons.info_outline_rounded,
    Color? accentColor,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    show(
      context,
      message: message,
      icon: icon,
      accentColor: accentColor ?? ZevColors.primaryBlue,
      duration: duration,
    );
  }
}
