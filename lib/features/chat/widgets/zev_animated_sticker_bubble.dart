import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/zev_sticker_model.dart';
import '../services/zev_dynamic_sticker_service.dart';
import 'zev_telegram_animated_sticker.dart';

/// Telegram-grade Live Animated Vector/Physics Sticker Bubble for ZEV Chat.
/// - Floating transparent rendering without bubble containers or white boxes.
/// - 60 FPS smooth vector and procedural physics playback with auto-loop.
/// - Interactive tap-to-bounce physics with haptic feedback.
/// - Subtle floating translucent timestamp and read-receipt badge.
class ZevAnimatedStickerBubble extends StatelessWidget {
  final String stickerUrl;
  final String? emojiFallback;
  final bool isMine;
  final String? timeText;
  final String? sendState; // 'sending', 'failed', 'sent'
  final bool isRead;
  final bool isDelivered;
  final bool isPeerOnline;
  final VoidCallback? onTap;

  const ZevAnimatedStickerBubble({
    super.key,
    required this.stickerUrl,
    this.emojiFallback,
    required this.isMine,
    this.timeText,
    this.sendState,
    this.isRead = false,
    this.isDelivered = false,
    this.isPeerOnline = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const double size = kIsWeb ? 165.0 : 155.0;
    final matchedSticker = ZevDynamicStickerService.instance.findByIdOrUrl(stickerUrl);
    final effectiveUrl = matchedSticker?.lottieUrl ?? stickerUrl;
    final localAsset = matchedSticker?.localAsset ??
        (stickerUrl.startsWith('assets/') ? stickerUrl : null);
    final emoji = matchedSticker?.emoji ?? emojiFallback ?? '⚡';

    return Container(
      width: size,
      height: size,
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Flagship Telegram 60 FPS Animated Sticker
          ZevTelegramAnimatedSticker(
            sticker: matchedSticker,
            emoji: emoji,
            animStyle: matchedSticker?.animStyle ?? TelegramAnimStyle.levitateFloat,
            lottieUrl: effectiveUrl,
            localAsset: localAsset,
            size: size,
            isInteractive: true,
            onTap: onTap,
          ),

          // Translucent floating timestamp pill (Telegram-style)
          if (timeText != null && timeText!.isNotEmpty)
            Positioned(
              bottom: 2,
              right: isMine ? 2 : null,
              left: isMine ? null : 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      timeText!,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (isMine) ...[
                      const SizedBox(width: 3),
                      if (sendState == 'sending')
                        const SizedBox(
                          width: 8,
                          height: 8,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.2,
                            color: Colors.white70,
                          ),
                        )
                      else if (sendState == 'failed')
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 10,
                          color: Color(0xFFEF4444),
                        )
                      else if (isRead)
                        const Icon(
                          Icons.done_all_rounded,
                          size: 12,
                          color: Color(0xFF38BDF8),
                        )
                      else if (isDelivered || isPeerOnline)
                        const Icon(
                          Icons.done_all_rounded,
                          size: 12,
                          color: Color(0xFF94A3B8),
                        )
                      else
                        const Icon(
                          Icons.done_rounded,
                          size: 12,
                          color: Color(0xFF94A3B8),
                        ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
