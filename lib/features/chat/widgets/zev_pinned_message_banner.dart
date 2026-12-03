import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/zev_theme.dart';
import '../models/direct_message_model.dart';

/// Glassmorphic Pinned Message Banner for ZEV chat conversations.
/// Supports smooth message jumping, multi-pin cycling, and one-tap unpinning.
class ZevPinnedMessageBanner extends StatefulWidget {
  final List<DirectMessageModel> pinnedMessages;
  final ValueChanged<String> onTapMessage;
  final ValueChanged<String> onUnpinMessage;
  final String currentUserId;

  const ZevPinnedMessageBanner({
    super.key,
    required this.pinnedMessages,
    required this.onTapMessage,
    required this.onUnpinMessage,
    required this.currentUserId,
  });

  @override
  State<ZevPinnedMessageBanner> createState() => _ZevPinnedMessageBannerState();
}

class _ZevPinnedMessageBannerState extends State<ZevPinnedMessageBanner> {
  int _currentIndex = 0;

  @override
  void didUpdateWidget(covariant ZevPinnedMessageBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_currentIndex >= widget.pinnedMessages.length) {
      _currentIndex = 0;
    }
  }

  void _cycleNext() {
    if (widget.pinnedMessages.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      _currentIndex = (_currentIndex + 1) % widget.pinnedMessages.length;
    });
    final active = widget.pinnedMessages[_currentIndex];
    widget.onTapMessage(active.id);
  }

  String _getPreviewText(DirectMessageModel msg) {
    if (msg.messageText.isNotEmpty && msg.effectiveType == 'text') {
      return msg.messageText;
    }
    switch (msg.effectiveType) {
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Video';
      case 'video_note':
        return '📹 Video note';
      case 'audio':
        return '🎙️ Voice note (${msg.messageText.isNotEmpty ? msg.messageText : 'Audio'})';
      case 'location':
        return '📍 Location';
      case 'contact':
        return '👤 Contact: ${msg.fileName ?? 'Shared contact'}';
      case 'file':
      case 'document':
        return '📄 ${msg.fileName ?? 'Document'}';
      case 'view_once':
        return '🔒 View-once media';
      default:
        return msg.messageText.isNotEmpty ? msg.messageText : 'Pinned message';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pinnedMessages.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeMsg = widget.pinnedMessages[_currentIndex.clamp(0, widget.pinnedMessages.length - 1)];
    final isMine = activeMsg.senderId == widget.currentUserId;
    final senderTitle = isMine ? 'You' : 'Pinned Message';
    final preview = _getPreviewText(activeMsg);
    final count = widget.pinnedMessages.length;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.88)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
              : const Color(0xFF0284C7).withValues(alpha: 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : const Color(0xFF0284C7))
                .withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onTapMessage(activeMsg.id);
                if (count > 1) {
                  _cycleNext();
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    // Pinned Icon Pill
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00D4FF), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.push_pin_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Content Preview
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Text(
                                count > 1
                                    ? '$senderTitle (${_currentIndex + 1}/$count)'
                                    : senderTitle,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : ZevColors.primaryBlue,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              if (count > 1) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (isDark
                                            ? const Color(0xFF38BDF8)
                                            : ZevColors.primaryBlue)
                                        .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Tap to cycle',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? const Color(0xFF38BDF8)
                                          : ZevColors.primaryBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFFE2E8F0)
                                  : ZevColors.deepNavy,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Unpin Action Button
                    Material(
                      color: Colors.transparent,
                      child: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                        splashRadius: 18,
                        tooltip: 'Unpin message',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onUnpinMessage(activeMsg.id);
                        },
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
}
