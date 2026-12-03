import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../core/services/zev_background_upload_service.dart';
import '../../../core/widgets/zev_cached_image.dart';

/// Preset color gradients for Voice Stories / Status.
class VoiceGradientPreset {
  final String id;
  final String label;
  final List<Color> colors;

  const VoiceGradientPreset({
    required this.id,
    required this.label,
    required this.colors,
  });

  static const List<VoiceGradientPreset> presets = [
    VoiceGradientPreset(
      id: 'neon_cyan',
      label: 'Neon Cyan',
      colors: [Color(0xFF060B19), Color(0xFF0284C7), Color(0xFF00D4FF)],
    ),
    VoiceGradientPreset(
      id: 'sunset_blaze',
      label: 'Sunset Blaze',
      colors: [Color(0xFF1A0B2E), Color(0xFF9333EA), Color(0xFFF43F5E), Color(0xFFF59E0B)],
    ),
    VoiceGradientPreset(
      id: 'violet_glow',
      label: 'Cyber Violet',
      colors: [Color(0xFF0D0221), Color(0xFF4C1D95), Color(0xFF8B5CF6), Color(0xFFEC4899)],
    ),
    VoiceGradientPreset(
      id: 'emerald_aurora',
      label: 'Emerald Aurora',
      colors: [Color(0xFF022C22), Color(0xFF059669), Color(0xFF10B981), Color(0xFF34D399)],
    ),
    VoiceGradientPreset(
      id: 'midnight_slate',
      label: 'Midnight Slate',
      colors: [Color(0xFF090D16), Color(0xFF1E293B), Color(0xFF334155), Color(0xFF475569)],
    ),
  ];
}

/// Dedicated studio screen/widget for recording and styling Voice Stories (up to 30s).
class VoiceStoryCreator extends StatefulWidget {
  final String authorUsername;
  final String authorAvatar;
  final bool isCloseFriends;
  final VoidCallback onStoryShared;

  const VoiceStoryCreator({
    super.key,
    required this.authorUsername,
    required this.authorAvatar,
    this.isCloseFriends = false,
    required this.onStoryShared,
  });

  @override
  State<VoiceStoryCreator> createState() => _VoiceStoryCreatorState();
}

