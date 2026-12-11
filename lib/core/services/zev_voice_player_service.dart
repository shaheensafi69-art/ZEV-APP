import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Data class holding live global voice playback state.
class ZevVoicePlaybackState {
  final String audioUrl;
  final String messageId;
  final String senderName;
  final String senderAvatar;
  final String conversationId;
  final Duration currentPosition;
  final Duration totalDuration;
  final PlayerState playerState;
  final double playbackSpeed;

  const ZevVoicePlaybackState({
    required this.audioUrl,
    required this.messageId,
    required this.senderName,
    required this.senderAvatar,
    required this.conversationId,
    required this.currentPosition,
    required this.totalDuration,
    required this.playerState,
    this.playbackSpeed = 1.0,
  });

  bool get isPlaying => playerState == PlayerState.playing;

  ZevVoicePlaybackState copyWith({
    String? audioUrl,
    String? messageId,
    String? senderName,
    String? senderAvatar,
    String? conversationId,
    Duration? currentPosition,
    Duration? totalDuration,
    PlayerState? playerState,
    double? playbackSpeed,
  }) {
    return ZevVoicePlaybackState(
      audioUrl: audioUrl ?? this.audioUrl,
      messageId: messageId ?? this.messageId,
      senderName: senderName ?? this.senderName,
      senderAvatar: senderAvatar ?? this.senderAvatar,
      conversationId: conversationId ?? this.conversationId,
      currentPosition: currentPosition ?? this.currentPosition,
      totalDuration: totalDuration ?? this.totalDuration,
      playerState: playerState ?? this.playerState,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
    );
  }
}

/// Global Voice Player Service for ZEV.
/// Manages unified voice message playback across the entire app so audio never stops
/// unexpectedly when switching tabs or backing out of a conversation.
class ZevVoicePlayerService {
  ZevVoicePlayerService._() {
    _initListeners();
  }
  static final ZevVoicePlayerService instance = ZevVoicePlayerService._();

  final AudioPlayer _player = AudioPlayer();

  final ValueNotifier<ZevVoicePlaybackState?> activeStateNotifier =
      ValueNotifier<ZevVoicePlaybackState?>(null);

  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _stateSub;
  StreamSubscription? _completeSub;

  void _initListeners() {
    _posSub = _player.onPositionChanged.listen((pos) {
      final current = activeStateNotifier.value;
      if (current != null) {
        activeStateNotifier.value = current.copyWith(currentPosition: pos);
      }
    });

    _durSub = _player.onDurationChanged.listen((dur) {
      final current = activeStateNotifier.value;
      if (current != null && dur.inMilliseconds > 0) {
        activeStateNotifier.value = current.copyWith(totalDuration: dur);
      }
    });

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      final current = activeStateNotifier.value;
      if (current != null) {
        activeStateNotifier.value = current.copyWith(playerState: state);
      }
    });

    _completeSub = _player.onPlayerComplete.listen((_) {
      final current = activeStateNotifier.value;
      if (current != null) {
        activeStateNotifier.value = current.copyWith(
          playerState: PlayerState.stopped,
          currentPosition: Duration.zero,
        );
      }
    });
  }

  /// Returns true if the messageId is currently playing or loaded in the global player.
  bool isCurrentPlaying(String messageId) {
    return activeStateNotifier.value?.messageId == messageId;
  }

  /// Starts or resumes voice note playback.
  Future<void> playVoice({
    required String audioUrl,
    required String messageId,
    required String senderName,
    required String senderAvatar,
    required String conversationId,
    Duration? initialDuration,
  }) async {
    final current = activeStateNotifier.value;

    if (current != null && current.messageId == messageId) {
      // Toggle if already loaded
      if (current.isPlaying) {
        await _player.pause();
      } else {
        await _player.resume();
      }
      return;
    }

    // New audio track
    await _player.stop();
    final speed = current?.playbackSpeed ?? 1.0;

    activeStateNotifier.value = ZevVoicePlaybackState(
      audioUrl: audioUrl,
      messageId: messageId,
      senderName: senderName.isNotEmpty ? senderName : 'Voice Message',
      senderAvatar: senderAvatar,
      conversationId: conversationId,
      currentPosition: Duration.zero,
      totalDuration: initialDuration ?? Duration.zero,
      playerState: PlayerState.playing,
      playbackSpeed: speed,
    );

    if (!kIsWeb && !audioUrl.startsWith('http://') && !audioUrl.startsWith('https://') && !audioUrl.startsWith('blob:')) {
      await _player.play(DeviceFileSource(audioUrl));
    } else {
      await _player.play(UrlSource(audioUrl));
    }
    if (speed != 1.0) {
      await _player.setPlaybackRate(speed);
    }
  }

  Future<void> togglePlayPause() async {
    final current = activeStateNotifier.value;
    if (current == null) return;

    if (current.isPlaying) {
      await _player.pause();
    } else {
      await _player.resume();
    }
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> resume() async {
    await _player.resume();
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  Future<void> cycleSpeed() async {
    final current = activeStateNotifier.value;
    if (current == null) return;

    double nextSpeed = 1.0;
    if (current.playbackSpeed == 1.0) {
      nextSpeed = 1.5;
    } else if (current.playbackSpeed == 1.5) {
      nextSpeed = 2.0;
    } else {
      nextSpeed = 1.0;
    }

    activeStateNotifier.value = current.copyWith(playbackSpeed: nextSpeed);
    await _player.setPlaybackRate(nextSpeed);
  }

  Future<void> stop() async {
    await _player.stop();
    activeStateNotifier.value = null;
  }

  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
  }
}
