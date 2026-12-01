import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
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

  /// Massive Master Catalog of Verified Top YouTube Hits (Iranian & International)
  static const List<AudioTrackInfo> allYouTubeTracks = [
    // --- TOP IRANIAN HITS ---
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
      title: 'Shadmehr Aghili - Barandeh',
      artist: 'Shadmehr Aghili',
      icon: Icons.music_note_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=SjvrtG9WXNs',
      thumbnailUrl: 'https://i.ytimg.com/vi/SjvrtG9WXNs/hqdefault.jpg',
      youtubeId: 'SjvrtG9WXNs',
      trendingTag: '🔥 Iranian Hit • 8.4M Views',
      accentColor: Color(0xFF00D4FF),
      duration: Duration(minutes: 3, seconds: 22),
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
      title: 'Shadmehr Aghili - Taghdir',
      artist: 'Shadmehr Aghili',
      icon: Icons.favorite_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=Wl4KjU8tPjY',
      thumbnailUrl: 'https://i.ytimg.com/vi/Wl4KjU8tPjY/hqdefault.jpg',
      youtubeId: 'Wl4KjU8tPjY',
      trendingTag: '❤️ Iranian Masterpiece • 28M Views',
      accentColor: Color(0xFFE11D48),
      duration: Duration(minutes: 4, seconds: 35),
    ),
    AudioTrackInfo(
      title: 'Behnam Bani - Bassame',
      artist: 'Behnam Bani',
      icon: Icons.flash_on_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=yvP6K1YF7YI',
      thumbnailUrl: 'https://i.ytimg.com/vi/yvP6K1YF7YI/hqdefault.jpg',
      youtubeId: 'yvP6K1YF7YI',
      trendingTag: '⚡ Energetic Persian Pop • 9.8M Views',
      accentColor: Color(0xFFF59E0B),
      duration: Duration(minutes: 3, seconds: 50),
    ),
    AudioTrackInfo(
      title: 'Aron Afshar - Tabibe Maher',
      artist: 'Aron Afshar',
      icon: Icons.audiotrack_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=K6F9Pq2m0Zk',
      thumbnailUrl: 'https://i.ytimg.com/vi/K6F9Pq2m0Zk/hqdefault.jpg',
      youtubeId: 'K6F9Pq2m0Zk',
      trendingTag: '🌟 Top Persian Hit • 11M Views',
      accentColor: Color(0xFF8B5CF6),
      duration: Duration(minutes: 3, seconds: 30),
    ),
    AudioTrackInfo(
      title: 'Ebi - Jane Javani',
      artist: 'Ebi',
      icon: Icons.workspace_premium_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=y3R8oF7q1mU',
      thumbnailUrl: 'https://i.ytimg.com/vi/y3R8oF7q1mU/hqdefault.jpg',
      youtubeId: 'y3R8oF7q1mU',
      trendingTag: '👑 King of Persian Pop • 18M Views',
      accentColor: Color(0xFF0284C7),
      duration: Duration(minutes: 4, seconds: 18),
    ),
    AudioTrackInfo(
      title: 'Shadmehr Aghili - Bi Ehsas',
      artist: 'Shadmehr Aghili',
      icon: Icons.nights_stay_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=JqgB8fCqO0o',
      thumbnailUrl: 'https://i.ytimg.com/vi/JqgB8fCqO0o/hqdefault.jpg',
      youtubeId: 'JqgB8fCqO0o',
      trendingTag: '🔥 Persian Sensation • 16M Views',
      accentColor: Color(0xFF7C3AED),
      duration: Duration(minutes: 3, seconds: 14),
    ),
    AudioTrackInfo(
      title: 'Mohsen Yeganeh - Dorahi',
      artist: 'Mohsen Yeganeh',
      icon: Icons.graphic_eq_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=k9H7P6zZl8w',
      thumbnailUrl: 'https://i.ytimg.com/vi/k9H7P6zZl8w/hqdefault.jpg',
      youtubeId: 'k9H7P6zZl8w',
      trendingTag: '🎶 Persian Acoustic • 14M Views',
      accentColor: Color(0xFF14B8A6),
      duration: Duration(minutes: 4, seconds: 2),
    ),
    AudioTrackInfo(
      title: 'Alireza Talischi - Ghaf',
      artist: 'Alireza Talischi',
      icon: Icons.sentiment_very_satisfied_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=mN8Z3k2l9pY',
      thumbnailUrl: 'https://i.ytimg.com/vi/mN8Z3k2l9pY/hqdefault.jpg',
      youtubeId: 'mN8Z3k2l9pY',
      trendingTag: '🔥 Trending Persian Track • 13M Views',
      accentColor: Color(0xFFEC4899),
      duration: Duration(minutes: 3, seconds: 40),
    ),

    // --- TOP INTERNATIONAL & GLOBAL HITS ---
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
    AudioTrackInfo(
      title: 'Ed Sheeran - Shape of You',
      artist: 'Ed Sheeran',
      icon: Icons.all_inclusive_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=JGwWNGJdvx8',
      thumbnailUrl: 'https://i.ytimg.com/vi/JGwWNGJdvx8/hqdefault.jpg',
      youtubeId: 'JGwWNGJdvx8',
      trendingTag: '🌍 Global Mega-Hit • 6.2B Views',
      accentColor: Color(0xFF06B6D4),
      duration: Duration(minutes: 3, seconds: 53),
    ),
    AudioTrackInfo(
      title: 'The Weeknd - Save Your Tears',
      artist: 'The Weeknd',
      icon: Icons.album_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=XXYlFuWEuKi',
      thumbnailUrl: 'https://i.ytimg.com/vi/XXYlFuWEuKi/hqdefault.jpg',
      youtubeId: 'XXYlFuWEuKi',
      trendingTag: '🌍 Billboard Global 200 • 1.6B Views',
      accentColor: Color(0xFFEF4444),
      duration: Duration(minutes: 3, seconds: 35),
    ),
    AudioTrackInfo(
      title: 'Adele - Someone Like You',
      artist: 'Adele',
      icon: Icons.piano_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=hLQl3WQQoQ0',
      thumbnailUrl: 'https://i.ytimg.com/vi/hLQl3WQQoQ0/hqdefault.jpg',
      youtubeId: 'hLQl3WQQoQ0',
      trendingTag: '🌍 Soul Classic • 2.1B Views',
      accentColor: Color(0xFF64748B),
      duration: Duration(minutes: 4, seconds: 45),
    ),
    AudioTrackInfo(
      title: 'Imagine Dragons - Believer',
      artist: 'Imagine Dragons',
      icon: Icons.local_fire_department_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=7wtfhZwyrcc',
      thumbnailUrl: 'https://i.ytimg.com/vi/7wtfhZwyrcc/hqdefault.jpg',
      youtubeId: '7wtfhZwyrcc',
      trendingTag: '🌍 Global Stadium Hit • 2.6B Views',
      accentColor: Color(0xFFDC2626),
      duration: Duration(minutes: 3, seconds: 24),
    ),
    AudioTrackInfo(
      title: 'Harry Styles - As It Was',
      artist: 'Harry Styles',
      icon: Icons.radio_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=H5v3kku4y6Q',
      thumbnailUrl: 'https://i.ytimg.com/vi/H5v3kku4y6Q/hqdefault.jpg',
      youtubeId: 'H5v3kku4y6Q',
      trendingTag: '🌍 Grammy Winner • 850M Views',
      accentColor: Color(0xFF3B82F6),
      duration: Duration(minutes: 2, seconds: 45),
    ),
    AudioTrackInfo(
      title: 'Taylor Swift - Cruel Summer',
      artist: 'Taylor Swift',
      icon: Icons.wb_sunny_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=ic8j13piAhQ',
      thumbnailUrl: 'https://i.ytimg.com/vi/ic8j13piAhQ/hqdefault.jpg',
      youtubeId: 'ic8j13piAhQ',
      trendingTag: '🌍 Summer Anthem • 180M Views',
      accentColor: Color(0xFFF97316),
      duration: Duration(minutes: 2, seconds: 58),
    ),
    AudioTrackInfo(
      title: 'Post Malone - Circles',
      artist: 'Post Malone',
      icon: Icons.blur_circular_rounded,
      audioUrl: 'https://www.youtube.com/watch?v=wXhTHyIgQ_U',
      thumbnailUrl: 'https://i.ytimg.com/vi/wXhTHyIgQ_U/hqdefault.jpg',
      youtubeId: 'wXhTHyIgQ_U',
      trendingTag: '🌍 Top Melodic Hit • 720M Views',
      accentColor: Color(0xFF8B5CF6),
      duration: Duration(minutes: 3, seconds: 35),
    ),
  ];

  /// Backward compatible default list
  static List<AudioTrackInfo> get topYouTubeTracks =>
      allYouTubeTracks.take(8).toList();

  /// Returns a fresh randomized/shuffled selection of songs each time!
  List<AudioTrackInfo> getRandomizedTracks({int count = 10}) {
    final list = List<AudioTrackInfo>.from(allYouTubeTracks);
    list.shuffle(math.Random());
    return list.take(count).toList();
  }

  /// Picks a random track from the entire catalog (different from [excludeYtId])
  AudioTrackInfo getRandomTrack({String? excludeYtId}) {
    final list = allYouTubeTracks
        .where((t) => t.youtubeId != excludeYtId)
        .toList();
    if (list.isEmpty) return allYouTubeTracks.first;
    list.shuffle(math.Random());
    return list.first;
  }

  /// Backward compatible alias for existing references
  static List<AudioTrackInfo> get curatedTracks => topYouTubeTracks;

  /// Sanitizes text and extracts valid 11-char YouTube Video ID instantly
  String? extractYouTubeId(String raw) {
    if (raw.trim().isEmpty) return null;

    // Remove bidirectional / RTL formatting Unicode marks and control chars
    String clean = raw
        .replaceAll(
          RegExp(r'[\u200E\u200F\u202A-\u202E\uFEFF\u061C\u2066-\u2069]'),
          '',
        )
        .trim();

    // Clean common prefixes introduced by RTL keyboards or pasting errors
    clean = clean.replaceAll(RegExp(r'^[!?/\\#@\s]+'), '');

    // Pattern 1: Standard YouTube URLs (watch?v=, youtu.be/, shorts/, embed/, live/, music.youtube.com, m.youtube.com)
    final urlRegex = RegExp(
      r'(?:(?:www\.|m\.|music\.)?youtube\.com\/(?:[^\/\n\s]+\/\S+\/|(?:v|e(?:mbed)?|shorts|live)\/|\S*?[?&]v=)|youtu\.be\/)([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    );
    final match = urlRegex.firstMatch(clean);
    if (match != null && match.group(1) != null) {
      return match.group(1);
    }

    // Pattern 2: When user pastes ID with query parameter like eYeAcu-8Rcl?si=...
    if (clean.contains('?')) {
      final beforeQuery = clean.split('?').first;
      final lastPart = beforeQuery.contains('/')
          ? beforeQuery.split('/').last
          : beforeQuery;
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

  /// In-memory cache for ultra-fast title resolutions
  final Map<String, String> _titleCache = {};

  /// Instant resolver: returns in 0 milliseconds WITHOUT blocking HTTP waits!
  Future<AudioTrackInfo> resolveUrl(String rawUrl) async {
    final cleanInput = rawUrl
        .replaceAll(
          RegExp(r'[\u200E\u200F\u202A-\u202E\uFEFF\u061C\u2066-\u2069]'),
          '',
        )
        .trim();

    if (cleanInput.isEmpty) {
      throw Exception('Please enter a YouTube link or audio URL.');
    }

    final ytId = extractYouTubeId(cleanInput);

    if (ytId != null) {
      // 1. Check if it matches any pre-cached catalog hit
      for (final t in allYouTubeTracks) {
        if (t.youtubeId == ytId) {
          return t;
        }
      }

      // 2. Check in-memory cache
      final cachedTitle = _titleCache[ytId];

      // Kick off background title fetch (fire and forget - never blocks user!)
      if (cachedTitle == null) {
        unawaited(_fetchMetadataInBackground(ytId));
      }

      // Return INSTANTLY so player starts in the exact same frame!
      return AudioTrackInfo(
        title: cachedTitle ?? 'YouTube Track',
        artist: 'YouTube Stream',
        icon: Icons.play_circle_fill_rounded,
        audioUrl: 'https://www.youtube.com/watch?v=$ytId',
        accentColor: const Color(0xFFFF0000),
        thumbnailUrl: 'https://i.ytimg.com/vi/$ytId/hqdefault.jpg',
        youtubeId: ytId,
        trendingTag: 'YouTube • Live Sync',
      );
    }

    // Direct HTTP MP3 / Stream link
    if (cleanInput.startsWith('http://') || cleanInput.startsWith('https://')) {
      String guessedTitle = 'Shared Audio Track';
      try {
        final uri = Uri.parse(cleanInput);
        final last = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (last.isNotEmpty) {
          guessedTitle = Uri.decodeComponent(
            last,
          ).replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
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

  /// Asynchronous background metadata fetcher (does not hold up UI)
  Future<void> _fetchMetadataInBackground(String ytId) async {
    try {
      final oembedUri = Uri.parse(
        'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$ytId&format=json',
      );
      final resp = await http
          .get(oembedUri)
          .timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final title = data['title']?.toString();
        if (title != null && title.isNotEmpty) {
          _titleCache[ytId] = title;
        }
      }
    } catch (_) {}
  }
}
