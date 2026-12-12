import '../../../../core/config/app_config.dart';

/// Represents the orientation requirement for launching a game.
enum GameOrientation {
  landscape,
  portrait,
  any,
}

/// Strict multiplayer classification per ZEV GAMES Master Architecture.
enum GameMultiplayerType {
  /// True verified private rooms with URL or deep invite support
  verifiedPrivateRoom,

  /// Friend invitation support via direct link / lobby
  verifiedFriendInvite,

  /// Real online multiplayer / co-op with Room Code
  verifiedOnlineMultiplayer,

  /// Public matchmaking only (random opponents, no friend rooms)
  publicMatchmakingOnly,

  /// Local two players on the same device
  localTwoPlayer,

  /// Single player only
  singlePlayer,

  /// Unknown / unverified
  unknown,
}

extension GameMultiplayerTypeExt on GameMultiplayerType {
  String get badgeLabel => displayName;

  String get displayName {
    switch (this) {
      case GameMultiplayerType.verifiedPrivateRoom:
        return 'Private Room';
      case GameMultiplayerType.verifiedFriendInvite:
        return 'Friend Invite';
      case GameMultiplayerType.verifiedOnlineMultiplayer:
        return 'Online Co-op';
      case GameMultiplayerType.publicMatchmakingOnly:
        return 'Public Match';
      case GameMultiplayerType.localTwoPlayer:
        return '2 Player (1 Device)';
      case GameMultiplayerType.singlePlayer:
        return 'Solo';
      case GameMultiplayerType.unknown:
        return 'Single Player';
    }
  }

  String get displayNameFa {
    switch (this) {
      case GameMultiplayerType.verifiedPrivateRoom:
        return 'اتاق خصوصی';
      case GameMultiplayerType.verifiedFriendInvite:
        return 'دعوت دوست';
      case GameMultiplayerType.verifiedOnlineMultiplayer:
        return 'چندنفره آنلاین';
      case GameMultiplayerType.publicMatchmakingOnly:
        return 'بازی همگانی';
      case GameMultiplayerType.localTwoPlayer:
        return 'دونفره یک گوشی';
      case GameMultiplayerType.singlePlayer:
        return 'تک‌نفره';
      case GameMultiplayerType.unknown:
        return 'تک‌نفره';
    }
  }

  bool get isPlayWithFriends =>
      this == GameMultiplayerType.verifiedPrivateRoom ||
      this == GameMultiplayerType.verifiedFriendInvite ||
      this == GameMultiplayerType.verifiedOnlineMultiplayer;
}

/// Normalized data model for a Playgama HTML5 game.
class GameModel {
  final String id;
  final String slug;
  final String title;
  final String description;
  final String howToPlayText;
  final String gameUrl; // Preserves partner CLID strictly!
  final String playgamaGameUrl;
  final String thumbUrl;
  final String iconUrl;
  final List<String> genres;
  final List<String> tags;
  final GameOrientation orientation;
  final bool mobileReady;
  final bool hasInAppPurchases;
  final List<String> supportedLanguages;
  final GameMultiplayerType multiplayerType;
  final bool isMultiplayerVerified;
  final bool supportsPrivateRooms;
  final bool supportsRoomCode;
  final int maxPlayers;
  final int playCount;
  final double rating;

  factory GameModel.fallback({
    required String id,
    required String title,
    String description = '',
    String thumbUrl = '',
    String gameUrl = '',
    GameOrientation orientation = GameOrientation.any,
    GameMultiplayerType multiplayerType = GameMultiplayerType.verifiedPrivateRoom,
  }) {
    return GameModel(
      id: id,
      slug: id,
      title: title,
      description: description,
      howToPlayText: '',
      gameUrl: gameUrl.isNotEmpty
          ? gameUrl
          : 'https://games.playgama.com/game/$id?clid=${AppConfig.effectivePlaygamaClid}',
      playgamaGameUrl: 'https://games.playgama.com/game/$id',
      thumbUrl: thumbUrl,
      iconUrl: thumbUrl,
      genres: const ['Multiplayer'],
      tags: const [],
      orientation: orientation,
      mobileReady: true,
      hasInAppPurchases: false,
      supportedLanguages: const ['en'],
      multiplayerType: multiplayerType,
      isMultiplayerVerified: true,
      supportsPrivateRooms: true,
      supportsRoomCode: true,
    );
  }

