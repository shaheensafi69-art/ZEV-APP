import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../profile/models/story_highlight_model.dart';

import '../models/game_model.dart';
import '../models/game_session_model.dart';
import '../models/game_invitation_model.dart';

/// Core service managing the Playgama catalog, search indexing,
/// favorites, recently played games, and multiplayer session management.
class GameService {
  GameService._();
  static final GameService instance = GameService._();

  static const String _prefRecent = 'zev_games_recent_ids';
  static const String _prefFavs = 'zev_games_fav_ids';

  final ValueNotifier<bool> isLoadedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isLoadingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<List<GameModel>> allGamesNotifier =
      ValueNotifier<List<GameModel>>([]);
  final ValueNotifier<List<GameModel>> recentlyPlayedNotifier =
      ValueNotifier<List<GameModel>>([]);
  final ValueNotifier<Set<String>> favoritesNotifier =
      ValueNotifier<Set<String>>({});

  List<GameModel> _allGames = [];
  Map<String, GameModel> _gameById = {};
  Map<String, List<GameModel>> _categoryBuckets = {};
  Future<void>? _loadFuture;

  List<GameModel> get allGames => _allGames;
  bool get isLoaded => isLoadedNotifier.value;
  bool get isLoading => isLoadingNotifier.value;

  SupabaseClient get _supabase => Supabase.instance.client;

  /// Loads and parses `assets/playgama/games.json`
  Future<void> loadCatalog() async {
    if (isLoadedNotifier.value && _allGames.isNotEmpty) return;
    if (_loadFuture != null) return _loadFuture!;

    _loadFuture = _doLoadCatalog();
    return _loadFuture!;
  }

  Future<void> _doLoadCatalog() async {
    isLoadingNotifier.value = true;
    try {
      String jsonString;
      try {
        jsonString = await rootBundle.loadString('assets/playgama/games.json');
      } catch (assetErr) {
        debugPrint('Direct assets/playgama/games.json failed: $assetErr. Trying games.json fallback.');
        jsonString = await rootBundle.loadString('games.json');
      }

      List<GameModel> parsed;
      try {
        parsed = await compute(_parseCatalogInBackground, jsonString);
      } catch (isolateErr) {
        debugPrint('compute isolate failed: $isolateErr. Parsing on current thread.');
        parsed = _parseCatalogInBackground(jsonString);
      }

      _allGames = parsed;
      _gameById = {for (final g in parsed) g.id: g};
      _buildCategoryBuckets();

      allGamesNotifier.value = _allGames;
      isLoadedNotifier.value = true;

      await _loadPreferences();
    } catch (e, st) {
      debugPrint('Error loading Playgama catalog: $e\n$st');
    } finally {
      isLoadingNotifier.value = false;
      _loadFuture = null;
    }
  }

  static List<GameModel> _parseCatalogInBackground(String rawJson) {
    try {
      final dynamic decoded = jsonDecode(rawJson);
      List hits = [];
      if (decoded is Map && decoded['segments'] is List) {
        final segments = decoded['segments'] as List;
        if (segments.isNotEmpty && segments[0]['hits'] is List) {
          hits = segments[0]['hits'] as List;
        }
      } else if (decoded is List) {
        hits = decoded;
      }

      final List<GameModel> list = [];
      for (final h in hits) {
        if (h is Map<String, dynamic>) {
          list.add(GameModel.fromJson(h));
        } else if (h is Map) {
          list.add(GameModel.fromJson(Map<String, dynamic>.from(h)));
        }
      }
      return list;
    } catch (e) {
      debugPrint('Failed to parse catalog in isolate: $e');
      return [];
    }
  }

