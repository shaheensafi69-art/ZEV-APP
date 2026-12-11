import 'game_model.dart';

/// Represents an active or pending multiplayer game session in ZEV.
class GameSessionModel {
  final String id;
  final String gameId;
  final String creatorId;
  final String? roomCode;
  final String? externalRoomUrl;
  final GameMultiplayerType multiplayerType;
  final String status; // 'waiting' | 'active' | 'ended' | 'cancelled'
  final int maxPlayers;
  final DateTime createdAt;
  final DateTime? expiresAt;

  const GameSessionModel({
    required this.id,
    required this.gameId,
    required this.creatorId,
    this.roomCode,
    this.externalRoomUrl,
    required this.multiplayerType,
    this.status = 'waiting',
    this.maxPlayers = 2,
    required this.createdAt,
    this.expiresAt,
  });

  factory GameSessionModel.fromJson(Map<String, dynamic> json) {
    GameMultiplayerType mpType = GameMultiplayerType.unknown;
    try {
      mpType = GameMultiplayerType.values.firstWhere(
        (e) => e.name == json['multiplayer_type'],
        orElse: () => GameMultiplayerType.unknown,
      );
    } catch (_) {}

    return GameSessionModel(
      id: json['id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      creatorId: json['creator_id']?.toString() ?? '',
      roomCode: json['room_code']?.toString(),
      externalRoomUrl: json['external_room_url']?.toString(),
      multiplayerType: mpType,
      status: json['status']?.toString() ?? 'waiting',
      maxPlayers: json['max_players'] is int ? json['max_players'] : 2,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'creator_id': creatorId,
      'room_code': roomCode,
      'external_room_url': externalRoomUrl,
      'multiplayer_type': multiplayerType.name,
      'status': status,
      'max_players': maxPlayers,
      'created_at': createdAt.toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
    };
  }
}
