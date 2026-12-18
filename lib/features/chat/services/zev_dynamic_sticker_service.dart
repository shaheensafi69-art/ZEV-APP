import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../models/zev_sticker_model.dart';
import '../utils/tgs_decoder.dart';

/// Dynamic Sticker Pack & Cloudflare CDN Sync Service for ZEV.
///
/// Purely dynamic and automated:
/// 1. Authoritative Database Driven: Sticker packs are 100% driven by Supabase
///    PostgreSQL (`sticker_packs` and `stickers` tables) and Cloudflare R2 CDN.
///    Zero hardcoded local assets or project folder dependencies.
/// 2. Instant Real-Time Sync: Subscribes to Supabase Realtime WebSocket changes.
///    When an admin deletes or adds a pack in the database, the app deletes or adds
///    the pack that exact second across all active clients!
/// 3. Offline Resilience: Caches active packs locally in SharedPreferences so the
///    app works even without network connection.
/// 4. WhatsApp-style Saved / Personal Stickers: Supports saving favorite stickers
///    and creating custom personal packs private to the user.
/// 5. 60 FPS Telegram .tgs engine: Pre-warms vector .tgs stickers.
class ZevDynamicStickerService extends ChangeNotifier {
  ZevDynamicStickerService._();
  static final ZevDynamicStickerService instance = ZevDynamicStickerService._();

  static const String _cachedRemoteManifestKey = 'zev_cached_remote_stickers_v2';
  static const String _userSavedStickersKey = 'zev_user_saved_stickers_v2';
  static const String _userPersonalPacksKey = 'zev_user_personal_packs_v2';
  static const String _userRecentStickersKey = 'zev_user_recent_stickers_v2';
  static const int maxRecentStickers = 30;

  final List<ZevStickerPack> _packs = [];
  final List<ZevSticker> _savedStickers = [];
  final List<ZevSticker> _recentStickers = [];
  final List<ZevStickerPack> _personalPacks = [];
  bool _isInitialized = false;
  bool _isSyncing = false;
  RealtimeChannel? _realtimeChannel;

  List<ZevStickerPack> get packs {
    if (!_isInitialized) {
      init();
    }
    return List.unmodifiable(_packs);
  }

  List<ZevSticker> get savedStickers {
    if (!_isInitialized) {
      init();
    }
    return List.unmodifiable(_savedStickers);
  }

  List<ZevSticker> get recentStickers {
    if (!_isInitialized) {
      init();
    }
    return List.unmodifiable(_recentStickers);
  }

  List<ZevStickerPack> get personalPacks {
    if (!_isInitialized) {
      init();
    }
    return List.unmodifiable(_personalPacks);
  }

  bool get isSyncing => _isSyncing;

  /// Reloads all packs from scratch.
  Future<void> reloadPacks() async {
    _isInitialized = false;
    await init();
  }

  /// Initializes the service, loads offline cache, connects real-time listener,
  /// and syncs directly with Supabase Database.
  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;

    _packs.clear();

    // 1. Load user personal and saved stickers (WhatsApp-style private storage)
    await _loadUserSavedAndPersonalStickers();
    await _loadUserRecentStickers();

    // 2. Load cached remote packs from persistent storage (instant offline fallback)
    await _loadCachedRemotePacks();

    // 3. Prepend user personal packs
    for (final personalPack in _personalPacks) {
      if (!_packs.any((p) => p.id == personalPack.id)) {
        _packs.insert(0, personalPack);
      }
    }

    notifyListeners();

    // 4. Setup Supabase Realtime channel for instant sub-second synchronization
    _setupRealtimeSubscription();