  void _buildCategoryBuckets() {
    _categoryBuckets = {
      'Multiplayer': [],
      'Private Rooms': [],
      '2 Player': [],
      'Racing': [],
      'Sports': [],
      'Chess & Board': [],
      'Action': [],
      'Adventure': [],
      'Puzzle': [],
      'Arcade': [],
      'Popular': [],
    };

    for (final game in _allGames) {
      final lowerGenres = game.genres.map((g) => g.toLowerCase()).toList();
      final lowerTags = game.tags.map((t) => t.toLowerCase()).toList();
      final allTerms = [...lowerGenres, ...lowerTags];

      final isTwoPlayer = game.multiplayerType == GameMultiplayerType.localTwoPlayer ||
          allTerms.any((t) =>
              t.contains('2 player') ||
              t.contains('2-player') ||
              t.contains('two-player') ||
              t.contains('two player'));

      final isMultiplayer = game.multiplayerType.isPlayWithFriends ||
          game.supportsPrivateRooms ||
          game.supportsRoomCode ||
          allTerms.any((t) => t.contains('multiplayer'));

      if (isMultiplayer) {
        _categoryBuckets['Multiplayer']!.add(game);
      }
      if (game.supportsPrivateRooms) {
        _categoryBuckets['Private Rooms']!.add(game);
      }
      if (isTwoPlayer) {
        _categoryBuckets['2 Player']!.add(game);
      }
      if (game.genres.any((g) =>
          g.toLowerCase().contains('race') ||
          g.toLowerCase().contains('car') ||
          g.toLowerCase().contains('driving'))) {
        _categoryBuckets['Racing']!.add(game);
      }
      if (game.genres.any((g) =>
          g.toLowerCase().contains('sport') ||
          g.toLowerCase().contains('soccer') ||
          g.toLowerCase().contains('basket'))) {
        _categoryBuckets['Sports']!.add(game);
      }
      if (game.genres.any((g) =>
          g.toLowerCase().contains('chess') ||
          g.toLowerCase().contains('checkers') ||
          g.toLowerCase().contains('domino') ||
          g.toLowerCase().contains('board'))) {
        _categoryBuckets['Chess & Board']!.add(game);
      }
      if (game.genres.any((g) => g.toLowerCase().contains('action'))) {
        _categoryBuckets['Action']!.add(game);
      }
      if (game.genres.any((g) => g.toLowerCase().contains('adventure'))) {
        _categoryBuckets['Adventure']!.add(game);
      }
      if (game.genres.any((g) => g.toLowerCase().contains('puzzle'))) {
        _categoryBuckets['Puzzle']!.add(game);
      }
      if (game.genres.any((g) => g.toLowerCase().contains('arcade'))) {
        _categoryBuckets['Arcade']!.add(game);
      }
    }

    // Popular: Take high-interest items or first 40 verified items
    final popular = <GameModel>[];
    popular.addAll(getMultiplayerCandidates());
    for (final g in _allGames) {
      if (popular.length >= 50) break;
      if (!popular.contains(g)) popular.add(g);
    }
    _categoryBuckets['Popular'] = popular;
  }

  /// Returns candidate games with verified or supported multiplayer features
  List<GameModel> getMultiplayerCandidates() {
    final list = <GameModel>[];
    // 1. Verified multiplayer items first
    list.addAll(_allGames.where((g) => g.isMultiplayerVerified && g.multiplayerType.isPlayWithFriends));

    // 2. Supported private rooms / friends next
    for (final g in _allGames) {
      if (!list.contains(g) &&
          (g.supportsPrivateRooms || g.supportsRoomCode || g.multiplayerType.isPlayWithFriends)) {
        list.add(g);
      }
    }

    // 3. Tagged / Genre multiplayer items
    for (final g in _allGames) {
      if (!list.contains(g) &&
          (g.genres.any((gen) => gen.toLowerCase().contains('multiplayer')) ||
           g.tags.any((t) => t.toLowerCase().contains('multiplayer')))) {
        list.add(g);
      }
    }
    return list;
  }

  /// Convenience alias for UI selectors
  List<GameModel> getMultiplayerGames() => getMultiplayerCandidates();

  /// Convenience alias for two player games
  List<GameModel> getTwoPlayerGames() => getGamesByCategory('2 Player');

  List<GameModel> getGamesByCategory(String category) {
    if (category == 'All') return _allGames;
    return _categoryBuckets[category] ?? [];
  }

  GameModel? getGameById(String id) => _gameById[id];

