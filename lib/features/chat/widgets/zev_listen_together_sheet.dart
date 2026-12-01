import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ListenTogetherTrack {
  final String title;
  final String artist;
  final String icon;
  final String audioUrl;
  final Color accentColor;

  const ListenTogetherTrack({
    required this.title,
    required this.artist,
    required this.icon,
    required this.audioUrl,
    required this.accentColor,
  });
}

class ZevListenTogetherSheet extends StatefulWidget {
  final String peerUsername;
  final Function(ListenTogetherTrack track) onTrackSelected;

  const ZevListenTogetherSheet({
    super.key,
    required this.peerUsername,
    required this.onTrackSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required String peerUsername,
    required Function(ListenTogetherTrack track) onTrackSelected,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ZevListenTogetherSheet(
        peerUsername: peerUsername,
        onTrackSelected: onTrackSelected,
      ),
    );
  }

  @override
  State<ZevListenTogetherSheet> createState() => _ZevListenTogetherSheetState();
}

class _ZevListenTogetherSheetState extends State<ZevListenTogetherSheet> {
  final _urlCtrl = TextEditingController();

  static const List<ListenTogetherTrack> _presetTracks = [
    ListenTogetherTrack(
      title: 'Midnight Lo-Fi Chill',
      artist: 'ZEV Curated Beats',
      icon: '🌙',
      audioUrl:
          'https://cdn.pixabay.com/download/audio/2022/05/27/audio_1808fbf07a.mp3?filename=lofi-study-112191.mp3',
      accentColor: Color(0xFF6366F1),
    ),
    ListenTogetherTrack(
      title: 'Deep Focus & Piano',
      artist: 'Acoustic Sessions',
      icon: '🎹',
      audioUrl:
          'https://cdn.pixabay.com/download/audio/2022/01/18/audio_d0a13f69d2.mp3?filename=ambient-piano-amp-strings-10711.mp3',
      accentColor: Color(0xFF06B6D4),
    ),
    ListenTogetherTrack(
      title: 'Sunset Acoustic Vibe',
      artist: 'Golden Hour Trio',
      icon: '🎸',
      audioUrl:
          'https://cdn.pixabay.com/download/audio/2022/03/15/audio_c8c8a73467.mp3?filename=acoustic-guitar-ambient-20239.mp3',
      accentColor: Color(0xFFFF7A00),
    ),
    ListenTogetherTrack(
      title: 'Cyberpunk Synthwave',
      artist: 'Neon Nightride',
      icon: '⚡',
      audioUrl:
          'https://cdn.pixabay.com/download/audio/2022/11/06/audio_c2be232924.mp3?filename=cyberpunk-2099-10701.mp3',
      accentColor: Color(0xFFFF2D55),
    ),
    ListenTogetherTrack(
      title: 'Gentle Rain & Lo-Fi',
      artist: 'Calm Spaces',
      icon: '🌧️',
      audioUrl:
          'https://cdn.pixabay.com/download/audio/2021/09/06/audio_276bc113b5.mp3?filename=rain-and-nostalgia-version-60s-10820.mp3',
      accentColor: Color(0xFF10B981),
    ),
  ];

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _submitCustomUrl() {
    final text = _urlCtrl.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).pop();
    widget.onTrackSelected(
      ListenTogetherTrack(
        title: 'Custom Audio Stream',
        artist: 'Shared Link',
        icon: '🔗',
        audioUrl: text,
        accentColor: const Color(0xFF8B5CF6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.90),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.15),
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pill
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Title
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF06B6D4)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.headphones_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Listen Together 🎧',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Synchronized real-time audio with @${widget.peerUsername}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Custom Audio URL input
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    const Icon(Icons.link_rounded, color: Colors.white54, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: const InputDecoration(
                          hintText: 'Paste audio stream / MP3 link...',
                          hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onSubmitted: (_) => _submitCustomUrl(),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.play_circle_fill_rounded,
                          color: Color(0xFF06B6D4), size: 26),
                      onPressed: _submitCustomUrl,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              const Text(
                'Featured Vibes & Tracks',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),

              // Tracks list
              ..._presetTracks.map((track) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: track.accentColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: track.accentColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Center(
                        child: Text(track.icon, style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                    title: Text(
                      track.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      track.artist,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 11.5,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white70,
                      size: 26,
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onTrackSelected(track);
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
