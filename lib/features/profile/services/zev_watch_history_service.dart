import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../feed/models/feed_post_item.dart';
import '../../reels/models/reel_item.dart';

/// Data model representing a watched Reel in the user's history.
class WatchedReelRecord {
  final String id;
  final String userId;
  final String authorUsername;
  final String authorFullName;
  final String authorAvatar;
  final bool isVerified;
  final String videoUrl;
  final String? thumbnailUrl;
  final String title;
  final String description;
  final String category;
  final int durationSeconds;
  final int viewsCount;
  final int likesCount;
  final int commentsCount;
  final DateTime watchedAt;

  const WatchedReelRecord({
    required this.id,
    required this.userId,
    required this.authorUsername,
    required this.authorFullName,
    required this.authorAvatar,
    required this.isVerified,
    required this.videoUrl,
    this.thumbnailUrl,
    required this.title,
    this.description = '',
    this.category = 'Explore',
    this.durationSeconds = 30,
    this.viewsCount = 0,
    this.likesCount = 0,
    this.commentsCount = 0,
    required this.watchedAt,
  });

  factory WatchedReelRecord.fromReelItem(ReelItem reel, [DateTime? watchedAt]) {
    return WatchedReelRecord(
      id: reel.id,
      userId: reel.userId,
      authorUsername: reel.authorUsername,
      authorFullName: reel.authorFullName,
      authorAvatar: reel.authorAvatar,
      isVerified: reel.isVerified,
      videoUrl: reel.videoUrl,
      thumbnailUrl: reel.thumbnailUrl,
      title: reel.title,
      description: reel.description,
      category: reel.category,
      durationSeconds: reel.durationSeconds,
      viewsCount: reel.viewsCount,
      likesCount: reel.likesCount,
      commentsCount: reel.commentsCount,
      watchedAt: watchedAt ?? DateTime.now(),
    );
  }

