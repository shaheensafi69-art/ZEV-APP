import 'package:flutter/material.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class AudioTrackInfo {
  final String title;
  final String artist;
  final IconData icon;
  final String audioUrl;
  final Color accentColor;
  final Duration? duration;
  final String? thumbnailUrl;

  const AudioTrackInfo({
    required this.title,
    required this.artist,
    required this.icon,
    required this.audioUrl,
    required this.accentColor,
    this.duration,
    this.thumbnailUrl,
  });
}

class ZevAudioExtractorService {
  ZevAudioExtractorService._();
  static final ZevAudioExtractorService instance = ZevAudioExtractorService._();

  /// Curated, verified, permanently working audio tracks with real icons
  static const List<AudioTrackInfo> curatedTracks = [
    AudioTrackInfo(
      title: 'Midnight Lo-Fi Chill',
      artist: 'ZEV Curated Beats',
      icon: Icons.nightlight_round,
      audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
      accentColor: Color(0xFF00D4FF),
    ),
    AudioTrackInfo(
      title: 'Deep Focus & Piano',
      artist: 'Acoustic Sessions',
      icon: Icons.piano_rounded,
      audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
      accentColor: Color(0xFF536DFE),
    ),
    AudioTrackInfo(
      title: 'Sunset Acoustic Vibe',
      artist: 'Golden Hour Trio',
      icon: Icons.music_note_rounded,
      audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
      accentColor: Color(0xFFFF9F43),
    ),
    AudioTrackInfo(
      title: 'Cyberpunk Synthwave',
      artist: 'Neon Nightride',
      icon: Icons.bolt_rounded,
      audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-8.mp3',
      accentColor: Color(0xFFFF2D55),
    ),
    AudioTrackInfo(
      title: 'Gentle Rain & Lo-Fi',
      artist: 'Calm Spaces',
      icon: Icons.water_drop_rounded,
      audioUrl: 'https://actions.google.com/sounds/v1/weather/rain_heavy_loud.ogg',
      accentColor: Color(0xFF10B981),
    ),
  ];

  /// Checks if a string is a YouTube URL
  bool isYouTubeUrl(String url) {
    final clean = url.trim().toLowerCase();
    return clean.contains('youtube.com/') ||
        clean.contains('youtu.be/') ||
        clean.contains('m.youtube.com/') ||
        clean.contains('youtube-nocookie.com/');
  }

  /// Extracts direct audio stream and metadata from a YouTube URL or direct link
  Future<AudioTrackInfo> resolveUrl(String rawUrl) async {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      throw Exception('Empty URL provided');
    }

    if (isYouTubeUrl(url)) {
      final yt = YoutubeExplode();
      try {
        final video = await yt.videos.get(url);
        final manifest = await yt.videos.streamsClient.getManifest(video.id);
        final audioStream = manifest.audioOnly.withHighestBitrate();

        return AudioTrackInfo(
          title: video.title,
          artist: video.author.isNotEmpty ? video.author : 'YouTube Stream',
          icon: Icons.smart_display_rounded,
          audioUrl: audioStream.url.toString(),
          accentColor: const Color(0xFFFF0000),
          duration: video.duration,
          thumbnailUrl: video.thumbnails.highResUrl,
        );
      } catch (e) {
        debugPrint('[ZevAudioExtractor] YouTube extraction error: $e');
        throw Exception('Could not extract audio from this YouTube link: $e');
      } finally {
        yt.close();
      }
    }

    // Direct MP3 or Audio Stream link
    String guessedTitle = 'Shared Audio Stream';
    try {
      final uri = Uri.parse(url);
      final segments = uri.pathSegments;
      if (segments.isNotEmpty && segments.last.isNotEmpty) {
        guessedTitle = Uri.decodeComponent(segments.last).replaceAll('_', ' ');
        if (guessedTitle.contains('.')) {
          guessedTitle = guessedTitle.substring(0, guessedTitle.lastIndexOf('.'));
        }
      }
    } catch (_) {}

    return AudioTrackInfo(
      title: guessedTitle,
      artist: 'Online Stream',
      icon: Icons.link_rounded,
      audioUrl: url,
      accentColor: const Color(0xFF00D4FF),
    );
  }
}
