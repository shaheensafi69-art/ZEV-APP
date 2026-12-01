import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class AudioTrackInfo {
  final String title;
  final String artist;
  final IconData icon;
  final String audioUrl;
  final Color accentColor;
  final Duration? duration;
  final String? thumbnailUrl;
  final String? youtubeId;
  final String? trendingTag;

  const AudioTrackInfo({
    required this.title,
    required this.artist,
    required this.icon,
    required this.audioUrl,
    required this.accentColor,
    this.duration,
    this.thumbnailUrl,
    this.youtubeId,
    this.trendingTag,
  });
}

class ZevAudioExtractorService {
  ZevAudioExtractorService._();
  static final ZevAudioExtractorService instance = ZevAudioExtractorService._();

  /// Real Verified Top Trending YouTube Hits (Iranian & International)
  static const List<AudioTrackInfo> topYouTubeTracks = [
    AudioTrackInfo(
      title: 'Shadmehr Aghili - Barandeh',
      artist: 'Shadmehr Aghili',
      icon: Icons.music_note_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=SjvrtG9WXNs',
      thumbnailUrl: 'https://i.ytimg.com/vi/SjvrtG9WXNs/hqdefault.jpg',
      youtubeId: 'SjvrtG9WXNs',
      trendingTag: '🔥 Trending Iranian Hit • 8.4M Views',
      accentColor: Color(0xFF00D4FF),
      duration: Duration(minutes: 3, seconds: 22),
    ),
    AudioTrackInfo(
      title: 'Behnam Bani - Bi Marefat',
      artist: 'Behnam Bani',
      icon: Icons.local_fire_department_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=BdaZgQqw5hw',
      thumbnailUrl: 'https://i.ytimg.com/vi/BdaZgQqw5hw/hqdefault.jpg',
      youtubeId: 'BdaZgQqw5hw',
      trendingTag: '🔥 Trending Iranian Hit • 12M Views',
      accentColor: Color(0xFFFF4757),
      duration: Duration(minutes: 4, seconds: 45),
    ),
    AudioTrackInfo(
      title: 'Aron Afshar - Janam Bash',
      artist: 'Aron Afshar',
      icon: Icons.star_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=gyW0-3XjW-o',
      thumbnailUrl: 'https://i.ytimg.com/vi/gyW0-3XjW-o/hqdefault.jpg',
      youtubeId: 'gyW0-3XjW-o',
      trendingTag: '⭐ Top Iranian Hit • 15M Views',
      accentColor: Color(0xFFFF9F43),
      duration: Duration(minutes: 3, seconds: 41),
    ),
    AudioTrackInfo(
      title: 'Mohsen Yeganeh - Behet Ghol Midam',
      artist: 'Mohsen Yeganeh',
      icon: Icons.diamond_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=2mpqi8PBEjU',
      thumbnailUrl: 'https://i.ytimg.com/vi/2mpqi8PBEjU/hqdefault.jpg',
      youtubeId: '2mpqi8PBEjU',
      trendingTag: '💎 All-Time Iranian Hit • 210M Views',
      accentColor: Color(0xFF3B82F6),
      duration: Duration(minutes: 5, seconds: 12),
    ),
    AudioTrackInfo(
      title: 'Moein - Safar',
      artist: 'Moein',
      icon: Icons.auto_awesome_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=Dw5EM1MqEWQ',
      thumbnailUrl: 'https://i.ytimg.com/vi/Dw5EM1MqEWQ/hqdefault.jpg',
      youtubeId: 'Dw5EM1MqEWQ',
      trendingTag: '🎵 Timeless Persian Classic • 22M Views',
      accentColor: Color(0xFF6366F1),
      duration: Duration(minutes: 4, seconds: 12),
    ),
    AudioTrackInfo(
      title: 'The Weeknd - Blinding Lights',
      artist: 'The Weeknd',
      icon: Icons.public_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=4NRXx6U8ABQ',
      thumbnailUrl: 'https://i.ytimg.com/vi/4NRXx6U8ABQ/hqdefault.jpg',
      youtubeId: '4NRXx6U8ABQ',
      trendingTag: '🌍 Global Billboard #1 • 3.2B Views',
      accentColor: Color(0xFFFF2D55),
      duration: Duration(minutes: 3, seconds: 20),
    ),
    AudioTrackInfo(
      title: 'Coldplay - Viva La Vida',
      artist: 'Coldplay',
      icon: Icons.electric_bolt_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=dvgZkm1xWPE',
      thumbnailUrl: 'https://i.ytimg.com/vi/dvgZkm1xWPE/hqdefault.jpg',
      youtubeId: 'dvgZkm1xWPE',
      trendingTag: '🌍 Global Rock Classic • 1.1B Views',
      accentColor: Color(0xFF10B981),
      duration: Duration(minutes: 4, seconds: 2),
    ),
    AudioTrackInfo(
      title: 'Dua Lipa - Levitating',
      artist: 'Dua Lipa',
      icon: Icons.headphones_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=TUVcZfQe-Kw',
      thumbnailUrl: 'https://i.ytimg.com/vi/TUVcZfQe-Kw/hqdefault.jpg',
      youtubeId: 'TUVcZfQe-Kw',
      trendingTag: '🌍 International Pop Hit • 950M Views',
      accentColor: Color(0xFFEC4899),
      duration: Duration(minutes: 3, seconds: 23),
    ),
  ];

  /// Backward compatible alias for existing references
  static List<AudioTrackInfo> get curatedTracks => topYouTubeTracks;