  ReelItem toReelItem() {
    return ReelItem(
      id: id,
      userId: userId,
      authorUsername: authorUsername,
      authorFullName: authorFullName,
      authorAvatar: authorAvatar,
      isVerified: isVerified,
      videoUrl: videoUrl,
      thumbnailUrl: thumbnailUrl,
      title: title,
      description: description,
      category: category,
      durationSeconds: durationSeconds,
      viewsCount: viewsCount,
      likesCount: likesCount,
      commentsCount: commentsCount,
      createdAt: watchedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'authorUsername': authorUsername,
        'authorFullName': authorFullName,
        'authorAvatar': authorAvatar,
        'isVerified': isVerified,
        'videoUrl': videoUrl,
        'thumbnailUrl': thumbnailUrl,
        'title': title,
        'description': description,
        'category': category,
        'durationSeconds': durationSeconds,
        'viewsCount': viewsCount,
        'likesCount': likesCount,
        'commentsCount': commentsCount,
        'watchedAt': watchedAt.toIso8601String(),
      };

  factory WatchedReelRecord.fromJson(Map<String, dynamic> j) {
    return WatchedReelRecord(
      id: (j['id'] ?? '').toString(),
      userId: (j['userId'] ?? '').toString(),
      authorUsername: (j['authorUsername'] ?? 'creator').toString(),
      authorFullName: (j['authorFullName'] ?? '').toString(),
      authorAvatar: (j['authorAvatar'] ?? '').toString(),
      isVerified: j['isVerified'] == true,
      videoUrl: (j['videoUrl'] ?? '').toString(),
      thumbnailUrl: j['thumbnailUrl']?.toString(),
      title: (j['title'] ?? '').toString(),
      description: (j['description'] ?? '').toString(),
      category: (j['category'] ?? 'Explore').toString(),
      durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 30,
      viewsCount: (j['viewsCount'] as num?)?.toInt() ?? 0,
      likesCount: (j['likesCount'] as num?)?.toInt() ?? 0,
      commentsCount: (j['commentsCount'] as num?)?.toInt() ?? 0,
      watchedAt: DateTime.tryParse((j['watchedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Data model representing a viewed feed post in the user's history.
class WatchedPostRecord {
  final String id;
  final String authorId;
  final String authorUsername;
  final String authorFullName;
  final String authorAvatar;
  final bool isVerified;
  final String title;
  final String content;
  final String imageUrl;
  final List<String> mediaUrls;
  final int likesCount;
  final int commentsCount;
  final String location;
  final DateTime createdAt;
  final DateTime viewedAt;

  const WatchedPostRecord({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorFullName,
    required this.authorAvatar,
    required this.isVerified,
    required this.title,
    required this.content,
    required this.imageUrl,
    this.mediaUrls = const [],
    this.likesCount = 0,
    this.commentsCount = 0,
    this.location = '',
    required this.createdAt,
    required this.viewedAt,
  });

  factory WatchedPostRecord.fromFeedPostItem(
    FeedPostItem post, [
    DateTime? viewedAt,
  ]) {
    return WatchedPostRecord(
      id: post.id,
      authorId: post.authorId,
      authorUsername: post.authorUsername,
      authorFullName: post.authorFullName,
      authorAvatar: post.authorAvatar,
      isVerified: post.isVerified,
      title: post.title,
      content: post.content,
      imageUrl: post.imageUrl,
      mediaUrls: post.effectiveMediaUrls,
      likesCount: post.likesCount,
      commentsCount: post.commentsCount,
      location: post.location,
      createdAt: post.createdAt,
      viewedAt: viewedAt ?? DateTime.now(),
    );
  }

  FeedPostItem toFeedPostItem() {
    final media = mediaUrls
        .asMap()
        .entries
        .map(
          (entry) => FeedPostMediaItem(
            id: '${id}_m_${entry.key}',
            mediaType: 'image',
            mediaUrl: entry.value,
            sortOrder: entry.key,
          ),
        )
        .toList();

    return FeedPostItem(
      id: id,
      authorId: authorId,
      authorUsername: authorUsername,
      authorFullName: authorFullName,
      authorAvatar: authorAvatar,
      isVerified: isVerified,
      title: title,
      content: content,
      imageUrl: imageUrl.isNotEmpty
          ? imageUrl
          : (mediaUrls.isNotEmpty ? mediaUrls.first : ''),
      mediaItems: media,
      createdAt: createdAt,
      likesCount: likesCount,
      commentsCount: commentsCount,
      location: location,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorId': authorId,
        'authorUsername': authorUsername,
        'authorFullName': authorFullName,
        'authorAvatar': authorAvatar,
        'isVerified': isVerified,
        'title': title,
        'content': content,
        'imageUrl': imageUrl,
        'mediaUrls': mediaUrls,
        'likesCount': likesCount,
        'commentsCount': commentsCount,
        'location': location,
        'createdAt': createdAt.toIso8601String(),
        'viewedAt': viewedAt.toIso8601String(),
      };

  factory WatchedPostRecord.fromJson(Map<String, dynamic> j) {
    return WatchedPostRecord(
      id: (j['id'] ?? '').toString(),
      authorId: (j['authorId'] ?? '').toString(),
      authorUsername: (j['authorUsername'] ?? 'user').toString(),
      authorFullName: (j['authorFullName'] ?? '').toString(),
      authorAvatar: (j['authorAvatar'] ?? '').toString(),
      isVerified: j['isVerified'] == true,
      title: (j['title'] ?? '').toString(),
      content: (j['content'] ?? '').toString(),
      imageUrl: (j['imageUrl'] ?? '').toString(),
      mediaUrls: (j['mediaUrls'] is List)
          ? (j['mediaUrls'] as List).map((e) => e.toString()).toList()
          : [],
      likesCount: (j['likesCount'] as num?)?.toInt() ?? 0,
      commentsCount: (j['commentsCount'] as num?)?.toInt() ?? 0,
      location: (j['location'] ?? '').toString(),
      createdAt: DateTime.tryParse((j['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      viewedAt: DateTime.tryParse((j['viewedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Data model representing a visited user profile / account.
class VisitedAccountRecord {
  final String userId;
  final String username;
  final String fullName;
  final String avatarUrl;
  final bool isVerified;
  final String bio;
  final DateTime visitedAt;

  const VisitedAccountRecord({
    required this.userId,
    required this.username,
    this.fullName = '',
    this.avatarUrl = '',
    this.isVerified = false,
    this.bio = '',
    required this.visitedAt,
  });

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'username': username,
        'fullName': fullName,
        'avatarUrl': avatarUrl,
        'isVerified': isVerified,
        'bio': bio,
        'visitedAt': visitedAt.toIso8601String(),
      };

  factory VisitedAccountRecord.fromJson(Map<String, dynamic> j) {
    return VisitedAccountRecord(
      userId: (j['userId'] ?? '').toString(),
      username: (j['username'] ?? 'user').toString(),
      fullName: (j['fullName'] ?? '').toString(),
      avatarUrl: (j['avatarUrl'] ?? '').toString(),
      isVerified: j['isVerified'] == true,
      bio: (j['bio'] ?? '').toString(),
      visitedAt: DateTime.tryParse((j['visitedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Category filter for clearing or organizing history.
enum WatchHistoryCategory { reels, posts, accounts, all }

/// High-Performance Claymorphic Watch & Seen History Service.
/// Persists watched reels, viewed posts, and visited accounts across sessions per authenticated user.
class ZevWatchHistoryService {
  ZevWatchHistoryService._();
  static final ZevWatchHistoryService instance = ZevWatchHistoryService._();

  static const int maxHistoryPerCategory = 200;

  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);

  String _getUserKey(String prefix) {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'guest';
    return '${prefix}_$uid';
  }

  // ==================== REELS ====================

  Future<void> recordReel(ReelItem reel) async {
    final reelId = reel.id.trim();
    if (reelId.isEmpty || reelId == 'preview_reel') return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_watch_reels');
      final list = await getReels();

      // Deduplicate: remove any existing occurrence so the latest watch moves to index 0
      list.removeWhere((item) => item.id == reelId);
      list.insert(0, WatchedReelRecord.fromReelItem(reel));

      if (list.length > maxHistoryPerCategory) {
        list.removeRange(maxHistoryPerCategory, list.length);
      }

      final encoded = jsonEncode(list.map((r) => r.toJson()).toList());
      await prefs.setString(key, encoded);
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.recordReel error: $e');
    }
  }

  Future<List<WatchedReelRecord>> getReels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_watch_reels');
      final raw = prefs.getString(key);
      if (raw == null || raw.trim().isEmpty) return [];

      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => WatchedReelRecord.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (e) {
      debugPrint('ZevWatchHistoryService.getReels error: $e');
    }
    return [];
  }

  Future<void> deleteReel(String reelId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_watch_reels');
      final list = await getReels();
      list.removeWhere((item) => item.id == reelId);

      final encoded = jsonEncode(list.map((r) => r.toJson()).toList());
      await prefs.setString(key, encoded);
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.deleteReel error: $e');
    }
  }

  // ==================== POSTS ====================

  Future<void> recordPost(FeedPostItem post) async {
    final postId = post.id.trim();
    if (postId.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_watch_posts');
      final list = await getPosts();

      list.removeWhere((item) => item.id == postId);
      list.insert(0, WatchedPostRecord.fromFeedPostItem(post));

      if (list.length > maxHistoryPerCategory) {
        list.removeRange(maxHistoryPerCategory, list.length);
      }

      final encoded = jsonEncode(list.map((r) => r.toJson()).toList());
      await prefs.setString(key, encoded);
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.recordPost error: $e');
    }
  }

  Future<List<WatchedPostRecord>> getPosts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_watch_posts');
      final raw = prefs.getString(key);
      if (raw == null || raw.trim().isEmpty) return [];

      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => WatchedPostRecord.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (e) {
      debugPrint('ZevWatchHistoryService.getPosts error: $e');
    }
    return [];
  }

  Future<void> deletePost(String postId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_watch_posts');
      final list = await getPosts();
      list.removeWhere((item) => item.id == postId);

      final encoded = jsonEncode(list.map((r) => r.toJson()).toList());
      await prefs.setString(key, encoded);
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.deletePost error: $e');
    }
  }

  // ==================== ACCOUNTS ====================

  Future<void> recordAccount({
    required String userId,
    required String username,
    String? fullName,
    String? avatarUrl,
    bool isVerified = false,
    String? bio,
  }) async {
    final uid = userId.trim();
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (uid.isEmpty || uid == currentUserId) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_visited_accounts');
      final list = await getAccounts();

      list.removeWhere((item) => item.userId == uid);
      list.insert(
        0,
        VisitedAccountRecord(
          userId: uid,
          username: username.trim().isNotEmpty ? username.trim() : 'user',
          fullName: fullName?.trim() ?? '',
          avatarUrl: avatarUrl?.trim() ?? '',
          isVerified: isVerified,
          bio: bio?.trim() ?? '',
          visitedAt: DateTime.now(),
        ),
      );

      if (list.length > maxHistoryPerCategory) {
        list.removeRange(maxHistoryPerCategory, list.length);
      }

      final encoded = jsonEncode(list.map((r) => r.toJson()).toList());
      await prefs.setString(key, encoded);
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.recordAccount error: $e');
    }
  }

  Future<List<VisitedAccountRecord>> getAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_visited_accounts');
      final raw = prefs.getString(key);
      if (raw == null || raw.trim().isEmpty) return [];

      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => VisitedAccountRecord.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (e) {
      debugPrint('ZevWatchHistoryService.getAccounts error: $e');
    }
    return [];
  }

  Future<void> deleteAccount(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getUserKey('zev_visited_accounts');
      final list = await getAccounts();
      list.removeWhere((item) => item.userId == userId);

      final encoded = jsonEncode(list.map((r) => r.toJson()).toList());
      await prefs.setString(key, encoded);
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.deleteAccount error: $e');
    }
  }

  // ==================== CLEAR ====================

  Future<void> clearCategory(WatchHistoryCategory category) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      switch (category) {
        case WatchHistoryCategory.reels:
          await prefs.remove(_getUserKey('zev_watch_reels'));
          break;
        case WatchHistoryCategory.posts:
          await prefs.remove(_getUserKey('zev_watch_posts'));
          break;
        case WatchHistoryCategory.accounts:
          await prefs.remove(_getUserKey('zev_visited_accounts'));
          break;
        case WatchHistoryCategory.all:
          await prefs.remove(_getUserKey('zev_watch_reels'));
          await prefs.remove(_getUserKey('zev_watch_posts'));
          await prefs.remove(_getUserKey('zev_visited_accounts'));
          break;
      }
      changeNotifier.value++;
    } catch (e) {
      debugPrint('ZevWatchHistoryService.clearCategory error: $e');
    }
  }
}
