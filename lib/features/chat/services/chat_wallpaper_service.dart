import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/cloudflare_storage_service.dart';

/// Service managing chat wallpapers per conversation.
/// Synchronizes the selected wallpaper across both participants via Supabase.
class ChatWallpaperService {
  ChatWallpaperService._();
  static final ChatWallpaperService instance = ChatWallpaperService._();

  static const String _prefPrefix = 'zev_chat_wallpaper_';

  SupabaseClient get _supabase => Supabase.instance.client;

  /// Cache of active wallpaper per conversationId
  final ValueNotifier<Map<String, String?>> wallpapersNotifier =
      ValueNotifier<Map<String, String?>>({});

  /// 21 built-in high-resolution wallpapers
  static final List<String> builtinWallpapers = List.generate(
    21,
    (index) => 'assets/wallpepar/wallpaper_${index + 1}.jpg',
  );

  /// Returns the current wallpaper for a given conversation (or null for default)
  String? getWallpaper(String conversationId, {String? peerId}) {
    String? wp;
    if (conversationId.isNotEmpty) {
      wp = wallpapersNotifier.value[conversationId];
    }
    if (wp == null && peerId != null && peerId.isNotEmpty) {
      wp = wallpapersNotifier.value['direct_$peerId'] ??
          wallpapersNotifier.value[peerId];
    }
    return wp;
  }

  /// Loads the saved wallpaper for a conversation from local cache and Supabase
  Future<String?> loadWallpaper(String conversationId, {String? peerId}) async {
    final effectiveKey = conversationId.isNotEmpty
        ? conversationId
        : (peerId != null && peerId.isNotEmpty ? 'direct_$peerId' : '');
    if (effectiveKey.isEmpty) return null;

    // 1. Check local cache first
    try {
      final prefs = await SharedPreferences.getInstance();
      var local = prefs.getString('$_prefPrefix$effectiveKey');
      if (local == null && peerId != null && peerId.isNotEmpty) {
        local = prefs.getString('$_prefPrefix' 'direct_$peerId');
      }
      if (local != null) {
        _setLocalCache(effectiveKey, local);
        if (peerId != null && peerId.isNotEmpty) {
          _setLocalCache('direct_$peerId', local);
        }
      }
    } catch (_) {}

    // 2. Fetch from Supabase conversations table
    if (conversationId.isNotEmpty && !conversationId.startsWith('direct_')) {
      try {
        final res = await _supabase
            .from('conversations')
            .select('wallpaper_url')
            .eq('id', conversationId)
            .maybeSingle();

        if (res != null && res['wallpaper_url'] != null) {
          final remoteUrl = res['wallpaper_url'].toString().trim();
          if (remoteUrl.isNotEmpty) {
            await _saveLocally(conversationId, remoteUrl);
            _setLocalCache(conversationId, remoteUrl);
            if (peerId != null && peerId.isNotEmpty) {
              await _saveLocally('direct_$peerId', remoteUrl);
              _setLocalCache('direct_$peerId', remoteUrl);
            }
            return remoteUrl;
          } else {
            await _saveLocally(conversationId, null);
            _setLocalCache(conversationId, null);
            return null;
          }
        }
      } catch (_) {
        // Table column may not exist yet or offline; fallback to local cache
      }
    }

    return wallpapersNotifier.value[effectiveKey] ??
        (peerId != null ? wallpapersNotifier.value['direct_$peerId'] : null);
  }

  /// Sets and syncs a wallpaper for both users in the conversation
  Future<void> setWallpaper({
    required String conversationId,
    String? peerId,
    required String? wallpaperUrl,
  }) async {
    final effectiveKey = conversationId.isNotEmpty
        ? conversationId
        : (peerId != null && peerId.isNotEmpty ? 'direct_$peerId' : '');
    if (effectiveKey.isEmpty) return;

    // 1. Update in-memory & SharedPreferences immediately
    _setLocalCache(effectiveKey, wallpaperUrl);
    await _saveLocally(effectiveKey, wallpaperUrl);
    if (peerId != null && peerId.isNotEmpty) {
      _setLocalCache('direct_$peerId', wallpaperUrl);
      await _saveLocally('direct_$peerId', wallpaperUrl);
    }

    // 2. Sync to Supabase conversation so partner sees it
    if (conversationId.isNotEmpty && !conversationId.startsWith('direct_')) {
      try {
        await _supabase.from('conversations').update({
          'wallpaper_url': wallpaperUrl,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', conversationId);
      } catch (e) {
        debugPrint('[ChatWallpaperService] Remote sync notice: $e');
      }
    }

    // 3. Broadcast real-time event to partner
    try {
      final channelId = conversationId.isNotEmpty ? conversationId : 'direct_$peerId';
      final channel = _supabase.channel('conv_wp_$channelId');
      await channel.sendBroadcastMessage(
        event: 'wallpaper_changed',
        payload: {
          'conversation_id': conversationId,
          'wallpaper_url': wallpaperUrl,
        },
      );
    } catch (_) {}
  }

  /// Uploads a custom image from gallery to Cloudflare R2 and sets as wallpaper
  Future<String> uploadAndSetCustomWallpaper({
    required String conversationId,
    required File imageFile,
  }) async {
    final fileName =
        'wallpaper_${conversationId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final url = await CloudflareStorageService.instance.upload(
      bucket: 'direct_messages',
      path: 'wallpapers/$fileName',
      file: imageFile,
      contentType: 'image/jpeg',
      compressImage: true,
      maxImageDimension: 1920,
      imageQuality: 88,
    );

    await setWallpaper(
      conversationId: conversationId,
      wallpaperUrl: url,
    );

    return url;
  }

  /// Subscribes to real-time wallpaper updates from the other participant
  RealtimeChannel subscribeToUpdates(
    String conversationId,
    void Function(String? newWallpaper) onUpdated,
  ) {
    final channel = _supabase.channel('conv_wp_$conversationId');
    channel.onBroadcast(
      event: 'wallpaper_changed',
      callback: (payload) {
        final cid = payload['conversation_id']?.toString() ?? '';
        if (cid == conversationId) {
          final wp = payload['wallpaper_url']?.toString();
          _setLocalCache(conversationId, wp);
          _saveLocally(conversationId, wp);
          onUpdated(wp);
        }
      },
    ).subscribe();

    return channel;
  }

  void _setLocalCache(String conversationId, String? wallpaperUrl) {
    final next = Map<String, String?>.from(wallpapersNotifier.value);
    if (wallpaperUrl == null || wallpaperUrl.isEmpty) {
      next.remove(conversationId);
    } else {
      next[conversationId] = wallpaperUrl;
    }
    wallpapersNotifier.value = next;
  }

  Future<void> _saveLocally(String conversationId, String? wallpaperUrl) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (wallpaperUrl == null || wallpaperUrl.isEmpty) {
        await prefs.remove('$_prefPrefix$conversationId');
      } else {
        await prefs.setString('$_prefPrefix$conversationId', wallpaperUrl);
      }
    } catch (_) {}
  }
}
