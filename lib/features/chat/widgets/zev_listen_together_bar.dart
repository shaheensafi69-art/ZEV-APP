import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../../../core/services/theme_service.dart';
import '../../../core/theme/zev_theme.dart';

/// Compact White Clearmorphic Mini Player Pill displayed in Chat AppBar
class ZevListenTogetherMiniPill extends StatefulWidget {
  final String title;
  final bool isPlaying;
  final bool isLoading;
  final VoidCallback onTap;
  final VoidCallback onTogglePlayPause;

  const ZevListenTogetherMiniPill({
    super.key,
    required this.title,
    required this.isPlaying,
    this.isLoading = false,
    required this.onTap,
    required this.onTogglePlayPause,
  });

  @override
  State<ZevListenTogetherMiniPill> createState() =>
      _ZevListenTogetherMiniPillState();
}

class _ZevListenTogetherMiniPillState extends State<ZevListenTogetherMiniPill>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        margin: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF131927).withValues(alpha: 0.94)
              : Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: widget.isLoading
                ? const Color(0xFFFF9F43).withValues(alpha: 0.70)
                : (isDark
                    ? const Color(0xFF1E293B)
                    : ZevColors.primaryBlue.withValues(alpha: 0.50)),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: widget.isLoading
                  ? const Color(0xFFFF9F43).withValues(alpha: 0.25)
                  : (isDark
                      ? Colors.black.withValues(alpha: 0.3)
                      : ZevColors.primaryBlue.withValues(alpha: 0.18)),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Play/Pause mini button OR Loading Spinner
            if (widget.isLoading)
              Container(
                width: 25,
                height: 25,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF9F43).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Color(0xFFFF9F43),
                ),
              )
            else
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  widget.onTogglePlayPause();
                },
                child: Container(
                  width: 25,
                  height: 25,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ZevColors.primaryBlue, ZevColors.secondaryBlue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      widget.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 8),

            // Animated Equalizer Wave when playing
            if (!widget.isLoading && widget.isPlaying)
              AnimatedBuilder(
                animation: _animCtrl,
                builder: (context, _) {
                  return Row(
                    children: [
                      _buildBar(6 + (_animCtrl.value * 8)),
                      const SizedBox(width: 2),
                      _buildBar(14 - (_animCtrl.value * 8)),
                      const SizedBox(width: 2),
                      _buildBar(8 + (_animCtrl.value * 6)),
                      const SizedBox(width: 6),
                    ],
                  );
                },
              ),

            // Track Title / Loading Text
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 105),
              child: Text(
                widget.isLoading
                    ? (widget.title.isNotEmpty ? widget.title : 'Connecting...')
                    : (widget.title.isNotEmpty
                          ? widget.title
                          : 'Listen Together'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.isLoading
                      ? const Color(0xFFD97706)
                      : (isDark
                          ? const Color(0xFFF8FAFC)
                          : ZevColors.deepNavy),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
            ),

            const SizedBox(width: 6),

            // Status Indicator Dot
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: widget.isLoading
                    ? const Color(0xFFFF9F43)
                    : (widget.isPlaying
                          ? const Color(0xFF10B981)
                          : const Color(0xFF94A3B8)),
                shape: BoxShape.circle,
                boxShadow: (widget.isPlaying || widget.isLoading)
                    ? [
                        BoxShadow(
                          color:
                              (widget.isLoading
                                      ? const Color(0xFFFF9F43)
                                      : const Color(0xFF10B981))
                                  .withValues(alpha: 0.7),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBar(double height) {
    return Container(
      width: 2.5,
      height: height.clamp(4.0, 16.0),
      decoration: BoxDecoration(
        color: ZevColors.primaryBlue,
        borderRadius: BorderRadius.circular(99),
      ),
    );
  }
}

/// Full Expanded White Clearmorphic Music Player Card (Matches User's Phone Screenshot)
class ZevListenTogetherExpandedCard extends StatefulWidget {
  final String title;
  final String artist;
  final String? thumbnailUrl;
  final String? youtubeId;
  final YoutubePlayerController? ytController;
  final VideoPlayerController? videoController;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onMinimize;
  final VoidCallback onClose;
  final ValueChanged<Duration> onSeek;

  const ZevListenTogetherExpandedCard({
    super.key,
    required this.title,
    required this.artist,
    this.thumbnailUrl,
    this.youtubeId,
    this.ytController,
    this.videoController,
    required this.isPlaying,
    this.isLoading = false,
    required this.position,
    required this.duration,
    required this.onTogglePlayPause,
    required this.onPrevious,
    required this.onNext,
    required this.onMinimize,
    required this.onClose,
    required this.onSeek,
  });

  @override
  State<ZevListenTogetherExpandedCard> createState() =>
      _ZevListenTogetherExpandedCardState();
}

class _ZevListenTogetherExpandedCardState
    extends State<ZevListenTogetherExpandedCard> {
  double? _dragValue;

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;
    final totalMs = widget.duration.inMilliseconds.toDouble();
    final currentMs = _dragValue ?? widget.position.inMilliseconds.toDouble();
    final maxMs = totalMs > 0 ? totalMs : 1.0;
    final progress = (currentMs / maxMs).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF131927).withValues(alpha: 0.96)
                  : Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                width: 1.2,
              ),
              boxShadow: isDark
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 25,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 25,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.10),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row: Source label & Minimize/Close icons (English)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: ZevColors.primaryBlue.withValues(
                              alpha: isDark ? 0.2 : 0.12,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.headphones_rounded,
                            color: ZevColors.primaryBlue,
                            size: 15,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Listen Together • Live Sync',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFF8FAFC)
                                : ZevColors.deepNavy,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Minimize button
                        IconButton(
                          tooltip: 'Minimize player',
                          icon: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                            size: 24,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            widget.onMinimize();
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                        const SizedBox(width: 12),
                        // Close / Stop button
                        IconButton(
                          tooltip: 'Stop & Close',
                          icon: Icon(
                            Icons.close_rounded,
                            color: isDark
                                ? const Color(0xFF64748B)
                                : const Color(0xFF94A3B8),
                            size: 20,
                          ),
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            widget.onClose();
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ],
                ),
                if (widget.isLoading) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: const LinearProgressIndicator(
                      minHeight: 2.5,
                      backgroundColor: Colors.transparent,
                      color: ZevColors.primaryBlue,
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // Video Player or Cover Thumbnail (if YouTube, direct video, or has cover)
                if (widget.ytController != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: YoutubePlayer(
                          key: ValueKey(
                            'zev_yt_${widget.youtubeId}_${widget.ytController.hashCode}',
                          ),
                          controller: widget.ytController!,
                          aspectRatio: 16 / 9,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else if (widget.videoController != null &&
                    widget.videoController!.value.isInitialized) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: AspectRatio(
                        aspectRatio:
                            widget.videoController!.value.aspectRatio > 0
                                ? widget.videoController!.value.aspectRatio
                                : (16 / 9),
                        child: VideoPlayer(widget.videoController!),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else if (widget.thumbnailUrl != null &&
                    widget.thumbnailUrl!.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.network(
                      widget.thumbnailUrl!,
                      height: 130,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Title & Artist
                Text(
                  widget.title.isNotEmpty
                      ? widget.title
                      : 'Connecting to track...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFFF8FAFC)
                        : ZevColors.deepNavy,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.artist.isNotEmpty ? widget.artist : 'YouTube Stream',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),

                // Progress Slider (Amber/Orange thumb & track matching user screenshot)
                SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 4.0,
                    activeTrackColor: const Color(0xFFFF9F43),
                    inactiveTrackColor: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFE2E8F0),
                    thumbColor: const Color(0xFFFF9F43),
                    overlayColor: const Color(
                      0xFFFF9F43,
                    ).withValues(alpha: 0.20),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 8.0,
                      elevation: 4,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 16,
                    ),
                  ),
                  child: Slider(
                    value: progress,
                    onChanged: totalMs <= 0
                        ? null
                        : (val) {
                            setState(() {
                              _dragValue = val * maxMs;
                            });
                          },
                    onChangeEnd: totalMs <= 0
                        ? null
                        : (val) {
                            final targetMs = (val * maxMs).round();
                            _dragValue = null;
                            widget.onSeek(Duration(milliseconds: targetMs));
                          },
                  ),
                ),

                // Timestamps (e.g. 00:25 / 04:45)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(widget.position),
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        widget.duration > Duration.zero
                            ? _formatDuration(widget.duration)
                            : '--:--',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Controls Row: Previous | Play/Pause | Next
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Previous Track / Rewind
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1A2234)
                            : const Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : ZevColors.border,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.2 : 0.04,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: Icon(
                          Icons.skip_previous_rounded,
                          color: isDark
                              ? const Color(0xFFF8FAFC)
                              : ZevColors.deepNavy,
                          size: 24,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onPrevious();
                        },
                      ),
                    ),
                    const SizedBox(width: 24),

                    // Central Play / Pause Button with Amber/Orange Glow
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF9F43), Color(0xFFFF6B6B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFFFF9F43,
                            ).withValues(alpha: 0.45),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (widget.isLoading)
                              const SizedBox(
                                width: 34,
                                height: 34,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                            Icon(
                              widget.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 32,
                            ),
                          ],
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          widget.onTogglePlayPause();
                        },
                      ),
                    ),
                    const SizedBox(width: 24),

                    // Next Track / Skip
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1A2234)
                            : const Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : ZevColors.border,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.2 : 0.04,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: Icon(
                          Icons.skip_next_rounded,
                          color: isDark
                              ? const Color(0xFFF8FAFC)
                              : ZevColors.deepNavy,
                          size: 24,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onNext();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
