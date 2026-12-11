import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/zev_rtc_service.dart';
import '../models/voice_stage_model.dart';

/// Service managing Clubhouse-style Live Voice Rooms with an audio stage,
/// Agora RTC audio broadcasting, and Supabase Realtime hand-raising coordination.
class VoiceStageService {
  VoiceStageService._();
  static final VoiceStageService instance = VoiceStageService._();

  SupabaseClient get _supabase => Supabase.instance.client;
  String? get currentUserId => _supabase.auth.currentUser?.id;

  RtcEngine? _rtcEngine;
  RealtimeChannel? _stageChannel;

  /// Derive stable 32-bit integer Agora UID from a user UUID string
  int deriveAgoraUid(String uid) {
    if (uid.isEmpty) return 1000 + (DateTime.now().millisecond % 9000);
    var hash = 0;
    for (var i = 0; i < uid.length; i++) {
      hash = (31 * hash + uid.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return (hash % 89999999) + 10000000;
  }

  /// Create a new Live Voice Stage Room in Supabase
  Future<VoiceStageRoom> createVoiceRoom({
    required String title,
    String? topic,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw Exception('User not authenticated');

    // Fetch user profile for host metadata
    final profileRes = await _supabase
        .from('profiles')
        .select('id, full_name, username, avatar_url')
        .eq('id', userId)
        .maybeSingle();

    final hostName = profileRes?['full_name']?.toString() ??
        profileRes?['username']?.toString() ??
        'Host';
    final hostAvatar = profileRes?['avatar_url']?.toString();

    final roomData = {
      'host_id': userId,
      'title': title,
      'description': topic ?? 'Live Voice Discussion',
      'category': 'Voice Stage',
      'status': 'live',
      'started_at': DateTime.now().toIso8601String(),
      'viewer_count': 1,
      'channel_name': 'voice_${DateTime.now().millisecondsSinceEpoch}',
    };

    final inserted = await _supabase
        .from('live_streams')
        .insert(roomData)
        .select()
        .single();

    return VoiceStageRoom(
      id: inserted['id'].toString(),
      title: title,
      topic: topic,
      hostId: userId,
      hostName: hostName,
      hostAvatar: hostAvatar,
      channelName: inserted['channel_name']?.toString() ?? inserted['id'].toString(),
      status: 'live',
      startedAt: DateTime.now(),
      totalParticipants: 1,
    );
  }

  /// Fetch active voice stages
  Future<List<VoiceStageRoom>> fetchActiveVoiceStages() async {
    try {
      final res = await _supabase
          .from('live_streams')
          .select()
          .eq('status', 'live')
          .eq('category', 'Voice Stage')
          .order('started_at', ascending: false)
          .limit(30);

      final List<VoiceStageRoom> rooms = [];
      for (final raw in (res as List)) {
        final hostId = raw['host_id']?.toString() ?? '';
        var hostName = 'Host';
        String? hostAvatar;

        if (hostId.isNotEmpty) {
          final p = await _supabase
              .from('profiles')
              .select('full_name, username, avatar_url')
              .eq('id', hostId)
              .maybeSingle();
          if (p != null) {
            hostName = p['full_name']?.toString() ?? p['username']?.toString() ?? 'Host';
            hostAvatar = p['avatar_url']?.toString();
          }
        }

        rooms.add(VoiceStageRoom(
          id: raw['id'].toString(),
          title: raw['title']?.toString() ?? 'Voice Stage',
          topic: raw['description']?.toString(),
          hostId: hostId,
          hostName: hostName,
          hostAvatar: hostAvatar,
          channelName: raw['channel_name']?.toString() ?? raw['id'].toString(),
          status: raw['status']?.toString() ?? 'live',
          startedAt: raw['started_at'] != null
              ? (DateTime.tryParse(raw['started_at'].toString()) ?? DateTime.now())
              : DateTime.now(),
          totalParticipants: (raw['viewer_count'] is num)
              ? (raw['viewer_count'] as num).toInt()
              : 1,
        ));
      }
      return rooms;
    } catch (e) {
      debugPrint('[VoiceStageService] fetchActiveVoiceStages error: $e');
      return [];
    }
  }

  /// Initialize Agora RTC audio engine for a voice stage
  Future<RtcEngine> initializeAgoraAudio({
    required String channelName,
    required bool isSpeakerOrHost,
    required void Function(int uid, int volume) onSpeakerVolume,
    required VoidCallback onJoinedSuccess,
  }) async {
    // 1. Fetch credentials from ZevRtcService
    final creds = await ZevRtcService.instance.fetchLiveToken(streamId: channelName);

    // 2. Initialize Agora engine
    final engine = createAgoraRtcEngine();
    await engine.initialize(
      RtcEngineContext(
        appId: creds.appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        audioScenario: AudioScenarioType.audioScenarioGameStreaming,
      ),
    );

    // 3. Audio only configurations
    await engine.disableVideo();
    await engine.enableAudio();
    await engine.setDefaultAudioRouteToSpeakerphone(true);

    // 4. Set Client Role
    final role = isSpeakerOrHost
        ? ClientRoleType.clientRoleBroadcaster
        : ClientRoleType.clientRoleAudience;
    await engine.setClientRole(role: role);

    // 5. Enable Volume Indication for pulsating speaker rings
    await engine.enableAudioVolumeIndication(
      interval: 250,
      smooth: 3,
      reportVad: true,
    );

    // 6. Register Event Handlers
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          debugPrint('[VoiceStageService] Successfully joined audio stage: ${connection.channelId}');
          onJoinedSuccess();
        },
        onAudioVolumeIndication: (
          RtcConnection connection,
          List<AudioVolumeInfo> speakers,
          int totalVolume,
          int speakerNumber,
        ) {
          for (final speaker in speakers) {
            final uid = speaker.uid ?? 0;
            final vol = speaker.volume ?? 0;
            onSpeakerVolume(uid, vol);
          }
        },
        onError: (ErrorCodeType err, String msg) {
          debugPrint('[VoiceStageService] Agora Error: $err, $msg');
        },
      ),
    );

    // 7. Join Channel
    final myUid = deriveAgoraUid(currentUserId ?? '');
    await engine.joinChannel(
      token: creds.token,
      channelId: creds.channelName.isNotEmpty ? creds.channelName : channelName,
      uid: myUid,
      options: ChannelMediaOptions(
        clientRoleType: role,
        publishMicrophoneTrack: isSpeakerOrHost,
        autoSubscribeAudio: true,
      ),
    );

    _rtcEngine = engine;
    return engine;
  }