  /// Sanitizes text and extracts valid 11-char YouTube Video ID
  String? extractYouTubeId(String raw) {
    if (raw.trim().isEmpty) return null;

    // Remove bidirectional / RTL formatting Unicode marks and control chars
    String clean = raw
        .replaceAll(RegExp(r'[\u200E\u200F\u202A-\u202E\uFEFF]'), '')
        .trim();

    // Clean common prefixes introduced by RTL keyboards or pasting errors
    clean = clean.replaceAll(RegExp(r'^[!?/\\#@\s]+'), '');

    // Pattern 1: Standard YouTube URLs (watch?v=, youtu.be/, shorts/, embed/)
    final urlRegex = RegExp(
      r'(?:youtube\.com\/(?:[^\/\n\s]+\/\S+\/|(?:v|e(?:mbed)?)\/|\S*?[?&]v=)|youtu\.be\/|youtube\.com\/shorts\/)([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    );
    final match = urlRegex.firstMatch(clean);
    if (match != null && match.group(1) != null) {
      return match.group(1);
    }

    // Pattern 2: When user pastes ID with query parameter like eYeAcu-8Rcl?si=...
    if (clean.contains('?')) {
      final beforeQuery = clean.split('?').first;
      final lastPart = beforeQuery.contains('/') ? beforeQuery.split('/').last : beforeQuery;
      final candidate = lastPart.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
      if (candidate.length == 11) {
        return candidate;
      }
    }

    // Pattern 3: Clean exact 11-character token
    final exactRegex = RegExp(r'^[a-zA-Z0-9_-]{11}$');
    if (exactRegex.hasMatch(clean)) {
      return clean;
    }

    // Pattern 4: Any 11-character alphanumeric YouTube token
    final idRegex = RegExp(r'[a-zA-Z0-9_-]{11}');
    final idMatch = idRegex.firstMatch(clean);
    if (idMatch != null) {
      return idMatch.group(0);
    }

    return null;
  }

  /// Checks if a string looks like a YouTube link or ID
  bool isYouTube(String input) {
    final lower = input.toLowerCase();
    return lower.contains('youtu.be') ||
        lower.contains('youtube.com') ||
        extractYouTubeId(input) != null;
  }

  /// Ultra-fast metadata and stream resolver for YouTube and Direct audio
  Future<AudioTrackInfo> resolveUrl(String rawUrl) async {
    final cleanInput = rawUrl
        .replaceAll(RegExp(r'[\u200E\u200F\u202A-\u202E\uFEFF]'), '')
        .trim();

    if (cleanInput.isEmpty) {
      throw Exception('Please enter a YouTube link or audio URL.');
    }

    final ytId = extractYouTubeId(cleanInput);

    if (ytId != null) {
      // 1. Check if it matches our pre-cached top hits
      for (final t in topYouTubeTracks) {
        if (t.youtubeId == ytId) {
          return t;
        }
      }

      // 2. Fetch metadata ultra-fast (<1500ms) from YouTube official oEmbed
      String? title;
      String? artist;
      String thumbnailUrl = 'https://i.ytimg.com/vi/$ytId/hqdefault.jpg';

      try {
        final oembedUri = Uri.parse(
          'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$ytId&format=json',
        );
        final resp = await http.get(oembedUri).timeout(const Duration(milliseconds: 1500));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          title = data['title']?.toString();
          artist = data['author_name']?.toString();
          if (data['thumbnail_url'] != null) {
            thumbnailUrl = data['thumbnail_url'].toString();
          }
        }
      } catch (e) {
        debugPrint('[ZevAudioExtractor] YouTube oEmbed note: $e');
      }

      // 3. Fallback to noembed if official oEmbed had network block
      if (title == null || title.isEmpty) {
        try {
          final noembedUri = Uri.parse(
            'https://noembed.com/embed?url=https://www.youtube.com/watch?v=$ytId',
          );
          final resp = await http.get(noembedUri).timeout(const Duration(milliseconds: 1500));
          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body) as Map<String, dynamic>;
            if (data['title'] != null && data['title'].toString().isNotEmpty) {
              title = data['title'].toString();
            }
            if (data['author_name'] != null && data['author_name'].toString().isNotEmpty) {
              artist = data['author_name'].toString();
            }
            if (data['thumbnail_url'] != null && data['thumbnail_url'].toString().isNotEmpty) {
              thumbnailUrl = data['thumbnail_url'].toString();
            }
          }
        } catch (e) {
          debugPrint('[ZevAudioExtractor] NoEmbed fallback note: $e');
        }
      }

      // Never block the user if YouTube network metadata is slow or blocked!
      // The YouTube IFrame player will load and play the video by its ID directly.
      return AudioTrackInfo(
        title: (title != null && title.isNotEmpty) ? title : 'YouTube Video',
        artist: (artist != null && artist.isNotEmpty) ? artist : 'YouTube Stream',
        icon: Icons.play_circle_fill_rounded,
        audioUrl: 'https://www.youtube.com/watch?v=$ytId',
        accentColor: const Color(0xFFFF0000),
        thumbnailUrl: thumbnailUrl,
        youtubeId: ytId,
        trendingTag: 'YouTube • Live Stream',
      );
    }

    // Direct HTTP MP3 / Stream link
    if (cleanInput.startsWith('http://') || cleanInput.startsWith('https://')) {
      String guessedTitle = 'Shared Audio Track';
      try {
        final uri = Uri.parse(cleanInput);
        final last = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (last.isNotEmpty) {
          guessedTitle = Uri.decodeComponent(last).replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        }
      } catch (_) {}

      return AudioTrackInfo(
        title: guessedTitle,
        artist: 'Direct Stream',
        icon: Icons.graphic_eq_rounded,
        audioUrl: cleanInput,
        accentColor: const Color(0xFF007AFF),
        trendingTag: 'Direct Audio',
      );
    }

    throw Exception('Please enter a valid YouTube or audio link.');
  }
}
