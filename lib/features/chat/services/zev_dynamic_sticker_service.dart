import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../models/zev_sticker_model.dart';
import '../utils/tgs_decoder.dart';

/// Dynamic Sticker Pack & Cloudflare CDN Sync Service for ZEV.
///
/// Features:
/// 1. Automatic Local Bundle Discovery: Scans `assets/stikers/` via AssetManifest.
///    Any new folder added under `assets/stikers/` automatically becomes an
///    animated pack with 0 code changes.
/// 2. Cloudflare R2 / Remote CDN Zero-Update Sync:
///    Fetches `stickers_manifest.json` from Cloudflare R2 (`${AppConfig.r2PublicDomain}/stickers/`)
///    or Supabase storage. New packs added on Cloudflare automatically appear in the
///    app for all users WITHOUT requiring an app store update.
/// 3. Offline Caching: Caches remote packs and manifests locally in SharedPreferences.
/// 4. 60 FPS Telegram .tgs engine: Pre-warms and decompresses .tgs files seamlessly.
class ZevDynamicStickerService extends ChangeNotifier {
  ZevDynamicStickerService._();
  static final ZevDynamicStickerService instance = ZevDynamicStickerService._();

  static const String _cachedRemoteManifestKey = 'zev_cached_remote_stickers_v1';
  static const String _userSavedStickersKey = 'zev_user_saved_stickers_v2';
  static const String _userPersonalPacksKey = 'zev_user_personal_packs_v2';

  final List<ZevStickerPack> _packs = [];
  final List<ZevSticker> _savedStickers = [];
  final List<ZevStickerPack> _personalPacks = [];
  bool _isInitialized = false;
  bool _isSyncing = false;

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

  List<ZevStickerPack> get personalPacks {
    if (!_isInitialized) {
      init();
    }
    return List.unmodifiable(_personalPacks);
  }

  bool get isSyncing => _isSyncing;

  /// Reloads all packs from scratch (local bundle + cache + remote sync).
  Future<void> reloadPacks() async {
    _isInitialized = false;
    await init();
  }

  /// Initializes local bundled packs and background-syncs remote Cloudflare packs.
  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;

    // 1. Seed with built-in procedural/vector packs
    _packs.clear();

    // 2. Load user personal and saved stickers (WhatsApp-style private storage)
    await _loadUserSavedAndPersonalStickers();

    // 3. Load cached remote packs from persistent storage first (instant zero-delay)
    await _loadCachedRemotePacks();

    // 4. Scan and dynamically discover all folders under `assets/stikers/`
    await _discoverBundledAssetPacks();

    // 5. Append procedural repository packs if not already present
    for (final repoPack in ZevStickerRepository.packs) {
      if (!_packs.any((p) => p.id == repoPack.id)) {
        _packs.add(repoPack);
      }
    }

    // 6. Prepend user personal packs
    for (final personalPack in _personalPacks) {
      if (!_packs.any((p) => p.id == personalPack.id)) {
        _packs.insert(0, personalPack);
      }
    }

    notifyListeners();