    // 5. Instantly sync authoritative packs from Supabase Database & Cloudflare R2
    await syncRemotePacks(forceRefresh: true);
  }

  /// Subscribes to Supabase Realtime PostgreSQL changes on `sticker_packs` and `stickers`.
  /// Provides immediate reflection of additions, updates, and deletions.
  void _setupRealtimeSubscription() {
    try {
      if (_realtimeChannel != null) {
        Supabase.instance.client.removeChannel(_realtimeChannel!);
        _realtimeChannel = null;
      }

      final channel =
          Supabase.instance.client.channel('public:sticker_sync_realtime');

      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'sticker_packs',
        callback: (payload) {
          if (kDebugMode) {
            debugPrint(
              '[ZevDynamicStickerService] Realtime sticker_packs event: ${payload.eventType}',
            );
          }

          // Instant optimistic deletion in memory
          if (payload.eventType == PostgresChangeEvent.delete) {
            final deletedId = payload.oldRecord['id']?.toString();
            if (deletedId != null && deletedId.isNotEmpty) {
              final beforeCount = _packs.length;
              _packs.removeWhere((p) => p.id == deletedId);
              if (_packs.length < beforeCount) {
                _pruneFromCache(deletedId).ignore();
                notifyListeners();
              }
            }
          }

          // Authoritative sync to ensure exact database match
          syncRemotePacks(forceRefresh: true).ignore();
        },
      );

      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'stickers',
        callback: (payload) {
          if (kDebugMode) {
            debugPrint(
              '[ZevDynamicStickerService] Realtime stickers table event: ${payload.eventType}',
            );
          }
          syncRemotePacks(forceRefresh: true).ignore();
        },
      );

      channel.subscribe((status, error) {
        if (kDebugMode) {
          debugPrint(
            '[ZevDynamicStickerService] Realtime status: $status, error: $error',
          );
        }
      });

      _realtimeChannel = channel;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZevDynamicStickerService] Realtime setup notice: $e');
      }
    }
  }

  /// Synchronizes remote packs.
  /// Primary source: Supabase PostgreSQL REST API (live, zero CDN cache delay).
  /// Secondary source: Cloudflare R2 CDN `stickers_manifest.json` with cache-buster.
  Future<void> syncRemotePacks({
    bool forceRefresh = false,
    String? customManifestUrl,
  }) async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      // 1. Try authoritative Supabase Database REST API directly
      final dbSuccess = await _syncFromSupabaseDatabase();
      if (dbSuccess) {
        return;
      }

      // 2. Fallback to Cloudflare R2 Manifest with cache-busting timestamp
      final cfUrl = customManifestUrl ??
          '${AppConfig.r2PublicDomain}/stickers/stickers_manifest.json?t=${DateTime.now().millisecondsSinceEpoch}';

      final res = await http.get(
        Uri.parse(cfUrl),
        headers: {
          'Cache-Control': 'no-cache, no-store, must-revalidate',
          'Pragma': 'no-cache',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        final rawPacks = decoded['packs'] as List<dynamic>? ?? [];
        final parsedPacks = <ZevStickerPack>[];

        for (final p in rawPacks) {
          if (p is Map<String, dynamic>) {
            parsedPacks.add(ZevStickerPack.fromMap(p));
          }
        }

        await _applyAuthoritativeRemotePacks(parsedPacks, saveCache: true);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZevDynamicStickerService] Sync remote packs notice: $e');
      }
    } finally {
      _isSyncing = false;
    }
  }

  /// Queries Supabase PostgreSQL tables `sticker_packs` and `stickers` directly.
  Future<bool> _syncFromSupabaseDatabase() async {
    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/sticker_packs?select=id,name,title,icon_emoji,cover_url,is_animated,stickers(id,name,emoji,url,file_name,local_asset,is_animated,sort_order)&order=created_at.desc',
      );

      final res = await http.get(
        url,
        headers: {
          'apikey': AppConfig.supabasePublishableKey,
          'Authorization': 'Bearer ${AppConfig.supabasePublishableKey}',
          'Cache-Control': 'no-cache, no-store, must-revalidate',
          'Pragma': 'no-cache',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200 && res.body.trim().startsWith('[')) {
        final decodedList = json.decode(res.body) as List<dynamic>;
        final parsedPacks = <ZevStickerPack>[];

        for (final p in decodedList) {
          if (p is Map<String, dynamic>) {
            final packId = p['id']?.toString() ?? '';
            if (packId.isEmpty) continue;

            final rawStickers = p['stickers'] as List<dynamic>? ?? [];
            final stickersList = <ZevSticker>[];

            for (final s in rawStickers) {
              if (s is Map<String, dynamic>) {
                final stickerId = s['id']?.toString() ?? '';
                final stickerUrl = s['url']?.toString() ?? '';
                if (stickerId.isEmpty && stickerUrl.isEmpty) continue;

                stickersList.add(
                  ZevSticker(
                    id: stickerId.isNotEmpty
                        ? stickerId
                        : '${packId}_${s['file_name'] ?? 'sticker'}',
                    name: s['name']?.toString() ?? 'Sticker',
                    emoji: s['emoji']?.toString() ??
                        p['icon_emoji']?.toString() ??
                        '✨',
                    lottieUrl: stickerUrl,
                    packId: packId,
                    localAsset: s['local_asset']?.toString(),
                    animStyle: TelegramAnimStyle.levitateFloat,
                  ),
                );
              }
            }

            final coverUrl = p['cover_url']?.toString() ??
                (stickersList.isNotEmpty
                    ? stickersList.first.animationUrl
                    : null);

            parsedPacks.add(
              ZevStickerPack(
                id: packId,
                title: p['title']?.toString() ??
                    _formatPackTitle(p['name']?.toString() ?? packId),
                iconEmoji: p['icon_emoji']?.toString() ??
                    _detectPackEmoji(p['name']?.toString() ?? packId),
                coverUrl: coverUrl,
                stickers: stickersList,
                isAnimated: p['is_animated'] as bool? ?? true,
                isRemote: true,
              ),
            );
          }
        }

        await _applyAuthoritativeRemotePacks(parsedPacks, saveCache: true);
        return true;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[ZevDynamicStickerService] Supabase DB direct sync notice: $e',
        );
      }
    }
    return false;
  }

  /// Applies authoritative remote packs to `_packs`.
  /// CRITICAL:
  /// - Any pack NOT present in `authoritativePacks` is IMMEDIATELY DELETED from `_packs`!
  /// - Preserves user personal packs at the top.
  /// - Overwrites offline cache with only active packs so deleted packs never resurrect.
  Future<void> _applyAuthoritativeRemotePacks(
    List<ZevStickerPack> authoritativePacks, {
    required bool saveCache,
  }) async {
    try {
      final activeRemoteIds = authoritativePacks.map((p) => p.id).toSet();
      final personalIds = _personalPacks.map((p) => p.id).toSet();

      // 1. Remove packs that no longer exist in database (prune deleted packs)
      final countBefore = _packs.length;
      _packs.removeWhere(
        (p) => !activeRemoteIds.contains(p.id) && !personalIds.contains(p.id),
      );

      bool hasChanges = (_packs.length != countBefore);

      // 2. Insert or update active remote packs
      for (final remotePack in authoritativePacks) {
        final existingIdx = _packs.indexWhere((p) => p.id == remotePack.id);
        if (existingIdx != -1) {
          final existing = _packs[existingIdx];
          final stickersChanged =
              existing.stickers.length != remotePack.stickers.length;
          final coverChanged = existing.coverUrl != remotePack.coverUrl;
          final titleChanged = existing.title != remotePack.title;
          final iconChanged = existing.iconEmoji != remotePack.iconEmoji;

          if (stickersChanged || coverChanged || titleChanged || iconChanged) {
            _packs[existingIdx] = remotePack;
            hasChanges = true;
          }
        } else {
          _packs.add(remotePack);
          hasChanges = true;
        }
      }

      // 3. Pre-warm top stickers
      for (final pack in authoritativePacks) {
        for (final s in pack.stickers.take(2)) {
          if (s.isTgs && s.animationUrl.isNotEmpty) {
            TgsDecoder.decode(s.animationUrl).ignore();
          }
        }
      }

      // 4. Overwrite cache in SharedPreferences with only currently active remote packs
      if (saveCache) {
        await _persistRemotePacks(authoritativePacks);
      }

      if (hasChanges) {
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[ZevDynamicStickerService] Apply authoritative remote packs error: $e',
        );
      }
    }
  }

  /// Loads cached remote packs from SharedPreferences for instant cold-start display.
  Future<void> _loadCachedRemotePacks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_cachedRemoteManifestKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = json.decode(cachedJson) as Map<String, dynamic>;
        final rawPacks = decoded['packs'] as List<dynamic>? ?? [];
        final cachedPacks = <ZevStickerPack>[];

        for (final p in rawPacks) {
          if (p is Map<String, dynamic>) {
            cachedPacks.add(ZevStickerPack.fromMap(p));
          }
        }

        for (final pack in cachedPacks) {
          if (!_packs.any((p) => p.id == pack.id)) {
            _packs.add(pack);
          }
        }
      }
    } catch (_) {}
  }

  /// Persists remote packs to disk cache.
  Future<void> _persistRemotePacks(List<ZevStickerPack> packsToSave) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final manifestMap = {
        'version': 2,
        'packs': packsToSave.map((p) => p.toMap()).toList(),
      };
      await prefs.setString(
        _cachedRemoteManifestKey,
        json.encode(manifestMap),
      );
    } catch (_) {}
  }

  /// Prunes a single deleted pack from persistent disk cache immediately.
  Future<void> _pruneFromCache(String deletedPackId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_cachedRemoteManifestKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = json.decode(cachedJson) as Map<String, dynamic>;
        final rawPacks = decoded['packs'] as List<dynamic>? ?? [];
        rawPacks.removeWhere(
          (p) => (p is Map<String, dynamic>) && p['id'] == deletedPackId,
        );
        decoded['packs'] = rawPacks;
        await prefs.setString(
          _cachedRemoteManifestKey,
          json.encode(decoded),
        );
      }
    } catch (_) {}
  }

  /// Loads WhatsApp-style user saved stickers and personal custom packs.
  Future<void> _loadUserSavedAndPersonalStickers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString(_userSavedStickersKey);
      if (savedJson != null && savedJson.isNotEmpty) {
        final decoded = json.decode(savedJson) as List<dynamic>;
        _savedStickers.clear();
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _savedStickers.add(ZevSticker.fromMap(item));
          }
        }
      }

      final personalJson = prefs.getString(_userPersonalPacksKey);
      if (personalJson != null && personalJson.isNotEmpty) {
        final decoded = json.decode(personalJson) as List<dynamic>;
        _personalPacks.clear();
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _personalPacks.add(ZevStickerPack.fromMap(item));
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZevDynamicStickerService] Load saved stickers notice: $e');
      }
    }
  }

  /// Checks if a sticker is saved in user's favorites library.
  bool isStickerSaved(String identifier) {
    if (identifier.isEmpty) return false;
    final clean = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    return _savedStickers.any(
      (s) =>
          s.id == clean ||
          s.id == identifier ||
          s.lottieUrl == identifier ||
          s.localAsset == identifier ||
          s.animationUrl == identifier,
    );
  }

  /// Saves a sticker to user's favorites library.
  Future<bool> saveSticker(ZevSticker sticker) async {
    if (isStickerSaved(sticker.id) || isStickerSaved(sticker.animationUrl)) {
      return true;
    }
    _savedStickers.insert(0, sticker);
    await _persistSavedStickers();
    notifyListeners();
    return true;
  }

  /// Removes a saved sticker from user's favorites library.
  Future<bool> removeSavedSticker(String identifier) async {
    final clean = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    _savedStickers.removeWhere(
      (s) =>
          s.id == clean ||
          s.id == identifier ||
          s.lottieUrl == identifier ||
          s.localAsset == identifier ||
          s.animationUrl == identifier,
    );
    await _persistSavedStickers();
    notifyListeners();
    return true;
  }

  /// Saves an entire pack to user's saved collection.
  Future<bool> saveFullPack(ZevStickerPack pack) async {
    for (final sticker in pack.stickers) {
      if (!isStickerSaved(sticker.id) && !isStickerSaved(sticker.animationUrl)) {
        _savedStickers.add(sticker);
      }
    }
    await _persistSavedStickers();

    if (!_personalPacks.any((p) => p.id == pack.id)) {
      _personalPacks.add(pack);
      await _persistPersonalPacks();
      if (!_packs.any((p) => p.id == pack.id)) {
        _packs.insert(0, pack);
      }
    }
    notifyListeners();
    return true;
  }

  /// Adds a personal user sticker (private to user).
  Future<bool> addPersonalCustomSticker({
    required String name,
    required String emoji,
    required String filePathOrUrl,
    String packTitle = 'My Custom Stickers',
  }) async {
    final packId =
        'personal_pack_${packTitle.toLowerCase().replaceAll(' ', '_')}';
    final stickerId = 'personal_${DateTime.now().millisecondsSinceEpoch}';

    final newSticker = ZevSticker(
      id: stickerId,
      name: name,
      emoji: emoji,
      lottieUrl: filePathOrUrl,
      localAsset: filePathOrUrl.startsWith('assets/') ? filePathOrUrl : null,
      packId: packId,
    );

    final packIdx = _personalPacks.indexWhere((p) => p.id == packId);
    if (packIdx != -1) {
      final existing = _personalPacks[packIdx];
      final updatedList = List<ZevSticker>.from(existing.stickers)
        ..add(newSticker);
      _personalPacks[packIdx] = ZevStickerPack(
        id: existing.id,
        title: existing.title,
        iconEmoji: existing.iconEmoji,
        stickers: updatedList,
        isAnimated: true,
      );
    } else {
      _personalPacks.add(
        ZevStickerPack(
          id: packId,
          title: packTitle,
          iconEmoji: emoji,
          stickers: [newSticker],
          isAnimated: true,
        ),
      );
    }

    if (!isStickerSaved(newSticker.id)) {
      _savedStickers.insert(0, newSticker);
      await _persistSavedStickers();
    }

    await _persistPersonalPacks();

    final publicPackIdx = _packs.indexWhere((p) => p.id == packId);
    final targetPack = _personalPacks.firstWhere((p) => p.id == packId);
    if (publicPackIdx != -1) {
      _packs[publicPackIdx] = targetPack;
    } else {
      _packs.insert(0, targetPack);
    }

    notifyListeners();
    return true;
  }

  /// Deletes an entire personal pack created by the user.
  Future<bool> deletePersonalPack(String packId) async {
    final packIndex = _personalPacks.indexWhere((p) => p.id == packId);
    if (packIndex == -1) return false;

    final removedPack = _personalPacks.removeAt(packIndex);
    _packs.removeWhere((p) => p.id == packId);

    // Remove any stickers of this pack from saved stickers
    final stickerIds = removedPack.stickers.map((s) => s.id).toSet();
    _savedStickers.removeWhere(
      (s) => stickerIds.contains(s.id) || s.packId == packId,
    );

    await _persistPersonalPacks();
    await _persistSavedStickers();
    notifyListeners();
    return true;
  }

  /// Deletes a specific sticker from a personal custom pack.
  Future<bool> deleteStickerFromPersonalPack(
    String packId,
    String stickerId,
  ) async {
    final packIndex = _personalPacks.indexWhere((p) => p.id == packId);
    if (packIndex == -1) return false;

    final pack = _personalPacks[packIndex];
    final updatedStickers =
        pack.stickers.where((s) => s.id != stickerId).toList();

    // Remove from saved stickers as well
    _savedStickers.removeWhere((s) => s.id == stickerId);
    await _persistSavedStickers();

    if (updatedStickers.isEmpty) {
      // If the pack has no stickers left, remove the pack entirely
      _personalPacks.removeAt(packIndex);
      _packs.removeWhere((p) => p.id == packId);
    } else {
      final updatedPack = ZevStickerPack(
        id: pack.id,
        title: pack.title,
        iconEmoji: pack.iconEmoji,
        stickers: updatedStickers,
        isAnimated: pack.isAnimated,
      );
      _personalPacks[packIndex] = updatedPack;
      final pubIdx = _packs.indexWhere((p) => p.id == packId);
      if (pubIdx != -1) {
        _packs[pubIdx] = updatedPack;
      }
    }

    await _persistPersonalPacks();
    notifyListeners();
    return true;
  }

  Future<void> _persistSavedStickers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded =
          json.encode(_savedStickers.map((s) => s.toMap()).toList());
      await prefs.setString(_userSavedStickersKey, encoded);
    } catch (_) {}
  }

  Future<void> _persistPersonalPacks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded =
          json.encode(_personalPacks.map((p) => p.toMap()).toList());
      await prefs.setString(_userPersonalPacksKey, encoded);
    } catch (_) {}
  }

  /// Loads WhatsApp/Telegram-style recent stickers (capped at maxRecentStickers = 30).
  Future<void> _loadUserRecentStickers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recentJson = prefs.getString(_userRecentStickersKey);
      if (recentJson != null && recentJson.isNotEmpty) {
        final decoded = json.decode(recentJson) as List<dynamic>;
        _recentStickers.clear();
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _recentStickers.add(ZevSticker.fromMap(item));
          }
        }
        if (_recentStickers.length > maxRecentStickers) {
          _recentStickers.removeRange(maxRecentStickers, _recentStickers.length);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZevDynamicStickerService] Load recent stickers notice: $e');
      }
    }
  }

  /// Records a sticker as recently used (like WhatsApp & Telegram).
  /// Deduplicates, prepends to index 0, and enforces maximum 30 stickers limit.
  Future<void> recordUsedSticker(ZevSticker sticker) async {
    try {
      // Remove any existing instance of this sticker to avoid duplicates
      _recentStickers.removeWhere(
        (s) =>
            s.id == sticker.id ||
            (s.animationUrl.isNotEmpty && s.animationUrl == sticker.animationUrl) ||
            (s.localAsset != null && s.localAsset == sticker.localAsset) ||
            (s.lottieUrl.isNotEmpty && s.lottieUrl == sticker.lottieUrl),
      );

      // Prepend to recent list
      _recentStickers.insert(0, sticker);

      // Enforce strict limit: max 30 stickers
      if (_recentStickers.length > maxRecentStickers) {
        _recentStickers.removeRange(maxRecentStickers, _recentStickers.length);
      }

      await _persistRecentStickers();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZevDynamicStickerService] recordUsedSticker error: $e');
      }
    }
  }

  /// Clears recent stickers history.
  Future<void> clearRecentStickers() async {
    _recentStickers.clear();
    await _persistRecentStickers();
    notifyListeners();
  }

  Future<void> _persistRecentStickers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded =
          json.encode(_recentStickers.map((s) => s.toMap()).toList());
      await prefs.setString(_userRecentStickersKey, encoded);
    } catch (_) {}
  }

  /// Locates parent pack for a given sticker identifier.
  ZevStickerPack? findPackForSticker(String identifier) {
    if (identifier.isEmpty) return null;
    final clean = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    for (final pack in _packs) {
      if (pack.stickers.any(
        (s) =>
            s.id == clean ||
            s.id == identifier ||
            s.lottieUrl == identifier ||
            s.localAsset == identifier ||
            s.animationUrl == identifier,
      )) {
        return pack;
      }
    }
    return null;
  }

  /// Look up sticker by ID, asset path, URL, or emoji.
  ZevSticker? findByIdOrUrl(String identifier) {
    if (identifier.isEmpty) return null;

    final cleanId = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    // 1. Search in active dynamic packs
    for (final pack in _packs) {
      for (final s in pack.stickers) {
        if (s.id == cleanId ||
            s.id == identifier ||
            s.lottieUrl == identifier ||
            s.localAsset == identifier ||
            s.animationUrl == identifier ||
            s.emoji == identifier) {
          return s;
        }
      }
    }

    // 2. Search in user's saved stickers
    for (final s in _savedStickers) {
      if (s.id == cleanId ||
          s.id == identifier ||
          s.lottieUrl == identifier ||
          s.localAsset == identifier ||
          s.animationUrl == identifier) {
        return s;
      }
    }

    // 2.5 Search in user's recent stickers
    for (final s in _recentStickers) {
      if (s.id == cleanId ||
          s.id == identifier ||
          s.lottieUrl == identifier ||
          s.localAsset == identifier ||
          s.animationUrl == identifier) {
        return s;
      }
    }

    // 3. Fallback to static repository
    return ZevStickerRepository.findByIdOrUrl(identifier);
  }

  /// Formats CamelCase or snake_case folder into clean human title.
  static String _formatPackTitle(String name) {
    final withSpaces = name
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');

    return withSpaces.trim();
  }

  /// Smart emoji detector based on pack name.
  static String _detectPackEmoji(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('goose') ||
        lower.contains('duck') ||
        lower.contains('bird')) {
      return '🪿';
    }
    if (lower.contains('cherry')) return '🍒';
    if (lower.contains('strawberry') || lower.contains('berry')) return '🍓';
    if (lower.contains('cat') || lower.contains('kitten')) return '🐱';
    if (lower.contains('dog') || lower.contains('puppy')) return '🐶';
    if (lower.contains('bear')) return '🐻';
    if (lower.contains('fire') || lower.contains('flame')) return '🔥';
    if (lower.contains('love') || lower.contains('heart')) return '❤️';
    if (lower.contains('cool') || lower.contains('meme')) return '😎';
    if (lower.contains('fun') || lower.contains('party')) return '🎉';
    return '✨';
  }
}
