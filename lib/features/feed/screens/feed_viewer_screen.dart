import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/badge_counter_service.dart';
import '../../../core/services/feed_algorithm_service.dart';
import '../../../core/services/restriction_service.dart';
import '../../../core/services/social_graph_service.dart';
import '../../../core/services/zev_ads_service.dart';
import '../../../core/services/zev_background_upload_service.dart';
import '../../../core/services/zev_realtime_sync_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_cached_image.dart';
import '../../../core/widgets/zev_native_ad_card.dart';
import '../../../core/widgets/zev_skeleton.dart';
import '../models/feed_post_item.dart';
import '../widgets/feed_post_card.dart';
import '../widgets/feed_stories_tray.dart';
import '../widgets/feed_desktop_right_sidebar.dart';
import '../../stories/screens/create_story_screen.dart';
import '../../stories/screens/story_viewer_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../chat/screens/chat_list_screen.dart';
import '../../discover/screens/discover_screen.dart';
import '../../live/screens/live_rooms_screen.dart';
import '../../live/screens/live_room_screen.dart';
import '../../main_navigation/screens/zev_main_layout.dart';
import '../../reels/models/reel_item.dart';
import 'create_post_screen.dart';

/// Next-Generation Instagram-Grade Home Feed Screen for ZEV.
/// Engineered with buttery-smooth 120 FPS sliver rendering, live Stories carousel,
/// real-time like/comment telemetry, and official brand palette (#00D4FF / #080D1A).
class FeedViewerScreen extends StatefulWidget {
  final VoidCallback? onOpenMessages;
  final VoidCallback? onOpenNotifications;
  final void Function(String? reelId)? onOpenReels;

  const FeedViewerScreen({
    super.key,
    this.onOpenMessages,
    this.onOpenNotifications,
    this.onOpenReels,
  });

  @override
  State<FeedViewerScreen> createState() => _FeedViewerScreenState();
}

class _FeedViewerScreenState extends State<FeedViewerScreen> {
  final supabase = Supabase.instance.client;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMorePosts = true;
  bool _followingOnly = false;
  DateTime? _cursorCreatedAt;
  String? _cursorId;
  int _fetchGeneration = 0;
  static const int _pageSize = 20;
  final Set<String> _loadedPostIds = <String>{};
  String? _errorMsg;
  List<FeedPostItem> _posts = [];
  ActiveFriendStory? _myActiveStory;
  List<ActiveFriendStory> _stories = [];
  List<Map<String, dynamic>> _suggestedUsers = [];
  List<ReelItem> _suggestedReels = [];
  List<Map<String, dynamic>> _activeLiveStreams = [];
  Map<String, Map<String, dynamic>> _liveHostProfiles = {};
  final Set<String> _followedSuggestedIds = {};
  final Set<String> _requestedSuggestedIds = {};
  bool _dismissSuggestedCarousel = false;
  bool _dismissSuggestedReels = false;
  String _myAvatarUrl = '';
  String _myUsername = '';
  String _myFullName = '';
  bool _isMyVerified = false;

  StreamSubscription<void>? _storySub;
  StreamSubscription<void>? _liveSub;
  StreamSubscription<ZevPostLifecycleUpdate>? _postSub;

  @override
  void initState() {
    super.initState();
    _loadMyProfile();
    _fetchFeedData();
    BadgeCounterService.instance.startListening();

    ZevBackgroundUploadService.instance.storyUploadNotifier.addListener(_onStoryUploadChanged);

    _storySub = ZevRealtimeSyncService.instance.onStoryUpdate.listen((_) {
      if (mounted) unawaited(_fetchStories());
    });
    _liveSub = ZevRealtimeSyncService.instance.onLiveStreamUpdate.listen((_) {
      if (mounted) {
        unawaited(_fetchStories());
        unawaited(_fetchActiveLiveStreams());
      }
    });
    _postSub = ZevRealtimeSyncService.instance.onPostUpdate.listen((event) {
      if (mounted && (event.action == 'delete' || event.authorId == supabase.auth.currentUser?.id)) {
        unawaited(_fetchPosts());
      }
    });
  }

  void _onStoryUploadChanged() {
    final task = ZevBackgroundUploadService.instance.storyUploadNotifier.value;
    if (task?.status == UploadStatus.completed && mounted) {
      unawaited(_fetchStories());
    }
  }

  @override
  void dispose() {
    ZevBackgroundUploadService.instance.storyUploadNotifier.removeListener(_onStoryUploadChanged);
    _storySub?.cancel();
    _liveSub?.cancel();
    _postSub?.cancel();
    super.dispose();
  }

  Future<void> _loadMyProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('profiles')
          .select('avatar_url, username, first_name, last_name, is_verified')
          .eq('id', user.id)
          .maybeSingle();

