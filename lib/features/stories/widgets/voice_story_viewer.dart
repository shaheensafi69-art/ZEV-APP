import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/zev_cached_image.dart';
import 'voice_story_creator.dart';

/// Fullscreen Player for Voice Stories with dancing neon waveform animation.
class VoiceStoryViewer extends StatefulWidget {
  final String mediaUrl;
  final String authorName;
  final String authorAvatar;
  final String caption;
  final bool isPaused;
  final VoidCallback? onCompleted;

  const VoiceStoryViewer({
    super.key,
    required this.mediaUrl,
    required this.authorName,
    required this.authorAvatar,
    required this.caption,
    this.isPaused = false,
    this.onCompleted,
  });

  @override
  State<VoiceStoryViewer> createState() => _VoiceStoryViewerState();
}

class _VoiceStoryViewerState extends State<VoiceStoryViewer>
    with SingleTickerProviderStateMixin {
  final AudioPlayer _player = AudioPlayer();
  late AnimationController _waveController;

  Duration _currentPos = Duration.zero;
  Duration _totalDuration = const Duration(seconds: 15);
  bool _isPlaying = false;
  String _gradientId = 'neon_cyan';

  final math.Random _rnd = math.Random();
  final List<double> _waveformHeights = List.generate(30, (i) => 0.2 + (i % 5) * 0.15);

  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _completeSub;

  @override
  void initState() {
    super.initState();
    _parseCaption();

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    )..addListener(() {
        if (_isPlaying && !widget.isPaused) {
          setState(() {
            for (int i = 0; i < _waveformHeights.length; i++) {
              _waveformHeights[i] = 0.2 + _rnd.nextDouble() * 0.8;
            }
          });
        }
      });
    _waveController.repeat();

    _initAudio();
  }

  void _parseCaption() {
    final match = RegExp(r'<!--VOICE:(.*?)-->').firstMatch(widget.caption);
    if (match != null) {
      try {
        final data = jsonDecode(match.group(1)!) as Map<String, dynamic>;
        _gradientId = data['gradient'] ?? 'neon_cyan';
        final dur = data['duration'] as num?;
        if (dur != null && dur > 0) {
          _totalDuration = Duration(seconds: dur.toInt());
        }
      } catch (_) {}
    }
  }

  Future<void> _initAudio() async {
    try {
      _posSub = _player.onPositionChanged.listen((pos) {
        if (mounted) setState(() => _currentPos = pos);
      });

      _durSub = _player.onDurationChanged.listen((dur) {
        if (mounted && dur.inSeconds > 0) {
          setState(() => _totalDuration = dur);
        }
      });

      _completeSub = _player.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _isPlaying = false;
            _currentPos = _totalDuration;
          });
          widget.onCompleted?.call();
        }
      });

      await _player.play(UrlSource(widget.mediaUrl));
      if (mounted) setState(() => _isPlaying = true);
    } catch (e) {
      debugPrint('[VoiceStoryViewer] audio error: $e');
    }
  }

  @override
  void didUpdateWidget(covariant VoiceStoryViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPaused != oldWidget.isPaused) {
      if (widget.isPaused) {
        _player.pause();
        setState(() => _isPlaying = false);
      } else {
        _player.resume();
        setState(() => _isPlaying = true);
      }
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    _posSub?.cancel();
    _durSub?.cancel();
    _completeSub?.cancel();
    _player.stop();
    _player.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final preset = VoiceGradientPreset.presets.firstWhere(
      (p) => p.id == _gradientId,
      orElse: () => VoiceGradientPreset.presets.first,
    );

    final progress = _totalDuration.inMilliseconds > 0
        ? (_currentPos.inMilliseconds / _totalDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: preset.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Center pulsating Avatar
            Stack(
              alignment: Alignment.center,
              children: [
                // Glowing outer ring
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: _isPlaying ? 144 : 124,
                  height: _isPlaying ? 144 : 124,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF00D4FF).withValues(alpha: _isPlaying ? 0.4 : 0.15),
                      width: 2.5,
                    ),
                  ),
                ),

                // Avatar container
                Container(
                  width: 108,
                  height: 108,
                  padding: const EdgeInsets.all(3.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF00D4FF), Color(0xFF38BDF8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
                        blurRadius: 22,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: widget.authorAvatar.isNotEmpty
                        ? ZevCachedImage(
                            imageUrl: widget.authorAvatar,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            color: const Color(0xFF1E293B),
                            child: const Icon(
                              Icons.person_rounded,
                              color: Colors.white70,
                              size: 48,
                            ),
                          ),
                  ),
                ),

                // Micro animated soundwave badge
                Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00D4FF),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFF0F172A),
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Author name
            Text(
              widget.authorName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
                shadows: [
                  Shadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 2)),
                ],
              ),
            ),

            const SizedBox(height: 6),

            // Voice Status Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: const Text(
                '🎙️ Voice Story',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Live Dancing Neon Waveform bars
            SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_waveformHeights.length, (i) {
                  final amp = _isPlaying ? _waveformHeights[i] : 0.15;
                  final isPassed = (i / _waveformHeights.length) <= progress;

                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 80),
                    margin: const EdgeInsets.symmetric(horizontal: 2.2),
                    width: 3.8,
                    height: (amp * 46.0).clamp(6.0, 48.0),
                    decoration: BoxDecoration(
                      color: isPassed
                          ? const Color(0xFF00D4FF)
                          : Colors.white.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: isPassed
                          ? [
                              BoxShadow(
                                color: const Color(0xFF00D4FF).withValues(alpha: 0.5),
                                blurRadius: 6,
                              ),
                            ]
                          : null,
                    ),
                  );
                }),
              ),
            ),

            const SizedBox(height: 16),

            // Progress Timestamp
            Text(
              '${_formatDuration(_currentPos)} / ${_formatDuration(_totalDuration)}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
                shadows: const [
                  Shadow(color: Colors.black54, blurRadius: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
