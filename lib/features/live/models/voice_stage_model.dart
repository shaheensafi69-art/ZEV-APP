import 'package:flutter/foundation.dart';

/// Roles on the live voice stage
enum VoiceStageRole {
  host,
  speaker,
  listener,
}

/// A participant inside a live voice room
@immutable
class VoiceStageParticipant {
  final String userId;
  final String displayName;
  final String username;
  final String? avatarUrl;
  final VoiceStageRole role;
  final bool isMuted;
  final bool isSpeaking;
  final int audioVolume; // 0..255
  final int agoraUid;
  final DateTime? handRaisedAt;

  const VoiceStageParticipant({
    required this.userId,
    required this.displayName,
    required this.username,
    this.avatarUrl,
    required this.role,
    this.isMuted = false,
    this.isSpeaking = false,
    this.audioVolume = 0,
    required this.agoraUid,
    this.handRaisedAt,
  });

  bool get isHost => role == VoiceStageRole.host;
  bool get isSpeaker => role == VoiceStageRole.speaker;
  bool get isListener => role == VoiceStageRole.listener;
  bool get hasHandRaised => handRaisedAt != null;

  VoiceStageParticipant copyWith({
    String? userId,
    String? displayName,
    String? username,
    String? avatarUrl,
    VoiceStageRole? role,
    bool? isMuted,
    bool? isSpeaking,
    int? audioVolume,
    int? agoraUid,
    DateTime? handRaisedAt,
    bool clearHandRaised = false,
  }) {
    return VoiceStageParticipant(
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      role: role ?? this.role,
      isMuted: isMuted ?? this.isMuted,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      audioVolume: audioVolume ?? this.audioVolume,
      agoraUid: agoraUid ?? this.agoraUid,
      handRaisedAt: clearHandRaised ? null : (handRaisedAt ?? this.handRaisedAt),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'display_name': displayName,
      'username': username,
      'avatar_url': avatarUrl,
      'role': role.name,
      'is_muted': isMuted,
      'is_speaking': isSpeaking,
      'agora_uid': agoraUid,
      'hand_raised_at': handRaisedAt?.toIso8601String(),
    };
  }

  factory VoiceStageParticipant.fromJson(Map<String, dynamic> json) {
    VoiceStageRole parsedRole;
    switch (json['role']) {
      case 'host':
        parsedRole = VoiceStageRole.host;
        break;
      case 'speaker':
        parsedRole = VoiceStageRole.speaker;
        break;
      default:
        parsedRole = VoiceStageRole.listener;
    }

    return VoiceStageParticipant(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'User',
      username: json['username']?.toString() ?? '',
      avatarUrl: json['avatar_url']?.toString(),
      role: parsedRole,
      isMuted: json['is_muted'] == true,
      isSpeaking: json['is_speaking'] == true,
      agoraUid: (json['agora_uid'] is num) ? (json['agora_uid'] as num).toInt() : 0,
      handRaisedAt: json['hand_raised_at'] != null
          ? DateTime.tryParse(json['hand_raised_at'].toString())
          : null,
    );
  }
}

/// A Live Voice Stage Room
@immutable
class VoiceStageRoom {
  final String id;
  final String title;
  final String? topic;
  final String hostId;
  final String hostName;
  final String? hostAvatar;
  final String channelName;
  final String status; // 'live' or 'ended'
  final DateTime startedAt;
  final int totalParticipants;

  const VoiceStageRoom({
    required this.id,
    required this.title,
    this.topic,
    required this.hostId,
    required this.hostName,
    this.hostAvatar,
    required this.channelName,
    this.status = 'live',
    required this.startedAt,
    this.totalParticipants = 1,
  });

  bool get isLive => status == 'live';

  factory VoiceStageRoom.fromJson(Map<String, dynamic> json) {
    return VoiceStageRoom(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Voice Stage',
      topic: json['topic']?.toString(),
      hostId: json['host_id']?.toString() ?? '',
      hostName: json['host_name']?.toString() ?? 'Host',
      hostAvatar: json['host_avatar']?.toString(),
      channelName: json['channel_name']?.toString() ?? json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'live',
      startedAt: json['started_at'] != null
          ? (DateTime.tryParse(json['started_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      totalParticipants: (json['participant_count'] is num)
          ? (json['participant_count'] as num).toInt()
          : 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'topic': topic,
      'host_id': hostId,
      'host_name': hostName,
      'host_avatar': hostAvatar,
      'channel_name': channelName,
      'status': status,
      'started_at': startedAt.toIso8601String(),
      'participant_count': totalParticipants,
    };
  }
}