  const GameModel({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.howToPlayText,
    required this.gameUrl,
    required this.playgamaGameUrl,
    required this.thumbUrl,
    required this.iconUrl,
    required this.genres,
    required this.tags,
    required this.orientation,
    required this.mobileReady,
    required this.hasInAppPurchases,
    required this.supportedLanguages,
    required this.multiplayerType,
    required this.isMultiplayerVerified,
    required this.supportsPrivateRooms,
    required this.supportsRoomCode,
    this.maxPlayers = 2,
    this.playCount = 0,
    this.rating = 4.8,
  });

  /// Launch URL with partner CLID guaranteed from AppConfig (.env).
  String get launchUrl {
    final clid = AppConfig.effectivePlaygamaClid;
    if (gameUrl.isEmpty) {
      return 'https://games.playgama.com/game/$id?clid=$clid';
    }
    final uri = Uri.tryParse(gameUrl);
    if (uri == null) return gameUrl;
    final queryParams = Map<String, String>.from(uri.queryParameters);
    if (clid.isNotEmpty) {
      queryParams['clid'] = clid;
    }
    return uri.replace(queryParameters: queryParams).toString();
  }

  /// Builds a playable invite URL including the partner CLID and room/invite code across standard parameters.
  String buildInviteUrl({String? roomCode}) {
    final base = launchUrl;
    if (roomCode == null || roomCode.trim().isEmpty) return base;
    final trimmed = roomCode.trim();
    final uri = Uri.tryParse(base);
    if (uri == null) return base;
    final queryParams = Map<String, String>.from(uri.queryParameters);
    // Playgama export wrapper specifically forwards 'multiplayer_room' and 'payload' to the inner game iframe
    queryParams['multiplayer_room'] = trimmed;
    queryParams['payload'] = trimmed;
    // Common HTML5 game room/lobby parameters
    queryParams['room'] = trimmed;
    queryParams['roomCode'] = trimmed;
    queryParams['code'] = trimmed;
    queryParams['roomId'] = trimmed;
    queryParams['lobby'] = trimmed;
    queryParams['server'] = trimmed;
    final withQuery = uri.replace(queryParameters: queryParams).toString();
    // Also append hash fragment for client-side single page HTML5 game engines
    return '$withQuery#room=$trimmed&multiplayer_room=$trimmed&code=$trimmed&payload=$trimmed';
  }

  /// Factory constructor to parse Playgama catalog hit JSON
  factory GameModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id']?.toString() ?? '';
    final rawSlug = json['slug']?.toString() ?? '';
    final rawTitle = json['title']?.toString() ?? 'Untitled Game';
    final rawDesc = json['description']?.toString() ?? '';
    final rawHowTo = json['howToPlayText']?.toString() ?? '';
    final rawGameUrl = json['gameURL']?.toString() ?? '';
    final rawPgUrl = json['playgamaGameUrl']?.toString() ?? '';

    // Images parsing
    String thumb = '';
    String icon = '';
    if (json['images'] is List) {
      final imgList = json['images'] as List;
      if (imgList.isNotEmpty) {
        thumb = imgList[0]?.toString() ?? '';
        if (imgList.length > 1) {
          icon = imgList[1]?.toString() ?? '';
        } else {
          icon = thumb;
        }
      }
    }

    // Genres & Tags
    final List<String> genreList = [];
    if (json['genres'] is List) {
      for (final g in json['genres']) {
        if (g is Map && g['name'] != null) {
          genreList.add(g['name'].toString());
        } else if (g is String) {
          genreList.add(g);
        }
      }
    }

    final List<String> tagList = [];
    if (json['tags'] is List) {
      for (final t in json['tags']) {
        if (t is Map && t['name'] != null) {
          tagList.add(t['name'].toString());
        } else if (t is String) {
          tagList.add(t);
        }
      }
    }

