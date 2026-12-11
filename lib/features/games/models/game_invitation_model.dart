import 'game_model.dart';

/// Represents a game invitation sent between users in a ZEV chat conversation.
class GameInvitationModel {
  final String id;
  final String? sessionId;
  final String gameId;
  final String gameTitle;
  final String gameCoverUrl;
  final String senderId;
  final String senderName;
  final String? senderAvatar;
  final String recipientId;
  final String conversationId;
  final String status; // 'pending' | 'accepted' | 'declined' | 'expired'
  final String? roomCode;
  final String? externalRoomUrl;
  final GameMultiplayerType multiplayerType;
  final DateTime createdAt;
  final DateTime expiresAt;

  const GameInvitationModel({
    required this.id,
    this.sessionId,
    required this.gameId,
    required this.gameTitle,
    required this.gameCoverUrl,
    required this.senderId,
    this.senderName = 'Friend',
    this.senderAvatar,
    required this.recipientId,
    required this.conversationId,
    this.status = 'pending',
    this.roomCode,
    this.externalRoomUrl,
    this.multiplayerType = GameMultiplayerType.verifiedPrivateRoom,
    required this.createdAt,
    required this.expiresAt,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get isPending => status == 'pending' && !isExpired;
  bool get isAccepted => status == 'accepted';
  bool get isDeclined => status == 'declined';

  factory GameInvitationModel.fromJson(Map<String, dynamic> json) {
    GameMultiplayerType mpType = GameMultiplayerType.verifiedPrivateRoom;
    try {
      mpType = GameMultiplayerType.values.firstWhere(
        (e) => e.name == json['multiplayer_type'],
        orElse: () => GameMultiplayerType.verifiedPrivateRoom,
      );
    } catch (_) {}

    return GameInvitationModel(
      id: json['id']?.toString() ?? '',
      sessionId: json['session_id']?.toString(),
      gameId: json['game_id']?.toString() ?? '',
      gameTitle: json['game_title']?.toString() ?? 'ZEV Game',
      gameCoverUrl: json['game_cover_url']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? 'Friend',
      senderAvatar: json['sender_avatar']?.toString(),
      recipientId: json['recipient_id']?.toString() ?? '',
      conversationId: json['conversation_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      roomCode: json['room_code']?.toString(),
      externalRoomUrl: json['external_room_url']?.toString(),
      multiplayerType: mpType,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString()) ??
              DateTime.now().add(const Duration(hours: 24))
          : DateTime.now().add(const Duration(hours: 24)),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'session_id': sessionId,
      'game_id': gameId,
      'game_title': gameTitle,
      'game_cover_url': gameCoverUrl,
      'sender_id': senderId,
      'sender_name': senderName,
      'sender_avatar': senderAvatar,
      'recipient_id': recipientId,
      'conversation_id': conversationId,
      'status': status,
      'room_code': roomCode,
      'external_room_url': externalRoomUrl,
      'multiplayer_type': multiplayerType.name,
      'created_at': createdAt.toIso8601String(),
      'expires_at': expiresAt.toIso8601String(),
    };
  }
}
