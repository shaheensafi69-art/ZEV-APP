import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/web_url_helper.dart';
import '../../features/chat/screens/archived_chats_screen.dart';
import '../../features/chat/screens/saved_messages_screen.dart';
import '../../features/profile/screens/text_size_settings_screen.dart';
import '../../features/profile/screens/data_saver_settings_screen.dart';
import '../../features/profile/screens/active_sessions_screen.dart';
import '../../features/profile/screens/theme_settings_screen.dart';
import '../../features/profile/screens/zev_coins_screen.dart';
import '../../features/profile/screens/zev_payout_screen.dart';
import '../../features/communities/screens/communities_list_screen.dart';
import '../../features/live/screens/live_rooms_screen.dart';
import '../../features/explore/screens/leaderboard_screen.dart';
import '../../features/feed/screens/post_detail_screen.dart';

/// Structured information parsed from a web URL or deep link.
class ZevRouteInfo {
  final int tabIndex;
  final String path;
  final Widget Function(BuildContext)? subScreenBuilder;
  final String? conversationId;
  final String? targetUsername;
  final String? reelId;
  final String? postId;

  const ZevRouteInfo({
    required this.tabIndex,
    required this.path,
    this.subScreenBuilder,
    this.conversationId,
    this.targetUsername,
    this.reelId,
    this.postId,
  });

  bool get hasSubScreen => subScreenBuilder != null;
}

/// Central URL router for ZEV Web and Deep Linking.
/// Maps URL paths to tabs and sub-screens, ensuring that every page is
/// deep-linkable and browser refresh retains the exact user context.
class ZevWebRouter {
  ZevWebRouter._();