    // Supported languages
    final List<String> languages = [];
    if (json['supportedLanguages'] is List) {
      for (final l in json['supportedLanguages']) {
        languages.add(l.toString());
      }
    }

    // Orientation
    GameOrientation orient = GameOrientation.any;
    if (json['screenOrientation'] is Map) {
      final so = json['screenOrientation'] as Map;
      final isH = so['horizontal'] == true;
      final isV = so['vertical'] == true;
      if (isH && !isV) {
        orient = GameOrientation.landscape;
      } else if (!isH && isV) {
        orient = GameOrientation.portrait;
      } else {
        orient = GameOrientation.any;
      }
    }

    final bool isMobile = json['mobileReady'] != null;
    final bool hasIap = json['inGamePurchases']?.toString().toLowerCase() == 'yes';

    // Rigorous classification logic
    final classification = _classifyGame(rawId, rawTitle, rawDesc, rawHowTo, genreList, tagList);

    return GameModel(
      id: rawId,
      slug: rawSlug,
      title: rawTitle,
      description: rawDesc,
      howToPlayText: rawHowTo,
      gameUrl: rawGameUrl,
      playgamaGameUrl: rawPgUrl,
      thumbUrl: thumb,
      iconUrl: icon.isNotEmpty ? icon : thumb,
      genres: genreList,
      tags: tagList,
      orientation: orient,
      mobileReady: isMobile,
      hasInAppPurchases: hasIap,
      supportedLanguages: languages,
      multiplayerType: classification.type,
      isMultiplayerVerified: classification.isVerified,
      supportsPrivateRooms: classification.supportsPrivateRooms,
      supportsRoomCode: classification.supportsRoomCode,
      maxPlayers: classification.maxPlayers,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'slug': slug,
      'title': title,
      'description': description,
      'howToPlayText': howToPlayText,
      'gameURL': gameUrl,
      'playgamaGameUrl': playgamaGameUrl,
      'thumbUrl': thumbUrl,
      'iconUrl': iconUrl,
      'genres': genres,
      'tags': tags,
      'orientation': orientation.name,
      'mobileReady': mobileReady,
      'hasInAppPurchases': hasInAppPurchases,
      'supportedLanguages': supportedLanguages,
      'multiplayerType': multiplayerType.name,
      'isMultiplayerVerified': isMultiplayerVerified,
      'supportsPrivateRooms': supportsPrivateRooms,
      'supportsRoomCode': supportsRoomCode,
      'maxPlayers': maxPlayers,
    };
  }

  static _GameClassification _classifyGame(
    String id,
    String title,
    String description,
    String howToPlay,
    List<String> genres,
    List<String> tags,
  ) {
    // 1. Explicitly verified candidates
    switch (id) {
      case '127103': // Hatch or Steal: Online
        return const _GameClassification(
          type: GameMultiplayerType.verifiedPrivateRoom,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 6,
        );
      case '126144': // Reversi Classic
        return const _GameClassification(
          type: GameMultiplayerType.verifiedOnlineMultiplayer,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 2,
        );
      case '123228': // Racing: Online!
        return const _GameClassification(
          type: GameMultiplayerType.verifiedFriendInvite,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: false,
          maxPlayers: 8,
        );
      case '141636': // Zomboblox 2: Real Online
        return const _GameClassification(
          type: GameMultiplayerType.verifiedOnlineMultiplayer,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 4,
        );
      case '125816': // Slime Heroes
        return const _GameClassification(
          type: GameMultiplayerType.verifiedOnlineMultiplayer,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 4,
        );
      case '118562': // Draw and Guess Online
        return const _GameClassification(
          type: GameMultiplayerType.verifiedPrivateRoom,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 8,
        );
      case '124658': // BOMB PONG: ONLINE
        return const _GameClassification(
          type: GameMultiplayerType.verifiedPrivateRoom,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: false,
          maxPlayers: 2,
        );
      case '125704': // LetterHold
        return const _GameClassification(
          type: GameMultiplayerType.verifiedFriendInvite,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 4,
        );
      case '111546': // Domino Online Multiplayer
        return const _GameClassification(
          type: GameMultiplayerType.verifiedFriendInvite,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: false,
          maxPlayers: 4,
        );
      case '118817': // Chess Online Playing
        return const _GameClassification(
          type: GameMultiplayerType.verifiedPrivateRoom,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 2,
        );
      case '124108': // 3D Chess - Arcane Edition
        return const _GameClassification(
          type: GameMultiplayerType.verifiedPrivateRoom,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 2,
        );
      case '127198': // Clankmates
        return const _GameClassification(
          type: GameMultiplayerType.verifiedPrivateRoom,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: true,
          maxPlayers: 4,
        );
      case '111579': // Chess Online Multiplayer
      case '111547': // English Checkers Online Multiplayer
        return const _GameClassification(
          type: GameMultiplayerType.verifiedFriendInvite,
          isVerified: true,
          supportsPrivateRooms: true,
          supportsRoomCode: false,
          maxPlayers: 2,
        );
      case '122769': // Soccer Random
      case '122770': // Basket Random
      case '114034': // Basketball Stars
      case '118865': // Escape School Duel
      case '115751': // Stickman Kombat 2D
      case '114658': // 2 Player Games Mini Games
        return const _GameClassification(
          type: GameMultiplayerType.localTwoPlayer,
          isVerified: true,
          supportsPrivateRooms: false,
          supportsRoomCode: false,
          maxPlayers: 2,
        );
    }

    // 2. Heuristic scan of text & tags
    final combinedText = '${title.toLowerCase()} ${description.toLowerCase()} ${howToPlay.toLowerCase()} ${genres.join(' ').toLowerCase()} ${tags.join(' ').toLowerCase()}';

    if (combinedText.contains('private room') ||
        combinedText.contains('create a room') ||
        combinedText.contains('room code') ||
        combinedText.contains('private online room')) {
      return const _GameClassification(
        type: GameMultiplayerType.verifiedPrivateRoom,
        isVerified: false, // Mark candidate until tested
        supportsPrivateRooms: true,
        supportsRoomCode: true,
        maxPlayers: 4,
      );
    }

    if (combinedText.contains('invite friend') ||
        combinedText.contains('invite your friend') ||
        combinedText.contains('play with friend') ||
        combinedText.contains('with a friend') ||
        combinedText.contains('challenge your friend')) {
      return const _GameClassification(
        type: GameMultiplayerType.verifiedFriendInvite,
        isVerified: false,
        supportsPrivateRooms: true,
        supportsRoomCode: false,
        maxPlayers: 2,
      );
    }

    if (combinedText.contains('2 player') ||
        combinedText.contains('two player') ||
        combinedText.contains('2-player') ||
        combinedText.contains('two-player') ||
        combinedText.contains('same device')) {
      return const _GameClassification(
        type: GameMultiplayerType.localTwoPlayer,
        isVerified: false,
        supportsPrivateRooms: false,
        supportsRoomCode: false,
        maxPlayers: 2,
      );
    }

    if (combinedText.contains('online multiplayer') ||
        combinedText.contains('real online') ||
        combinedText.contains('pvp online') ||
        combinedText.contains('online co-op')) {
      return const _GameClassification(
        type: GameMultiplayerType.verifiedOnlineMultiplayer,
        isVerified: false,
        supportsPrivateRooms: false,
        supportsRoomCode: false,
        maxPlayers: 4,
      );
    }

    if (genres.any((g) => g.toLowerCase() == 'multiplayer')) {
      return const _GameClassification(
        type: GameMultiplayerType.publicMatchmakingOnly,
        isVerified: false,
        supportsPrivateRooms: false,
        supportsRoomCode: false,
        maxPlayers: 2,
      );
    }

    return const _GameClassification(
      type: GameMultiplayerType.singlePlayer,
      isVerified: false,
      supportsPrivateRooms: false,
      supportsRoomCode: false,
      maxPlayers: 1,
    );
  }
}

class _GameClassification {
  final GameMultiplayerType type;
  final bool isVerified;
  final bool supportsPrivateRooms;
  final bool supportsRoomCode;
  final int maxPlayers;

  const _GameClassification({
    required this.type,
    required this.isVerified,
    required this.supportsPrivateRooms,
    required this.supportsRoomCode,
    required this.maxPlayers,
  });
}
