import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/zev_theme.dart';

/// Compact Mini Player Pill displayed in the Chat AppBar (Image 2 style)
class ZevListenTogetherMiniPill extends StatefulWidget {
  final String title;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onTogglePlayPause;

  const ZevListenTogetherMiniPill({
    super.key,
    required this.title,
    required this.isPlaying,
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
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF080D1A).withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: ZevColors.primaryBlue.withValues(alpha: 0.65),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: ZevColors.primaryBlue.withValues(alpha: 0.30),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Mini Play/Pause button
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.onTogglePlayPause();
              },
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(
                    widget.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: const Color(0xFF080D1A),
                    size: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Animated Equalizer Wave when playing
            if (widget.isPlaying)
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

            // Title
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 100),
              child: Text(
                widget.title.isNotEmpty ? widget.title : 'Listen Together',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),

            const SizedBox(width: 6),

            // Live green dot
            Container(
              width: 6.5,
              height: 6.5,
              decoration: BoxDecoration(
                color: widget.isPlaying
                    ? const Color(0xFF10B981)
                    : Colors.white.withValues(alpha: 0.4),
                shape: BoxShape.circle,
                boxShadow: widget.isPlaying
                    ? [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.8),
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
      width: 2.2,
      height: height.clamp(4.0, 16.0),
      decoration: BoxDecoration(
        color: ZevColors.primaryBlue,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Full Expanded Glassmorphic Music Player Card (Image 3 style)
class ZevListenTogetherExpandedCard extends StatefulWidget {
  final String title;
  final String artist;
  final bool isPlaying;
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
    required this.isPlaying,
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
    final totalMs = widget.duration.inMilliseconds.toDouble();
    final currentMs = _dragValue ?? widget.position.inMilliseconds.toDouble();
    final maxMs = totalMs > 0 ? totalMs : 1.0;
    final progress = (currentMs / maxMs).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF080D1A).withValues(alpha: 0.94),
                  const Color(0xFF111827).withValues(alpha: 0.92),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.40),
                  blurRadius: 25,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: ZevColors.primaryBlue.withValues(alpha: 0.15),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row: Source label & Cast/Minimize/Close icons
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.speaker_group_rounded,
                            color: ZevColors.primaryBlue,
                            size: 15,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Synced Audio Stream',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Minimize button
                        IconButton(
                          tooltip: 'Minimize player',
                          icon: const Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: Colors.white70,
                            size: 22,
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
                          tooltip: 'Stop & Exit Listen Together',
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white60,
                            size: 18,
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
                const SizedBox(height: 12),

                // Title & Subtitle
                Text(
                  widget.title.isNotEmpty ? widget.title : 'Live Audio Stream',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.artist.isNotEmpty ? widget.artist : 'ZEV Stream',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 14),

                // Progress Slider (Image 3 style: glowing amber/orange thumb & sleek rail)
                SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3.5,
                    activeTrackColor: const Color(0xFFFF9F43),
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
                    thumbColor: const Color(0xFFFF9F43),
                    overlayColor: const Color(0xFFFF9F43).withValues(alpha: 0.20),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7.5,
                      elevation: 4,
                    ),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                  ),
                  child: Slider(
                    value: progress,
                    onChanged: (val) {
                      setState(() {
                        _dragValue = val * maxMs;
                      });
                    },
                    onChangeEnd: (val) {
                      final targetMs = (val * maxMs).round();
                      _dragValue = null;
                      widget.onSeek(Duration(milliseconds: targetMs));
                    },
                  ),
                ),

                // Timestamps (00:25 / 04:45)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(widget.position),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _formatDuration(widget.duration),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Control Buttons (Image 3: Previous | Play/Pause | Next)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Previous Track / Rewind 10s
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: IconButton(
                        icon: const Icon(
                          Icons.skip_previous_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onPrevious();
                        },
                      ),
                    ),
                    const SizedBox(width: 24),

                    // Play / Pause prominent central button
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFF9F43),
                            Color(0xFFFF6B6B),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF9F43).withValues(alpha: 0.40),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: Icon(
                          widget.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          widget.onTogglePlayPause();
                        },
                      ),
                    ),
                    const SizedBox(width: 24),

                    // Next Track / Skip 10s
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: IconButton(
                        icon: const Icon(
                          Icons.skip_next_rounded,
                          color: Colors.white,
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
