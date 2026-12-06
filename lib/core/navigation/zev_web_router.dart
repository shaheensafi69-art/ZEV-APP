import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/web_url_helper.dart';
import '../widgets/zev_web_shell.dart';
import '../../features/main_navigation/screens/zev_main_layout.dart';
import '../../features/feed/screens/post_detail_screen.dart';
import '../../features/feed/screens/create_post_screen.dart';

import '../../features/reels/screens/create_reel_screen.dart';

import '../../features/reels/screens/sound_detail_screen.dart';
import '../../features/reels/widgets/audio_picker_sheet.dart';
import '../../features/stories/screens/create_story_screen.dart';
import '../../features/profile/screens/profile_screen.dart';

import '../../features/profile/screens/edit_profile_screen.dart';
import '../../features/profile/screens/theme_settings_screen.dart';
import '../../features/profile/screens/notification_settings_screen.dart';
import '../../features/profile/screens/text_size_settings_screen.dart';
import '../../features/profile/screens/privacy_security_screen.dart';
import '../../features/profile/screens/two_factor_auth_screen.dart';

import '../../features/profile/screens/activity/activity_likes_screen.dart';
import '../../features/profile/screens/activity/activity_content_screen.dart';
import '../../features/profile/screens/activity/activity_comments_screen.dart';
import '../../features/profile/screens/activity/activity_archive_screen.dart';
import '../../features/profile/screens/activity/activity_deleted_screen.dart';
import '../../features/profile/screens/user_follows_screen.dart';
import '../../features/profile/screens/personal_stickers_screen.dart';
import '../../features/profile/screens/account_restriction_screen.dart';

import '../../features/profile/screens/zev_coins_screen.dart';
import '../../features/profile/screens/zev_payout_screen.dart';
import '../../features/profile/screens/data_saver_settings_screen.dart';
import '../../features/profile/screens/active_sessions_screen.dart';

import '../../features/chat/screens/saved_messages_screen.dart';
import '../../features/chat/screens/archived_chats_screen.dart';
import '../../features/communities/screens/communities_list_screen.dart';
import '../../features/communities/screens/community_detail_screen.dart';
import '../../features/communities/screens/create_community_screen.dart';
import '../../features/communities/screens/community_post_detail_screen.dart';
import '../../features/live/screens/live_rooms_screen.dart';
import '../../features/live/screens/live_room_screen.dart';

import '../../features/notifications/screens/follow_requests_screen.dart';

import '../../features/explore/screens/leaderboard_screen.dart';
import '../../features/discover/screens/hashtag_feed_screen.dart';
import '../../features/auth/screens/welcome_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';

/// Centralized Next-Gen Web & Deep-Link Router for ZEV Social Network.
/// Handles:
/// 1. Clean HTML5 Path Routing for Web without `#`
/// 2. Seamless Browser Refresh Persistence (F5 / Cmd+R keeps exact screen & state)
/// 3. Deep Linking & Direct URL resolution (/p/:id, /@:username, /messages?id=..., /communities/:id, etc.)
/// 4. Universal Web Shell integration guaranteeing that the sidebar is visible on EVERY page
class ZevWebRouter {
  ZevWebRouter._();

  // Route Path Constants
  static const String feed = '/';
  static const String explore = '/explore';
  static const String reels = '/reels';
  static const String profile = '/profile';
  static const String messages = '/messages';
  static const String notifications = '/notifications';
  static const String ads = '/ads';
  static const String creatorInsights = '/creator-insights';
  static const String drafts = '/drafts';
  static const String zevBlue = '/zev-blue';
  static const String settings = '/settings';
  static const String activity = '/activity';
  static const String security = '/security';
  static const String help = '/help';
  static const String coins = '/coins';
  static const String payout = '/payout';
  static const String communities = '/communities';
  static const String saved = '/saved';
  static const String live = '/live';
  static const String archived = '/archived-chats';
  static const String createPost = '/create-post';
  static const String createReel = '/create-reel';
  static const String createStory = '/create-story';
  static const String dataSaver = '/data-saver';
  static const String activeSessions = '/active-sessions';
  static const String leaderboard = '/leaderboard';
  static const String editProfile = '/edit-profile';
  static const String followRequests = '/follow-requests';
  static const String welcome = '/welcome';
  static const String login = '/login';
  static const String register = '/register';

