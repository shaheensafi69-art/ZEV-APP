import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/chat/screens/chat_conversation_screen.dart';
import '../services/zev_voice_player_service.dart';
import '../theme/zev_theme.dart';
import 'zev_cached_image.dart';

/// Global Floating Voice Mini-Player for ZEV.
/// Appears at the top of the screen when audio is playing and user navigates
/// away from the chat conversation.
class ZevGlobalVoiceMiniPlayer extends StatefulWidget {
  const ZevGlobalVoiceMiniPlayer({super.key});

  @override
  State<ZevGlobalVoiceMiniPlayer> createState() =>
      _ZevGlobalVoiceMiniPlayerState();
}

class _ZevGlobalVoiceMiniPlayerState extends State<ZevGlobalVoiceMiniPlayer>
    with SingleTickerProviderStateMixin {
  late AnimationController _waveAnimCtrl;

  @override
  void initState() {
    super.initState();
    _waveAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _waveAnimCtrl.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ZevVoicePlaybackState?>(
      valueListenable: ZevVoicePlayerService.instance.activeStateNotifier,
      builder: (context, state, _) {
        if (state == null) {
          return const SizedBox.shrink();
        }

        final isDark = Theme.of(context).brightness == Brightness.dark;
        final isPlaying = state.isPlaying;
        final currTime = _formatDuration(state.currentPosition);
        final totalTime = state.totalDuration.inMilliseconds > 0
            ? _formatDuration(state.totalDuration)
            : '0:00';

        final progress = state.totalDuration.inMilliseconds > 0
            ? (state.currentPosition.inMilliseconds /
                    state.totalDuration.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0;

        return SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A).withValues(alpha: 0.92)
                    : Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                      : const Color(0xFF0284C7).withValues(alpha: 0.22),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Linear progress track
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 2.5,
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFE2E8F0),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isDark
                              ? const Color(0xFF38BDF8)
                              : ZevColors.primaryBlue,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Row(
                          children: [
                            // Tap avatar or body to jump to conversation
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ChatConversationScreen.open(
                                  context,
                                  conversationId: state.conversationId,
                                  peerUsername: state.senderName,
                                  peerAvatar: state.senderAvatar,
                                );
                              },
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    backgroundColor: isDark
                                        ? const Color(0xFF1E293B)
                                        : const Color(0xFFE2E8F0),
                                    child: state.senderAvatar.isNotEmpty
                                        ? ClipOval(
                                            child: ZevCachedImage(
                                              imageUrl: state.senderAvatar,
                                              width: 34,
                                              height: 34,
                                              fit: BoxFit.cover,
                                            ),
                                          )
                                        : Icon(
                                            Icons.mic_rounded,
                                            size: 18,
                                            color: isDark
                                                ? const Color(0xFF38BDF8)
                                                : ZevColors.primaryBlue,
                                          ),
                                  ),
                                  if (isPlaying)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isDark
                                                ? const Color(0xFF0F172A)
                                                : Colors.white,
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 9),

                            // Details + Mini Dancing Waveform
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  ChatConversationScreen.open(
                                    context,
                                    conversationId: state.conversationId,
                                    peerUsername: state.senderName,
                                    peerAvatar: state.senderAvatar,
                                  );
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      state.senderName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? Colors.white
                                            : ZevColors.deepNavy,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Text(
                                          '$currTime / $totalTime',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: isDark
                                                ? const Color(0xFF94A3B8)
                                                : ZevColors.textMuted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures()
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),

                                        // Mini dancing waveform
                                        AnimatedBuilder(
                                          animation: _waveAnimCtrl,
                                          builder: (context, _) {
                                            return Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: List.generate(4, (idx) {
                                                final factor = isPlaying
                                                    ? (0.3 +
                                                        0.7 *
                                                            ((_waveAnimCtrl.value +
                                                                    (idx * 0.25)) %
                                                                1.0))
                                                    : 0.3;
                                                return Container(
                                                  margin: const EdgeInsets
                                                      .symmetric(horizontal: 1),
                                                  width: 2.2,
                                                  height: 4.0 + (10.0 * factor),
                                                  decoration: BoxDecoration(
                                                    color: isDark
                                                        ? const Color(
                                                            0xFF38BDF8)
                                                        : ZevColors.primaryBlue,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            1),
                                                  ),
                                                );
                                              }),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Controls: Play/Pause, Speed, Close
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ZevVoicePlayerService.instance
                                    .togglePlayPause();
                              },
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : ZevColors.primaryBlue,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: isDark
                                      ? const Color(0xFF0F172A)
                                      : Colors.white,
                                  size: 19,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),

                            // Speed Pill
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ZevVoicePlayerService.instance.cycleSpeed();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6.5,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1E293B)
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  '${state.playbackSpeed == 1.0 ? '1' : state.playbackSpeed}x',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? const Color(0xFFE2E8F0)
                                        : ZevColors.deepNavy,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),

                            // Close Button
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                              splashRadius: 16,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                ZevVoicePlayerService.instance.stop();
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