  /// Change Agora Client Role dynamically (e.g. promoting from listener to speaker)
  Future<void> updateClientRole({
    required bool isSpeaker,
    required bool isMuted,
  }) async {
    final engine = _rtcEngine;
    if (engine == null) return;

    if (isSpeaker) {
      await engine.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      await engine.muteLocalAudioStream(isMuted);
      await engine.updateChannelMediaOptions(
        const ChannelMediaOptions(
          publishMicrophoneTrack: true,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
        ),
      );
    } else {
      await engine.muteLocalAudioStream(true);
      await engine.setClientRole(role: ClientRoleType.clientRoleAudience);
      await engine.updateChannelMediaOptions(
        const ChannelMediaOptions(
          publishMicrophoneTrack: false,
          clientRoleType: ClientRoleType.clientRoleAudience,
        ),
      );
    }
  }

  /// Toggle local microphone mute
  Future<void> toggleMicrophone(bool isMuted) async {
    final engine = _rtcEngine;
    if (engine == null) return;
    await engine.muteLocalAudioStream(isMuted);
  }

  /// Leave the active voice stage and release Agora RTC
  Future<void> leaveVoiceStage() async {
    try {
      final channel = _stageChannel;
      _stageChannel = null;
      if (channel != null) {
        unawaited(channel.unsubscribe());
      }

      final engine = _rtcEngine;
      _rtcEngine = null;
      if (engine != null) {
        await engine.leaveChannel();
        await engine.release();
      }
    } catch (e) {
      debugPrint('[VoiceStageService] leaveVoiceStage notice: $e');
    }
  }
}