  /// Resolves the initial route or any dynamically requested route
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    String raw = settings.name ?? '/';
    if (raw.isEmpty || raw == '/') {
      if (kIsWeb) {
        final browserPath = getBrowserPath();
        final browserSearch = getBrowserSearch();
        if (browserPath.isNotEmpty && browserPath != '/') {
          raw = '$browserPath$browserSearch';
        }
      }
    }

    Uri uri;
    try {
      uri = Uri.parse(raw);
    } catch (_) {
      uri = Uri(path: '/');
    }

    String path = uri.path.trim();
    if (path.isEmpty) path = '/';
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    final queryParams = uri.queryParameters;
    final segments = uri.pathSegments;

    // Public Auth screens (accessible without login)
    final lowerPath = path.toLowerCase();
    if (lowerPath == '/welcome') {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => const WelcomeScreen(),
      );
    }
    if (lowerPath == '/login') {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => const LoginScreen(),
      );
    }
    if (lowerPath == '/register') {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => const RegisterScreen(),
      );
    }

    // Check Supabase authentication
    final session = Supabase.instance.client.auth.currentSession;
    final bool isAuthenticated = session != null;

    if (!isAuthenticated) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => const WelcomeScreen(),
      );
    }

    // Resolve Screen based on path
    Widget screen = _resolveScreen(
      path: path,
      segments: segments,
      queryParams: queryParams,
    );

    return MaterialPageRoute(
      settings: settings,
      builder: (_) => screen,
    );
  }

  static Widget _resolveScreen({
    required String path,
    required List<String> segments,
    required Map<String, String> queryParams,
  }) {
    final lowerPath = path.toLowerCase();

    // 1. Home Feed
    if (lowerPath == '/' || lowerPath == '/feed' || lowerPath == '/home') {
      return const ZevMainLayout(initialIndex: 0);
    }

    // 2. Explore / Search
    if (lowerPath == '/explore' || lowerPath == '/search') {
      return const ZevMainLayout(initialIndex: 1);
    }

    // 3. Reels & Specific Reel (/reels or /reels/:id)
    if (lowerPath == '/reels' || lowerPath == '/reel') {
      return const ZevMainLayout(initialIndex: 3);
    }
    if (lowerPath.startsWith('/reels/') || lowerPath.startsWith('/reel/')) {
      final reelId = segments.length > 1 ? segments[1] : '';
      return ZevMainLayout(initialIndex: 3, initialReelId: reelId);
    }

    // 4. Current User Profile
    if (lowerPath == '/profile' || lowerPath == '/me') {
      return const ZevMainLayout(initialIndex: 4);
    }

    // 5. Visitor Profile by Username (/@username)
    if (lowerPath.startsWith('/@') && lowerPath.length > 2) {
      final username = path.substring(2);
      return ZevWebShell(
        activeIndex: 4,
        child: ProfileScreen(username: username),
      );
    }

    // 6. Visitor Profile by User ID (/profile/:id or /u/:id or /user/:id)
    if ((lowerPath.startsWith('/profile/') ||
            lowerPath.startsWith('/u/') ||
            lowerPath.startsWith('/user/')) &&
        segments.length > 1) {
      final uid = segments[1];
      return ZevWebShell(
        activeIndex: 4,
        child: ProfileScreen(userId: uid),
      );
    }

    // 7. Messages / Chat
    if (lowerPath == '/messages' || lowerPath == '/chat' || lowerPath == '/direct') {
      final convId = queryParams['id'] ?? queryParams['conv'] ?? queryParams['user'];
      return ZevMainLayout(
        initialIndex: 5,
        initialConversationId: convId,
      );
    }
    if ((lowerPath.startsWith('/messages/') || lowerPath.startsWith('/chat/')) &&
        segments.length > 1) {
      final convId = segments[1];
      return ZevMainLayout(
        initialIndex: 5,
        initialConversationId: convId,
      );
    }

    // 8. Notifications
    if (lowerPath == '/notifications' || lowerPath == '/activity-feed') {
      return const ZevMainLayout(initialIndex: 6);
    }

    // 9. Advertise / Ads Manager
    if (lowerPath == '/ads' || lowerPath == '/advertise' || lowerPath == '/ads-manager') {
      return const ZevMainLayout(initialIndex: 7);
    }

    // 10. Creator Insights
    if (lowerPath == '/creator-insights' || lowerPath == '/insights' || lowerPath == '/analytics') {
      return const ZevMainLayout(initialIndex: 8);
    }

    // 11. Drafts & Scheduled
    if (lowerPath == '/drafts' || lowerPath == '/scheduled') {
      return const ZevMainLayout(initialIndex: 9);
    }

    // 12. ZEV Blue Verification
    if (lowerPath == '/zev-blue' || lowerPath == '/blue' || lowerPath == '/verify') {
      return const ZevMainLayout(initialIndex: 10);
    }

    // 13. Settings & Privacy
    if (lowerPath == '/settings' || lowerPath == '/profile-settings' || lowerPath == '/privacy') {
      return const ZevMainLayout(initialIndex: 11);
    }

    // 14. Your Activity
    if (lowerPath == '/activity' || lowerPath == '/your-activity' || lowerPath == '/history') {
      return const ZevMainLayout(initialIndex: 12);
    }

    // 15. Security & 2FA
    if (lowerPath == '/security' || lowerPath == '/2fa' || lowerPath == '/mfa') {
      return const ZevMainLayout(initialIndex: 13);
    }

    // 16. Help & Support
    if (lowerPath == '/help' || lowerPath == '/support') {
      return const ZevMainLayout(initialIndex: 14);
    }

    // 17. Single Post Detail (/p/:id or /post/:id)
    if ((lowerPath.startsWith('/p/') || lowerPath.startsWith('/post/')) &&
        segments.length > 1) {
      final postId = segments[1];
      return ZevWebShell(
        activeIndex: 0,
        child: PostDetailScreen(postId: postId),
      );
    }

    // 18. Saved Messages / Cloud
    if (lowerPath == '/saved' || lowerPath == '/saved-messages' || lowerPath == '/cloud') {
      return const ZevWebShell(
        activeIndex: 17,
        child: SavedMessagesScreen(),
      );
    }

    // 19. ZEV Coins & Wallet
    if (lowerPath == '/coins' || lowerPath == '/wallet' || lowerPath == '/buy-coins') {
      return const ZevWebShell(
        activeIndex: 15,
        child: ZevCoinsScreen(),
      );
    }

    // 20. Creator Payout / Cashout
    if (lowerPath == '/payout' || lowerPath == '/cashout') {
      return const ZevWebShell(
        activeIndex: 15,
        child: ZevPayoutScreen(),
      );
    }

    // 21. Communities / Groups List
    if (lowerPath == '/communities' || lowerPath == '/groups') {
      return const ZevWebShell(
        activeIndex: 16,
        child: CommunitiesListScreen(),
      );
    }

    // 22. Create Community
    if (lowerPath == '/communities/create' || lowerPath == '/create-community') {
      return const ZevWebShell(
        activeIndex: 16,
        child: CreateCommunityScreen(),
      );
    }

    // 23. Community Detail (/communities/:id or /community/:id)
    if ((lowerPath.startsWith('/communities/') || lowerPath.startsWith('/community/')) &&
        segments.length > 1) {
      final communityId = segments[1];
      return ZevWebShell(
        activeIndex: 16,
        child: CommunityDetailScreen(communityId: communityId),
      );
    }

    // 24. Community Post Detail (/community-post/:id)
    if (lowerPath.startsWith('/community-post/') && segments.length > 1) {
      final postId = segments[1];
      return ZevWebShell(
        activeIndex: 16,
        child: CommunityPostDetailScreen(postId: postId),
      );
    }

    // 25. Live Rooms List
    if (lowerPath == '/live' || lowerPath == '/live-rooms') {
      return const ZevWebShell(
        activeIndex: 18,
        child: LiveRoomsScreen(),
      );
    }

    // 26. Live Room Detail (/live/:id)
    if (lowerPath.startsWith('/live/') && segments.length > 1) {
      final channelId = segments[1];
      return ZevWebShell(
        activeIndex: 18,
        child: LiveRoomScreen(
          stream: {'id': channelId, 'channel_name': channelId},
          hostProfile: const {},
          isHost: false,
        ),
      );
    }

    // 27. Archived Chats
    if (lowerPath == '/archived' || lowerPath == '/archived-chats') {
      return const ZevWebShell(
        activeIndex: 5,
        child: ArchivedChatsScreen(),
      );
    }

    // 28. Create Post / Reel / Story
    if (lowerPath == '/create-post') {
      return const ZevWebShell(
        activeIndex: 0,
        child: CreatePostScreen(),
      );
    }
    if (lowerPath == '/create-reel') {
      return const ZevWebShell(
        activeIndex: 3,
        isReels: true,
        child: CreateReelScreen(),
      );
    }
    if (lowerPath == '/create-story') {
      return const ZevWebShell(
        activeIndex: 0,
        child: CreateStoryScreen(),
      );
    }

    // 29. Data Saver & Sessions
    if (lowerPath == '/data-saver' || lowerPath == '/settings/data-saver') {
      return const ZevWebShell(
        activeIndex: 11,
        child: DataSaverSettingsScreen(),
      );
    }
    if (lowerPath == '/active-sessions' ||
        lowerPath == '/sessions' ||
        lowerPath == '/settings/sessions') {
      return const ZevWebShell(
        activeIndex: 13,
        child: ActiveSessionsScreen(),
      );
    }

    // 30. Leaderboard
    if (lowerPath == '/leaderboard') {
      return const ZevWebShell(
        activeIndex: 1,
        child: LeaderboardScreen(),
      );
    }

    // 31. Hashtag Feed (/hashtag/:tag or /tag/:tag)
    if ((lowerPath.startsWith('/hashtag/') || lowerPath.startsWith('/tag/')) &&
        segments.length > 1) {
      final tag = segments[1];
      return ZevWebShell(
        activeIndex: 1,
        child: HashtagFeedScreen(tag: tag),
      );
    }

    // 32. Sound Detail (/sound/:id or /audio/:id)
    if ((lowerPath.startsWith('/sound/') || lowerPath.startsWith('/audio/')) &&
        segments.length > 1) {
      final soundId = segments[1];
      return ZevWebShell(
        activeIndex: 3,
        isReels: true,
        child: SoundDetailScreen(
          sound: AudioTrackItem(
            id: soundId,
            title: 'Audio Track',
            artist: 'ZEV Creator',
            duration: '0:30',
            coverUrl: '',
            audioUrl: '',
            category: 'Music',
          ),
        ),
      );
    }

    // 33. Edit Profile
    if (lowerPath == '/edit-profile') {
      return const ZevWebShell(
        activeIndex: 4,
        child: EditProfileScreen(initialProfile: {}),
      );
    }

    // 34. Settings Sub-pages
    if (lowerPath == '/settings/theme') {
      return const ZevWebShell(
        activeIndex: 11,
        child: ThemeSettingsScreen(),
      );
    }
    if (lowerPath == '/settings/notifications') {
      return const ZevWebShell(
        activeIndex: 11,
        child: NotificationSettingsScreen(),
      );
    }
    if (lowerPath == '/settings/text-size') {
      return const ZevWebShell(
        activeIndex: 11,
        child: TextSizeSettingsScreen(),
      );
    }
    if (lowerPath == '/settings/privacy') {
      return const ZevWebShell(
        activeIndex: 11,
        child: PrivacySecurityScreen(profile: {}),
      );
    }
    if (lowerPath == '/settings/2fa') {
      return const ZevWebShell(
        activeIndex: 13,
        child: TwoFactorAuthScreen(),
      );
    }

    // 35. Activity Sub-pages
    if (lowerPath == '/activity/likes') {
      return const ZevWebShell(
        activeIndex: 12,
        child: ActivityLikesScreen(),
      );
    }
    if (lowerPath == '/activity/content') {
      return const ZevWebShell(
        activeIndex: 12,
        child: ActivityContentScreen(),
      );
    }
    if (lowerPath == '/activity/comments') {
      return const ZevWebShell(
        activeIndex: 12,
        child: ActivityCommentsScreen(),
      );
    }
    if (lowerPath == '/activity/archive') {
      return const ZevWebShell(
        activeIndex: 12,
        child: ActivityArchiveScreen(),
      );
    }
    if (lowerPath == '/activity/deleted') {
      return const ZevWebShell(
        activeIndex: 12,
        child: ActivityDeletedScreen(),
      );
    }

    // 36. User Follows (/follows/:id)
    if (lowerPath.startsWith('/follows/') && segments.length > 1) {
      final uid = segments[1];
      final tabStr = queryParams['tab'];
      final initialTab = int.tryParse(tabStr ?? '0') ?? 0;
      return ZevWebShell(
        activeIndex: 4,
        child: UserFollowsScreen(
          userId: uid,
          username: '',
          initialTabIndex: initialTab,
        ),
      );
    }

    // 37. Follow Requests
    if (lowerPath == '/follow-requests') {
      return const ZevWebShell(
        activeIndex: 6,
        child: FollowRequestsScreen(),
      );
    }

    // 38. Personal Stickers Studio
    if (lowerPath == '/stickers' || lowerPath == '/personal-stickers') {
      return const ZevWebShell(
        activeIndex: 4,
        child: PersonalStickersScreen(),
      );
    }

    // 39. Account Standing / Restriction
    if (lowerPath == '/account-standing' || lowerPath == '/restriction') {
      return const ZevWebShell(
        activeIndex: 11,
        child: AccountRestrictionScreen(),
      );
    }

    // Fallback default: Home Feed
    return const ZevMainLayout(initialIndex: 0);
  }

  /// Global Tab Navigation Helper for Sidebar and in-app triggers
  static void navigateToTab(BuildContext context, int index) {
    String targetUrl = '/';
    Widget? targetScreen;

    switch (index) {
      case 0:
        targetUrl = '/';
        break;
      case 1:
        targetUrl = '/explore';
        break;
      case 3:
        targetUrl = '/reels';
        break;
      case 4:
        targetUrl = '/profile';
        break;
      case 5:
        targetUrl = '/messages';
        break;
      case 6:
        targetUrl = '/notifications';
        break;
      case 7:
        targetUrl = '/ads';
        break;
      case 8:
        targetUrl = '/creator-insights';
        break;
      case 9:
        targetUrl = '/drafts';
        break;
      case 10:
        targetUrl = '/zev-blue';
        break;
      case 11:
        targetUrl = '/settings';
        break;
      case 12:
        targetUrl = '/activity';
        break;
      case 13:
        targetUrl = '/security';
        break;
      case 14:
        targetUrl = '/help';
        break;
      case 15:
        targetUrl = '/coins';
        targetScreen = const ZevWebShell(activeIndex: 15, child: ZevCoinsScreen());
        break;
      case 16:
        targetUrl = '/communities';
        targetScreen = const ZevWebShell(activeIndex: 16, child: CommunitiesListScreen());
        break;
      case 17:
        targetUrl = '/saved';
        targetScreen = const ZevWebShell(activeIndex: 17, child: SavedMessagesScreen());
        break;
      case 18:
        targetUrl = '/live';
        targetScreen = const ZevWebShell(activeIndex: 18, child: LiveRoomsScreen());
        break;
    }

    if (kIsWeb) {
      setBrowserUrl(targetUrl);
    }

    if (index <= 14) {
      // If already inside main layout, switch tab directly
      final isInsideMain = context.findAncestorStateOfType<State<ZevMainLayout>>() != null;
      if (isInsideMain) {
        ZevMainLayout.switchTab(index);
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          settings: RouteSettings(name: targetUrl),
          builder: (_) => ZevMainLayout(initialIndex: index),
        ),
        (route) => false,
      );
    } else if (targetScreen != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          settings: RouteSettings(name: targetUrl),
          builder: (_) => targetScreen!,
        ),
      );
    }
  }
}