  /// Fast multi-field search across title, tags, genres, and description
  List<GameModel> searchGames(
    String query, {
    String? category,
    bool onlyMultiplayer = false,
  }) {
    final q = query.trim().toLowerCase();
    List<GameModel> source = _allGames;

    if (category != null && category != 'All') {
      source = getGamesByCategory(category);
    } else if (onlyMultiplayer) {
      source = getMultiplayerCandidates();
    }

    if (q.isEmpty) return source;

    return source.where((g) {
      if (g.title.toLowerCase().contains(q)) return true;
      if (g.tags.any((t) => t.toLowerCase().contains(q))) return true;
      if (g.genres.any((gen) => gen.toLowerCase().contains(q))) return true;
      if (g.description.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  // --- Preferences & History ---

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recentIds = prefs.getStringList(_prefRecent) ?? [];
      final favIds = (prefs.getStringList(_prefFavs) ?? []).toSet();

      final recent = <GameModel>[];
      for (final id in recentIds) {
        final g = _gameById[id];
        if (g != null) recent.add(g);
      }

      recentlyPlayedNotifier.value = recent;
      favoritesNotifier.value = favIds;
    } catch (_) {}
  }

  Future<void> recordGamePlayed(String id) async {
    final game = _gameById[id];
    if (game == null) return;

    final current = List<GameModel>.from(recentlyPlayedNotifier.value);
    current.removeWhere((g) => g.id == id);
    current.insert(0, game);
    if (current.length > 20) current.removeLast();

    recentlyPlayedNotifier.value = current;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefRecent,
        current.map((g) => g.id).toList(),
      );
    } catch (_) {}
  }

  Future<void> toggleFavorite(String id) async {
    final current = Set<String>.from(favoritesNotifier.value);
    if (current.contains(id)) {
      current.remove(id);
    } else {
      current.add(id);
    }
    favoritesNotifier.value = current;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefFavs, current.toList());
    } catch (_) {}
  }

  bool isFavorite(String id) => favoritesNotifier.value.contains(id);

  // --- Supabase Session & Invitation Management ---

  /// Creates a shared game session in Supabase (or local fallback)
  Future<GameSessionModel> createGameSession({
    required String gameId,
    String? roomCode,
    String? externalRoomUrl,
  }) async {
    final game = getGameById(gameId);
    final user = _supabase.auth.currentUser;
    final userId = user?.id ?? 'anonymous';

    final session = GameSessionModel(
      id: generateUuidV4(),
      gameId: gameId,
      creatorId: userId,
      roomCode: roomCode,
      externalRoomUrl: externalRoomUrl,
      multiplayerType: game?.multiplayerType ?? GameMultiplayerType.verifiedPrivateRoom,
      status: 'waiting',
      maxPlayers: game?.maxPlayers ?? 2,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(hours: 2)),
    );

    try {
      await _supabase.from('game_sessions').insert(session.toJson());
    } catch (e) {
      debugPrint('Supabase game_sessions table not available, using client session: $e');
    }

    return session;
  }

  /// Sends a game invitation through existing ZEV chat
  Future<GameInvitationModel> sendGameInvitation({
    required String gameId,
    required String recipientId,
    required String conversationId,
    String? roomCode,
    String? externalRoomUrl,
    String? sessionId,
  }) async {
    final game = getGameById(gameId);
    final user = _supabase.auth.currentUser;
    final senderId = user?.id ?? '';
    final senderName = user?.userMetadata?['full_name']?.toString() ??
        user?.userMetadata?['name']?.toString() ??
        'Friend';
    final senderAvatar = user?.userMetadata?['avatar_url']?.toString();

    final invite = GameInvitationModel(
      id: generateUuidV4(),
      sessionId: sessionId,
      gameId: gameId,
      gameTitle: game?.title ?? 'ZEV Game',
      gameCoverUrl: game?.thumbUrl ?? '',
      senderId: senderId,
      senderName: senderName,
      senderAvatar: senderAvatar,
      recipientId: recipientId,
      conversationId: conversationId,
      status: 'pending',
      roomCode: roomCode,
      externalRoomUrl: externalRoomUrl,
      multiplayerType: game?.multiplayerType ?? GameMultiplayerType.verifiedPrivateRoom,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
    );

    try {
      await _supabase.from('game_invitations').insert(invite.toJson());
    } catch (e) {
      debugPrint('Supabase game_invitations insert fallback: $e');
    }

    return invite;
  }

  /// Responds to an invitation (accept or decline)
  Future<void> respondToInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    final status = accept ? 'accepted' : 'declined';
    try {
      await _supabase
          .from('game_invitations')
          .update({'status': status})
          .eq('id', invitationId);
    } catch (e) {
      debugPrint('Error updating invitation status: $e');
    }
  }
}