      if (res != null && mounted) {
        final full = [res['first_name'], res['last_name']]
            .where((s) => s != null && s.toString().trim().isNotEmpty)
            .join(' ');
        setState(() {
          _myAvatarUrl = res['avatar_url'] ?? '';
          _myUsername = res['username'] ?? '';
          _myFullName = full.isNotEmpty ? full : (res['username'] ?? 'You');
          _isMyVerified = res['is_verified'] == true;
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchFeedData() async {
    try {
      await Future.wait([
        _fetchStories(),
        _fetchPosts(),
        _fetchSuggestedUsers(),
        _fetchSuggestedReels(),
        _fetchActiveLiveStreams(),
      ]);
    } catch (e) {
      debugPrint("Feed data fetch warning: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchSuggestedUsers() async {
    final currentUserId = supabase.auth.currentUser?.id;
    try {
      final results = await Future.wait<dynamic>([
        SocialGraphService.instance.fetchSafetyFilters(),
        supabase
            .from('profiles')
            .select(
              'id, username, first_name, last_name, avatar_url, is_verified',
            )
            .neq('id', currentUserId ?? '')
            .limit(20),
        if (currentUserId != null)
          supabase
              .from('user_follows')
              .select('following_id')
              .eq('follower_id', currentUserId),
      ]);

      final filters = results[0] as UserSafetyFilters;
      final res = results[1] as List;
      final alreadyFollowing = <String>{};
      if (results.length > 2) {
        for (final f in (results[2] as List)) {
          final fid = f['following_id']?.toString() ?? '';
          if (fid.isNotEmpty) alreadyFollowing.add(fid);
        }
      }

      final list = res
          .where((p) {
            final id = p['id']?.toString() ?? '';
            return id.isNotEmpty &&
                !filters.blockedUserIds.contains(id) &&
                !alreadyFollowing.contains(id);
          })
          .take(8)
          .map((p) {
            final fn = p['first_name'] ?? '';
            final ln = p['last_name'] ?? '';
            final full = "$fn $ln".trim();
            return {
              'id': p['id'].toString(),
              'username': p['username'] ?? (full.isNotEmpty ? full : 'user'),
              'name': full.isNotEmpty ? full : (p['username'] ?? 'User'),
              'avatar_url': p['avatar_url'] ?? '',
              'is_verified': p['is_verified'] == true,
            };
          })
          .toList();

      if (mounted) {
        setState(() => _suggestedUsers = list);
      }
    } catch (e) {
      debugPrint("Suggested users warning: $e");
    }
  }

  Future<void> _fetchSuggestedReels() async {
    try {
      final filters = await SocialGraphService.instance.fetchSafetyFilters();

      List<Map<String, dynamic>> rawRows = [];
      try {
        final rpcRes = await supabase.rpc(
          'get_reels_page',
          params: {
            'p_limit': 12,
            'p_following_only': false,
          },
        );
        if (rpcRes is List) {
          rawRows = rpcRes
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } catch (rpcErr) {
        debugPrint("get_reels_page RPC fallback in feed: $rpcErr");
      }

      if (rawRows.isEmpty) {
        final queryRes = await supabase
            .from('reels')
            .select('''
              id,
              user_id,
              video_url,
              thumbnail_url,
              title,
              description,
              views_count,
              likes_count,
              comments_count,
              created_at,
              profiles:user_id (
                id,
                username,
                first_name,
                last_name,
                avatar_url,
                is_verified
              )
            ''')
            .order('views_count', ascending: false)
            .order('created_at', ascending: false)
            .limit(12);

        final queryList = queryRes as List;
        rawRows = queryList.map((item) {
          final r = item as Map<String, dynamic>;
          final p = r['profiles'] as Map<String, dynamic>? ?? {};
          return {
              'id': r['id'],
              'user_id': r['user_id'],
              'video_url': r['video_url'],
              'thumbnail_url': r['thumbnail_url'],
              'title': r['title'] ?? '',
              'description': r['description'] ?? '',
              'views_count': r['views_count'] ?? 0,
              'likes_count': r['likes_count'] ?? 0,
              'comments_count': r['comments_count'] ?? 0,
              'created_at': r['created_at'],
              'author_username': p['username'] ?? '',
              'author_first_name': p['first_name'] ?? '',
              'author_last_name': p['last_name'] ?? '',
              'author_avatar_url': p['avatar_url'] ?? '',
              'author_is_verified': p['is_verified'] == true,
            };
          }).toList();
      }

      final List<ReelItem> items = [];
      for (final r in rawRows) {
        final uId = r['user_id']?.toString() ?? '';
        if (uId.isNotEmpty && filters.blockedUserIds.contains(uId)) continue;
        items.add(ReelItem.fromRpcMap(r));
      }

      if (mounted) {
        setState(() {
          _suggestedReels = items;
        });
      }
    } catch (e) {
      debugPrint("Suggested reels fetch error: $e");
    }
  }

  Future<void> _fetchActiveLiveStreams() async {
    try {
      final safety = await SocialGraphService.instance.fetchSafetyFilters();
      final res = await supabase
          .from('live_streams')
          .select()
          .eq('status', 'live')
          .order('started_at', ascending: false)
          .limit(20);

      final rawRooms = (res as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((r) {
            final hostId = r['host_id']?.toString() ?? '';
            return hostId.isNotEmpty && !safety.blockedUserIds.contains(hostId);
          })
          .toList();

      final hostIds = rawRooms
          .map((r) => r['host_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      Map<String, Map<String, dynamic>> profilesMap = {};
      if (hostIds.isNotEmpty) {
        final profRes = await supabase
            .from('profiles')
            .select('id, username, first_name, last_name, avatar_url, is_verified')
            .inFilter('id', hostIds);
        for (final p in (profRes as List)) {
          profilesMap[p['id'].toString()] = Map<String, dynamic>.from(p);
        }
      }

      if (mounted) {
        setState(() {
          _activeLiveStreams = rawRooms;
          _liveHostProfiles = profilesMap;
        });
      }
    } catch (e) {
      debugPrint("Active live streams fetch error: $e");
    }
  }

  String _formatNumberCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return '$count';
  }

  Future<void> _fetchStories() async {
    final currentUserId = supabase.auth.currentUser?.id;
    try {
      final results = await Future.wait<dynamic>([
        SocialGraphService.instance.fetchSafetyFilters(),
        supabase.rpc('get_story_feed_trays'),
      ]);

      final filters = results[0] as UserSafetyFilters;
      final rawRows = (results[1] is List)
          ? List<Map<String, dynamic>>.from(
              (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)),
            )
          : <Map<String, dynamic>>[];

      ActiveFriendStory? myStory;
      final List<ActiveFriendStory> friendStories = [];

      for (final row in rawRows) {
        final uId = row['user_id']?.toString() ?? '';
        if (uId.isEmpty) continue;
        final isMe = currentUserId != null && uId == currentUserId;
        if (!isMe && filters.storyExcludedUserIds.contains(uId)) continue;

        final item = ActiveFriendStory(
          userId: uId,
          username: (row['username']?.toString() ?? '').isNotEmpty
              ? row['username'].toString()
              : 'user',
          avatarUrl: row['avatar_url']?.toString() ?? '',
          storiesCount: (row['stories_count'] as num?)?.toInt() ?? 1,
          isMe: isMe,
          hasUnseen: row['has_unseen'] == true,
          hasCloseFriendStory: row['has_close_friend_story'] == true,
        );

        if (isMe) {
          myStory = item;
        } else {
          friendStories.add(item);
        }
      }

      if (mounted) {
        setState(() {
          _myActiveStory = myStory;
          _stories = friendStories;
        });
      }
    } catch (e) {
      debugPrint("Stories query warning: $e");
    }
  }

  Future<void> _fetchPosts({bool loadMore = false}) async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (loadMore) {
      if (_isLoadingMore || !_hasMorePosts) return;
      if (mounted) setState(() => _isLoadingMore = true);
    }

    final int generation = loadMore ? _fetchGeneration : ++_fetchGeneration;
    final DateTime? reqCursorCreatedAt = loadMore ? _cursorCreatedAt : null;
    final String? reqCursorId = loadMore ? _cursorId : null;

    try {
      final rawRes = await supabase.rpc(
        'get_feed_posts_page',
        params: {
          'p_cursor_created_at': reqCursorCreatedAt?.toUtc().toIso8601String(),
          'p_cursor_id': reqCursorId,
          'p_limit': _pageSize,
          'p_following_only': _followingOnly,
        },
      );

      if (generation != _fetchGeneration) return;

      final rawRows = (rawRes is List)
          ? rawRes.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[];

      DateTime? nextCursorCreatedAt = reqCursorCreatedAt;
      String? nextCursorId = reqCursorId;
      if (rawRows.isNotEmpty) {
        final lastRow = rawRows.last;
        nextCursorCreatedAt = DateTime.tryParse(
          lastRow['created_at']?.toString() ?? '',
        );
        nextCursorId = lastRow['id']?.toString();
      }
      final bool hasMore = rawRows.length >= _pageSize && nextCursorId != null;

      if (!loadMore) {
        _loadedPostIds.clear();
      }

      final List<FeedPostItem> pageItems = [];
      for (final p in rawRows) {
        final id = p['id']?.toString() ?? '';
        if (id.isEmpty || _loadedPostIds.contains(id)) continue;
        _loadedPostIds.add(id);
        pageItems.add(FeedPostItem.fromRpcMap(p));
      }

      final mixedPage = FeedAlgorithmService.instance.mixPosts(
        pageItems,
        currentUserId: currentUserId,
      );

      if (mounted && generation == _fetchGeneration) {
        setState(() {
          if (loadMore) {
            _posts = [..._posts, ...mixedPage];
          } else {
            _posts = mixedPage;
          }
          _cursorCreatedAt = nextCursorCreatedAt;
          _cursorId = nextCursorId;
          _hasMorePosts = hasMore;
          _isLoadingMore = false;
          _errorMsg = null;
        });
      }
    } catch (e) {
      debugPrint("Fetch posts error: $e");
      if (mounted && generation == _fetchGeneration) {
        setState(() {
          _isLoadingMore = false;
          if (!loadMore) {
            _errorMsg = e.toString();
          }
        });
      }
    }
  }

  Future<void> _loadMorePosts() => _fetchPosts(loadMore: true);

  void _openCreatePostModal() {
    final user = supabase.auth.currentUser;
    if (user == null) {
      _showNotice("Please log in to create a post.");
      return;
    }

    CreatePostScreen.open(context, onPostCreated: _fetchPosts);
  }

  void _openCreateStoryModal() {
    final user = supabase.auth.currentUser;
    if (user == null) {
      _showNotice("Please log in to create a story.");
      return;
    }

    CreateStoryScreen.open(context, onStoryCreated: _fetchFeedData);
  }

  void _showNotice(String msg) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _toggleFollowSuggestedUser(
    String targetUserId,
    String name,
  ) async {
    HapticFeedback.lightImpact();
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) {
      _showNotice("Please sign in to follow users.");
      return;
    }

    final status = await SocialGraphService.instance.toggleFollow(targetUserId);
    if (!mounted) return;
    setState(() {
      switch (status) {
        case FollowToggleStatus.following:
          _followedSuggestedIds.add(targetUserId);
          _requestedSuggestedIds.remove(targetUserId);
          _showNotice("Following $name");
          break;
        case FollowToggleStatus.requested:
          _followedSuggestedIds.remove(targetUserId);
          _requestedSuggestedIds.add(targetUserId);
          _showNotice("Follow request sent to $name");
          break;
        case FollowToggleStatus.unfollowed:
        case FollowToggleStatus.cancelled:
          _followedSuggestedIds.remove(targetUserId);
          _requestedSuggestedIds.remove(targetUserId);
          _showNotice("Unfollowed $name");
          break;
        case FollowToggleStatus.blocked:
          _showNotice("Cannot follow this account.");
          break;
        case FollowToggleStatus.restricted:
          RestrictionService.instance.showRestrictionToast(
            context,
            actionName: 'Following accounts',
          );
          break;
        case FollowToggleStatus.error:
          _showNotice("Could not update follow status.");
          break;
      }
    });
  }

  Widget _buildSuggestedCarousel() {
    if (_dismissSuggestedCarousel || _suggestedUsers.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : Colors.white.withValues(alpha: 0.95),
          width: 1.8,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
                const BoxShadow(
                  color: Colors.white,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: "Suggested for you" + "See all"
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Suggested for you",
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                    letterSpacing: -0.2,
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    DiscoverScreen.open(context);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? const Color(0xFF1E293B) : Colors.transparent,
                        width: 0.8,
                      ),
                    ),
                    child: const Text(
                      "See all",
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: ZevColors.secondaryBlue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Horizontal Carousel
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _suggestedUsers.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final user = _suggestedUsers[i];
                final id = user['id'] as String;
                final isFollowed = _followedSuggestedIds.contains(id);
                final isRequested = _requestedSuggestedIds.contains(id);
                final avatarUrl = user['avatar_url'] as String? ?? '';
                final name = user['name'] as String? ?? 'User';

                return Container(
                  width: 154,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.25)
                            : const Color(0xFF0F172A).withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      // Dismiss '✕' button
                      Positioned(
                        top: 8,
                        right: 8,
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            setState(() {
                              _suggestedUsers.removeAt(i);
                              if (_suggestedUsers.isEmpty) {
                                _dismissSuggestedCarousel = true;
                              }
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.transparent,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: ZevColors.textMuted,
                            ),
                          ),
                        ),
                      ),

                      // Card body
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Circular Avatar
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ProfileScreen.open(context, userId: id);
                              },
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isDark ? const Color(0xFF131927) : Colors.white,
                                  border: Border.all(
                                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                    width: 2.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: isDark
                                          ? Colors.black.withValues(alpha: 0.3)
                                          : const Color(0xFF0F172A).withValues(alpha: 0.08),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: avatarUrl.isNotEmpty
                                    ? ZevCachedImage.avatar(
                                        imageUrl: avatarUrl,
                                        size: 64,
                                      )
                                    : const Icon(
                                        Icons.person,
                                        size: 34,
                                        color: ZevColors.textMuted,
                                      ),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Display Name
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ProfileScreen.open(context, userId: id);
                              },
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),

                            // Subtitle
                            const Text(
                              "Suggested for you",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                color: ZevColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Blue Follow / Following Button
                            SizedBox(
                              width: double.infinity,
                              height: 32,
                              child: ElevatedButton(
                                onPressed: () =>
                                    _toggleFollowSuggestedUser(id, name),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: (isFollowed || isRequested)
                                      ? const Color(0xFFE2E8F0)
                                      : const Color(0xFF0095F6),
                                  foregroundColor: (isFollowed || isRequested)
                                      ? ZevColors.deepNavy
                                      : Colors.white,
                                  elevation: 0,
                                  padding: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: (isFollowed || isRequested)
                                        ? BorderSide.none
                                        : const BorderSide(
                                            color: Colors.white,
                                            width: 1.0,
                                          ),
                                  ),
                                ),
                                child: Text(
                                  isFollowed
                                      ? "Following"
                                      : isRequested
                                          ? "Requested"
                                          : "Follow",
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: (isFollowed || isRequested)
                                        ? ZevColors.deepNavy
                                        : Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestedReelsCarousel() {
    if (_dismissSuggestedReels || _suggestedReels.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : Colors.white.withValues(alpha: 0.95),
          width: 1.8,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
                const BoxShadow(
                  color: Colors.white,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: "Suggested reels" + three-dots icon
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Suggested reels",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                    letterSpacing: -0.2,
                  ),
                ),
                GestureDetector(
                  onTap: _showSuggestedReelsMenu,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Horizontal Carousel of vertical portrait reel cards
          SizedBox(
            height: 280,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _suggestedReels.length,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final reel = _suggestedReels[i];
                return _buildSuggestedReelCard(reel, i);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestedReelCard(ReelItem reel, int index) {
    final views = reel.viewsCount > 0 ? reel.viewsCount : 124;
    final thumb = (reel.thumbnailUrl != null && reel.thumbnailUrl!.isNotEmpty)
        ? reel.thumbnailUrl!
        : '';

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        if (widget.onOpenReels != null) {
          widget.onOpenReels!(reel.id);
        } else {
          ZevMainLayout.switchTab(3, targetReelId: reel.id);
        }
      },
      child: Container(
        width: 164,
        height: 280,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Thumbnail Image
            if (thumb.isNotEmpty)
              ZevCachedImage(
                imageUrl: thumb,
                fit: BoxFit.cover,
                placeholder: Container(
                  color: const Color(0xFF1E293B),
                  child: const Center(
                    child: Icon(Icons.movie_outlined, color: Colors.white24, size: 32),
                  ),
                ),
                errorWidget: Container(
                  color: const Color(0xFF1E293B),
                  child: const Center(
                    child: Icon(Icons.play_circle_fill_rounded, color: Colors.white30, size: 36),
                  ),
                ),
              )
            else
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0A0F1D), Color(0xFF1E293B)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: const Center(
                  child: Icon(Icons.play_circle_fill_rounded, color: Colors.white30, size: 36),
                ),
              ),

            // 2. Top Scrim Gradient
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 50,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.45),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // 3. Top-Right Views Badge (Instagram style)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      _formatNumberCount(views),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Bottom Scrim Gradient
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 125,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.45),
                      Colors.black.withValues(alpha: 0.88),
                    ],
                    stops: const [0.0, 0.4, 1.0],
                  ),
                ),
              ),
            ),

            // 5. Bottom Overlay: Creator info + Title
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Author avatar & username
                  Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        child: ClipOval(
                          child: reel.authorAvatar.isNotEmpty
                              ? ZevCachedImage.avatar(
                                  imageUrl: reel.authorAvatar,
                                  size: 22,
                                )
                              : Container(
                                  color: ZevColors.primaryBlue,
                                  child: Center(
                                    child: Text(
                                      reel.authorUsername.isNotEmpty
                                          ? reel.authorUsername[0].toUpperCase()
                                          : 'Z',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                reel.authorUsername.isNotEmpty
                                    ? reel.authorUsername
                                    : 'creator',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black,
                                      blurRadius: 3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (reel.isVerified) ...[
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.verified_rounded,
                                color: Color(0xFF00D4FF),
                                size: 12,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),

                  // Title / Caption
                  if (reel.title.isNotEmpty || reel.description.isNotEmpty)
                    Text(
                      reel.title.isNotEmpty ? reel.title : reel.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        shadows: [
                          Shadow(
                            color: Colors.black,
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveStreamsCarousel() {
    if (_activeLiveStreams.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : Colors.white.withValues(alpha: 0.95),
          width: 1.8,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
                const BoxShadow(
                  color: Colors.white,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF0055), Color(0xFFE11D48)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF0055).withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            "LIVE",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "Live Broadcasts",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    LiveRoomsScreen.open(context);
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? const Color(0xFF1E293B) : Colors.transparent,
                        width: 0.8,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "View all",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ZevColors.primaryBlue,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10,
                          color: ZevColors.primaryBlue,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 230,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _activeLiveStreams.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final stream = _activeLiveStreams[i];
                final hostId = stream['host_id']?.toString() ?? '';
                final hostProfile = _liveHostProfiles[hostId] ?? {};
                return _buildLiveStreamCard(stream, hostProfile);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStreamCard(
    Map<String, dynamic> stream,
    Map<String, dynamic> hostProfile,
  ) {
    final title = (stream['title']?.toString() ?? '').trim();
    final viewerCount = (stream['viewer_count'] as num?)?.toInt() ?? 0;
    final username = hostProfile['username']?.toString() ?? 'host';
    final avatarUrl = hostProfile['avatar_url']?.toString() ?? '';
    final isVerified = hostProfile['is_verified'] == true;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        LiveRoomScreen.open(
          context,
          stream: stream,
          hostProfile: hostProfile,
          isHost: false,
        );
      },
      child: Container(
        width: 154,
        height: 230,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.14),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (avatarUrl.isNotEmpty)
              ZevCachedImage(
                imageUrl: avatarUrl,
                fit: BoxFit.cover,
                placeholder: Container(
                  color: const Color(0xFF1E293B),
                ),
                errorWidget: Container(
                  color: const Color(0xFF1E293B),
                ),
              )
            else
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E1B4B)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.4),
                    Colors.black.withValues(alpha: 0.2),
                    Colors.black.withValues(alpha: 0.85),
                  ],
                  stops: const [0.0, 0.4, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF0055), Color(0xFFE11D48)],
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      "LIVE",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.visibility_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          _formatNumberCount(viewerCount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Center(
              child: Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF0055), Color(0xFF00D4FF), Color(0xFF7928CA)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF0055).withValues(alpha: 0.4),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black,
                  ),
                  padding: const EdgeInsets.all(1.5),
                  child: ClipOval(
                    child: avatarUrl.isNotEmpty
                        ? ZevCachedImage.avatar(
                            imageUrl: avatarUrl,
                            size: 54,
                          )
                        : const Icon(
                            Icons.person,
                            color: Colors.white70,
                            size: 32,
                          ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                      if (isVerified) ...[
                        const SizedBox(width: 3),
                        const Icon(
                          Icons.verified_rounded,
                          color: Color(0xFF00D4FF),
                          size: 12,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title.isNotEmpty ? title : "Interactive Live",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF00D4FF), Color(0xFF536DFE)],
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00D4FF).withValues(alpha: 0.3),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        "Watch Live",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSuggestedReelsMenu() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: Icon(
                  Icons.visibility_off_outlined,
                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                ),
                title: Text(
                  "Hide suggested reels",
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                  ),
                ),
                subtitle: Text(
                  "Don't show reels suggestions in your feed for now",
                  style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _dismissSuggestedReels = true);
                  _showNotice("Suggested reels hidden");
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.explore_outlined,
                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                ),
                title: Text(
                  "Explore all reels",
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                  ),
                ),
                subtitle: Text(
                  "Discover creators and trending short videos",
                  style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  if (widget.onOpenReels != null) {
                    widget.onOpenReels!(null);
                  } else {
                    ZevMainLayout.switchTab(3);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClayAppbarButton({
    required Widget child,
    required VoidCallback onTap,
    required String tooltip,
    bool isDark = false,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: 38,
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.3)
                  : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
            if (!isDark)
              const BoxShadow(
                color: Colors.white,
                blurRadius: 4,
                offset: Offset(0, -1),
              ),
          ],
        ),
        child: Center(child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth >= 720;
    final isWideDesktop = screenWidth >= 1080;

    final feedBody = RefreshIndicator(
      color: ZevColors.primaryBlue,
      onRefresh: () {
        ZevAdsService.instance.clearSlotCache();
        return _fetchFeedData();
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (!_isLoading &&
              !_isLoadingMore &&
              _hasMorePosts &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 600) {
            _loadMorePosts();
          }
          return false;
        },
        child: CustomScrollView(
          // ignore: deprecated_member_use
          cacheExtent: 1200.0,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
              // 1. Next-Gen Claymorphic Top Navigation Bar
              SliverAppBar(
                floating: true,
                pinned: false,
                snap: true,
                backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF1F5F9),
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                centerTitle: false,
                title: PopupMenuButton<bool>(
                  tooltip: 'Switch Feed Mode',
                  color: isDark ? const Color(0xFF131927) : Colors.white,
                  elevation: 10,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: isDark ? const Color(0xFF1E293B) : ZevColors.border),
                  ),
                  initialValue: _followingOnly,
                  onSelected: (followOnly) {
                    if (followOnly == _followingOnly) return;
                    HapticFeedback.selectionClick();
                    setState(() {
                      _followingOnly = followOnly;
                      _isLoading = true;
                      _posts = [];
                      _cursorCreatedAt = null;
                      _cursorId = null;
                      _hasMorePosts = true;
                      _loadedPostIds.clear();
                    });
                    _fetchPosts().whenComplete(() {
                      if (mounted) setState(() => _isLoading = false);
                    });
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem<bool>(
                      value: false,
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                            color: !_followingOnly
                                ? ZevColors.secondaryBlue
                                : (isDark ? const Color(0xFF64748B) : ZevColors.textMuted),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'For You',
                            style: TextStyle(
                              fontWeight: !_followingOnly
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                            ),
                          ),
                          if (!_followingOnly) ...[
                            const Spacer(),
                            const Icon(
                              Icons.check_rounded,
                              size: 17,
                              color: ZevColors.secondaryBlue,
                            ),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuItem<bool>(
                      value: true,
                      child: Row(
                        children: [
                          Icon(
                            Icons.people_alt_rounded,
                            size: 18,
                            color: _followingOnly
                                ? ZevColors.secondaryBlue
                                : (isDark ? const Color(0xFF64748B) : ZevColors.textMuted),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Following',
                            style: TextStyle(
                              fontWeight: _followingOnly
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                            ),
                          ),
                          if (_followingOnly) ...[
                            const Spacer(),
                            const Icon(
                              Icons.check_rounded,
                              size: 17,
                              color: ZevColors.secondaryBlue,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF131927) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withValues(alpha: 0.3)
                                  : const Color(0xFF0F172A).withValues(alpha: 0.05),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Image.asset(
                          'assets/icon/icon-192x192.png',
                          height: 24,
                          width: 24,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                            Icons.bolt_rounded,
                            color: ZevColors.primaryBlue,
                            size: 24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "ZEV",
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (_followingOnly) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF131927) : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: isDark ? const Color(0xFF1E293B) : ZevColors.border),
                          ),
                          child: const Text(
                            'Following',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: ZevColors.secondaryBlue,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 3),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                      ),
                    ],
                  ),
                ),
                actions: [
                  // Interactive ZEV Live Chat & Presence Rooms Pill
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      LiveRoomsScreen.open(context);
                    },
                    child: Container(
                      height: 36,
                      margin: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 10,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF131927) : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark
                                ? Colors.black.withValues(alpha: 0.3)
                                : const Color(0xFF0F172A).withValues(alpha: 0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                          if (!isDark)
                            const BoxShadow(
                              color: Colors.white,
                              blurRadius: 4,
                              offset: Offset(0, -1),
                            ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: ZevColors.errorRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Live',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Create Post (+) Button
                  _buildClayAppbarButton(
                    tooltip: "Create Post",
                    onTap: _openCreatePostModal,
                    isDark: isDark,
                    child: Icon(
                      Icons.add_rounded,
                      color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                      size: 24,
                    ),
                  ),

                  if (!isDesktop) ...[
                    // Heart / Activity Button with live synced numeric badge
                    ValueListenableBuilder<int>(
                      valueListenable:
                          BadgeCounterService.instance.unreadNotificationsCount,
                      builder: (context, count, _) {
                        final hasUnread = count > 0;
                        final badgeText = count > 99 ? '99+' : '$count';
                        return Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            _buildClayAppbarButton(
                              tooltip: "Notifications",
                              isDark: isDark,
                              onTap: () async {
                                HapticFeedback.lightImpact();
                                BadgeCounterService.instance
                                    .markNotificationsReadOptimistic();
                                if (widget.onOpenNotifications != null) {
                                  widget.onOpenNotifications!();
                                } else {
                                  await NotificationsScreen.open(context);
                                  BadgeCounterService.instance.refreshCounts();
                                }
                              },
                              child: Icon(
                                Icons.favorite_border_rounded,
                                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                                size: 21,
                              ),
                            ),
                            if (hasUnread)
                              Positioned(
                                top: 2,
                                right: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 16,
                                      minHeight: 16,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF3040),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isDark ? const Color(0xFF131927) : Colors.white,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        badgeText,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),

                    // Direct Messages (Paper Plane / Chat) with live unread badge
                    ValueListenableBuilder<int>(
                      valueListenable:
                          BadgeCounterService.instance.unreadMessagesCount,
                      builder: (context, count, _) {
                        final hasUnread = count > 0;
                        final badgeText = count > 99 ? '99+' : '$count';
                        return Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            _buildClayAppbarButton(
                              tooltip: "Messages",
                              isDark: isDark,
                              onTap: () async {
                                if (widget.onOpenMessages != null) {
                                  widget.onOpenMessages!();
                                } else {
                                  await ChatListScreen.open(context);
                                  BadgeCounterService.instance.refreshCounts();
                                }
                              },
                              child: Icon(
                                Icons.send_rounded,
                                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                                size: 19,
                              ),
                            ),
                            if (hasUnread)
                              Positioned(
                                top: 2,
                                right: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 16,
                                      minHeight: 16,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF3040),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isDark ? const Color(0xFF131927) : Colors.white,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        badgeText,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                  const SizedBox(width: 8),
                ],
              ),

              // 2. Stories Tray (Claymorphic Horizontal Carousel)
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isDesktop ? 630 : double.infinity,
                    ),
                    child: FeedStoriesTray(
                  myAvatarUrl: _myAvatarUrl,
                  myActiveStory: _myActiveStory,
                  stories: _stories,
                  onAddStory: _openCreateStoryModal,
                  onStoryTap: (story) async {
                    final allStories = <ActiveFriendStory>[
                      ?_myActiveStory,
                      ..._stories,
                    ];
                    final idx = allStories.indexWhere(
                      (s) => s.userId == story.userId,
                    );
                    await StoryViewerScreen.open(
                      context,
                      friendStory: story,
                      allFriendStories: allStories,
                      initialFriendIndex: idx < 0 ? 0 : idx,
                    );
                    if (mounted) {
                      _fetchStories();
                    }
                  },
                ),
              ),
            ),
          ),

              // 2.05 Background Upload Banner (Instagram-style for Posts and Reels)
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isDesktop ? 630 : double.infinity,
                    ),
                    child: _buildBackgroundUploadBanner(context, isDark),
                  ),
                ),
              ),

              // 2.1 Live Streams Shelf (Dynamically rendered only when live broadcasts exist)
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isDesktop ? 630 : double.infinity,
                    ),
                    child: _buildLiveStreamsCarousel(),
                  ),
                ),
              ),

              // 3. Posts Stream / Feed List
              if (_isLoading)
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, _) => const ZevFeedCardSkeleton(),
                    childCount: 3,
                  ),
                )
              else if (_errorMsg != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 48,
                            color: ZevColors.textMuted,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            "Couldn't load feed",
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _errorMsg!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 18),
                          ElevatedButton(
                            onPressed: _fetchFeedData,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ZevColors.primaryBlue,
                              foregroundColor: ZevColors.deepNavy,
                            ),
                            child: const Text("Retry"),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (_posts.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isDesktop ? 630 : double.infinity,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF131927) : Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: isDark ? const Color(0xFF1E293B) : Colors.white.withValues(alpha: 0.95),
                            width: 1.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withValues(alpha: 0.4)
                                  : const Color(0xFF0F172A).withValues(alpha: 0.06),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                            if (!isDark)
                              const BoxShadow(
                                color: Colors.white,
                                blurRadius: 10,
                                offset: Offset(0, -2),
                              ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF1F5F9),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  width: 2.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: isDark
                                        ? Colors.black.withValues(alpha: 0.3)
                                        : const Color(0xFF0F172A).withValues(alpha: 0.06),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.camera_alt_outlined,
                                size: 36,
                                color: ZevColors.primaryBlue,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              _followingOnly
                                  ? "No posts from Following yet"
                                  : "Welcome to your Feed",
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _followingOnly
                                  ? "Follow creators you like or switch back to For You to explore the community."
                                  : "When creators and friends share stories, photos, and thoughts, they will appear here.",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 22),
                            GestureDetector(
                              onTap: _followingOnly
                                  ? () {
                                      setState(() {
                                        _followingOnly = false;
                                        _isLoading = true;
                                        _posts = [];
                                        _cursorCreatedAt = null;
                                        _cursorId = null;
                                        _hasMorePosts = true;
                                        _loadedPostIds.clear();
                                      });
                                      _fetchPosts().whenComplete(() {
                                        if (mounted) {
                                          setState(() => _isLoading = false);
                                        }
                                      });
                                    }
                                  : _openCreatePostModal,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFF00D4FF), Color(0xFF536DFE)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    width: 1.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF00D4FF).withValues(alpha: 0.4),
                                      blurRadius: 14,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _followingOnly
                                          ? Icons.auto_awesome_rounded
                                          : Icons.add_rounded,
                                      size: 20,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _followingOnly
                                          ? "Switch to For You"
                                          : "Create First Post",
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final post = _posts[index];
                      final card = RepaintBoundary(
                        child: FeedPostCard(
                          key: ValueKey(post.id),
                          post: post,
                          onCommentsUpdated: _fetchPosts,
                          onPostUpdated: (updated) {
                            setState(() {
                              final idx = _posts.indexWhere((p) => p.id == updated.id);
                              if (idx != -1) _posts[idx] = updated;
                            });
                          },
                          onHideOrMute: () {
                            FeedAlgorithmService.instance.recordNegativeFeedback(
                              postId: post.id,
                              authorId: post.authorId,
                            );
                            setState(() {
                              _posts.removeWhere((p) => p.id == post.id);
                            });
                            _fetchPosts();
                          },
                          onPostDeleted: () {
                            setState(() {
                              _posts.removeWhere((p) => p.id == post.id);
                            });
                          },
                        ),
                      );

                      // Display a native in-stream ad card every 3 posts (posts 0, 1, 2 -> Ad below 2, etc.)
                      final showNativeAd = (index + 1) % 3 == 0;

                      // Render "Suggested for you" (users) carousel directly below post 0
                      // and "Suggested reels" directly below post 1 (or below post 0 if only 1 post exists)
                      Widget itemWidget = card;
                      if (index == 0 &&
                          _suggestedUsers.isNotEmpty &&
                          !_dismissSuggestedCarousel) {
                        itemWidget = Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            card,
                            _buildSuggestedCarousel(),
                            if (_posts.length == 1 &&
                                _suggestedReels.isNotEmpty &&
                                !_dismissSuggestedReels)
                              _buildSuggestedReelsCarousel(),
                            if (showNativeAd)
                              ZevNativeAdCard(
                                key: ValueKey('feed_ad_${post.id}'),
                                placement: 'feed',
                                slotKey: 'feed_${post.id}',
                              ),
                          ],
                        );
                      } else if (index == 1 &&
                          _suggestedReels.isNotEmpty &&
                          !_dismissSuggestedReels) {
                        itemWidget = Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            card,
                            _buildSuggestedReelsCarousel(),
                            if (showNativeAd)
                              ZevNativeAdCard(
                                key: ValueKey('feed_ad_${post.id}'),
                                placement: 'feed',
                                slotKey: 'feed_${post.id}',
                              ),
                          ],
                        );
                      } else if (showNativeAd) {
                        itemWidget = Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            card,
                            ZevNativeAdCard(
                              key: ValueKey('feed_ad_${post.id}'),
                              placement: 'feed',
                              slotKey: 'feed_${post.id}',
                            ),
                          ],
                        );
                      }

                      if (isDesktop) {
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 630),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: itemWidget,
                            ),
                          ),
                        );
                      }

                      return itemWidget;
                    },
                    childCount: _posts.length,
                    addAutomaticKeepAlives: true,
                    addRepaintBoundaries: true,
                  ),
                ),

              if (_isLoadingMore)
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isDesktop ? 630 : double.infinity,
                      ),
                      child: const ZevFeedCardSkeleton(),
                    ),
                  ),
                ),

              // Bottom Spacer to comfortably clear the floating navigation dock
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        ),
      );

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF1F5F9),
      body: SafeArea(
        child: isWideDesktop
            ? Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 630),
                      child: feedBody,
                    ),
                    const SizedBox(width: 32),
                    SizedBox(
                      width: 330,
                      child: FeedDesktopRightSidebar(
                        myAvatarUrl: _myAvatarUrl,
                        myUsername: _myUsername,
                        myFullName: _myFullName,
                        isMyVerified: _isMyVerified,
                        suggestedUsers: _suggestedUsers,
                      ),
                    ),
                  ],
                ),
              )
            : feedBody,
      ),
    );
  }

  Widget _buildBackgroundUploadBanner(BuildContext context, bool isDark) {
    return ValueListenableBuilder<FeedUploadTask?>(
      valueListenable: ZevBackgroundUploadService.instance.feedUploadNotifier,
      builder: (context, task, _) {
        if (task == null) return const SizedBox.shrink();

        final isReel = task.type == 'reel';
        String statusText;
        switch (task.status) {
          case UploadStatus.compressing:
            statusText = 'Optimizing media...';
            break;
          case UploadStatus.safetyCheck:
            statusText = 'Verifying content guidelines...';
            break;
          case UploadStatus.uploading:
            final pct = (task.progress * 100).toInt().clamp(0, 99);
            statusText = 'Uploading... $pct%';
            break;
          case UploadStatus.finalizing:
            statusText = 'Finishing up...';
            break;
          case UploadStatus.completed:
            statusText = 'Shared successfully!';
            break;
          case UploadStatus.failed:
            statusText = 'Upload failed. Tap to dismiss.';
            break;
          default:
            statusText = 'Preparing...';
        }

        Widget? thumbWidget;
        if (task.thumbnailFile != null && task.thumbnailFile!.existsSync()) {
          thumbWidget = Image.file(
            task.thumbnailFile!,
            width: 44,
            height: 44,
            fit: BoxFit.cover,
          );
        } else if (task.mediaFiles.isNotEmpty &&
            task.mediaFiles.first.existsSync() &&
            !task.mediaFiles.first.path.toLowerCase().endsWith('.mp4') &&
            !task.mediaFiles.first.path.toLowerCase().endsWith('.mov')) {
          thumbWidget = Image.file(
            task.mediaFiles.first,
            width: 44,
            height: 44,
            fit: BoxFit.cover,
          );
        } else {
          thumbWidget = Container(
            width: 44,
            height: 44,
            color: const Color(0xFF00D4FF).withValues(alpha: 0.15),
            child: Icon(
              isReel ? Icons.movie_creation_rounded : Icons.photo_rounded,
              color: const Color(0xFF00D4FF),
              size: 22,
            ),
          );
        }

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131927) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFE2E8F0),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: thumbWidget,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isReel ? 'Posting reel...' : 'Sharing post...',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? const Color(0xFFF8FAFC)
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: task.status == UploadStatus.failed
                                ? const Color(0xFFEF4444)
                                : (task.status == UploadStatus.completed
                                    ? const Color(0xFF10B981)
                                    : (isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B))),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (task.status == UploadStatus.completed)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF10B981),
                      size: 22,
                    )
                  else if (task.status == UploadStatus.failed)
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFFEF4444),
                        size: 20,
                      ),
                      onPressed: () {
                        ZevBackgroundUploadService.instance.feedUploadNotifier.value = null;
                      },
                    )
                  else
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Color(0xFF00D4FF),
                        ),
                      ),
                    ),
                ],
              ),
              if (task.status != UploadStatus.completed &&
                  task.status != UploadStatus.failed) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (task.progress > 0 && task.progress <= 1)
                        ? task.progress
                        : null,
                    minHeight: 4,
                    backgroundColor: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF00D4FF),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