    // 7. Subscribe to Supabase Realtime changes for zero-refresh dynamic updates
    try {
      Supabase.instance.client
          .channel('public:sticker_packs_sync')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'sticker_packs',
            callback: (payload) {
              if (kDebugMode) {
                print('[ZevDynamicStickerService] Realtime sync trigger on sticker_packs');
              }
              syncRemotePacks().ignore();
            },
          )
          .subscribe();
    } catch (_) {}

    // 8. In background, sync latest packs from Cloudflare CDN (zero-update)
    syncRemotePacks().ignore();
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
        print('[ZevDynamicStickerService] Load saved stickers error: $e');
      }
    }
  }

  /// Checks if a sticker is saved in user's WhatsApp-style favorites library.
  bool isStickerSaved(String identifier) {
    if (identifier.isEmpty) return false;
    final clean = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    return _savedStickers.any((s) =>
        s.id == clean ||
        s.id == identifier ||
        s.lottieUrl == identifier ||
        s.localAsset == identifier ||
        s.animationUrl == identifier);
  }

  /// Saves a sticker to user's favorites library (WhatsApp style).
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

    _savedStickers.removeWhere((s) =>
        s.id == clean ||
        s.id == identifier ||
        s.lottieUrl == identifier ||
        s.localAsset == identifier ||
        s.animationUrl == identifier);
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

  /// Adds a personal user sticker (strictly private to user, not uploaded to public manifest).
  Future<bool> addPersonalCustomSticker({
    required String name,
    required String emoji,
    required String filePathOrUrl,
    String packTitle = 'My Custom Stickers',
  }) async {
    final packId = 'personal_pack_${packTitle.toLowerCase().replaceAll(' ', '_')}';
    final stickerId = 'personal_${DateTime.now().millisecondsSinceEpoch}';

    final newSticker = ZevSticker(
      id: stickerId,
      name: name,
      emoji: emoji,
      lottieUrl: filePathOrUrl,
      localAsset: filePathOrUrl.startsWith('assets/') ? filePathOrUrl : null,
      packId: packId,
    );

    // Find or create the personal pack
    final packIdx = _personalPacks.indexWhere((p) => p.id == packId);
    if (packIdx != -1) {
      final existing = _personalPacks[packIdx];
      final updatedList = List<ZevSticker>.from(existing.stickers)..add(newSticker);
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

    // Also auto-save to favorites
    if (!isStickerSaved(newSticker.id)) {
      _savedStickers.insert(0, newSticker);
      await _persistSavedStickers();
    }

    await _persistPersonalPacks();

    // Ensure it shows in _packs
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

  Future<void> _persistSavedStickers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(_savedStickers.map((s) => s.toMap()).toList());
      await prefs.setString(_userSavedStickersKey, encoded);
    } catch (_) {}
  }

  Future<void> _persistPersonalPacks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(_personalPacks.map((p) => p.toMap()).toList());
      await prefs.setString(_userPersonalPacksKey, encoded);
    } catch (_) {}
  }

  /// Locates parent pack for a given sticker identifier
  ZevStickerPack? findPackForSticker(String identifier) {
    if (identifier.isEmpty) return null;
    final clean = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    for (final pack in _packs) {
      if (pack.stickers.any((s) =>
          s.id == clean ||
          s.id == identifier ||
          s.lottieUrl == identifier ||
          s.localAsset == identifier ||
          s.animationUrl == identifier)) {
        return pack;
      }
    }
    return null;
  }

  /// Scans `assets/stikers/` using AssetManifest.
  /// Any subfolder (e.g. `assets/stikers/FunkyGoose/`) automatically becomes
  /// a live animated pack named "Funky Goose".
  Future<void> _discoverBundledAssetPacks() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final allAssets = manifest.listAssets();

      // Filter sticker assets (both 'assets/stikers/' and 'assets/stickers/')
      final stickerAssets = allAssets.where((a) {
        final lower = a.toLowerCase();
        final isUnderStikers =
            lower.startsWith('assets/stikers/') || lower.startsWith('assets/stickers/');
        final isValidExt = lower.endsWith('.tgs') ||
            lower.endsWith('.json') ||
            lower.endsWith('.webp') ||
            lower.endsWith('.png');
        final isIgnored = lower.contains('.ds_store') || lower.contains('thumbs.db');
        return isUnderStikers && isValidExt && !isIgnored;
      }).toList();

      // Group by folder name: assets/stikers/<folderName>/<fileName>
      final Map<String, List<String>> folderMap = {};

      for (final asset in stickerAssets) {
        final segments = asset.split('/');
        // Pattern: assets/stikers/<folderName>/<fileName> (at least 4 segments)
        if (segments.length >= 4) {
          final folderName = segments[2];
          folderMap.putIfAbsent(folderName, () => []).add(asset);
        }
      }

      final discoveredPacks = <ZevStickerPack>[];

      for (final entry in folderMap.entries) {
        final folderName = entry.key;
        final assetList = entry.value;

        // Sort naturally (e.g. 01, 02, ... 10)
        assetList.sort((a, b) => a.compareTo(b));

        final packTitle = _formatPackTitle(folderName);
        final packEmoji = _detectPackEmoji(folderName);

        final stickers = <ZevSticker>[];
        for (int i = 0; i < assetList.length; i++) {
          final assetPath = assetList[i];
          final fileName = assetPath.split('/').last;
          final nameWithoutExt = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
          final stickerId = '${folderName}_$nameWithoutExt';

          stickers.add(
            ZevSticker(
              id: stickerId,
              name: _formatStickerName(nameWithoutExt, i + 1),
              emoji: packEmoji,
              lottieUrl: assetPath,
              localAsset: assetPath,
              packId: folderName,
              animStyle: TelegramAnimStyle.levitateFloat,
            ),
          );
        }

        if (stickers.isNotEmpty) {
          discoveredPacks.add(
            ZevStickerPack(
              id: folderName,
              title: packTitle,
              iconEmoji: packEmoji,
              coverUrl: stickers.first.animationUrl,
              stickers: stickers,
              isAnimated: true,
              isRemote: false,
            ),
          );
        }
      }

      // Pre-warm the first 2 stickers of each local pack for instant display
      for (final pack in discoveredPacks) {
        for (final s in pack.stickers.take(2)) {
          if (s.localAsset != null && s.localAsset!.endsWith('.tgs')) {
            TgsDecoder.decode(s.localAsset!).ignore();
          }
        }
      }

      // Prepend discovered local packs at the top of the list!
      for (final pack in discoveredPacks.reversed) {
        final existingIdx = _packs.indexWhere((p) => p.id == pack.id);
        if (existingIdx != -1) {
          _packs[existingIdx] = pack;
        } else {
          _packs.insert(0, pack);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('[ZevDynamicStickerService] Asset discovery error: $e');
      }
    }
  }

  /// Syncs remote packs from Cloudflare R2 CDN or Supabase Storage.
  /// Allows adding new sticker packs over time with ZERO app updates!
  Future<void> syncRemotePacks({String? customManifestUrl}) async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final candidates = <String>[
        if (customManifestUrl != null && customManifestUrl.isNotEmpty)
          customManifestUrl,
        // Cloudflare R2 Public CDN
        '${AppConfig.r2PublicDomain}/stickers/stickers_manifest.json',
        // Fallback Supabase Storage public bucket
        '${AppConfig.supabaseUrl}/storage/v1/object/public/stickers/stickers_manifest.json',
      ];

      http.Response? successfulResponse;
      for (final url in candidates) {
        try {
          final res = await http.get(Uri.parse(url)).timeout(
                const Duration(seconds: 6),
              );
          if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
            successfulResponse = res;
            break;
          }
        } catch (_) {}
      }

      if (successfulResponse != null) {
        final jsonStr = successfulResponse.body;
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        await _applyRemoteManifest(decoded, saveCache: true, rawJson: jsonStr);
      } else {
        // Fallback to direct Supabase PostgreSQL REST query
        await _syncFromSupabaseDatabase();
      }
    } catch (e) {
      if (kDebugMode) {
        print('[ZevDynamicStickerService] Remote sync notice: $e');
      }
    } finally {
      _isSyncing = false;
    }
  }

  /// Syncs packs directly from Supabase PostgreSQL tables `sticker_packs` and `stickers`
  Future<void> _syncFromSupabaseDatabase() async {
    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/sticker_packs?select=id,name,title,icon_emoji,cover_url,stickers(id,name,emoji,url,file_name,local_asset,is_animated,sort_order)&order=created_at.desc',
      );
      final res = await http.get(
        url,
        headers: {
          'apikey': AppConfig.supabasePublishableKey,
          'Authorization': 'Bearer ${AppConfig.supabasePublishableKey}',
        },
      ).timeout(const Duration(seconds: 6));

      if (res.statusCode == 200 && res.body.trim().startsWith('[')) {
        final decodedPacks = json.decode(res.body) as List<dynamic>;
        final formattedPacks = <Map<String, dynamic>>[];
        for (final p in decodedPacks) {
          if (p is Map<String, dynamic>) {
            final rawStickers = p['stickers'] as List<dynamic>? ?? [];
            final stickersList = rawStickers.map((s) {
              final sm = s as Map<String, dynamic>;
              return {
                'id': sm['id'],
                'name': sm['name'],
                'emoji': sm['emoji'] ?? p['icon_emoji'] ?? '✨',
                'url': sm['url'],
                'localAsset': sm['local_asset'],
                'isAnimated': sm['is_animated'] ?? true,
              };
            }).toList();

            formattedPacks.add({
              'id': p['id'],
              'title': p['title'] ?? p['name'],
              'iconEmoji': p['icon_emoji'] ?? '✨',
              'coverUrl': p['cover_url'],
              'isAnimated': true,
              'stickersCount': stickersList.length,
              'stickers': stickersList,
            });
          }
        }

        if (formattedPacks.isNotEmpty) {
          await _applyRemoteManifest({'packs': formattedPacks}, saveCache: true);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('[ZevDynamicStickerService] Supabase DB sync fallback notice: $e');
      }
    }
  }

  /// Loads cached remote packs from SharedPreferences
  Future<void> _loadCachedRemotePacks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_cachedRemoteManifestKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = json.decode(cachedJson) as Map<String, dynamic>;
        await _applyRemoteManifest(decoded, saveCache: false);
      }
    } catch (_) {}
  }

  /// Applies remote manifest data to _packs
  Future<void> _applyRemoteManifest(
    Map<String, dynamic> manifest, {
    required bool saveCache,
    String? rawJson,
  }) async {
    try {
      final rawPacks = manifest['packs'] as List<dynamic>? ?? [];
      bool hasChanges = false;

      for (final p in rawPacks) {
        if (p is Map<String, dynamic>) {
          final remotePack = ZevStickerPack.fromMap(p);
          final existingIdx = _packs.indexWhere((x) => x.id == remotePack.id);

          if (existingIdx != -1) {
            // Update if changed
            if (_packs[existingIdx].stickers.length != remotePack.stickers.length ||
                _packs[existingIdx].coverUrl != remotePack.coverUrl) {
              _packs[existingIdx] = remotePack;
              hasChanges = true;
            }
          } else {
            // Insert after local packs but before generic procedural packs
            final insertIndex = _packs.indexWhere((x) => !x.isAnimated || x.id == 'reactions');
            if (insertIndex != -1) {
              _packs.insert(insertIndex, remotePack);
            } else {
              _packs.add(remotePack);
            }
            hasChanges = true;
          }
        }
      }

      if (saveCache && rawJson != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cachedRemoteManifestKey, rawJson);
      }

      if (hasChanges) {
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) {
        print('[ZevDynamicStickerService] Apply remote manifest error: $e');
      }
    }
  }

  /// Look up sticker by ID, asset path, URL, or emoji
  ZevSticker? findByIdOrUrl(String identifier) {
    if (identifier.isEmpty) return null;

    final cleanId = identifier.startsWith('telegram://')
        ? identifier.substring('telegram://'.length)
        : identifier;

    // 1. Search in loaded dynamic packs (local + remote + procedural)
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

    // 2. Fallback to static repository
    return ZevStickerRepository.findByIdOrUrl(identifier);
  }

  /// Formats CamelCase or snake_case folder into clean human title
  static String _formatPackTitle(String folderName) {
    final withSpaces = folderName
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');

    return withSpaces.trim();
  }

  /// Formats sticker name
  static String _formatStickerName(String fileName, int index) {
    final clean = fileName
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');
    return clean.trim();
  }

  /// Smart emoji detector based on folder name
  static String _detectPackEmoji(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('goose') || lower.contains('duck') || lower.contains('bird')) {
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
