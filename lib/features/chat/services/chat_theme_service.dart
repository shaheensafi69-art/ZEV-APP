import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_theme_model.dart';
import 'chat_wallpaper_service.dart';

/// Service managing custom chat themes per conversation.
/// Stores chosen theme locally, synchronizes with Supabase,
/// and pairs with the matching high-resolution wallpaper.
class ChatThemeService {
  ChatThemeService._();
  static final ChatThemeService instance = ChatThemeService._();

  static const String _prefPrefix = 'zev_chat_theme_';

  SupabaseClient get _supabase => Supabase.instance.client;

  /// Cache of active theme IDs per conversationId
  final ValueNotifier<Map<String, String?>> themesNotifier =
      ValueNotifier<Map<String, String?>>({});

  /// Returns the current ChatThemeModel for a conversation
  ChatThemeModel getTheme(String conversationId, {String? peerId}) {
    String? themeId;
    if (conversationId.isNotEmpty) {
      themeId = themesNotifier.value[conversationId];
    }
    if (themeId == null && peerId != null && peerId.isNotEmpty) {
      themeId = themesNotifier.value['direct_$peerId'] ??
          themesNotifier.value[peerId];
    }
    return ChatThemeModel.getById(themeId);
  }

  /// Loads the theme for a conversation from local cache and Supabase
  Future<ChatThemeModel> loadTheme(String conversationId, {String? peerId}) async {
    final effectiveKey = conversationId.isNotEmpty
        ? conversationId
        : (peerId != null && peerId.isNotEmpty ? 'direct_$peerId' : '');
    if (effectiveKey.isEmpty) return ChatThemeModel.defaultTheme;

    // 1. Check local storage
    try {
      final prefs = await SharedPreferences.getInstance();
      var localThemeId = prefs.getString('$_prefPrefix$effectiveKey');
      if (localThemeId == null && peerId != null && peerId.isNotEmpty) {
        localThemeId = prefs.getString('$_prefPrefix' 'direct_$peerId');
      }
      if (localThemeId != null && localThemeId.isNotEmpty) {
        _setLocalCache(effectiveKey, localThemeId);
        if (peerId != null && peerId.isNotEmpty) {
          _setLocalCache('direct_$peerId', localThemeId);
        }
      }
    } catch (_) {}

    // 2. Fetch remote from Supabase (if valid conversationId)
    if (conversationId.isNotEmpty && !conversationId.startsWith('direct_')) {
      try {
        final res = await _supabase
            .from('conversations')
            .select('chat_theme_id')
            .eq('id', conversationId)
            .maybeSingle();

        if (res != null && res['chat_theme_id'] != null) {
          final remoteThemeId = res['chat_theme_id'].toString().trim();
          if (remoteThemeId.isNotEmpty) {
            await _saveLocally(conversationId, remoteThemeId);
            _setLocalCache(conversationId, remoteThemeId);
            if (peerId != null && peerId.isNotEmpty) {
              await _saveLocally('direct_$peerId', remoteThemeId);
              _setLocalCache('direct_$peerId', remoteThemeId);
            }
            return ChatThemeModel.getById(remoteThemeId);
          }
        }
      } catch (_) {
        // Table column may not exist yet or offline; fallback to local cache
      }
    }

    final currentId = themesNotifier.value[effectiveKey] ??
        (peerId != null ? themesNotifier.value['direct_$peerId'] : null);
    return ChatThemeModel.getById(currentId);
  }

  /// Sets theme for conversation, updates local cache, broadcasts real-time,
  /// and optionally sets the matching wallpaper (defaults to false so wallpaper is decoupled).
  Future<void> setTheme({
    required String conversationId,
    String? peerId,
    required String themeId,
    bool syncMatchingWallpaper = false,
  }) async {
    final effectiveKey = conversationId.isNotEmpty
        ? conversationId
        : (peerId != null && peerId.isNotEmpty ? 'direct_$peerId' : '');
    if (effectiveKey.isEmpty) return;

    final theme = ChatThemeModel.getById(themeId);

    // 1. Update in-memory & SharedPreferences
    _setLocalCache(effectiveKey, themeId);
    await _saveLocally(effectiveKey, themeId);
    if (peerId != null && peerId.isNotEmpty) {
      _setLocalCache('direct_$peerId', themeId);
      await _saveLocally('direct_$peerId', themeId);
    }

    // 2. Update matching wallpaper ONLY if explicitly requested
    if (syncMatchingWallpaper && theme.wallpaperPath.isNotEmpty) {
      await ChatWallpaperService.instance.setWallpaper(
        conversationId: effectiveKey,
        peerId: peerId,
        wallpaperUrl: theme.wallpaperPath,
      );
    }

    // 3. Sync to Supabase
    if (conversationId.isNotEmpty && !conversationId.startsWith('direct_')) {
      try {
        await _supabase.from('conversations').update({
          'chat_theme_id': themeId,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', conversationId);
      } catch (e) {
        debugPrint('[ChatThemeService] Supabase sync notice: $e');
      }
    }

    // 4. Real-time broadcast to peer
    try {
      final channelId = conversationId.isNotEmpty ? conversationId : 'direct_$peerId';
      final channel = _supabase.channel('conv_theme_$channelId');
      await channel.sendBroadcastMessage(
        event: 'theme_changed',
        payload: {
          'conversation_id': channelId,
          'theme_id': themeId,
        },
      );
    } catch (_) {}
  }

  /// Subscribes to real-time theme updates for this conversation
  RealtimeChannel subscribeToUpdates(
    String conversationId,
    void Function(String? newThemeId) onUpdated,
  ) {
    final channel = _supabase.channel('conv_theme_$conversationId');
    channel.onBroadcast(
      event: 'theme_changed',
      callback: (payload) {
        final cid = payload['conversation_id']?.toString() ?? '';
        if (cid == conversationId || cid.isEmpty) {
          final tid = payload['theme_id']?.toString();
          _setLocalCache(conversationId, tid);
          _saveLocally(conversationId, tid);
          onUpdated(tid);
        }
      },
    ).subscribe();

    return channel;
  }

  void _setLocalCache(String conversationId, String? themeId) {
    final copy = Map<String, String?>.from(themesNotifier.value);
    copy[conversationId] = themeId;
    themesNotifier.value = copy;
  }

  Future<void> _saveLocally(String conversationId, String? themeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefPrefix$conversationId';
      if (themeId == null || themeId.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, themeId);
      }
    } catch (_) {}
  }
}