  /// Parse any incoming URL, path, or deep link into [ZevRouteInfo].
  static ZevRouteInfo parseUrl(String fullUrlOrPath) {
    Uri uri;
    try {
      uri = Uri.parse(fullUrlOrPath);
    } catch (_) {
      uri = Uri.parse('/');
    }

    String path = uri.path.trim();
    if (path.isEmpty) path = '/';
    if (!path.startsWith('/')) path = '/$path';

    // Normalize multiple slashes and trailing slashes (except root)
    path = path.replaceAll(RegExp(r'/+'), '/');
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    final query = uri.queryParameters;
    final lower = path.toLowerCase();

    // 1. Root / Home / Feed
    if (path == '/' || lower == '/home' || lower == '/feed') {
      return const ZevRouteInfo(tabIndex: 0, path: '/');
    }

    // 2. Post / Detail (/p/123 or /post/123)
    if (lower.startsWith('/p/') || lower.startsWith('/post/')) {
      final segments = path.split('/').where((s) => s.isNotEmpty).toList();
      final postId = segments.length >= 2 ? segments[1] : '';
      if (postId.isNotEmpty) {
        return ZevRouteInfo(
          tabIndex: 0,
          path: '/p/$postId',
          postId: postId,
          subScreenBuilder: (_) => PostDetailScreen(postId: postId),
        );
      }
    }

    // 3. Coins / Wallet
    if (lower == '/coins' || lower == '/wallet') {
      return ZevRouteInfo(
        tabIndex: 0,
        path: '/coins',
        subScreenBuilder: (_) => const ZevCoinsScreen(),
      );
    }

    // 4. Communities
    if (lower == '/communities') {
      return ZevRouteInfo(
        tabIndex: 0,
        path: '/communities',
        subScreenBuilder: (_) => const CommunitiesListScreen(),
      );
    }

    // 5. Explore / Search
    if (lower == '/explore' || lower == '/search') {
      return const ZevRouteInfo(tabIndex: 1, path: '/explore');
    }

    // 6. Live Rooms
    if (lower == '/live') {
      return ZevRouteInfo(
        tabIndex: 1,
        path: '/live',
        subScreenBuilder: (_) => const LiveRoomsScreen(),
      );
    }

    // 7. Leaderboard
    if (lower == '/leaderboard') {
      return ZevRouteInfo(
        tabIndex: 1,
        path: '/leaderboard',
        subScreenBuilder: (_) => const LeaderboardScreen(),
      );
    }

    // 8. Reels
    if (lower == '/reels') {
      final reelId = query['id'] ?? query['reel_id'];
      return ZevRouteInfo(
        tabIndex: 3,
        path: reelId != null && reelId.isNotEmpty ? '/reels?id=$reelId' : '/reels',
        reelId: reelId,
      );
    }

    // 9. Profile by Username (/@username or /u/username)
    if (path.startsWith('/@') && path.length > 2) {
      final username = path.substring(2);
      return ZevRouteInfo(
        tabIndex: 4,
        path: '/@$username',
        targetUsername: username,
      );
    }
    if (lower.startsWith('/u/') && path.length > 3) {
      final username = path.substring(3);
      return ZevRouteInfo(
        tabIndex: 4,
        path: '/@$username',
        targetUsername: username,
      );
    }
    if (lower == '/profile') {
      return const ZevRouteInfo(tabIndex: 4, path: '/profile');
    }

    // 10. Messages / Chat
    if (lower.startsWith('/messages') ||
        lower.startsWith('/chat') ||
        lower.startsWith('/direct')) {
      // Sub-routes under messages
      if (lower.endsWith('/archived')) {
        return ZevRouteInfo(
          tabIndex: 5,
          path: '/messages/archived',
          subScreenBuilder: (_) => const ArchivedChatsScreen(),
        );
      }
      if (lower.endsWith('/saved')) {
        return ZevRouteInfo(
          tabIndex: 5,
          path: '/messages/saved',
          subScreenBuilder: (_) => const SavedMessagesScreen(),
        );
      }

      final convId = query['id'] ?? query['conv'] ?? query['conversation_id'];
      return ZevRouteInfo(
        tabIndex: 5,
        path: convId != null ? '/messages?id=$convId' : '/messages',
        conversationId: convId,
      );
    }

    // 11. Notifications
    if (lower == '/notifications') {
      return const ZevRouteInfo(tabIndex: 6, path: '/notifications');
    }

    // 12. Ads Manager
    if (lower == '/ads' || lower == '/advertise') {
      return const ZevRouteInfo(tabIndex: 7, path: '/ads');
    }

    // 13. Creator Insights
    if (lower == '/creator-insights' || lower == '/insights') {
      return const ZevRouteInfo(tabIndex: 8, path: '/creator-insights');
    }

    // 14. Drafts & Scheduled
    if (lower == '/drafts' || lower == '/scheduled') {
      return const ZevRouteInfo(tabIndex: 9, path: '/drafts');
    }

    // 15. ZEV Blue
    if (lower == '/zev-blue' || lower == '/blue' || lower == '/verification') {
      return const ZevRouteInfo(tabIndex: 10, path: '/zev-blue');
    }

    // 16. Settings & Sub-Settings
    if (lower.startsWith('/settings')) {
      if (lower == '/settings/text-size') {
        return ZevRouteInfo(
          tabIndex: 11,
          path: '/settings/text-size',
          subScreenBuilder: (_) => const TextSizeSettingsScreen(),
        );
      }
      if (lower == '/settings/data-saver') {
        return ZevRouteInfo(
          tabIndex: 11,
          path: '/settings/data-saver',
          subScreenBuilder: (_) => const DataSaverSettingsScreen(),
        );
      }
      if (lower == '/settings/sessions' || lower == '/settings/devices') {
        return ZevRouteInfo(
          tabIndex: 11,
          path: '/settings/sessions',
          subScreenBuilder: (_) => const ActiveSessionsScreen(),
        );
      }
      if (lower == '/settings/theme') {
        return ZevRouteInfo(
          tabIndex: 11,
          path: '/settings/theme',
          subScreenBuilder: (_) => const ThemeSettingsScreen(),
        );
      }
      if (lower == '/settings/payout') {
        return ZevRouteInfo(
          tabIndex: 11,
          path: '/settings/payout',
          subScreenBuilder: (_) => const ZevPayoutScreen(),
        );
      }
      return const ZevRouteInfo(tabIndex: 11, path: '/settings');
    }

    // 17. User Activity
    if (lower == '/activity' || lower == '/user-activity') {
      return const ZevRouteInfo(tabIndex: 12, path: '/user-activity');
    }

    // 18. Security & MFA
    if (lower == '/security' || lower == '/2fa' || lower == '/mfa') {
      return const ZevRouteInfo(tabIndex: 13, path: '/security');
    }

    // 19. Help & Support
    if (lower == '/help' || lower == '/support') {
      return const ZevRouteInfo(tabIndex: 14, path: '/help');
    }

    // Default Fallback: Home
    return const ZevRouteInfo(tabIndex: 0, path: '/');
  }

  /// Get the standard canonical URL for a main tab index.
  static String getUrlForTab(int tabIndex, {String? username, String? myUsername}) {
    final effectiveUsername = username ?? myUsername;
    switch (tabIndex) {
      case 0:
        return '/';
      case 1:
        return '/explore';
      case 3:
        return '/reels';
      case 4:
        return (effectiveUsername != null && effectiveUsername.isNotEmpty)
            ? '/@$effectiveUsername'
            : '/profile';
      case 5:
        return '/messages';
      case 6:
        return '/notifications';
      case 7:
        return '/ads';
      case 8:
        return '/creator-insights';
      case 9:
        return '/drafts';
      case 10:
        return '/zev-blue';
      case 11:
        return '/settings';
      case 12:
        return '/user-activity';
      case 13:
        return '/security';
      case 14:
        return '/help';
      default:
        return '/';
    }
  }

  /// Update browser URL without reloading on web.
  static void syncBrowserUrl(String url) {
    if (kIsWeb) {
      setBrowserUrl(url);
    }
  }
}