class _VoiceStoryCreatorState extends State<VoiceStoryCreator>
    with SingleTickerProviderStateMixin {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  int _selectedGradientIndex = 0;
  bool _isRecording = false;
  bool _hasRecorded = false;
  bool _isPlayingPreview = false;

  int _recordedSeconds = 0;
  Timer? _recordTimer;
  String? _recordedFilePath;

  late AnimationController _pulseController;
  final math.Random _rnd = math.Random();
  final List<double> _liveWaveAmplitudes = List.generate(28, (_) => 0.15);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isPlayingPreview = false);
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _pulseController.dispose();
    _recorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    HapticFeedback.heavyImpact();
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission is required for voice stories.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final filePath =
        '${tempDir.path}/zev_voice_story_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    setState(() {
      _isRecording = true;
      _recordedSeconds = 0;
      _recordedFilePath = filePath;
      _hasRecorded = false;
      _isPlayingPreview = false;
    });

    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted) return;
      if (t.tick % 10 == 0) {
        setState(() {
          _recordedSeconds++;
          if (_recordedSeconds >= 30) {
            _stopRecording();
          }
        });
      }

      // Animate dancing wave bars
      setState(() {
        for (int i = 0; i < _liveWaveAmplitudes.length; i++) {
          _liveWaveAmplitudes[i] = 0.2 + _rnd.nextDouble() * 0.8;
        }
      });
    });
  }

  Future<void> _stopRecording() async {
    HapticFeedback.mediumImpact();
    _recordTimer?.cancel();
    final path = await _recorder.stop();

    setState(() {
      _isRecording = false;
      _hasRecorded = true;
      if (path != null) _recordedFilePath = path;
      if (_recordedSeconds == 0) _recordedSeconds = 1;
    });
  }

  Future<void> _togglePreview() async {
    if (_recordedFilePath == null) return;
    HapticFeedback.selectionClick();

    if (_isPlayingPreview) {
      await _audioPlayer.pause();
      setState(() => _isPlayingPreview = false);
    } else {
      await _audioPlayer.play(DeviceFileSource(_recordedFilePath!));
      setState(() => _isPlayingPreview = true);
    }
  }

  void _shareVoiceStory() {
    if (_recordedFilePath == null) return;
    final file = File(_recordedFilePath!);
    if (!file.existsSync()) return;

    HapticFeedback.mediumImpact();

    final preset = VoiceGradientPreset.presets[_selectedGradientIndex];

    ZevBackgroundUploadService.instance.startVoiceStoryUpload(
      file: file,
      durationSeconds: _recordedSeconds.clamp(3, 30),
      gradientTheme: preset.id,
      isCloseFriends: widget.isCloseFriends,
      onComplete: () {
        widget.onStoryShared();
      },
    );

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: const [
            Icon(Icons.mic_rounded, color: Color(0xFF00D4FF), size: 18),
            SizedBox(width: 12),
            Text('Sharing Voice Story in background...'),
          ],
        ),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preset = VoiceGradientPreset.presets[_selectedGradientIndex];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: preset.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Top Title & Preset Selector
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.graphic_eq_rounded, color: Color(0xFF00D4FF), size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Voice Story (30s)',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Close Friends indicator
                  if (widget.isCloseFriends)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF10B981)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_rounded, color: Color(0xFF10B981), size: 13),
                          SizedBox(width: 4),
                          Text(
                            'Close Friends',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            const Spacer(flex: 2),

            // Center: Creator Avatar with pulsing rings & soundwave
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Outer animated pulse ring
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      final scale = _isRecording || _isPlayingPreview
                          ? 1.0 + (_pulseController.value * 0.22)
                          : 1.0;
                      return Transform.scale(
                        scale: scale,
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: (_isRecording
                                      ? const Color(0xFFFF2A6D)
                                      : const Color(0xFF00D4FF))
                                  .withValues(alpha: 0.35),
                              width: 3,
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // Avatar circle
                  Container(
                    width: 108,
                    height: 108,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: _isRecording
                            ? [const Color(0xFFFF2A6D), const Color(0xFFFF758C)]
                            : [const Color(0xFF00D4FF), const Color(0xFF0284C7)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (_isRecording
                                  ? const Color(0xFFFF2A6D)
                                  : const Color(0xFF00D4FF))
                              .withValues(alpha: 0.4),
                          blurRadius: 20,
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

                  // Mic / Play overlay badge
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _isRecording
                            ? const Color(0xFFFF2A6D)
                            : const Color(0xFF00D4FF),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Icon(
                        _isRecording
                            ? Icons.mic_rounded
                            : (_hasRecorded ? Icons.volume_up_rounded : Icons.mic_none_rounded),
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Creator handle
            Text(
              '@${widget.authorUsername}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),

            const SizedBox(height: 16),

            // Dancing Live Waveform visualizer
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_liveWaveAmplitudes.length, (i) {
                  final amp = _isRecording || _isPlayingPreview
                      ? _liveWaveAmplitudes[i]
                      : 0.15;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    margin: const EdgeInsets.symmetric(horizontal: 2.2),
                    width: 3.5,
                    height: (amp * 42.0).clamp(6.0, 44.0),
                    decoration: BoxDecoration(
                      color: _isRecording
                          ? Colors.white
                          : (_hasRecorded
                              ? const Color(0xFF00D4FF)
                              : Colors.white.withValues(alpha: 0.45)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),

            const SizedBox(height: 12),

            // Timer display
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24),
              ),
              child: Text(
                _isRecording
                    ? '00:${_recordedSeconds.toString().padLeft(2, '0')} / 00:30'
                    : (_hasRecorded
                        ? 'Recorded: ${_recordedSeconds}s (Max 30s)'
                        : 'Tap mic to start recording (up to 30s)'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                ),
              ),
            ),

            const Spacer(flex: 2),

            // Gradient theme selector pills
            SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: VoiceGradientPreset.presets.length,
                itemBuilder: (context, idx) {
                  final p = VoiceGradientPreset.presets[idx];
                  final isSelected = _selectedGradientIndex == idx;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedGradientIndex = idx);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: p.colors),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? Colors.white : Colors.white24,
                          width: isSelected ? 2.5 : 1,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: p.colors.last.withValues(alpha: 0.5),
                                  blurRadius: 10,
                                ),
                              ]
                            : null,
                      ),
                      child: Center(
                        child: Text(
                          p.label,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 24),

            // Bottom Controls Bar (Record, Play/Pause Preview, Discard, Share)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: _hasRecorded
                  ? Row(
                      children: [
                        // Retake / Discard button
                        IconButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _hasRecorded = false;
                              _recordedSeconds = 0;
                              _recordedFilePath = null;
                            });
                          },
                          icon: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.refresh_rounded, color: Colors.white),
                          ),
                        ),

                        const SizedBox(width: 12),

                        // Play / Pause preview
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _togglePreview,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white.withValues(alpha: 0.25),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: const BorderSide(color: Colors.white30),
                              ),
                            ),
                            icon: Icon(
                              _isPlayingPreview
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 22,
                            ),
                            label: Text(
                              _isPlayingPreview ? 'Pause' : 'Preview',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),

                        const SizedBox(width: 12),

                        // Share Voice Story Button
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _shareVoiceStory,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00D4FF),
                              foregroundColor: const Color(0xFF0F172A),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 6,
                            ),
                            icon: const Icon(Icons.send_rounded, size: 18),
                            label: const Text(
                              'Share Story',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Center(
                      child: GestureDetector(
                        onTap: _isRecording ? _stopRecording : _startRecording,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: _isRecording
                                  ? [const Color(0xFFFF2A6D), const Color(0xFFFF5E7E)]
                                  : [const Color(0xFF00D4FF), const Color(0xFF0284C7)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (_isRecording
                                        ? const Color(0xFFFF2A6D)
                                        : const Color(0xFF00D4FF))
                                    .withValues(alpha: 0.45),
                                blurRadius: 20,
                                spreadRadius: 3,
                              ),
                            ],
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          child: Center(
                            child: Icon(
                              _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                              color: Colors.white,
                              size: 36,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
