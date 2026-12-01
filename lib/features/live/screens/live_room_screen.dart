import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/social_graph_service.dart';
import '../../../core/services/zev_rtc_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/utils/time_ago.dart';
import '../../../core/widgets/zev_cached_image.dart';
import '../../profile/screens/profile_screen.dart';
import '../../profile/screens/zev_coins_screen.dart';

class _FloatingReaction {
  final String id;
  final String emoji;
  final double leftFraction;

  _FloatingReaction({
    required this.id,
    required this.emoji,
    required this.leftFraction,
  });
}

class _FlyingHeartItem {
  final String id;
  final Offset position;
  final Color color;
  final double size;
  final double angle;
  final double drift;

  _FlyingHeartItem({
    required this.id,
    required this.position,
    required this.color,
    this.size = 36.0,
    required this.angle,
    required this.drift,
  });
}

/// Interactive ZEV Live Video, Audio & Real-Time Chat Room (Agora RTC + Supabase Realtime).
/// 100% Light Clearmorphic interface with live Agora broadcasting, audience playback,
/// real-time comments, emoji reactions, live participant presence, and host termination.
class LiveRoomScreen extends StatefulWidget {
  final Map<String, dynamic> stream;
  final Map<String, dynamic> hostProfile;
  final bool isHost;

  const LiveRoomScreen({
    super.key,
    required this.stream,
    required this.hostProfile,
    this.isHost = false,
  });

  static Future<void> open(
    BuildContext context, {
    required Map<String, dynamic> stream,
    required Map<String, dynamic> hostProfile,
    bool isHost = false,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveRoomScreen(
          stream: stream,
          hostProfile: hostProfile,
          isHost: isHost,
        ),
      ),
    );
  }

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _commentCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _random = math.Random();

  late final AnimationController _pulseCtrl;
  final Map<int, VideoViewController> _remoteBroadcasters = {};
  bool _isPkMatchActive = false;
  int _pkRedScore = 0;
  int _pkBlueScore = 0;
  int _pkTimeRemaining = 180; // 03:00 standard battle
  Timer? _pkTimer;
  Map<String, dynamic>? _pkOpponentProfile;
  int _hostWinStreak = 0;
  int _opponentWinStreak = 0;
  String? _pkBattleResult;
  bool _isFollowingHost = false;

  // Stage Guest & Multi-Guest state (100+ room capacity)
  bool _isGuestOnStage = false;
  bool _hasPendingStageRequest = false;
  final List<Map<String, dynamic>> _stageRequests = [];
  final List<Map<String, dynamic>> _audioGuests = [];

  // Floating Sleek Toast State (Top-positioned, non-blocking)
  String? _activeToastMessage;
  bool _activeToastIsError = false;
  Timer? _activeToastTimer;

  // Processed Gift Ids to prevent duplicate processing / double scoring
  final Set<String> _processedGiftIds = {};

  // Stream Total Coins & Leaderboard
  int _streamTotalCoins = 0;

  String _formatCoins(int amount) {
    if (amount >= 1000000) {
      final val = (amount / 1000000.0).toStringAsFixed(1);
      return '${val.replaceAll('.0', '')}M';
    }
    if (amount >= 1000) {
      final val = (amount / 1000.0).toStringAsFixed(1);
      return '${val.replaceAll('.0', '')}K';
    }
    return amount.toString();
  }

  Future<void> _fetchStreamTotalCoins() async {
    if (_streamId.isEmpty) return;
    try {
      final res = await _supabase
          .from('live_streams')
          .select('total_coins')
          .eq('id', _streamId)
          .maybeSingle();
      if (res != null && mounted) {
        final coins = (res['total_coins'] as num?)?.toInt() ?? 0;
        setState(() => _streamTotalCoins = coins);
      }
    } catch (e) {
      debugPrint('[LiveRoom] Error fetching stream total coins: $e');
    }
  }

  Future<void> _loadPendingStageRequests() async {
    if (!widget.isHost || _streamId.isEmpty) return;
    try {
      final res = await _supabase
          .from('live_stage_requests')
          .select()
          .eq('stream_id', _streamId)
          .eq('status', 'pending')
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          _stageRequests.clear();
          for (final row in res) {
            _stageRequests.add(Map<String, dynamic>.from(row));
          }
        });
      }
    } catch (e) {
      debugPrint('[LiveRoom] Error loading pending stage requests: $e');
    }
  }

  Future<void> _checkMyStageRequestStatus() async {
    final myUid = _supabase.auth.currentUser?.id;
    if (myUid == null || widget.isHost || _streamId.isEmpty) return;
    try {
      final res = await _supabase
          .from('live_stage_requests')
          .select()
          .eq('stream_id', _streamId)
          .eq('user_id', myUid)
          .maybeSingle();
      if (res != null && mounted) {
        final status = res['status']?.toString();
        setState(() {
          _hasPendingStageRequest = (status == 'pending');
        });
        if (status == 'accepted' && !_isGuestOnStage) {
          unawaited(_becomeStageGuest());
        }
      }
    } catch (_) {}
  }

  RenderModeType get _effectiveRenderMode {
    if (_isCurrentStreamLandscape ||
        _isRemoteLandscape ||
        (widget.isHost && kIsWeb)) {
      return RenderModeType.renderModeFit;
    }
    if (kIsWeb) return RenderModeType.renderModeFit;
    if (!mounted) return RenderModeType.renderModeHidden;
    final size = MediaQuery.sizeOf(context);
    return (size.width > 700 || size.aspectRatio > 1.0)
        ? RenderModeType.renderModeFit
        : RenderModeType.renderModeHidden;
  }

  // Realtime Gift Celebration Banner
  Map<String, dynamic>? _activeGiftBanner;
  Timer? _giftBannerTimer;
  int _myCoinsBalance = 0;

  Future<void> _fetchMyCoinsBalance() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final res = await _supabase
          .from('profiles')
          .select('coins_balance')
          .eq('id', uid)
          .maybeSingle();
      if (res != null && mounted) {
        setState(() {
          _myCoinsBalance = (res['coins_balance'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (_) {}
  }

  static const List<Map<String, dynamic>> _availableGifts = [
    {'id': 'rose', 'name': 'Rose', 'emoji': '🌹', 'coins': 1},
    {'id': 'heart', 'name': 'Heart Gem', 'emoji': '💖', 'coins': 5},
    {'id': 'diamond', 'name': 'Diamond', 'emoji': '💎', 'coins': 20},
    {'id': 'car', 'name': 'Supercar', 'emoji': '🏎️', 'coins': 100},
    {'id': 'crown', 'name': 'Royal Crown', 'emoji': '👑', 'coins': 250},
    {'id': 'rocket', 'name': 'Space Rocket', 'emoji': '🚀', 'coins': 500},
    {'id': 'lion', 'name': 'Golden Lion', 'emoji': '🦁', 'coins': 1000},
    {'id': 'dragon', 'name': 'Mythic Dragon', 'emoji': '🐉', 'coins': 2500},
  ];

  late final String _streamId;
  late String _status;
  late int _viewerCount;
  late int _peakViewerCount;
  String? _joinError;

  bool _isLoadingComments = true;
  bool _isSendingComment = false;
  bool _isEndingRoom = false;
  bool _allowHostPop = false;
  int _reactionTotal = 0;

  final List<Map<String, dynamic>> _comments = [];
  final Set<String> _commentIds = {};
  final Map<String, Map<String, dynamic>> _profileCache = {};
  final Set<String> _pendingProfileFetches = {};
  Set<String> _blockedUserIds = {};
  final List<_FloatingReaction> _floatingReactions = [];
  final List<_FlyingHeartItem> _flyingHearts = [];
  DateTime? _lastHeartSentTime;
  final Map<String, Map<String, dynamic>> _onlinePresenceUsers = {};

  // Native Agora platform views (useFlutterTexture = false) prevent black screens and Metal texture sync bugs
  int _remoteHostEpoch = 0;
  final Map<int, int> _remoteBroadcastersEpoch = {};

  double _remoteVideoAspectRatio = 9 / 16;
  bool _isRemoteLandscape = false;

  bool get _isCurrentStreamLandscape {
    if (_isRemoteLandscape) return true;
    if (_remoteVideoAspectRatio > 1.05) return true;
    if (widget.isHost && kIsWeb) return true;
    if (widget.stream['is_landscape'] == true) return true;
    final orientation = widget.stream['orientation']?.toString().toLowerCase();
    if (orientation == 'landscape') return true;
    final platform = widget.stream['platform']?.toString().toLowerCase();
    if (platform == 'web') return true;
    return false;
  }

  int _deriveAgoraUid(String userId) {
    final clean = userId.trim().toLowerCase();
    if (clean.isEmpty) return 0;
    final bytes = utf8.encode(clean);
    final digest = sha256.convert(bytes).bytes;
    final bd = ByteData.sublistView(Uint8List.fromList(digest));
    final raw = bd.getUint32(0, Endian.big) & 0x7fffffff;
    return raw == 0 ? 1 : raw;
  }

  RealtimeChannel? _roomChannel;

  // Agora RTC Interactive Live Broadcasting state
  RtcEngine? _rtcEngine;
  RtcEngineEventHandler? _rtcHandler;
  VideoViewController? _localBroadcasterController;
  VideoViewController? _remoteHostController;
  int? _remoteHostUid;
  bool _remoteHostVideoOn = true;
  bool _rtcJoined = false;
  bool _isRtcConnecting = false;
  bool _isMicMuted = false;
  bool _isCameraOff = false;
  String? _rtcError;

  // Live Voice FX, Mute Opponent & Lucky Chest State
  AudioEffectPreset _selectedVoiceFx = AudioEffectPreset.audioEffectOff;
  bool _isOpponentAudioMuted = false;
  Map<String, dynamic>? _activeCoinChest;
  Timer? _coinChestTimer;
  int _coinChestRemainingSeconds = 0;
  bool _hasClaimedActiveChest = false;

  static const List<String> _quickEmojis = ['❤️', '🔥', '👏', '😂', '😮', '💯'];

  bool get _isEnded => _status != 'live';

  @override
  void initState() {
    super.initState();
    _streamId = widget.stream['id']?.toString() ?? '';
    _status = (widget.stream['status'] ?? 'live').toString();
    _viewerCount = (widget.stream['viewer_count'] as num?)?.toInt() ?? 1;
    _peakViewerCount =
        (widget.stream['peak_viewer_count'] as num?)?.toInt() ?? _viewerCount;
    _streamTotalCoins = (widget.stream['total_coins'] as num?)?.toInt() ?? 0;

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    final hostId =
        widget.hostProfile['id']?.toString() ??
        widget.stream['host_id']?.toString() ??
        '';
    if (hostId.isNotEmpty && widget.hostProfile.isNotEmpty) {
      _profileCache[hostId] = Map<String, dynamic>.from(widget.hostProfile);
    }

    _bootstrapRoom();
    _checkFollowingHost();
    _fetchMyCoinsBalance();
  }

  void _startPkTimer() {
    _pkTimer?.cancel();
    _pkTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_pkTimeRemaining > 0) {
        setState(() => _pkTimeRemaining--);
        if (_pkTimeRemaining == 0) {
          timer.cancel();
          _finishPkBattle();
        }
      }
    });
  }

  String _formatPkTime(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _checkFollowingHost() async {
    final hostId =
        widget.hostProfile['id']?.toString() ??
        widget.stream['host_id']?.toString() ??
        '';
    if (hostId.isEmpty || widget.isHost) return;
    try {
      final myId = _supabase.auth.currentUser?.id;
      if (myId == null) return;
      final res = await _supabase
          .from('user_follows')
          .select('follower_id')
          .eq('follower_id', myId)
          .eq('following_id', hostId)
          .maybeSingle();
      if (mounted) setState(() => _isFollowingHost = res != null);
    } catch (_) {}
  }

  Future<void> _toggleFollowHost() async {
    final hostId =
        widget.hostProfile['id']?.toString() ??
        widget.stream['host_id']?.toString() ??
        '';
    if (hostId.isEmpty || widget.isHost) return;
    HapticFeedback.selectionClick();
    try {
      final status = await SocialGraphService.instance.toggleFollow(hostId);
      if (mounted) {
        setState(() {
          _isFollowingHost =
              status == FollowToggleStatus.following ||
              status == FollowToggleStatus.requested;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _activeToastTimer?.cancel();
    _pulseCtrl.dispose();
    _pkTimer?.cancel();
    _giftBannerTimer?.cancel();
    _coinChestTimer?.cancel();
    final channel = _roomChannel;
    _roomChannel = null;
    if (channel != null) {
      unawaited(channel.unsubscribe());
    }
    unawaited(_teardownAgora());
    if (!widget.isHost && _streamId.isNotEmpty) {
      unawaited(_leaveStreamQuietly());
    }
    _commentCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _teardownAgora() async {
    _localBroadcasterController?.dispose();
    _localBroadcasterController = null;
    _remoteHostController?.dispose();
    _remoteHostController = null;
    for (final ctrl in _remoteBroadcasters.values) {
      ctrl.dispose();
    }
    _remoteBroadcasters.clear();

    final eng = _rtcEngine;
    final handler = _rtcHandler;
    _rtcEngine = null;
    _rtcHandler = null;
    if (eng != null) {
      try {
        if (handler != null) eng.unregisterEventHandler(handler);
      } catch (_) {}
      try {
        await eng.leaveChannel();
      } catch (_) {}
      try {
        await eng.release();
      } catch (_) {}
    }
  }

  Future<void> _leaveStreamQuietly() async {
    try {
      await _supabase.rpc(
        'leave_live_stream',
        params: {'p_stream_id': _streamId},
      );
    } catch (_) {}
  }

  Future<void> _bootstrapRoom() async {
    if (_streamId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingComments = false;
          _joinError = 'Invalid live room identifier.';
        });
      }
      return;
    }

    final safety = await SocialGraphService.instance.fetchSafetyFilters();
    _blockedUserIds = safety.blockedUserIds;

    if (!widget.isHost) {
      try {
        final cnt = await _supabase.rpc(
          'join_live_stream',
          params: {'p_stream_id': _streamId},
        );
        if (mounted && cnt is num) {
          setState(() {
            _viewerCount = cnt.toInt();
            _peakViewerCount = math.max(_peakViewerCount, _viewerCount);
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _status = 'ended';
            _joinError = e.toString().replaceFirst('Exception: ', '');
          });
        }
      }
    }

    await _loadInitialComments();
    _subscribeRealtime();
    unawaited(_fetchStreamTotalCoins());
    if (widget.isHost) {
      unawaited(_loadPendingStageRequests());
    } else {
      unawaited(_checkMyStageRequestStatus());
    }
    if (!_isEnded) {
      unawaited(_initAgoraLive());
      if (widget.isHost && _status == 'live') {
        unawaited(_broadcastLiveStartToFollowers());
      }
    }
  }

  Future<bool> _requestBroadcastPermissions() async {
    if (!widget.isHost) return true;
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return true;
    }
    final cam = await Permission.camera.request();
    final mic = await Permission.microphone.request();
    return cam.isGranted && mic.isGranted;
  }

  Future<void> _initAgoraLive() async {
    if (_streamId.isEmpty ||
        _isEnded ||
        _isRtcConnecting ||
        _rtcEngine != null) {
      return;
    }
    if (mounted) {
      setState(() {
        _isRtcConnecting = true;
        _rtcError = null;
      });
    }

    try {
      final permsOk = await _requestBroadcastPermissions();
      if (!permsOk) {
        if (mounted) {
          setState(() {
            _isRtcConnecting = false;
            _rtcError =
                'Camera & Microphone permission required to broadcast video.';
          });
        }
        return;
      }

      final creds = await ZevRtcService.instance.fetchLiveToken(
        streamId: _streamId,
      );
      if (!mounted || _isEnded) return;

      final resolvedAppId = creds.appId.isNotEmpty
          ? creds.appId
          : AppConfig.agoraAppId;
      if (resolvedAppId.isEmpty || creds.token.isEmpty) {
        throw Exception('Agora Live credentials unavailable.');
      }

      final engine = createAgoraRtcEngine();
      await engine.initialize(
        RtcEngineContext(
          appId: resolvedAppId,
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          audioScenario: AudioScenarioType.audioScenarioGameStreaming,
        ),
      );

      final hostId =
          widget.hostProfile['id']?.toString() ??
          widget.stream['host_id']?.toString() ??
          '';
      final expectedHostUid = _deriveAgoraUid(hostId);

      final hostRole = (widget.isHost && creds.isPublisher)
          ? ClientRoleType.clientRoleBroadcaster
          : ClientRoleType.clientRoleAudience;

      void setupRemoteHostController(
        int remoteUid,
        RtcConnection connection, {
        bool forceRecreate = false,
      }) {
        if (!mounted || remoteUid == 0) return;
        final effConn =
            (connection.channelId != null && connection.channelId!.isNotEmpty)
                ? connection
                : RtcConnection(channelId: creds.channelName, localUid: creds.uid);
        if (!forceRecreate &&
            _remoteHostController != null &&
            _remoteHostUid == remoteUid) {
          if (!_remoteHostVideoOn) {
            setState(() => _remoteHostVideoOn = true);
          }
          return;
        }
        _remoteHostController?.dispose();
        setState(() {
          _remoteHostUid = remoteUid;
          _remoteHostVideoOn = true;
          _remoteHostEpoch++;
          _remoteHostController = VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(
              uid: remoteUid,
              renderMode: _effectiveRenderMode,
            ),
            connection: effConn,
            useFlutterTexture: false,
          );
        });
      }

      final handler = RtcEngineEventHandler(
        onError: (ErrorCodeType err, String msg) {
          debugPrint('[LiveRoomScreen][Agora] onError $err $msg');
        },
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          if (!mounted) return;
          setState(() {
            _rtcJoined = true;
            _isRtcConnecting = false;
          });
          if (!widget.isHost) {
            engine.muteAllRemoteVideoStreams(false);
            engine.muteAllRemoteAudioStreams(false);
          }
        },
        onFirstRemoteVideoDecoded:
            (
              RtcConnection connection,
              int remoteUid,
              int width,
              int height,
              int elapsed,
            ) {
              debugPrint(
                '[LiveRoomScreen] First remote video decoded: uid=$remoteUid, ${width}x$height in ${elapsed}ms',
              );
              if (!mounted || remoteUid == 0) return;
              if (width > 0 && height > 0) {
                setState(() {
                  _remoteVideoAspectRatio = width / height;
                  _isRemoteLandscape = width > height;
                });
              }
              final effConn =
                  (connection.channelId != null &&
                          connection.channelId!.isNotEmpty)
                      ? connection
                      : RtcConnection(
                        channelId: creds.channelName,
                        localUid: creds.uid,
                      );
              if (!widget.isHost &&
                  (_remoteHostUid == null ||
                      _remoteHostUid == remoteUid ||
                      remoteUid == expectedHostUid)) {
                setupRemoteHostController(remoteUid, effConn, forceRecreate: true);
              } else {
                _remoteBroadcasters[remoteUid]?.dispose();
                setState(() {
                  _remoteBroadcastersEpoch[remoteUid] =
                      (_remoteBroadcastersEpoch[remoteUid] ?? 0) + 1;
                  _remoteBroadcasters[remoteUid] = VideoViewController.remote(
                    rtcEngine: engine,
                    canvas: VideoCanvas(
                      uid: remoteUid,
                      renderMode: _effectiveRenderMode,
                    ),
                    connection: effConn,
                    useFlutterTexture: false,
                  );
                });
              }
            },
        onFirstRemoteVideoFrame:
            (
              RtcConnection connection,
              int remoteUid,
              int width,
              int height,
              int elapsed,
            ) {
              debugPrint(
                '[LiveRoomScreen] First remote video frame: uid=$remoteUid, ${width}x$height in ${elapsed}ms',
              );
              if (!mounted || remoteUid == 0) return;
              if (width > 0 && height > 0) {
                final isLandscape = width > height;
                final changed = _isRemoteLandscape != isLandscape;
                setState(() {
                  _remoteVideoAspectRatio = width / height;
                  _isRemoteLandscape = isLandscape;
                });
                final effConn =
                    (connection.channelId != null &&
                            connection.channelId!.isNotEmpty)
                        ? connection
                        : RtcConnection(
                          channelId: creds.channelName,
                          localUid: creds.uid,
                        );
                if (!widget.isHost &&
                    (_remoteHostUid == null ||
                        _remoteHostUid == remoteUid ||
                        remoteUid == expectedHostUid)) {
                  if (_remoteHostController == null || (changed && isLandscape)) {
                    setupRemoteHostController(remoteUid, effConn, forceRecreate: true);
                  }
                }
              }
            },
        onVideoSizeChanged:
            (
              RtcConnection connection,
              VideoSourceType sourceType,
              int uid,
              int width,
              int height,
              int rotation,
            ) {
              debugPrint(
                '[LiveRoomScreen] Video size changed: uid=$uid, ${width}x$height, rotation=$rotation',
              );
              if (!mounted || width <= 0 || height <= 0) return;
              final effW = (rotation == 90 || rotation == 270) ? height : width;
              final effH = (rotation == 90 || rotation == 270) ? width : height;
              if (effW > 0 && effH > 0) {
                final isLandscape = effW > effH;
                final changed = _isRemoteLandscape != isLandscape;
                setState(() {
                  _remoteVideoAspectRatio = effW / effH;
                  _isRemoteLandscape = isLandscape;
                });
                if (changed) {
                  final effConn =
                      (connection.channelId != null &&
                              connection.channelId!.isNotEmpty)
                          ? connection
                          : RtcConnection(
                            channelId: creds.channelName,
                            localUid: creds.uid,
                          );
                  if (!widget.isHost &&
                      (_remoteHostUid == null ||
                          _remoteHostUid == uid ||
                          uid == expectedHostUid)) {
                    setupRemoteHostController(uid, effConn, forceRecreate: true);
                  } else if (_remoteBroadcasters.containsKey(uid)) {
                    _remoteBroadcasters[uid]?.dispose();
                    setState(() {
                      _remoteBroadcastersEpoch[uid] =
                          (_remoteBroadcastersEpoch[uid] ?? 0) + 1;
                      _remoteBroadcasters[uid] = VideoViewController.remote(
                        rtcEngine: engine,
                        canvas: VideoCanvas(
                          uid: uid,
                          renderMode: _effectiveRenderMode,
                        ),
                        connection: effConn,
                        useFlutterTexture: false,
                      );
                    });
                  }
                }
              }
            },
        onRemoteVideoStateChanged:
            (
              RtcConnection connection,
              int remoteUid,
              RemoteVideoState state,
              RemoteVideoStateReason reason,
              int elapsed,
            ) {
              if (!mounted || remoteUid == 0) return;
              if (!widget.isHost &&
                  (_remoteHostUid == null ||
                      _remoteHostUid == remoteUid ||
                      remoteUid == expectedHostUid)) {
                final isVideoActive =
                    state != RemoteVideoState.remoteVideoStateStopped &&
                    state != RemoteVideoState.remoteVideoStateFailed;
                if (isVideoActive) {
                  setupRemoteHostController(remoteUid, connection);
                } else if (state == RemoteVideoState.remoteVideoStateStopped) {
                  setState(() => _remoteHostVideoOn = false);
                }
              } else if (state == RemoteVideoState.remoteVideoStateStarting ||
                  state == RemoteVideoState.remoteVideoStateDecoding) {
                final effConn = (connection.channelId != null && connection.channelId!.isNotEmpty)
                    ? connection
                    : RtcConnection(channelId: creds.channelName, localUid: creds.uid);
                if (!_remoteBroadcasters.containsKey(remoteUid)) {
                  setState(() {
                    _remoteBroadcastersEpoch[remoteUid] =
                        (_remoteBroadcastersEpoch[remoteUid] ?? 0) + 1;
                    _remoteBroadcasters[remoteUid] = VideoViewController.remote(
                      rtcEngine: engine,
                      canvas: VideoCanvas(
                        uid: remoteUid,
                        renderMode: _effectiveRenderMode,
                      ),
                      connection: effConn,
                      useFlutterTexture: false,
                    );
                  });
                }
              }
            },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          if (!mounted || remoteUid == 0) return;
          final effConn = (connection.channelId != null && connection.channelId!.isNotEmpty)
              ? connection
              : RtcConnection(channelId: creds.channelName, localUid: creds.uid);
          if (!widget.isHost &&
              (_remoteHostUid == null ||
                  _remoteHostUid == remoteUid ||
                  remoteUid == expectedHostUid)) {
            setupRemoteHostController(remoteUid, effConn);
          } else {
            // Remote Co-Host / Multi-guest broadcaster
            if (!_remoteBroadcasters.containsKey(remoteUid)) {
              _remoteBroadcasters[remoteUid]?.dispose();
              setState(() {
                _remoteBroadcastersEpoch[remoteUid] =
                    (_remoteBroadcastersEpoch[remoteUid] ?? 0) + 1;
                _remoteBroadcasters[remoteUid] = VideoViewController.remote(
                  rtcEngine: engine,
                  canvas: VideoCanvas(
                    uid: remoteUid,
                    renderMode: _effectiveRenderMode,
                  ),
                  connection: effConn,
                  useFlutterTexture: false,
                );
              });
            }
          }
        },
        onUserOffline:
            (
              RtcConnection connection,
              int remoteUid,
              UserOfflineReasonType reason,
            ) {
              if (!mounted) return;
              setState(() {
                if (_remoteHostUid == remoteUid) {
                  _remoteHostUid = null;
                  _remoteHostController?.dispose();
                  _remoteHostController = null;
                }
                if (_remoteBroadcasters.containsKey(remoteUid)) {
                  _remoteBroadcasters[remoteUid]?.dispose();
                  _remoteBroadcasters.remove(remoteUid);
                }
                if (_remoteBroadcasters.isEmpty) {
                  _isPkMatchActive = false;
                }
              });
            },
        onUserMuteVideo: (RtcConnection connection, int remoteUid, bool muted) {
          if (!mounted) return;
          if (_remoteHostUid == remoteUid) {
            setState(() => _remoteHostVideoOn = !muted);
          }
        },
      );

      engine.registerEventHandler(handler);
      _rtcEngine = engine;
      _rtcHandler = handler;

      await engine.enableVideo();
      await engine.enableAudio();
      try {
        await engine.setParameters("{\"rtc.video.quick_start\":true}");
        await engine.setParameters("{\"rtc.audio.quick_start\":true}");
      } catch (_) {}
      try {
        await engine.setAudioProfile(
          profile: AudioProfileType.audioProfileMusicStandard,
          scenario: AudioScenarioType.audioScenarioGameStreaming,
        );
      } catch (_) {}
      try {
        await engine.enableDualStreamMode(enabled: true);
      } catch (_) {}

      await engine.setClientRole(
        role: hostRole,
        options: const ClientRoleOptions(
          audienceLatencyLevel:
              AudienceLatencyLevelType.audienceLatencyLevelLowLatency,
        ),
      );

      if (hostRole == ClientRoleType.clientRoleBroadcaster) {
        if (!kIsWeb) {
          try {
            await engine.setCameraCapturerConfiguration(
              const CameraCapturerConfiguration(
                cameraDirection: CameraDirection.cameraFront,
                followEncodeDimensionRatio: true,
              ),
            );
          } catch (e) {
            debugPrint('[LiveRoomScreen] Host camera capturer config error: $e');
          }
        }
        await engine.enableLocalVideo(true);
        await engine.muteLocalVideoStream(false);
        await engine.muteLocalAudioStream(false);
        try {
          final videoConfig = kIsWeb
              ? const VideoEncoderConfiguration(
                  dimensions: VideoDimensions(width: 1280, height: 720),
                  frameRate: 30,
                  bitrate: 1800,
                  minBitrate: 350,
                  orientationMode: OrientationMode.orientationModeAdaptive,
                  degradationPreference:
                      DegradationPreference.maintainFramerate,
                )
              : const VideoEncoderConfiguration(
                  dimensions: VideoDimensions(width: 720, height: 1280),
                  frameRate: 30,
                  bitrate: 1700,
                  minBitrate: 300,
                  orientationMode: OrientationMode.orientationModeAdaptive,
                  degradationPreference:
                      DegradationPreference.maintainFramerate,
                );
          await engine.setVideoEncoderConfiguration(videoConfig);
        } catch (_) {}
        try {
          await engine.startPreview();
        } catch (_) {}
        if (mounted) {
          setState(() {
            _localBroadcasterController = VideoViewController(
              rtcEngine: engine,
              canvas: VideoCanvas(
                uid: 0,
                renderMode: _effectiveRenderMode,
                mirrorMode: VideoMirrorModeType.videoMirrorModeAuto,
              ),
              useFlutterTexture: false,
            );
          });
        }
      } else {
        // Audience role: Strictly prevent local camera and mic from engaging (removes yellow mic dot on iOS)
        await engine.enableLocalAudio(false);
        await engine.enableLocalVideo(false);
        await engine.muteLocalVideoStream(true);
        await engine.muteLocalAudioStream(true);
      }

      await engine.joinChannel(
        token: creds.token,
        channelId: creds.channelName,
        uid: creds.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: hostRole,
          publishCameraTrack: hostRole == ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack:
              hostRole == ClientRoleType.clientRoleBroadcaster,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          audienceLatencyLevel:
              AudienceLatencyLevelType.audienceLatencyLevelLowLatency,
          isInteractiveAudience: true,
          defaultVideoStreamType: VideoStreamType.videoStreamHigh,
        ),
      );

      if (!widget.isHost) {
        try {
          await engine.muteAllRemoteVideoStreams(false);
          await engine.muteAllRemoteAudioStreams(false);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[LiveRoomScreen] Agora init notice: $e');
      if (mounted) {
        setState(() {
          _isRtcConnecting = false;
          _rtcError = e.toString().replaceFirst('Exception: ', '').trim();
        });
      }
    }
  }

  Future<void> _toggleLiveMic() async {
    HapticFeedback.selectionClick();
    final next = !_isMicMuted;
    setState(() => _isMicMuted = next);
    try {
      await _rtcEngine?.muteLocalAudioStream(next);
    } catch (_) {}
  }

  Future<void> _toggleLiveCam() async {
    HapticFeedback.selectionClick();
    final nextOff = !_isCameraOff;
    setState(() => _isCameraOff = nextOff);
    try {
      await _rtcEngine?.muteLocalVideoStream(nextOff);
      await _rtcEngine?.enableLocalVideo(!nextOff);
      if (!nextOff && !kIsWeb) {
        try {
          await _rtcEngine?.setCameraCapturerConfiguration(
            const CameraCapturerConfiguration(
              cameraDirection: CameraDirection.cameraFront,
              followEncodeDimensionRatio: true,
            ),
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _switchLiveCamera() async {
    HapticFeedback.selectionClick();
    try {
      await _rtcEngine?.switchCamera();
    } catch (_) {}
  }

  Future<void> _loadInitialComments() async {
    try {
      final [commentsRes, reactRes] = await Future.wait<dynamic>([
        _supabase
            .from('live_comments')
            .select('id, stream_id, user_id, comment_text, created_at')
            .eq('stream_id', _streamId)
            .order('created_at', ascending: true)
            .limit(80),
        _supabase
            .from('live_reactions')
            .select('id')
            .eq('stream_id', _streamId),
      ]);

      final rows = (commentsRes as List)
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .where((r) {
            final uid = r['user_id']?.toString() ?? '';
            return !_blockedUserIds.contains(uid);
          })
          .toList();

      await _ensureProfilesLoaded(
        rows.map((r) => r['user_id']?.toString() ?? ''),
      );

      if (!mounted) return;
      setState(() {
        _comments.clear();
        _commentIds.clear();
        for (final row in rows) {
          final id = row['id']?.toString() ?? '';
          if (id.isNotEmpty) _commentIds.add(id);
          _comments.add(row);
        }
        _reactionTotal = (reactRes as List).length;
        _isLoadingComments = false;
      });
      _scrollToBottom();
    } catch (e) {
      debugPrint('[LiveRoomScreen] loadInitialComments notice: $e');
      if (mounted) setState(() => _isLoadingComments = false);
    }
  }

  Future<void> _ensureProfilesLoaded(Iterable<String> userIds) async {
    final missing = userIds
        .map((id) => id.trim())
        .where(
          (id) =>
              id.isNotEmpty &&
              !_profileCache.containsKey(id) &&
              !_pendingProfileFetches.contains(id),
        )
        .toSet()
        .toList();
    if (missing.isEmpty) return;

    _pendingProfileFetches.addAll(missing);
    try {
      final res = await _supabase
          .from('profiles')
          .select(
            'id, username, first_name, last_name, avatar_url, is_verified',
          )
          .inFilter('id', missing);
      for (final item in (res as List)) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final id = map['id']?.toString() ?? '';
          if (id.isNotEmpty) {
            _profileCache[id] = map;
          }
        }
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('[LiveRoomScreen] ensureProfilesLoaded notice: $e');
    } finally {
      _pendingProfileFetches.removeAll(missing);
    }
  }

  void _subscribeRealtime() {
    if (_streamId.isEmpty) return;
    _roomChannel?.unsubscribe();
    try {
      _roomChannel = _supabase
          .channel('live_room:$_streamId')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'live_streams',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: _streamId,
            ),
            callback: (payload) {
              final next = payload.newRecord;
              if (!mounted || next.isEmpty) return;
              final nextStatus = next['status']?.toString();
              setState(() {
                if (nextStatus != null) {
                  _status = nextStatus;
                }
                if (next['total_coins'] is num) {
                  _streamTotalCoins = (next['total_coins'] as num).toInt();
                }
                if (next['viewer_count'] is num) {
                  _viewerCount = (next['viewer_count'] as num).toInt();
                }
                if (next['peak_viewer_count'] is num) {
                  _peakViewerCount = math.max(
                    _peakViewerCount,
                    (next['peak_viewer_count'] as num).toInt(),
                  );
                }
              });
              if (nextStatus != null && nextStatus != 'live') {
                unawaited(_teardownAgora());
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'live_comments',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'stream_id',
              value: _streamId,
            ),
            callback: (payload) {
              final row = Map<String, dynamic>.from(payload.newRecord);
              final id = row['id']?.toString() ?? '';
              final uid = row['user_id']?.toString() ?? '';
              if (uid.isEmpty || _blockedUserIds.contains(uid)) return;
              if (id.isNotEmpty && _commentIds.contains(id)) return;
              unawaited(_ensureProfilesLoaded([uid]));
              if (!mounted) return;
              setState(() {
                if (id.isNotEmpty) _commentIds.add(id);
                _comments.add(row);
                if (_comments.length > 200) {
                  _comments.removeRange(0, _comments.length - 150);
                }
              });
              _scrollToBottom();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'live_reactions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'stream_id',
              value: _streamId,
            ),
            callback: (payload) {
              final row = payload.newRecord;
              final uid = row['user_id']?.toString() ?? '';
              if (_blockedUserIds.contains(uid)) return;
              final emoji = (row['emoji'] ?? '❤️').toString();
              _spawnFloatingEmoji(emoji, incrementCounter: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'live_stage_requests',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'stream_id',
              value: _streamId,
            ),
            callback: (payload) {
              if (!mounted) return;
              final record = payload.newRecord;
              if (record.isEmpty) return;
              final status = record['status']?.toString();
              final userId = record['user_id']?.toString() ?? '';
              final myUid = _supabase.auth.currentUser?.id;

              // Viewer logic
              if (!widget.isHost && userId == myUid) {
                if (status == 'accepted' && !_isGuestOnStage) {
                  unawaited(_becomeStageGuest());
                } else if ((status == 'declined' ||
                        status == 'rejected' ||
                        status == 'kicked' ||
                        status == 'kick' ||
                        status == 'left') &&
                    _isGuestOnStage) {
                  unawaited(_leaveStageGuest());
                } else if (status == 'declined' || status == 'rejected') {
                  setState(() => _hasPendingStageRequest = false);
                  _showToast('Host declined your stage request');
                }
              }

              // Host logic
              if (widget.isHost) {
                setState(() {
                  _stageRequests.removeWhere((r) => r['user_id'] == userId);
                  if (status == 'pending') {
                    _stageRequests.add({
                      'user_id': userId,
                      'username': record['username'] ?? 'User',
                      'avatar_url': record['avatar_url'] ?? '',
                      'requested_at': record['created_at'],
                    });
                  }
                });
              }
            },
          )
          .onBroadcast(
            event: 'pk_battle_start',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              if (!mounted) return;
              setState(() {
                _isPkMatchActive = true;
                _pkRedScore = 0;
                _pkBlueScore = 0;
                _pkTimeRemaining =
                    (payload['duration'] as num?)?.toInt() ?? 180;
                _pkBattleResult = null;
                if (payload['opponent'] is Map) {
                  _pkOpponentProfile = Map<String, dynamic>.from(
                    payload['opponent'] as Map,
                  );
                }
              });
              final oppUid =
                  payload['opponent_user_id']?.toString() ??
                  (payload['opponent'] is Map
                      ? payload['opponent']['id']?.toString()
                      : null);
              final myUid = _supabase.auth.currentUser?.id;
              if (oppUid != null &&
                  oppUid == myUid &&
                  !widget.isHost &&
                  !_isGuestOnStage) {
                unawaited(_becomeStageGuest());
              }
              if (!widget.isHost) {
                _startPkTimer();
              }
            },
          )
          .onBroadcast(
            event: 'pk_battle_ended',
            callback: (raw) {
              if (!mounted) return;
              _pkTimer?.cancel();
              _pkTimer = null;
              setState(() {
                _isPkMatchActive = false;
              });
            },
          )
          .onBroadcast(
            event: 'pk_battle_result',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              if (!mounted) return;
              setState(() {
                _pkBattleResult = payload['result']?.toString();
                if (payload['red'] is num) {
                  _pkRedScore = (payload['red'] as num).toInt();
                }
                if (payload['blue'] is num) {
                  _pkBlueScore = (payload['blue'] as num).toInt();
                }
              });
            },
          )
          .onBroadcast(
            event: 'pk_update',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              if (!mounted) return;
              setState(() {
                if (payload['red'] is num) {
                  _pkRedScore = (payload['red'] as num).toInt();
                }
                if (payload['blue'] is num) {
                  _pkBlueScore = (payload['blue'] as num).toInt();
                }
                if (payload['time'] is num) {
                  _pkTimeRemaining = (payload['time'] as num).toInt();
                }
              });
            },
          )
          .onBroadcast(
            event: 'stage_request',
            callback: (raw) {
              if (!widget.isHost || !mounted) return;
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final uid = payload['user_id']?.toString() ?? '';
              if (uid.isEmpty) return;
              final uname = payload['username']?.toString() ?? 'User';
              final avatar = payload['avatar_url']?.toString() ?? '';
              setState(() {
                _stageRequests.removeWhere((r) => r['user_id'] == uid);
                _stageRequests.add({
                  'user_id': uid,
                  'username': uname,
                  'avatar_url': avatar,
                  'requested_at': DateTime.now().toIso8601String(),
                });
              });
              _showToast('@$uname requested to join the stage!');
            },
          )
          .onBroadcast(
            event: 'stage_accepted',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final uid = payload['user_id']?.toString() ?? '';
              final myUid = _supabase.auth.currentUser?.id;
              if (uid == myUid && mounted) {
                _becomeStageGuest();
              }
            },
          )
          .onBroadcast(
            event: 'stage_declined',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final uid = payload['user_id']?.toString() ?? '';
              final myUid = _supabase.auth.currentUser?.id;
              if (uid == myUid && mounted) {
                setState(() => _hasPendingStageRequest = false);
                _showToast('Host declined your stage request');
              }
            },
          )
          .onBroadcast(
            event: 'stage_rejected',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final uid = payload['user_id']?.toString() ?? '';
              final myUid = _supabase.auth.currentUser?.id;
              if (uid == myUid && mounted) {
                setState(() => _hasPendingStageRequest = false);
                _showToast('Host declined your stage request');
              }
            },
          )
          .onBroadcast(
            event: 'stage_kicked',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final uid = payload['user_id']?.toString() ?? '';
              final myUid = _supabase.auth.currentUser?.id;
              if (uid == myUid && mounted) {
                _leaveStageGuest();
              }
            },
          )
          .onBroadcast(
            event: 'stage_invite',
            callback: (raw) {
              if (!mounted) return;
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final targetUid = payload['target_user_id']?.toString();
              final hostName = payload['host_name']?.toString() ?? 'Host';
              final myUid = _supabase.auth.currentUser?.id;
              if (targetUid == myUid && !widget.isHost && !_isGuestOnStage) {
                _showStageInviteDialog(hostName);
              }
            },
          )
          .onBroadcast(
            event: 'pk_invite',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final targetUid = payload['target_user_id']?.toString() ?? '';
              final myUid = _supabase.auth.currentUser?.id;
              if (targetUid == myUid && mounted) {
                _showPkInviteDialog(payload);
              }
            },
          )
          .onBroadcast(
            event: 'pk_invite_accepted',
            callback: (raw) {
              if (!widget.isHost || !mounted) return;
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              _startRealPkBattle(payload);
              _showToast(
                '${payload['username'] ?? 'User'} joined the PK Battle!',
              );
            },
          )
          .onBroadcast(
            event: 'pk_invite_declined',
            callback: (raw) {
              if (!widget.isHost || !mounted) return;
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final uname = payload['username'] ?? 'User';
              _showToast('@$uname declined the PK challenge');
            },
          )
          .onBroadcast(
            event: 'gift_sent',
            callback: (raw) {
              if (!mounted) return;
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final giftId = payload['gift_id']?.toString() ?? '';
              final senderId = payload['sender_id']?.toString() ?? '';
              final myId = _supabase.auth.currentUser?.id;

              // Prevent double counting / echo if this client is the sender or already processed this gift
              if ((senderId.isNotEmpty && senderId == myId) ||
                  (giftId.isNotEmpty && _processedGiftIds.contains(giftId))) {
                if (payload['stream_total_coins'] is num) {
                  setState(() {
                    _streamTotalCoins =
                        (payload['stream_total_coins'] as num).toInt();
                  });
                }
                return;
              }

              if (giftId.isNotEmpty) {
                _processedGiftIds.add(giftId);
                if (_processedGiftIds.length > 500) {
                  _processedGiftIds.clear();
                }
              }

              final senderName = payload['sender_name']?.toString() ?? 'Fan';
              final senderAvatar = payload['sender_avatar']?.toString() ?? '';
              final giftName = payload['gift_name']?.toString() ?? 'Rose';
              final giftEmoji = payload['gift_emoji']?.toString() ?? '🌹';
              final points = (payload['points'] as num?)?.toInt() ?? 1;

              setState(() {
                if (payload['stream_total_coins'] is num) {
                  _streamTotalCoins = (payload['stream_total_coins'] as num)
                      .toInt();
                } else {
                  _streamTotalCoins += points;
                }
              });

              _showGiftCelebration(
                senderName: senderName,
                senderAvatar: senderAvatar,
                giftName: giftName,
                giftEmoji: giftEmoji,
                points: points,
              );

              // Host receives 40% of the gifted coins instantly into their wallet
              if (widget.isHost) {
                final creatorCoins = (points * 0.40).floor();
                if (creatorCoins > 0) {
                  setState(() {
                    _myCoinsBalance += creatorCoins;
                  });
                }
              }
            },
          )
          .onBroadcast(
            event: 'live_reaction',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              final emoji = (payload['emoji'] ?? '❤️').toString();
              _spawnFloatingEmoji(emoji, incrementCounter: true);
            },
          )
          .onBroadcast(
            event: 'coin_chest_dropped',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              if (!mounted) return;
              _handleCoinChestDropped(payload);
            },
          )
          .onBroadcast(
            event: 'coin_chest_claimed',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              if (!mounted) return;
              _handleCoinChestClaimed(payload);
            },
          )
          .onBroadcast(
            event: 'peer_audio_muted',
            callback: (raw) {
              final payload = raw['payload'] is Map
                  ? Map<String, dynamic>.from(raw['payload'] as Map)
                  : raw;
              if (!mounted) return;
              final targetUid = payload['target_uid'];
              final isMuted = payload['is_muted'] == true;
              final myUid = _deriveAgoraUid(_supabase.auth.currentUser?.id ?? '');
              if (targetUid == myUid) {
                _showToast(isMuted ? 'Host muted incoming audio' : 'Audio unmuted');
              }
            },
          )
          .onPresenceSync((_) {
            if (!mounted) return;
            final presenceState = _roomChannel?.presenceState();
            if (presenceState != null) {
              final Map<String, Map<String, dynamic>> newPresence = {};
              for (final state in presenceState) {
                for (final pr in state.presences) {
                  final payload = pr.payload;
                  final uid = (payload['user_id'] ?? state.key).toString();
                  if (uid.isNotEmpty) {
                    newPresence[uid] = Map<String, dynamic>.from(payload);
                  }
                }
              }
              setState(() {
                _onlinePresenceUsers.clear();
                _onlinePresenceUsers.addAll(newPresence);
                _viewerCount = math.max(_viewerCount, _onlinePresenceUsers.length);
              });
            }
          })
          .onPresenceJoin((payload) {
            if (!mounted) return;
            final p = payload.newPresences;
            for (final pr in p) {
              final uid = (pr.payload['user_id'] ?? '').toString();
              if (uid.isNotEmpty) {
                _onlinePresenceUsers[uid] = Map<String, dynamic>.from(pr.payload);
              }
            }
            setState(() {
              _viewerCount = math.max(_viewerCount, _onlinePresenceUsers.length);
            });
          })
          .onPresenceLeave((payload) {
            if (!mounted) return;
            final p = payload.leftPresences;
            for (final pr in p) {
              final uid = (pr.payload['user_id'] ?? '').toString();
              if (uid.isNotEmpty) {
                _onlinePresenceUsers.remove(uid);
              }
            }
            setState(() {});
          })
          .subscribe((status, _) async {
            if (status == RealtimeSubscribeStatus.subscribed) {
              final curUser = _supabase.auth.currentUser;
              if (curUser != null) {
                final uname = (curUser.userMetadata?['username'] ??
                        curUser.userMetadata?['full_name'] ??
                        'User')
                    .toString();
                final avatar =
                    (curUser.userMetadata?['avatar_url'] ?? '').toString();
                try {
                  await _roomChannel?.track({
                    'user_id': curUser.id,
                    'username': uname,
                    'avatar_url': avatar,
                    'joined_at': DateTime.now().toUtc().toIso8601String(),
                  });
                } catch (_) {}
              }
            }
          });
    } catch (e) {
      debugPrint('[LiveRoomScreen] subscribeRealtime notice: $e');
    }
  }

  void _spawnFloatingEmoji(String emoji, {bool incrementCounter = false}) {
    if (!mounted) return;
    final key =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(999)}';
    final particle = _FloatingReaction(
      id: key,
      emoji: emoji,
      leftFraction: 0.15 + _random.nextDouble() * 0.70,
    );
    setState(() {
      if (incrementCounter) _reactionTotal += 1;
      _floatingReactions.add(particle);
      if (_floatingReactions.length > 20) {
        _floatingReactions.removeAt(0);
      }
    });
    Future.delayed(const Duration(milliseconds: 1650), () {
      if (!mounted) return;
      setState(() {
        _floatingReactions.removeWhere((p) => p.id == key);
      });
    });
  }

  void _triggerDoubleTapHeart(Offset tapPosition) {
    if (!mounted || _isEnded) return;
    HapticFeedback.lightImpact();

    final colors = const [
      Color(0xFFFF2D55),
      Color(0xFFFF3B30),
      Color(0xFFFF9500),
      Color(0xFFAF52DE),
      Color(0xFF00C7BE),
      Color(0xFFFF2D85),
      Color(0xFFFFD600),
      Color(0xFF38EF7D),
    ];
    final color = colors[_random.nextInt(colors.length)];
    final id =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(9999)}';
    final drift = (_random.nextDouble() - 0.5) * 60;
    final angle = (_random.nextDouble() - 0.5) * 0.4;
    final size = 32.0 + _random.nextDouble() * 14.0;

    setState(() {
      _reactionTotal++;
      _flyingHearts.add(
        _FlyingHeartItem(
          id: id,
          position: tapPosition,
          color: color,
          size: size,
          angle: angle,
          drift: drift,
        ),
      );
      if (_flyingHearts.length > 30) {
        _flyingHearts.removeAt(0);
      }
    });

    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() {
        _flyingHearts.removeWhere((h) => h.id == id);
      });
    });

    _sendReactionThrottled();
  }

  void _sendReactionThrottled() {
    final now = DateTime.now();
    if (_lastHeartSentTime == null ||
        now.difference(_lastHeartSentTime!).inMilliseconds > 500) {
      _lastHeartSentTime = now;
      _sendReaction('❤️');
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    final me = _supabase.auth.currentUser?.id;
    if (text.isEmpty || me == null || _isSendingComment || _isEnded) return;
    if (text.length > 500) {
      _showToast('Message must be 500 characters or fewer.', isError: true);
      return;
    }

    HapticFeedback.selectionClick();
    setState(() => _isSendingComment = true);
    _commentCtrl.clear();

    try {
      final inserted = await _supabase
          .from('live_comments')
          .insert({'stream_id': _streamId, 'user_id': me, 'comment_text': text})
          .select()
          .single();

      final row = Map<String, dynamic>.from(inserted);
      final id = row['id']?.toString() ?? '';
      unawaited(_ensureProfilesLoaded([me]));
      if (mounted) {
        setState(() {
          if (id.isNotEmpty && !_commentIds.contains(id)) {
            _commentIds.add(id);
            _comments.add(row);
            if (_comments.length > 200) {
              _comments.removeRange(0, _comments.length - 150);
            }
          }
          _isSendingComment = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        _commentCtrl.text = text;
        setState(() => _isSendingComment = false);
        _showToast('Could not post message: $e', isError: true);
      }
    }
  }

  Future<void> _sendReaction(String emoji) async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null || _isEnded) return;
    HapticFeedback.lightImpact();
    try {
      await _supabase.from('live_reactions').insert({
        'stream_id': _streamId,
        'user_id': me,
        'emoji': emoji,
      });
    } catch (e) {
      if (mounted) {
        _showToast('Could not send reaction: $e', isError: true);
      }
    }
  }

  Future<bool> _confirmAndEndRoom() async {
    if (!widget.isHost || _isEnded || _isEndingRoom) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: ZevColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'End Live Room?',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: ZevColors.deepNavy,
          ),
        ),
        content: const Text(
          'Ending this interactive ZEV Live Chat & Presence Room will disconnect active viewers and archive chat input.',
          style: TextStyle(
            color: ZevColors.textSecondary,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text(
              'Stay Live',
              style: TextStyle(
                color: ZevColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: ZevColors.errorRed,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'End Room',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;

    setState(() => _isEndingRoom = true);
    try {
      await _teardownAgora();
      await _supabase.rpc(
        'end_live_stream',
        params: {'p_stream_id': _streamId},
      );
      if (mounted) {
        setState(() {
          _status = 'ended';
          _viewerCount = 0;
          _isEndingRoom = false;
          _allowHostPop = true;
        });
      }
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => _isEndingRoom = false);
        _showToast('Could not end room: $e', isError: true);
      }
      return false;
    }
  }

  Widget _wrapResponsiveVideo({
    required String thumbnailUrl,
    required Widget child,
    bool forceRaw = false,
  }) {
    if (forceRaw) return child;
    final size = MediaQuery.sizeOf(context);
    final isWide = kIsWeb || size.width > 700 || size.aspectRatio > 1.0;

    if (!isWide && !_isCurrentStreamLandscape) {
      return child;
    }

    final double targetRatio = _isCurrentStreamLandscape ? (16 / 9) : (9 / 16);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumbnailUrl.isNotEmpty)
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 35, sigmaY: 35),
              child: Opacity(
                opacity: 0.35,
                child: ZevCachedImage(
                  imageUrl: thumbnailUrl,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        Container(color: Colors.black.withValues(alpha: 0.75)),
        Center(
          child: AspectRatio(
            aspectRatio: targetRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: child,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFullscreenVideoStage({
    required String hostAvatar,
    required String hostUsername,
    required String thumbnailUrl,
    bool forceRaw = false,
  }) {
    final showHostLocal =
        widget.isHost && _localBroadcasterController != null && !_isCameraOff;
    final showRemoteVideo =
        !widget.isHost && _remoteHostController != null && _remoteHostVideoOn;
    final hasRemoteGuest = _remoteBroadcasters.isNotEmpty;
    if (_isPkMatchActive) {
      return _buildPkBattleStage(
        hostAvatar: hostAvatar,
        hostUsername: hostUsername,
        showHostLocal: showHostLocal,
        showRemoteVideo: showRemoteVideo,
        hasRemoteGuest: hasRemoteGuest,
      );
    }

    if (_remoteBroadcasters.length >= 2) {
      return _buildMultiGuestGridStage(
        hostAvatar: hostAvatar,
        hostUsername: hostUsername,
        showHostLocal: showHostLocal,
        showRemoteVideo: showRemoteVideo,
      );
    }

    if (hasRemoteGuest || _isGuestOnStage) {
      return _buildCoHostSplitStage(
        hostAvatar: hostAvatar,
        hostUsername: hostUsername,
        showHostLocal: showHostLocal,
        showRemoteVideo: showRemoteVideo,
      );
    }

    // Single Broadcaster: Full Screen 100% video
    if (showHostLocal) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _wrapResponsiveVideo(
            thumbnailUrl: thumbnailUrl,
            forceRaw: forceRaw,
            child: AgoraVideoView(
              key: const ValueKey('live_host_local_full'),
              controller: _localBroadcasterController!,
            ),
          ),
          if (_audioGuests.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 310,
              child: _buildActiveAudioGuestChips(),
            ),
        ],
      );
    }
    if (showRemoteVideo) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _wrapResponsiveVideo(
            thumbnailUrl: thumbnailUrl,
            forceRaw: forceRaw,
            child: AgoraVideoView(
              key: ValueKey('live_remote_full_${_remoteHostUid}_$_remoteHostEpoch'),
              controller: _remoteHostController!,
            ),
          ),
          if (_audioGuests.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 310,
              child: _buildActiveAudioGuestChips(),
            ),
        ],
      );
    }

    // Waiting / Connecting / Camera Off Full Screen View
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumbnailUrl.isNotEmpty)
          Opacity(
            opacity: 0.4,
            child: ZevCachedImage(imageUrl: thumbnailUrl, fit: BoxFit.cover),
          ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF0F172A).withValues(alpha: 0.75),
                const Color(0xFF050811).withValues(alpha: 0.95),
              ],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (context, child) {
                    final glow = 14.0 + (_pulseCtrl.value * 18.0);
                    return Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: ZevColors.primaryBlue.withValues(alpha: 0.6),
                          width: 2.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.4),
                            blurRadius: glow,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: child,
                    );
                  },
                  child: ZevCachedImage.avatar(imageUrl: hostAvatar, size: 90),
                ),
                const SizedBox(height: 14),
                Text(
                  '@$hostUsername',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _rtcError != null
                      ? _rtcError!
                      : _isRtcConnecting
                      ? 'Connecting to live room...'
                      : widget.isHost && _isCameraOff
                      ? 'Your camera is off'
                      : (_rtcJoined
                            ? 'Waiting for @$hostUsername...'
                            : 'Joining live stream...'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_audioGuests.isNotEmpty)
          Positioned(
            left: 12,
            bottom: 310,
            child: _buildActiveAudioGuestChips(),
          ),
      ],
    );
  }

  Widget _buildWaitingPlaceholder({
    required String avatar,
    required String username,
    required String label,
  }) {
    return Container(
      color: const Color(0xFF0B1120),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ZevCachedImage.avatar(imageUrl: avatar, size: 54),
            const SizedBox(height: 8),
            Text(
              '@$username',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  double get _webDesktopVideoAspectRatio {
    if (_isCurrentStreamLandscape) return 16 / 9;
    if (_isPkMatchActive ||
        _remoteBroadcasters.length == 1 ||
        (_isGuestOnStage && _remoteBroadcasters.isNotEmpty)) {
      return 18 / 16;
    }
    if (_remoteBroadcasters.length >= 2) return 16 / 9;
    return 9 / 16;
  }

  void _triggerHeartFromBottom([Offset? customPosition]) {
    final sz = MediaQuery.of(context).size;
    final isDesktop = kIsWeb && sz.width >= 720;
    if (isDesktop) {
      _triggerDoubleTapHeart(customPosition ?? const Offset(220.0, 460.0));
    } else {
      _triggerDoubleTapHeart(
        customPosition ?? Offset(sz.width - 40, sz.height - 90),
      );
    }
  }

  Widget _buildPkBattleStage({
    required String hostAvatar,
    required String hostUsername,
    required bool showHostLocal,
    required bool showRemoteVideo,
    required bool hasRemoteGuest,
  }) {
    final opponentUid = _remoteBroadcasters.isNotEmpty
        ? _remoteBroadcasters.keys.first
        : null;
    final opponentController = opponentUid != null
        ? _remoteBroadcasters[opponentUid]
        : null;

    final int redFlex;
    final int blueFlex;
    if (_pkRedScore == 0 && _pkBlueScore == 0) {
      redFlex = 50;
      blueFlex = 50;
    } else {
      final total = _pkRedScore + _pkBlueScore;
      final rawRed = ((_pkRedScore / total) * 100).round();
      redFlex = rawRed.clamp(12, 88);
      blueFlex = 100 - redFlex;
    }

    final isDesktop = kIsWeb && MediaQuery.of(context).size.width >= 720;
    final screenHeight = MediaQuery.of(context).size.height;
    final stageHeight = isDesktop
        ? (screenHeight * 0.70).clamp(460.0, 720.0)
        : (screenHeight * 0.44).clamp(310.0, 420.0);

    final videoRow = Row(
      children: [
        // Left Video: Host
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(left: 8, right: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFFF2D55).withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (showHostLocal)
                    AgoraVideoView(
                      key: const ValueKey('live_host_local_split'),
                      controller: _localBroadcasterController!,
                    )
                  else if (showRemoteVideo)
                    AgoraVideoView(
                      key: ValueKey(
                        'live_remote_split_${_remoteHostUid}_$_remoteHostEpoch',
                      ),
                      controller: _remoteHostController!,
                    )
                  else
                    _buildWaitingPlaceholder(
                      avatar: hostAvatar,
                      username: hostUsername,
                      label: 'Host',
                    ),

                  // Host Bottom Sub-Bar: Real Name Pill
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      children: [
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '@$hostUsername',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Right Video: Opponent / Co-Host
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(left: 3, right: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF0072FF).withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (opponentController != null)
                    AgoraVideoView(
                      key: ValueKey(
                        'live_remote_guest_${opponentUid}_${_remoteBroadcastersEpoch[opponentUid] ?? 0}',
                      ),
                      controller: opponentController,
                    )
                  else if (_isGuestOnStage &&
                      _localBroadcasterController != null &&
                      !_isCameraOff)
                    AgoraVideoView(
                      key: const ValueKey('live_guest_local_split'),
                      controller: _localBroadcasterController!,
                    )
                  else
                    _buildWaitingPlaceholder(
                      avatar: (_pkOpponentProfile?['avatar_url'] ?? '')
                          .toString(),
                      username: (_pkOpponentProfile?['username'] ?? 'Opponent')
                          .toString(),
                      label: 'Challenger',
                    ),

                  // Opponent Top-Right Mute Button Overlay
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () => _toggleMuteOpponent(opponentUid),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: _isOpponentAudioMuted
                              ? const Color(0xFFFF2D55).withValues(alpha: 0.85)
                              : Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _isOpponentAudioMuted
                                ? Colors.white
                                : Colors.white24,
                            width: 1.2,
                          ),
                        ),
                        child: Icon(
                          _isOpponentAudioMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),

                  // Opponent Bottom Sub-Bar: Real Name Pill
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      children: [
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '@${(_pkOpponentProfile?['username'] ?? 'opponent')}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return Column(
      mainAxisSize: isDesktop ? MainAxisSize.max : MainAxisSize.min,
      children: [
        // Spacing from top HUD
        SizedBox(
          height: isDesktop ? 12 : MediaQuery.of(context).padding.top + 76,
        ),

        // 1. PK Battle Score Bar matching reference exactly
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Dynamic Tug-of-War Score Bar
              Container(
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: Row(
                    children: [
                      // Red Side (Host)
                      Expanded(
                        flex: redFlex,
                        child: Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 14),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFFFF1E56), Color(0xFFFF5252)],
                            ),
                          ),
                          child: Text(
                            '$_pkRedScore',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                      // Center VS Capsule with Countdown Timer
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        color: const Color(0xFF0F172A),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              '⚡ VS',
                              style: TextStyle(
                                color: Color(0xFFFFD600),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatPkTime(_pkTimeRemaining),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Blue Side (Opponent)
                      Expanded(
                        flex: blueFlex,
                        child: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 14),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF0072FF), Color(0xFF00C6FF)],
                            ),
                          ),
                          child: Text(
                            '$_pkBlueScore',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 4),

              // Win Streak Badges directly under scores
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB800).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'WIN × $_hostWinStreak',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB800).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'WIN × $_opponentWinStreak',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 6),

        // 2. Side-by-Side Video Frames (Expanded on Desktop for spacious layout)
        if (isDesktop)
          Expanded(child: videoRow)
        else
          SizedBox(height: stageHeight, child: videoRow),

        if (_audioGuests.isNotEmpty) _buildActiveAudioGuestChips(),
      ],
    );
  }

  Widget _buildCoHostSplitStage({
    required String hostAvatar,
    required String hostUsername,
    required bool showHostLocal,
    required bool showRemoteVideo,
  }) {
    final opponentUid = _remoteBroadcasters.isNotEmpty
        ? _remoteBroadcasters.keys.first
        : null;
    final opponentController = opponentUid != null
        ? _remoteBroadcasters[opponentUid]
        : null;

    final isDesktop = kIsWeb && MediaQuery.of(context).size.width >= 720;
    final screenHeight = MediaQuery.of(context).size.height;
    final stageHeight = isDesktop
        ? (screenHeight * 0.70).clamp(460.0, 720.0)
        : (screenHeight * 0.44).clamp(320.0, 440.0);

    final videoRow = Row(
      children: [
        // Broadcaster 1 (Left Tile: Host)
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(left: 8, right: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.15),
                width: 1.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (showHostLocal)
                    AgoraVideoView(
                      key: const ValueKey('live_host_local_split'),
                      controller: _localBroadcasterController!,
                    )
                  else if (showRemoteVideo)
                    AgoraVideoView(
                      key: ValueKey(
                        'live_remote_split_${_remoteHostUid}_$_remoteHostEpoch',
                      ),
                      controller: _remoteHostController!,
                    )
                  else
                    _buildWaitingPlaceholder(
                      avatar: hostAvatar,
                      username: hostUsername,
                      label: 'Host',
                    ),
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '@$hostUsername',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Broadcaster 2 (Right Tile: Guest)
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(left: 3, right: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.15),
                width: 1.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (opponentController != null)
                    AgoraVideoView(
                      key: ValueKey(
                        'live_remote_guest_${opponentUid}_${_remoteBroadcastersEpoch[opponentUid] ?? 0}',
                      ),
                      controller: opponentController,
                    )
                  else if (_isGuestOnStage &&
                      _localBroadcasterController != null &&
                      !_isCameraOff)
                    AgoraVideoView(
                      key: const ValueKey('live_guest_local_split'),
                      controller: _localBroadcasterController!,
                    )
                  else
                    _buildWaitingPlaceholder(
                      avatar: '',
                      username: 'Co-Host',
                      label: 'Guest',
                    ),
                  // Guest Top-Right Mute Button Overlay
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () => _toggleMuteOpponent(opponentUid),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: _isOpponentAudioMuted
                              ? const Color(0xFFFF2D55).withValues(alpha: 0.85)
                              : Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _isOpponentAudioMuted
                                ? Colors.white
                                : Colors.white24,
                            width: 1.2,
                          ),
                        ),
                        child: Icon(
                          _isOpponentAudioMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Co-Host',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return Column(
      mainAxisSize: isDesktop ? MainAxisSize.max : MainAxisSize.min,
      children: [
        SizedBox(
          height: isDesktop ? 12 : MediaQuery.of(context).padding.top + 76,
        ),
        if (isDesktop)
          Expanded(child: videoRow)
        else
          SizedBox(height: stageHeight, child: videoRow),
        if (_audioGuests.isNotEmpty) _buildActiveAudioGuestChips(),
      ],
    );
  }

  Widget _buildMultiGuestGridStage({
    required String hostAvatar,
    required String hostUsername,
    required bool showHostLocal,
    required bool showRemoteVideo,
  }) {
    final guestUids = _remoteBroadcasters.keys.toList();

    return Column(
      children: [
        SizedBox(height: MediaQuery.of(context).padding.top + 70),
        Expanded(
          child: GridView.count(
            crossAxisCount: 2,
            padding: const EdgeInsets.all(4),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              // Host tile
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (showHostLocal)
                        AgoraVideoView(
                          key: const ValueKey('grid_host_local'),
                          controller: _localBroadcasterController!,
                        )
                      else if (showRemoteVideo)
                        AgoraVideoView(
                          key: ValueKey('grid_remote_$_remoteHostUid'),
                          controller: _remoteHostController!,
                        )
                      else
                        _buildWaitingPlaceholder(
                          avatar: hostAvatar,
                          username: hostUsername,
                          label: 'Host',
                        ),
                      Positioned(
                        bottom: 4,
                        left: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '@$hostUsername (Host)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Remote guest tiles
              ...guestUids.take(3).map((uid) {
                final ctrl = _remoteBroadcasters[uid];
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (ctrl != null)
                          AgoraVideoView(
                            key: ValueKey('grid_guest_$uid'),
                            controller: ctrl,
                          )
                        else
                          _buildWaitingPlaceholder(
                            avatar: '',
                            username: 'Guest $uid',
                            label: 'Co-Host',
                          ),
                        Positioned(
                          bottom: 4,
                          left: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Guest $uid',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        if (_audioGuests.isNotEmpty) _buildActiveAudioGuestChips(),
      ],
    );
  }

  Widget _buildActiveAudioGuestChips() {
    if (_audioGuests.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.50),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _audioGuests.take(5).map((guest) {
          final avatar = (guest['avatar_url'] ?? '').toString();
          final isMuted = guest['is_muted'] == true;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Stack(
              children: [
                AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (context, child) {
                    return Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: 0.4 + (_pulseCtrl.value * 0.5)),
                          width: 1.8,
                        ),
                      ),
                      child: child,
                    );
                  },
                  child: ZevCachedImage.avatar(imageUrl: avatar, size: 28),
                ),
                if (isMuted)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFEF4444),
                      ),
                      child: const Icon(
                        Icons.mic_off_rounded,
                        size: 8,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Future<void> _requestJoinStage() async {
    HapticFeedback.mediumImpact();
    final myProfile = _supabase.auth.currentUser;
    final myUid = myProfile?.id ?? '';
    if (myUid.isEmpty) return;

    final uname =
        (myProfile?.userMetadata?['username'] ??
                myProfile?.userMetadata?['full_name'] ??
                'User')
            .toString();
    final avatar = (myProfile?.userMetadata?['avatar_url'] ?? '').toString();

    setState(() => _hasPendingStageRequest = true);

    try {
      await _supabase.rpc(
        'request_live_stage',
        params: {
          'p_stream_id': _streamId,
          'p_username': uname,
          'p_avatar_url': avatar,
        },
      );
    } catch (e) {
      debugPrint('[LiveRoomScreen] Error requesting stage in DB: $e');
      try {
        await _supabase.from('live_stage_requests').upsert({
          'stream_id': _streamId,
          'user_id': myUid,
          'username': uname,
          'avatar_url': avatar,
          'status': 'pending',
          'created_at': DateTime.now().toIso8601String(),
        });
      } catch (err) {
        debugPrint(
          '[LiveRoomScreen] Fallback upsert stage request error: $err',
        );
      }
    }

    try {
      _roomChannel?.sendBroadcastMessage(
        event: 'stage_request',
        payload: {'user_id': myUid, 'username': uname, 'avatar_url': avatar},
      );
    } catch (_) {}

    _showToast('Stage request sent to host');
  }

  Future<void> _becomeStageGuest() async {
    final eng = _rtcEngine;
    if (eng == null) return;
    HapticFeedback.heavyImpact();

    try {
      final myUid = _supabase.auth.currentUser?.id;
      if (myUid != null) {
        await _supabase.from('live_stage_requests').upsert({
          'stream_id': _streamId,
          'user_id': myUid,
          'status': 'accepted',
          'is_video': true,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'stream_id,user_id').catchError((_) {});
      }

      if (!kIsWeb) {
        await Permission.camera.request();
        await Permission.microphone.request();
      }

      // 1. Fetch fresh live token with publisher privileges from backend
      final creds = await ZevRtcService.instance.fetchLiveToken(
        streamId: _streamId,
      );
      if (creds.token.isNotEmpty) {
        await eng.renewToken(creds.token);
      }

      await eng.updateChannelMediaOptions(
        const ChannelMediaOptions(
          publishCameraTrack: true,
          publishMicrophoneTrack: true,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
        ),
      );
      await eng.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      if (!kIsWeb) {
        try {
          await eng.setCameraCapturerConfiguration(
            const CameraCapturerConfiguration(
              cameraDirection: CameraDirection.cameraFront,
              followEncodeDimensionRatio: true,
            ),
          );
        } catch (e) {
          debugPrint('[LiveRoomScreen] Guest camera capturer config error: $e');
        }
      }
      await eng.enableLocalAudio(true);
      await eng.enableLocalVideo(true);
      await eng.muteLocalVideoStream(false);
      await eng.muteLocalAudioStream(false);
      try {
        await eng.startPreview();
      } catch (_) {}

      if (mounted) {
        setState(() {
          _isGuestOnStage = true;
          _hasPendingStageRequest = false;
          _localBroadcasterController = VideoViewController(
            rtcEngine: eng,
            canvas: VideoCanvas(
              uid: 0,
              renderMode: _effectiveRenderMode,
              mirrorMode: VideoMirrorModeType.videoMirrorModeAuto,
            ),
            useFlutterTexture: false,
          );
        });
        _showToast('You are now live on stage!');
      }
    } catch (e) {
      debugPrint('[LiveRoomScreen] Error becoming stage guest: $e');
    }
  }

  Future<void> _leaveStageGuest() async {
    final eng = _rtcEngine;
    if (eng == null) return;
    HapticFeedback.mediumImpact();

    try {
      final myUid = _supabase.auth.currentUser?.id;
      if (myUid != null) {
        try {
          await _supabase
              .from('live_stage_requests')
              .delete()
              .eq('stream_id', _streamId)
              .eq('user_id', myUid);
        } catch (_) {
          try {
            await _supabase
                .from('live_stage_requests')
                .update({'status': 'left'})
                .eq('stream_id', _streamId)
                .eq('user_id', myUid);
          } catch (_) {}
        }
      }

      _roomChannel?.sendBroadcastMessage(
        event: 'stage_left',
        payload: {'user_id': myUid},
      );

      await eng.stopPreview();
      await eng.enableLocalVideo(false);
      await eng.muteLocalVideoStream(true);
      await eng.muteLocalAudioStream(true);
      await eng.setClientRole(role: ClientRoleType.clientRoleAudience);
      if (mounted) {
        setState(() {
          _isGuestOnStage = false;
          _localBroadcasterController?.dispose();
          _localBroadcasterController = null;
        });
        _showToast('You left the stage');
      }
    } catch (e) {
      debugPrint('[LiveRoomScreen] Error leaving stage: $e');
    }
  }

  void _openStageManagementSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.65,
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.98),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white30,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.groups_rounded,
                          color: Color(0xFF38BDF8),
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          widget.isHost
                              ? 'Stage Guests & Queue'
                              : 'Stage Co-host',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            'Room: $_viewerCount viewers (100+ cap)',
                            style: const TextStyle(
                              color: Color(0xFF6EE7B7),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Stage content
                    Expanded(
                      child: widget.isHost
                          ? _buildHostStageContent(setSheetState)
                          : _buildViewerStageContent(setSheetState),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHostStageContent(StateSetter setSheetState) {
    final participants = _collectInRoomParticipants();
    final activeBroadcasterUids =
        _remoteBroadcasters.keys.map((k) => k.toString()).toSet();
    final pendingRequestUids =
        _stageRequests.map((r) => r['user_id']?.toString()).toSet();
    final availableAudience = participants.where((u) {
      final uid = (u['id'] ?? u['user_id'] ?? '').toString();
      return uid.isNotEmpty &&
          !activeBroadcasterUids.contains(uid) &&
          !pendingRequestUids.contains(uid);
    }).toList();

    if (_stageRequests.isEmpty &&
        _remoteBroadcasters.isEmpty &&
        availableAudience.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.person_add_disabled_rounded,
              color: Colors.white38,
              size: 40,
            ),
            const SizedBox(height: 10),
            const Text(
              'No viewers in room yet',
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Active viewers in the room will appear here for you to invite to stage.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.4),
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      children: [
        if (_remoteBroadcasters.isNotEmpty) ...[
          const Text(
            'ACTIVE CO-HOSTS ON STAGE',
            style: TextStyle(
              color: Color(0xFF6EE7B7),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          ..._remoteBroadcasters.keys.map((uid) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.videocam_rounded,
                    color: Color(0xFF10B981),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'UID $uid (Co-Host)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () async {
                      try {
                        await _supabase.rpc(
                          'respond_live_stage_request',
                          params: {
                            'p_stream_id': _streamId,
                            'p_target_user_id': '$uid',
                            'p_action': 'kick',
                          },
                        );
                      } catch (e) {
                        debugPrint(
                          '[LiveRoomScreen] Error kicking stage guest: $e',
                        );
                        try {
                          await _supabase
                              .from('live_stage_requests')
                              .update({'status': 'kicked'})
                              .eq('stream_id', _streamId)
                              .eq('user_id', '$uid');
                        } catch (_) {}
                      }
                      _roomChannel?.sendBroadcastMessage(
                        event: 'stage_kicked',
                        payload: {'user_id': '$uid'},
                      );
                      setState(() {
                        _remoteBroadcasters[uid]?.dispose();
                        _remoteBroadcasters.remove(uid);
                      });
                      setSheetState(() {});
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFEF4444)),
                      ),
                      child: const Text(
                        'Remove',
                        style: TextStyle(
                          color: Color(0xFFFCA5A5),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 14),
        ],

        if (_stageRequests.isNotEmpty) ...[
          Text(
            'PENDING REQUESTS (${_stageRequests.length})',
            style: const TextStyle(
              color: Color(0xFFFFD600),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          ..._stageRequests.map((req) {
            final uid = req['user_id']?.toString() ?? '';
            final uname = req['username']?.toString() ?? 'User';
            final avatar = req['avatar_url']?.toString() ?? '';

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  ZevCachedImage.avatar(imageUrl: avatar, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '@$uname',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () async {
                      try {
                        await _supabase.rpc(
                          'respond_live_stage_request',
                          params: {
                            'p_stream_id': _streamId,
                            'p_target_user_id': uid,
                            'p_action': 'reject',
                          },
                        );
                      } catch (e) {
                        debugPrint(
                          '[LiveRoomScreen] Error declining stage request: $e',
                        );
                        try {
                          await _supabase
                              .from('live_stage_requests')
                              .update({'status': 'rejected'})
                              .eq('stream_id', _streamId)
                              .eq('user_id', uid);
                        } catch (_) {}
                      }
                      _roomChannel?.sendBroadcastMessage(
                        event: 'stage_declined',
                        payload: {'user_id': uid},
                      );
                      _roomChannel?.sendBroadcastMessage(
                        event: 'stage_rejected',
                        payload: {'user_id': uid},
                      );
                      setState(
                        () => _stageRequests.removeWhere(
                          (r) => r['user_id'] == uid,
                        ),
                      );
                      setSheetState(() {});
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Decline',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () async {
                      try {
                        await _supabase.rpc(
                          'respond_live_stage_request',
                          params: {
                            'p_stream_id': _streamId,
                            'p_target_user_id': uid,
                            'p_action': 'accept',
                          },
                        );
                      } catch (e) {
                        debugPrint(
                          '[LiveRoomScreen] Error accepting stage request: $e',
                        );
                        try {
                          await _supabase
                              .from('live_stage_requests')
                              .update({'status': 'accepted'})
                              .eq('stream_id', _streamId)
                              .eq('user_id', uid);
                        } catch (_) {}
                      }
                      _roomChannel?.sendBroadcastMessage(
                        event: 'stage_accepted',
                        payload: {'user_id': uid},
                      );
                      setState(() {
                        _stageRequests.removeWhere((r) => r['user_id'] == uid);
                      });
                      setSheetState(() {});
                      _showToast('Accepted @$uname to stage!');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF059669)],
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Accept',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 14),
        ],

        // Audience in room that host can invite directly
        if (availableAudience.isNotEmpty) ...[
          const Text(
            'AUDIENCE IN ROOM (INVITE TO STAGE 🎙️)',
            style: TextStyle(
              color: Color(0xFF38BDF8),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          ...availableAudience.map((user) {
            final uid = (user['id'] ?? user['user_id'] ?? '').toString();
            final uname = (user['username'] ?? 'User').toString();
            final avatar = (user['avatar_url'] ?? '').toString();

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  ZevCachedImage.avatar(imageUrl: avatar, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '@$uname',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      final myUid = _supabase.auth.currentUser?.id ?? '';
                      final myUname = (_supabase
                                  .auth
                                  .currentUser
                                  ?.userMetadata?['username'] ??
                              _supabase
                                  .auth
                                  .currentUser
                                  ?.userMetadata?['full_name'] ??
                              'Host')
                          .toString();
                      _supabase.from('live_stage_requests').upsert({
                        'stream_id': _streamId,
                        'user_id': uid,
                        'status': 'accepted',
                        'is_video': true,
                        'updated_at': DateTime.now().toUtc().toIso8601String(),
                      }, onConflict: 'stream_id,user_id').catchError((_) {});
                      _roomChannel?.sendBroadcastMessage(
                        event: 'stage_invite',
                        payload: {
                          'target_user_id': uid,
                          'host_id': myUid,
                          'host_name': myUname,
                          'stream_id': _streamId,
                        },
                      );
                      _showToast('🎙️ Stage invitation sent to @$uname');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Invite to Stage 🎙️',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildViewerStageContent(StateSetter setSheetState) {
    if (_isGuestOnStage) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF10B981).withValues(alpha: 0.2),
              ),
              child: const Icon(
                Icons.videocam_rounded,
                color: Color(0xFF10B981),
                size: 38,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'You are live on stage!',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your video and mic are broadcasting live.',
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
            const SizedBox(height: 18),
            // Quick guest tools row
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    _switchLiveCamera();
                  },
                  icon: const Icon(Icons.flip_camera_ios_rounded, size: 16),
                  label: const Text('Flip Camera'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    _toggleLiveMic();
                    setSheetState(() {});
                  },
                  icon: Icon(
                    _isMicMuted
                        ? Icons.mic_off_rounded
                        : Icons.mic_rounded,
                    size: 16,
                    color: _isMicMuted
                        ? const Color(0xFFFF2D55)
                        : const Color(0xFF10B981),
                  ),
                  label: Text(_isMicMuted ? 'Unmute' : 'Mute'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _leaveStageGuest();
              },
              icon: const Icon(Icons.logout_rounded, size: 16),
              label: const Text('Leave Stage'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_hasPendingStageRequest) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              color: Color(0xFFFFD600),
              size: 36,
            ),
            const SizedBox(height: 10),
            const Text(
              'Request Sent (Pending Approval)',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'The host has been notified. You will join the stage once approved.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () async {
                final myUid = _supabase.auth.currentUser?.id;
                if (myUid != null) {
                  try {
                    await _supabase
                        .from('live_stage_requests')
                        .delete()
                        .eq('stream_id', _streamId)
                        .eq('user_id', myUid);
                  } catch (_) {
                    try {
                      await _supabase
                          .from('live_stage_requests')
                          .update({'status': 'left'})
                          .eq('stream_id', _streamId)
                          .eq('user_id', myUid);
                    } catch (_) {}
                  }
                  try {
                    _roomChannel?.sendBroadcastMessage(
                      event: 'stage_left',
                      payload: {'user_id': myUid},
                    );
                  } catch (_) {}
                }
                setState(() => _hasPendingStageRequest = false);
                setSheetState(() {});
                _showToast('Request canceled');
              },
              child: const Text(
                'Cancel Request',
                style: TextStyle(color: Color(0xFFFCA5A5)),
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.person_add_alt_1_rounded,
            color: Color(0xFF38BDF8),
            size: 40,
          ),
          const SizedBox(height: 12),
          const Text(
            'Request to Join Stage',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Go live with the host in split screen or audio seats in front of 100+ viewers.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _requestJoinStage();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Send Stage Request',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  void _openGiftSheet() {
    HapticFeedback.selectionClick();
    _fetchMyCoinsBalance();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Sheet Handle
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white30,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Coins Header
                    Row(
                      children: [
                        const Text(
                          'Send Gift',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            await ZevCoinsScreen.open(context);
                            await _fetchMyCoinsBalance();
                            if (mounted) {
                              setSheetState(() {});
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFFFB800,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(
                                  0xFFFFB800,
                                ).withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  '🪙',
                                  style: TextStyle(fontSize: 13),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '$_myCoinsBalance Coins',
                                  style: const TextStyle(
                                    color: Color(0xFFFFD600),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: Color(0xFFFFD600),
                                  size: 13,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Gift Grid (8 gifts)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.85,
                          ),
                      itemCount: _availableGifts.length,
                      itemBuilder: (ctx, idx) {
                        final gift = _availableGifts[idx];
                        return GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            _sendGift(gift);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  gift['emoji'] as String,
                                  style: const TextStyle(fontSize: 32),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  gift['name'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      '🪙',
                                      style: TextStyle(fontSize: 9),
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      '${gift['coins']}',
                                      style: const TextStyle(
                                        color: Color(0xFFFFD600),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _sendGift(Map<String, dynamic> gift) async {
    HapticFeedback.heavyImpact();
    final myProfile = _supabase.auth.currentUser;
    if (myProfile == null) {
      _showToast('Please sign in to send gifts.');
      return;
    }

    final hostId =
        widget.hostProfile['id']?.toString() ??
        widget.stream['host_id']?.toString() ??
        '';

    if (hostId.isEmpty) {
      _showToast('Host information unavailable.');
      return;
    }

    if (widget.isHost || hostId == myProfile.id) {
      _showToast('You cannot send gifts to your own live stream.');
      return;
    }

    final giftName = gift['name'] as String;
    final giftEmoji = gift['emoji'] as String;
    final points = (gift['coins'] as num).toInt();

    if (_myCoinsBalance < points) {
      _showToast(
        'Insufficient coins. You have $_myCoinsBalance coins, but need $points coins.',
      );
      ZevCoinsScreen.open(context);
      return;
    }

    // 1. Atomic Supabase RPC: Deduct sender coins, convert to USD, credit 40% to Creator and 60% to Platform
    try {
      final res = await _supabase.rpc(
        'send_live_gift',
        params: {
          'p_receiver_id': hostId,
          'p_gift_name': giftName,
          'p_gift_emoji': giftEmoji,
          'p_coins': points,
          'p_room_id': widget.stream['id']?.toString() ?? '',
        },
      );

      if (res != null && res is Map) {
        if (res['sender_coins_balance'] != null && mounted) {
          setState(() {
            _myCoinsBalance = (res['sender_coins_balance'] as num).toInt();
          });
        }
        if (res['stream_total_coins'] != null && mounted) {
          setState(() {
            _streamTotalCoins = (res['stream_total_coins'] as num).toInt();
          });
        }
      } else if (mounted) {
        setState(() {
          _myCoinsBalance = (_myCoinsBalance - points).clamp(0, 999999999);
          _streamTotalCoins += points;
        });
      }

      final senderName =
          (myProfile.userMetadata?['username'] ??
                  myProfile.userMetadata?['full_name'] ??
                  'Viewer')
              .toString();
      final senderAvatar = (myProfile.userMetadata?['avatar_url'] ?? '')
          .toString();

      // Trigger local animation & haptics
      _showGiftCelebration(
        senderName: senderName,
        senderAvatar: senderAvatar,
        giftName: giftName,
        giftEmoji: giftEmoji,
        points: points,
      );

      // Broadcast realtime event to everyone in the room
      try {
        _roomChannel?.sendBroadcastMessage(
          event: 'gift_sent',
          payload: {
            'sender_name': senderName,
            'sender_avatar': senderAvatar,
            'gift_name': giftName,
            'gift_emoji': giftEmoji,
            'points': points,
            'stream_total_coins': _streamTotalCoins,
          },
        );
      } catch (_) {}

      // Add gift message to comment stream
      final giftComment = {
        'id': 'gift_${DateTime.now().millisecondsSinceEpoch}',
        'user_id': myProfile.id,
        'comment_text': 'sent $giftName $giftEmoji',
        'created_at': DateTime.now().toIso8601String(),
      };
      if (mounted) {
        setState(() {
          _comments.add(giftComment);
          if (_comments.length > 200) {
            _comments.removeRange(0, _comments.length - 150);
          }
        });
        _scrollToBottom();
      }
      _showToast('Sent $giftName $giftEmoji to support the creator!');
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('INSUFFICIENT_COINS')) {
        _showRechargeDialog(points, giftName);
      } else {
        _showToast('Gift transaction error: $e');
      }
    }
  }

  void _showRechargeDialog(int requiredCoins, String giftName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Text('🪙', style: TextStyle(fontSize: 26)),
            SizedBox(width: 8),
            Text(
              'Not Enough Coins',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
          ],
        ),
        content: Text(
          'You need $requiredCoins coins to send $giftName.\n\nRecharge your coins on the ZEV Web Portal with 0% platform fee and get up to 30% bonus coins!',
          style: const TextStyle(
            fontSize: 13,
            height: 1.45,
            color: Color(0xFF475569),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00D4FF),
              foregroundColor: const Color(0xFF080D1A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              ZevCoinsScreen.open(context);
            },
            child: const Text(
              'Recharge Coins',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  void _showGiftCelebration({
    required String senderName,
    required String senderAvatar,
    required String giftName,
    required String giftEmoji,
    required int points,
  }) {
    HapticFeedback.heavyImpact();
    _spawnFloatingEmoji(giftEmoji, incrementCounter: true);
    for (int i = 0; i < 6; i++) {
      Future.delayed(Duration(milliseconds: i * 80), () {
        if (mounted) _spawnFloatingEmoji(giftEmoji);
      });
    }

    if (_isPkMatchActive) {
      setState(() {
        _pkRedScore += points;
      });
      try {
        _roomChannel?.sendBroadcastMessage(
          event: 'pk_update',
          payload: {
            'red': _pkRedScore,
            'blue': _pkBlueScore,
            'time': _pkTimeRemaining,
          },
        );
      } catch (_) {}
    }

    setState(() {
      _reactionTotal += points;
      _activeGiftBanner = {
        'sender': senderName,
        'avatar': senderAvatar,
        'gift': giftName,
        'emoji': giftEmoji,
        'points': points,
      };
    });

    _giftBannerTimer?.cancel();
    _giftBannerTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) {
        setState(() => _activeGiftBanner = null);
      }
    });
  }

  Widget _buildGiftCelebrationBanner() {
    final banner = _activeGiftBanner;
    if (banner == null) return const SizedBox.shrink();

    final isDesktop = kIsWeb && MediaQuery.of(context).size.width >= 720;
    final topPos = isDesktop
        ? 20.0
        : (_isPkMatchActive
            ? MediaQuery.of(context).padding.top + 130
            : MediaQuery.of(context).padding.top + 60);

    return Positioned(
      top: topPos,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 350),
          curve: Curves.elasticOut,
          builder: (context, val, child) {
            return Transform.scale(
              scale: 0.8 + (0.2 * val),
              child: Opacity(opacity: val.clamp(0.0, 1.0), child: child),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF2D55), Color(0xFFFF8A00), Color(0xFFFFD600)],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF2D55).withValues(alpha: 0.6),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ],
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ZevCachedImage.avatar(
                  imageUrl: banner['avatar']?.toString() ?? '',
                  size: 28,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${banner['sender']} sent ${banner['gift']}!',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                        ),
                      ),
                      Text(
                        '+${banner['points']} points to host',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Text('${banner['emoji']}', style: const TextStyle(fontSize: 26)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showParticipantsSheet() {
    HapticFeedback.lightImpact();
    bool loadedOnce = false;
    bool loading = true;
    List<Map<String, dynamic>> participants = [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          if (!loadedOnce) {
            loadedOnce = true;
            Future(() async {
              List<Map<String, dynamic>> combined = [];
              try {
                final vRes = await _supabase
                    .from('live_viewers')
                    .select('user_id, joined_at')
                    .eq('stream_id', _streamId)
                    .eq('is_active', true)
                    .order('joined_at', ascending: false);
                final rows = (vRes as List)
                    .whereType<Map>()
                    .map((r) => Map<String, dynamic>.from(r))
                    .toList();
                final uids = rows
                    .map((r) => r['user_id']?.toString() ?? '')
                    .where((id) => id.isNotEmpty)
                    .toSet()
                    .toList();
                await _ensureProfilesLoaded(uids);
                combined = rows.map((r) {
                  final uid = r['user_id']?.toString() ?? '';
                  final p = _profileCache[uid] ?? const <String, dynamic>{};
                  return {
                    'user_id': uid,
                    'joined_at': r['joined_at']?.toString(),
                    ...p,
                  };
                }).toList();
              } catch (e) {
                debugPrint('[LiveRoomScreen] load participants notice: $e');
              }
              if (ctx.mounted) {
                setSheetState(() {
                  participants = combined;
                  loading = false;
                });
              }
            });
          }

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: Container(
              decoration: const BoxDecoration(
                color: ZevColors.softSurface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.fromBorderSide(
                  BorderSide(color: Colors.white, width: 1.5),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: ZevColors.secondaryBlue.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.groups_rounded,
                            color: ZevColors.secondaryBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Active Participants',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: ZevColors.deepNavy,
                                ),
                              ),
                              Text(
                                '$_viewerCount in room • Peak $_peakViewerCount',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: ZevColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: ZevColors.primaryBlue,
                          ),
                        ),
                      )
                    else if (participants.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: ZevColors.border),
                        ),
                        child: const Text(
                          'No active participants currently listed.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: ZevColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: participants.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final p = participants[idx];
                            final uid = p['user_id']?.toString() ?? '';
                            final uname = (p['username'] ?? 'user').toString();
                            final full =
                                '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'
                                    .trim();
                            final avatar = (p['avatar_url'] ?? '').toString();
                            final verified = p['is_verified'] == true;
                            final isRoomHost =
                                uid == widget.stream['host_id']?.toString();

                            return GestureDetector(
                              onTap: () {
                                Navigator.pop(ctx);
                                if (uid.isNotEmpty) {
                                  ProfileScreen.open(context, userId: uid);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: ZevColors.border),
                                ),
                                child: Row(
                                  children: [
                                    ZevCachedImage.avatar(
                                      imageUrl: avatar,
                                      size: 40,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  full.isNotEmpty
                                                      ? full
                                                      : '@$uname',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: ZevColors.deepNavy,
                                                  ),
                                                ),
                                              ),
                                              if (verified) ...[
                                                const SizedBox(width: 4),
                                                const Icon(
                                                  Icons.verified_rounded,
                                                  size: 14,
                                                  color: ZevColors.primaryBlue,
                                                ),
                                              ],
                                            ],
                                          ),
                                          Text(
                                            '@$uname • ${TimeAgo.fromIsoString(p['joined_at']?.toString())}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: ZevColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isRoomHost)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ZevColors.primaryBlue
                                              .withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Text(
                                          'HOST',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: ZevColors.deepNavy,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showToast(String msg, {bool isError = false}) {
    if (!mounted) return;
    _activeToastTimer?.cancel();
    setState(() {
      _activeToastMessage = msg;
      _activeToastIsError = isError;
    });
    _activeToastTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        setState(() {
          _activeToastMessage = null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hostId = widget.stream['host_id']?.toString() ?? '';
    final hostUsername = (widget.hostProfile['username'] ?? 'host').toString();
    final hostFullName =
        '${widget.hostProfile['first_name'] ?? ''} ${widget.hostProfile['last_name'] ?? ''}'
            .trim();
    final hostAvatar = (widget.hostProfile['avatar_url'] ?? '').toString();
    final hostVerified = widget.hostProfile['is_verified'] == true;
    final roomTitle = (widget.stream['title'] ?? 'Live Room').toString();
    final category = (widget.stream['category'] ?? 'General').toString();
    final thumbnailUrl = (widget.stream['thumbnail_url'] ?? '').toString();
    final startedAt = widget.stream['started_at']?.toString();

    final screenSize = MediaQuery.sizeOf(context);
    final isWideWeb = kIsWeb && screenSize.width > 768;

    return PopScope(
      canPop: !widget.isHost || _isEnded || _allowHostPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final ended = await _confirmAndEndRoom();
        if (ended && mounted) {
          navigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: isWideWeb
                  ? _buildWebDesktopLayout(
                      hostId: hostId,
                      hostUsername: hostUsername,
                      hostFullName: hostFullName,
                      hostAvatar: hostAvatar,
                      hostVerified: hostVerified,
                      roomTitle: roomTitle,
                      category: category,
                      thumbnailUrl: thumbnailUrl,
                    )
                  : (_isCurrentStreamLandscape
                        ? _buildMobileLandscapeLayout(
                            hostId: hostId,
                            hostUsername: hostUsername,
                            hostFullName: hostFullName,
                            hostAvatar: hostAvatar,
                            hostVerified: hostVerified,
                            roomTitle: roomTitle,
                            category: category,
                            thumbnailUrl: thumbnailUrl,
                            startedAt: startedAt,
                          )
                        : _buildMobilePortraitLayout(
                            hostId: hostId,
                            hostUsername: hostUsername,
                            hostFullName: hostFullName,
                            hostAvatar: hostAvatar,
                            hostVerified: hostVerified,
                            roomTitle: roomTitle,
                            category: category,
                            thumbnailUrl: thumbnailUrl,
                            startedAt: startedAt,
                          )),
            ),
            if (_activeCoinChest != null)
              Positioned(
                top: isWideWeb ? 28 : MediaQuery.of(context).padding.top + 72,
                right: 14,
                child: _buildFloatingCoinChest(),
              ),
            if (_activeToastMessage != null)
              Positioned(
                top: isWideWeb ? 24 : MediaQuery.of(context).padding.top + 64,
                left: 24,
                right: 24,
                child: Center(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _activeToastMessage != null ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: (_activeToastIsError
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF0F172A))
                              .withValues(alpha: 0.82),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                            width: 0.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Text(
                          _activeToastMessage!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebDesktopLayout({
    required String hostId,
    required String hostUsername,
    required String hostFullName,
    required String hostAvatar,
    required bool hostVerified,
    required String roomTitle,
    required String category,
    required String thumbnailUrl,
  }) {
    return Row(
      children: [
        // Main video player stage
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Ambient blurred backdrop
              if (thumbnailUrl.isNotEmpty)
                Positioned.fill(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 45, sigmaY: 45),
                    child: Opacity(
                      opacity: 0.28,
                      child: ZevCachedImage(
                        imageUrl: thumbnailUrl,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              Container(color: Colors.black.withValues(alpha: 0.82)),

              // Centered video player card (dynamic aspect ratio: 9/16 for portrait, 18/16 for PK/co-host, 16/9 for landscape/grid)
              Center(
                child: AspectRatio(
                  aspectRatio: _webDesktopVideoAspectRatio,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.8),
                          blurRadius: 30,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onDoubleTapDown: (details) {
                              _triggerDoubleTapHeart(details.localPosition);
                            },
                            child: _buildFullscreenVideoStage(
                              hostAvatar: hostAvatar,
                              hostUsername: hostUsername,
                              thumbnailUrl: thumbnailUrl,
                              forceRaw: true,
                            ),
                          ),
                          // LIVE badge over the video card
                          Positioned(
                            top: 14,
                            left: 14,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFF2D55),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'LIVE',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  if (category.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      category,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.7,
                                        ),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          // Floating reactions inside the video card
                          Positioned.fill(
                            child: IgnorePointer(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  return Stack(
                                    children: _floatingReactions.map((r) {
                                      return _AnimatedReactionParticle(
                                        key: ValueKey(r.id),
                                        emoji: r.emoji,
                                        left:
                                            constraints.maxWidth *
                                            r.leftFraction,
                                      );
                                    }).toList(),
                                  );
                                },
                              ),
                            ),
                          ),
                          // Floating hearts inside the video card
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Stack(
                                children: _flyingHearts.map((heart) {
                                  return _FlyingHeartWidget(
                                    key: ValueKey(heart.id),
                                    item: heart,
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                          // Gift Celebration Banner over Desktop Video Card
                          _buildGiftCelebrationBanner(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Web Exit / Close Button (top-left)
              Positioned(
                top: 18,
                left: 18,
                child: GestureDetector(
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    final ended = await _confirmAndEndRoom();
                    if (ended && mounted) {
                      navigator.pop();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Dedicated Right Interaction Sidebar (width 380)
        _buildWebChatSidebar(
          hostId: hostId,
          hostUsername: hostUsername,
          hostFullName: hostFullName,
          hostAvatar: hostAvatar,
          hostVerified: hostVerified,
          roomTitle: roomTitle,
          category: category,
        ),
      ],
    );
  }

  Widget _buildWebChatSidebar({
    required String hostId,
    required String hostUsername,
    required String hostFullName,
    required String hostAvatar,
    required bool hostVerified,
    required String roomTitle,
    required String category,
  }) {
    return Container(
      width: 380,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.96),
        border: Border(
          left: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        top: true,
        bottom: true,
        child: Column(
          children: [
            // Sidebar Header: Host profile + coins + viewer count
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: hostId.isNotEmpty
                            ? () => ProfileScreen.open(context, userId: hostId)
                            : null,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                Color(0xFFFF007A),
                                Color(0xFFFF5400),
                                Color(0xFFFFD600),
                              ],
                            ),
                          ),
                          child: ZevCachedImage.avatar(
                            imageUrl: hostAvatar,
                            size: 38,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    hostFullName.isNotEmpty
                                        ? hostFullName
                                        : '@$hostUsername',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (hostVerified) ...[
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.verified_rounded,
                                    color: Color(0xFF38BDF8),
                                    size: 14,
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              '@$hostUsername',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!widget.isHost) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _toggleFollowHost,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              gradient: _isFollowingHost
                                  ? null
                                  : const LinearGradient(
                                      colors: [
                                        Color(0xFFFF007A),
                                        Color(0xFFFF5400),
                                      ],
                                    ),
                              color: _isFollowingHost
                                  ? Colors.white.withValues(alpha: 0.15)
                                  : null,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _isFollowingHost ? 'Following' : 'Follow',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      // Stream Gift Coins Badge (Gold)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFFFB800,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(
                              0xFFFFB800,
                            ).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('🪙', style: TextStyle(fontSize: 12)),
                            const SizedBox(width: 5),
                            Text(
                              _formatCoins(_streamTotalCoins),
                              style: const TextStyle(
                                color: Color(0xFFFFD600),
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Viewers count badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.people_rounded,
                              color: Colors.white70,
                              size: 13,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$_viewerCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (roomTitle.isNotEmpty)
                        Flexible(
                          child: Text(
                            roomTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // Realtime gift banner if active
            _buildGiftCelebrationBanner(),

            // Active Co-Host or Audio Guest Chips if any
            if (_audioGuests.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: _buildActiveAudioGuestChips(),
              ),

            // Live Chat Messages Stream
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: _buildFloatingChatOverlay(
                  hostId: hostId,
                  isWebSidebar: true,
                ),
              ),
            ),

            // Sidebar Footer: Web input field + action buttons
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Text input row
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: TextField(
                            controller: _commentCtrl,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                            cursorColor: const Color(0xFF67E8F9),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendComment(),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: 'Send a comment...',
                              hintStyle: TextStyle(
                                color: Colors.white.withValues(alpha: 0.45),
                                fontSize: 13,
                              ),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 11,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _sendComment,
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFF38BDF8)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF6366F1,
                                ).withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: _isSendingComment
                              ? const Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                )
                              : const Center(
                                  child: Icon(
                                    Icons.send_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Quick Action Buttons Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (widget.isHost && !_isEnded) ...[
                        // Stage requests
                        _buildRoundActionButton(
                          icon: Icons.groups_rounded,
                          iconColor: _stageRequests.isNotEmpty
                              ? const Color(0xFF10B981)
                              : Colors.white,
                          gradient: _stageRequests.isNotEmpty
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFF10B981),
                                    Color(0xFF059669),
                                  ],
                                )
                              : null,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          badge: _stageRequests.isNotEmpty
                              ? '${_stageRequests.length}'
                              : (_audioGuests.isNotEmpty
                                    ? '${_audioGuests.length}'
                                    : null),
                          onTap: _openStageManagementSheet,
                        ),
                        // PK Battle
                        _buildRoundActionButton(
                          icon: Icons.sports_kabaddi_rounded,
                          iconColor: _isPkMatchActive
                              ? const Color(0xFFFFD600)
                              : Colors.white,
                          gradient: _isPkMatchActive
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFFFF2D55),
                                    Color(0xFF6366F1),
                                  ],
                                )
                              : null,
                          backgroundColor: _isPkMatchActive
                              ? null
                              : Colors.white.withValues(alpha: 0.08),
                          badge: 'PK',
                          onTap: _openPkMatchSheet,
                        ),
                        // Share
                        _buildRoundActionButton(
                          icon: Icons.reply_rounded,
                          iconColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          badge: 'Share',
                          onTap: _openShareWithFollowersSheet,
                        ),
                        // Host Tools
                        _buildRoundActionButton(
                          icon: Icons.more_horiz_rounded,
                          iconColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          badge: 'Tools',
                          onTap: _openHostToolsSheet,
                        ),
                      ] else ...[
                        // Viewer: Stage request
                        _buildRoundActionButton(
                          icon: Icons.person_add_alt_1_rounded,
                          iconColor: _isGuestOnStage
                              ? const Color(0xFF10B981)
                              : Colors.white,
                          gradient: _isGuestOnStage
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFF10B981),
                                    Color(0xFF059669),
                                  ],
                                )
                              : null,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          badge: _isGuestOnStage ? 'Live' : null,
                          onTap: _openStageManagementSheet,
                        ),
                        if (_isGuestOnStage) ...[
                          _buildRoundActionButton(
                            icon: Icons.flip_camera_ios_rounded,
                            iconColor: Colors.white,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            badge: 'Flip',
                            onTap: _switchLiveCamera,
                          ),
                          _buildRoundActionButton(
                            icon: _isMicMuted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            iconColor: _isMicMuted
                                ? const Color(0xFFFF2D55)
                                : const Color(0xFF10B981),
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            badge: _isMicMuted ? 'Muted' : 'Mic',
                            onTap: _toggleLiveMic,
                          ),
                        ],
                        // Rose
                        _buildRoundActionButton(
                          icon: Icons.local_florist_rounded,
                          iconColor: const Color(0xFFFF2D55),
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF2D55), Color(0xFFFF758C)],
                          ),
                          badge: 'Rose',
                          onTap: () => _sendGift(_availableGifts[0]),
                        ),
                        // Gift
                        _buildRoundActionButton(
                          icon: Icons.card_giftcard_rounded,
                          gradient: const LinearGradient(
                            colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                          ),
                          badge: 'Gift',
                          onTap: _openGiftSheet,
                        ),
                        // Like / Heart
                        _buildRoundActionButton(
                          icon: Icons.favorite_rounded,
                          iconColor: const Color(0xFFFF2D55),
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          onTap: () {
                            _triggerHeartFromBottom();
                          },
                        ),
                        // Share
                        _buildRoundActionButton(
                          icon: Icons.reply_rounded,
                          iconColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          onTap: _openShareWithFollowersSheet,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileLandscapeLayout({
    required String hostId,
    required String hostUsername,
    required String hostFullName,
    required String hostAvatar,
    required bool hostVerified,
    required String roomTitle,
    required String category,
    required String thumbnailUrl,
    required String? startedAt,
  }) {
    return SafeArea(
      child: Column(
        children: [
          // Top Overlay Header
          _buildTopOverlayHeader(
            hostId: hostId,
            hostUsername: hostUsername,
            hostFullName: hostFullName,
            hostAvatar: hostAvatar,
            hostVerified: hostVerified,
            roomTitle: roomTitle,
            category: category,
            startedAt: startedAt,
          ),
          // 16:9 Landscape Video Fit (Zero cropping / zero forehead zoom)
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTapDown: (details) {
                      _triggerDoubleTapHeart(details.localPosition);
                    },
                    child: _buildFullscreenVideoStage(
                      hostAvatar: hostAvatar,
                      hostUsername: hostUsername,
                      thumbnailUrl: thumbnailUrl,
                      forceRaw: true,
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Stack(
                        children: _flyingHearts.map((heart) {
                          return _FlyingHeartWidget(
                            key: ValueKey(heart.id),
                            item: heart,
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Realtime Fullscreen Gift Celebration Banner
          _buildGiftCelebrationBanner(),
          // Floating Comments Stream (fills rest of screen)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF0F172A).withValues(alpha: 0.95),
                    const Color(0xFF050811).withValues(alpha: 0.98),
                  ],
                ),
              ),
              child: _buildFloatingChatOverlay(hostId: hostId),
            ),
          ),
          // Bottom Actions Dock
          _buildBottomActionsBar(),
        ],
      ),
    );
  }

  Widget _buildMobilePortraitLayout({
    required String hostId,
    required String hostUsername,
    required String hostFullName,
    required String hostAvatar,
    required bool hostVerified,
    required String roomTitle,
    required String category,
    required String thumbnailUrl,
    required String? startedAt,
  }) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Fullscreen Agora Live Video Stage
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTapDown: (details) {
              _triggerDoubleTapHeart(details.localPosition);
            },
            onTap: () {
              FocusScope.of(context).unfocus();
            },
            child: _buildFullscreenVideoStage(
              hostAvatar: hostAvatar,
              hostUsername: hostUsername,
              thumbnailUrl: thumbnailUrl,
            ),
          ),
        ),

        // 2. Dark Vignette Gradients for clear text/control readability over video
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 180,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.75),
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 380,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.92),
                    Colors.black.withValues(alpha: 0.55),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),

        // 3. Top Overlay Header (Host Pill, Follow, Contributors, Viewers & Close)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _buildTopOverlayHeader(
            hostId: hostId,
            hostUsername: hostUsername,
            hostFullName: hostFullName,
            hostAvatar: hostAvatar,
            hostVerified: hostVerified,
            roomTitle: roomTitle,
            category: category,
            startedAt: startedAt,
          ),
        ),

        // 4. Floating Realtime Live Comments Stream (TikTok / Instagram style)
        Positioned(
          left: 12,
          right: 84,
          bottom: 74,
          height: _isPkMatchActive ? 210 : 250,
          child: _buildFloatingChatOverlay(hostId: hostId),
        ),

        // Realtime Fullscreen Gift Celebration Banner
        _buildGiftCelebrationBanner(),

        // 5. Floating Realtime Animated Emoji Reactions Layer
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  children: _floatingReactions.map((r) {
                    return _AnimatedReactionParticle(
                      key: ValueKey(r.id),
                      emoji: r.emoji,
                      left: constraints.maxWidth * r.leftFraction,
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ),

        // 5b. TikTok-style Multi-colored Floating Flying Hearts Layer
        Positioned.fill(
          child: IgnorePointer(
            child: Stack(
              children: _flyingHearts.map((heart) {
                return _FlyingHeartWidget(key: ValueKey(heart.id), item: heart);
              }).toList(),
            ),
          ),
        ),

        // 6. Bottom Actions Dock (Comment Trigger, Quick Reactions, Rose/Gift, Share & Host Controls)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _buildBottomActionsBar(),
        ),
      ],
    );
  }

  Widget _buildTopOverlayHeader({
    required String hostId,
    required String hostUsername,
    required String hostFullName,
    required String hostAvatar,
    required bool hostVerified,
    required String roomTitle,
    required String category,
    required String? startedAt,
  }) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Host pill with gradient story ring & follow button
                GestureDetector(
                  onTap: hostId.isNotEmpty
                      ? () => ProfileScreen.open(context, userId: hostId)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(3, 3, 8, 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                Color(0xFFFF007A),
                                Color(0xFFFF5400),
                                Color(0xFFFFD600),
                              ],
                            ),
                          ),
                          child: ZevCachedImage.avatar(
                            imageUrl: hostAvatar,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 105,
                                  ),
                                  child: Text(
                                    hostFullName.isNotEmpty
                                        ? hostFullName
                                        : '@$hostUsername',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                if (hostVerified) ...[
                                  const SizedBox(width: 3),
                                  const Icon(
                                    Icons.verified_rounded,
                                    color: Color(0xFF38BDF8),
                                    size: 13,
                                  ),
                                ],
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.favorite_rounded,
                                  color: Color(0xFFFF2D55),
                                  size: 11,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  _reactionTotal > 1000
                                      ? '${(_reactionTotal / 1000).toStringAsFixed(1)}K'
                                      : '$_reactionTotal',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (!widget.isHost) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _toggleFollowHost,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                gradient: _isFollowingHost
                                    ? null
                                    : const LinearGradient(
                                        colors: [
                                          Color(0xFFFF2D55),
                                          Color(0xFFFF5252),
                                        ],
                                      ),
                                color: _isFollowingHost
                                    ? Colors.white.withValues(alpha: 0.18)
                                    : null,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _isFollowingHost
                                        ? Icons.check_rounded
                                        : Icons.add_rounded,
                                    color: Colors.white,
                                    size: 13,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    _isFollowingHost ? 'Following' : 'Follow',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // Viewers Pill
                GestureDetector(
                  onTap: _showParticipantsSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.people_alt_rounded,
                          color: Colors.white70,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$_viewerCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                // Close Button
                GestureDetector(
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    if (widget.isHost && !_isEnded) {
                      final ended = await _confirmAndEndRoom();
                      if (ended && mounted) navigator.pop();
                    } else {
                      navigator.pop();
                    }
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),

            // Daily Rank and LIVE Badges matching TikTok UI
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.40),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFFFFB800).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('🪙', style: TextStyle(fontSize: 10.5)),
                      const SizedBox(width: 3.5),
                      Text(
                        _formatCoins(_streamTotalCoins),
                        style: const TextStyle(
                          color: Color(0xFFFFD600),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFFEC4899)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'ZEV LIVE FEST',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                if (_isEnded || _joinError != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _joinError ?? 'ENDED',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingChatOverlay({
    required String hostId,
    bool isWebSidebar = false,
  }) {
    if (_isLoadingComments) {
      return const SizedBox.shrink();
    }

    final chatList = ListView.builder(
      controller: _scrollCtrl,
      padding: EdgeInsets.zero,
      physics: const BouncingScrollPhysics(),
      itemCount: _comments.length + (_isPkMatchActive ? 1 : 0),
      itemBuilder: (context, idx) {
        // Highlight banner at top when PK battle is active
        if (_isPkMatchActive && idx == 0) {
          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFFFF2D55).withValues(alpha: 0.65),
                  const Color(0xFF6366F1).withValues(alpha: 0.65),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bolt_rounded, color: Color(0xFFFFD600), size: 16),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'LIVE Match has started! Cheer on your host, like the match, and send Gifts.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final commentIndex = _isPkMatchActive ? idx - 1 : idx;
        final c = _comments[commentIndex];
        final uid = c['user_id']?.toString() ?? '';
        final prof = _profileCache[uid];
        final uname = (prof?['username'] ?? 'user').toString();
        final avatar = (prof?['avatar_url'] ?? '').toString();
        final isAuthorHost = uid == hostId;
        final body = (c['comment_text'] ?? '').toString();

        return Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: uid.isNotEmpty
                      ? () => ProfileScreen.open(context, userId: uid)
                      : null,
                  child: ZevCachedImage.avatar(imageUrl: avatar, size: 22),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '@$uname ',
                          style: TextStyle(
                            color: isAuthorHost
                                ? const Color(0xFFFFD600)
                                : const Color(0xFF67E8F9),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (isAuthorHost)
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Container(
                              margin: const EdgeInsets.only(right: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF2D55),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'HOST',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        TextSpan(
                          text: body,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            shadows: [
                              Shadow(color: Colors.black87, blurRadius: 3),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    return ShaderMask(
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.transparent, Colors.white],
          stops: [0.0, isWebSidebar ? 0.08 : 0.28],
        ).createShader(bounds);
      },
      blendMode: BlendMode.dstIn,
      child: chatList,
    );
  }

  Widget _buildBottomActionsBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Row(
          children: [
            // Comment input pill
            Expanded(
              child: GestureDetector(
                onTap: _openCommentSheet,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.50),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Comment...',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.sentiment_satisfied_alt_rounded,
                        color: Colors.white70,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Action Buttons (Overflow-proof with FittedBox scaling)
            Flexible(
              flex: 0,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isHost && !_isEnded) ...[
                      // 1. Stage / Co-Hosts Button (ONE unified button for all seats & requests)
                      _buildRoundActionButton(
                        icon: Icons.groups_rounded,
                        iconColor: _stageRequests.isNotEmpty
                            ? const Color(0xFF10B981)
                            : Colors.white,
                        gradient: _stageRequests.isNotEmpty
                            ? const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF059669)],
                              )
                            : null,
                        backgroundColor: Colors.black.withValues(alpha: 0.50),
                        badge: _stageRequests.isNotEmpty
                            ? '${_stageRequests.length}'
                            : (_audioGuests.isNotEmpty
                                  ? '${_audioGuests.length}'
                                  : null),
                        onTap: _openStageManagementSheet,
                      ),
                      const SizedBox(width: 6),

                      // 2. PK Battle Button
                      _buildRoundActionButton(
                        icon: Icons.sports_kabaddi_rounded,
                        iconColor: _isPkMatchActive
                            ? const Color(0xFFFFD600)
                            : Colors.white,
                        gradient: _isPkMatchActive
                            ? const LinearGradient(
                                colors: [Color(0xFFFF2D55), Color(0xFF6366F1)],
                              )
                            : null,
                        backgroundColor: _isPkMatchActive
                            ? null
                            : Colors.black.withValues(alpha: 0.50),
                        badge: 'PK',
                        onTap: _openPkMatchSheet,
                      ),
                      const SizedBox(width: 6),

                      // 3. Share Button (Opens Followers/Following drawer)
                      _buildRoundActionButton(
                        icon: Icons.reply_rounded,
                        iconColor: Colors.white,
                        backgroundColor: Colors.black.withValues(alpha: 0.50),
                        badge: 'Share',
                        onTap: _openShareWithFollowersSheet,
                      ),
                      const SizedBox(width: 6),

                      // 4. Host Tools (Flip camera, camera on/off, mute mic, gifts)
                      _buildRoundActionButton(
                        icon: Icons.more_horiz_rounded,
                        iconColor: Colors.white,
                        backgroundColor: Colors.black.withValues(alpha: 0.50),
                        badge: 'Tools',
                        onTap: _openHostToolsSheet,
                      ),
                    ] else ...[
                      // Viewer Actions
                      // 1. Stage request
                      _buildRoundActionButton(
                        icon: Icons.person_add_alt_1_rounded,
                        iconColor: _isGuestOnStage
                            ? const Color(0xFF10B981)
                            : Colors.white,
                        gradient: _isGuestOnStage
                            ? const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF059669)],
                              )
                            : null,
                        backgroundColor: Colors.black.withValues(alpha: 0.50),
                        badge: _isGuestOnStage ? 'Live' : null,
                        onTap: _openStageManagementSheet,
                      ),
                      const SizedBox(width: 6),

                      if (_isGuestOnStage) ...[
                        // Quick Guest Flip Camera
                        _buildRoundActionButton(
                          icon: Icons.flip_camera_ios_rounded,
                          iconColor: Colors.white,
                          backgroundColor:
                              Colors.black.withValues(alpha: 0.50),
                          badge: 'Flip',
                          onTap: _switchLiveCamera,
                        ),
                        const SizedBox(width: 6),

                        // Quick Guest Mic Mute/Unmute
                        _buildRoundActionButton(
                          icon: _isMicMuted
                              ? Icons.mic_off_rounded
                              : Icons.mic_rounded,
                          iconColor: _isMicMuted
                              ? const Color(0xFFFF2D55)
                              : const Color(0xFF10B981),
                          backgroundColor:
                              Colors.black.withValues(alpha: 0.50),
                          badge: _isMicMuted ? 'Muted' : 'Mic',
                          onTap: _toggleLiveMic,
                        ),
                        const SizedBox(width: 6),
                      ],

                      // 2. Share
                      _buildRoundActionButton(
                        icon: Icons.reply_rounded,
                        iconColor: Colors.white,
                        backgroundColor: Colors.black.withValues(alpha: 0.50),
                        onTap: _openShareWithFollowersSheet,
                      ),
                      const SizedBox(width: 6),

                      // 3. Quick Rose
                      _buildRoundActionButton(
                        icon: Icons.local_florist_rounded,
                        iconColor: const Color(0xFFFF2D55),
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF2D55), Color(0xFFFF758C)],
                        ),
                        badge: 'Rose',
                        onTap: () => _sendGift(_availableGifts[0]),
                      ),
                      const SizedBox(width: 6),

                      // 4. Gift Drawer
                      _buildRoundActionButton(
                        icon: Icons.card_giftcard_rounded,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                        ),
                        badge: 'Gift',
                        onTap: _openGiftSheet,
                      ),
                      const SizedBox(width: 6),

                      // 5. Heart / Reaction
                      _buildRoundActionButton(
                        icon: Icons.favorite_rounded,
                        iconColor: const Color(0xFFFF2D55),
                        backgroundColor: Colors.black.withValues(alpha: 0.50),
                        onTap: () {
                          final sz = MediaQuery.of(context).size;
                          _triggerDoubleTapHeart(
                            Offset(sz.width - 36, sz.height - 80),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoundActionButton({
    required IconData icon,
    Color iconColor = Colors.white,
    Color? backgroundColor,
    Gradient? gradient,
    String? badge,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: gradient == null
                  ? (backgroundColor ?? Colors.black.withValues(alpha: 0.45))
                  : null,
              gradient: gradient,
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(child: Icon(icon, color: iconColor, size: 20)),
          ),
          if (badge != null && badge.isNotEmpty)
            Positioned(
              top: -4,
              right: -3,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF2D55), Color(0xFFFF5252)],
                  ),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openHostToolsSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.98),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Host Controls',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Tools & Settings',
                          style: TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _buildHostToolCard(
                            icon: Icons.flip_camera_ios_rounded,
                            label: 'Flip Camera',
                            sublabel: 'Front / Back',
                            onTap: () {
                              _switchLiveCamera();
                              Navigator.pop(ctx);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildHostToolCard(
                            icon: _isCameraOff
                                ? Icons.videocam_off_rounded
                                : Icons.videocam_rounded,
                            label: _isCameraOff ? 'Camera Off' : 'Camera On',
                            sublabel: _isCameraOff ? 'Disabled' : 'Streaming',
                            iconColor: _isCameraOff
                                ? const Color(0xFFFF2D55)
                                : const Color(0xFF10B981),
                            onTap: () {
                              _toggleLiveCam();
                              setSheetState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildHostToolCard(
                            icon: _isMicMuted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            label: _isMicMuted ? 'Muted' : 'Unmuted',
                            sublabel: _isMicMuted ? 'Mic Off' : 'Mic Live',
                            iconColor: _isMicMuted
                                ? const Color(0xFFFF2D55)
                                : const Color(0xFF10B981),
                            onTap: () {
                              _toggleLiveMic();
                              setSheetState(() {});
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildHostToolCard(
                            icon: Icons.card_giftcard_rounded,
                            label: 'Gift Drawer',
                            sublabel: 'Rewards & Chest',
                            gradient: const LinearGradient(
                              colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              _openGiftSheet();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildHostToolCard(
                            icon: Icons.record_voice_over_rounded,
                            label: 'Voice FX',
                            sublabel: _selectedVoiceFx ==
                                    AudioEffectPreset.audioEffectOff
                                ? 'Original Voice'
                                : _getVoiceFxName(_selectedVoiceFx),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              _openVoiceFxSheet();
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildHostToolCard(
                            icon: Icons.inventory_2_rounded,
                            label: 'Lucky Chest',
                            sublabel: 'Drop Coins 🎁',
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              _openDropCoinChestSheet();
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_remoteBroadcasters.isNotEmpty || _isPkMatchActive) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildHostToolCard(
                              icon: _isOpponentAudioMuted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              label: _isOpponentAudioMuted
                                  ? 'Opponent Muted'
                                  : 'Mute Opponent',
                              sublabel: _isOpponentAudioMuted
                                  ? 'Silenced 🔇'
                                  : 'Unmuted 🔊',
                              iconColor: _isOpponentAudioMuted
                                  ? const Color(0xFFFF2D55)
                                  : const Color(0xFF10B981),
                              onTap: () {
                                _toggleMuteOpponent();
                                setSheetState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHostToolCard({
    required IconData icon,
    required String label,
    required String sublabel,
    Color? iconColor,
    Gradient? gradient,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: gradient,
                color: gradient == null
                    ? Colors.white.withValues(alpha: 0.1)
                    : null,
              ),
              child: Center(
                child: Icon(icon, color: iconColor ?? Colors.white, size: 22),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sublabel,
              style: const TextStyle(color: Colors.white38, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // REAL-TIME VOICE FX (Agora Voice Changer)
  // ==========================================

  Future<void> _applyVoiceFx(AudioEffectPreset preset, [double pitch = 1.0]) async {
    final eng = _rtcEngine;
    if (eng == null) return;
    try {
      setState(() {
        _selectedVoiceFx = preset;
      });
      await eng.setAudioEffectPreset(preset);
      if (preset == AudioEffectPreset.audioEffectOff) {
        await eng.setLocalVoicePitch(1.0);
      } else {
        await eng.setLocalVoicePitch(pitch);
      }
      if (mounted) {
        _showToast(
          preset == AudioEffectPreset.audioEffectOff
              ? 'Voice FX disabled (Normal audio)'
              : 'Voice FX: ${_getVoiceFxName(preset)} applied 🎙️',
        );
      }
    } catch (e) {
      debugPrint('[LiveRoom] Voice FX error: $e');
    }
  }

  String _getVoiceFxName(AudioEffectPreset preset) {
    switch (preset) {
      case AudioEffectPreset.audioEffectOff:
        return 'Original / Off';
      case AudioEffectPreset.voiceChangerEffectUncle:
        return 'Deep Voice 🧔';
      case AudioEffectPreset.voiceChangerEffectBoy:
        return 'Chipmunk 🐿️';
      case AudioEffectPreset.voiceChangerEffectGirl:
        return 'Girl / High Pitch 👧';
      case AudioEffectPreset.voiceChangerEffectHulk:
        return 'Monster / Hulk 🧟';
      case AudioEffectPreset.roomAcousticsKtv:
        return 'KTV Karaoke 🎤';
      case AudioEffectPreset.roomAcousticsStudio:
        return 'Studio Crisp 🎧';
      case AudioEffectPreset.pitchCorrection:
        return 'Auto-Tune 🎶';
      case AudioEffectPreset.roomAcoustics3dVoice:
        return '3D Spatial 🌐';
      default:
        return 'Voice FX';
    }
  }

  void _openVoiceFxSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final presets = [
              {
                'preset': AudioEffectPreset.audioEffectOff,
                'name': 'Original (Off)',
                'icon': Icons.mic_none_rounded,
                'pitch': 1.0,
                'gradient': [const Color(0xFF64748B), const Color(0xFF475569)],
              },
              {
                'preset': AudioEffectPreset.voiceChangerEffectUncle,
                'name': 'Deep / Uncle 🧔',
                'icon': Icons.record_voice_over_rounded,
                'pitch': 0.8,
                'gradient': [const Color(0xFF3B82F6), const Color(0xFF1D4ED8)],
              },
              {
                'preset': AudioEffectPreset.voiceChangerEffectBoy,
                'name': 'Chipmunk / Boy 🐿️',
                'icon': Icons.pets_rounded,
                'pitch': 1.35,
                'gradient': [const Color(0xFFF59E0B), const Color(0xFFD97706)],
              },
              {
                'preset': AudioEffectPreset.voiceChangerEffectHulk,
                'name': 'Monster / Hulk 🧟',
                'icon': Icons.sports_mma_rounded,
                'pitch': 0.65,
                'gradient': [const Color(0xFF10B981), const Color(0xFF047857)],
              },
              {
                'preset': AudioEffectPreset.roomAcousticsKtv,
                'name': 'KTV Karaoke 🎤',
                'icon': Icons.mic_external_on_rounded,
                'pitch': 1.0,
                'gradient': [const Color(0xFFEC4899), const Color(0xFFBE185D)],
              },
              {
                'preset': AudioEffectPreset.roomAcousticsStudio,
                'name': 'Studio Crisp 🎧',
                'icon': Icons.headphones_rounded,
                'pitch': 1.0,
                'gradient': [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)],
              },
              {
                'preset': AudioEffectPreset.pitchCorrection,
                'name': 'Auto-Tune 🎶',
                'icon': Icons.music_note_rounded,
                'pitch': 1.0,
                'gradient': [const Color(0xFF06B6D4), const Color(0xFF0E7490)],
              },
              {
                'preset': AudioEffectPreset.roomAcoustics3dVoice,
                'name': '3D Spatial 🌐',
                'icon': Icons.surround_sound_rounded,
                'pitch': 1.0,
                'gradient': [const Color(0xFF6366F1), const Color(0xFF4338CA)],
              },
            ];

            return Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('🎙️', style: TextStyle(fontSize: 22)),
                        SizedBox(width: 8),
                        Text(
                          'Live Voice FX & Morphing',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Real-time Agora hardware voice changers and acoustic presets',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 2.3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: presets.length,
                      itemBuilder: (context, i) {
                        final p = presets[i];
                        final preset = p['preset'] as AudioEffectPreset;
                        final isSel = _selectedVoiceFx == preset;
                        final colors = p['gradient'] as List<Color>;

                        return GestureDetector(
                          onTap: () {
                            _applyVoiceFx(
                              preset,
                              (p['pitch'] as num).toDouble(),
                            );
                            setSheetState(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              gradient:
                                  isSel ? LinearGradient(colors: colors) : null,
                              color: isSel
                                  ? null
                                  : Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.12),
                                width: isSel ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: isSel
                                        ? Colors.white.withValues(alpha: 0.25)
                                        : Colors.white.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    p['icon'] as IconData,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    p['name'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: isSel
                                          ? FontWeight.w900
                                          : FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // MUTE OPPONENT / CO-HOST (Bidirectional)
  // ==========================================

  Future<void> _toggleMuteOpponent([int? targetUid]) async {
    final uid = targetUid ??
        (_remoteBroadcasters.isNotEmpty
            ? _remoteBroadcasters.keys.first
            : null);
    final newMuted = !_isOpponentAudioMuted;
    setState(() {
      _isOpponentAudioMuted = newMuted;
    });

    final eng = _rtcEngine;
    if (uid != null && eng != null) {
      try {
        await eng.muteRemoteAudioStream(uid: uid, mute: newMuted);
        await eng.adjustUserPlaybackSignalVolume(
          uid: uid,
          volume: newMuted ? 0 : 100,
        );
      } catch (e) {
        debugPrint('[LiveRoom] Error toggling opponent audio: $e');
      }
    }

    try {
      await _roomChannel?.sendBroadcastMessage(
        event: 'peer_audio_muted',
        payload: {
          'target_uid': uid,
          'muted_by': _supabase.auth.currentUser?.id,
          'is_muted': newMuted,
        },
      );
    } catch (_) {}

    if (mounted) {
      _showToast(
        newMuted ? 'Opponent audio muted 🔇' : 'Opponent audio unmuted 🔊',
      );
    }
  }

  // ==========================================
  // LUCKY COIN CHEST (Live Drop & Realtime Claim)
  // ==========================================

  void _handleCoinChestDropped(Map<String, dynamic> chestData) {
    _coinChestTimer?.cancel();
    setState(() {
      _activeCoinChest = chestData;
      _coinChestRemainingSeconds =
          (chestData['countdown_seconds'] as num?)?.toInt() ?? 30;
      _hasClaimedActiveChest = false;
    });

    final senderName = chestData['sender_name'] ?? 'Someone';
    final coins = chestData['coins'] ?? 100;
    _showToast('🎁 $senderName dropped a Lucky Chest ($coins Coins)!');

    _coinChestTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_coinChestRemainingSeconds > 0) {
        setState(() {
          _coinChestRemainingSeconds--;
        });
      } else {
        timer.cancel();
        Future.delayed(const Duration(seconds: 25), () {
          if (mounted && _coinChestRemainingSeconds <= 0) {
            setState(() {
              _activeCoinChest = null;
            });
          }
        });
      }
    });
  }

  void _handleCoinChestClaimed(Map<String, dynamic> payload) {
    final winnerName = payload['winner_name'] ?? 'User';
    final coinsWon = payload['coins_won'] ?? 0;
    _showToast('🪙 $winnerName grabbed $coinsWon Coins from the Lucky Chest!');
  }

  void _openDropCoinChestSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        int selectedCoins = 100;
        int selectedCountdown = 30;

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final options = [
              {
                'coins': 100,
                'time': 30,
                'title': 'Bronze Chest 🪙',
                'badge': 'Quick'
              },
              {
                'coins': 500,
                'time': 45,
                'title': 'Silver Chest 🥈',
                'badge': 'Popular'
              },
              {
                'coins': 1000,
                'time': 60,
                'title': 'Royal Gold Chest 👑',
                'badge': 'Mega Drop'
              },
            ];

            return Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('🎁', style: TextStyle(fontSize: 22)),
                        SizedBox(width: 8),
                        Text(
                          'Drop Lucky Coin Chest',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Drop a gift chest in the live stream for all viewers to compete & claim!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Your Wallet: ',
                          style: TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                        Text(
                          '🪙 $_myCoinsBalance Coins',
                          style: const TextStyle(
                            color: Color(0xFFFFD700),
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ...options.map((opt) {
                      final c = opt['coins'] as int;
                      final t = opt['time'] as int;
                      final isSel = selectedCoins == c;
                      return GestureDetector(
                        onTap: () {
                          setSheetState(() {
                            selectedCoins = c;
                            selectedCountdown = t;
                          });
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isSel
                                ? const Color(0xFFFFD700).withValues(alpha: 0.15)
                                : Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSel
                                  ? const Color(0xFFFFD700)
                                  : Colors.white12,
                              width: isSel ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                opt['title'] as String,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isSel
                                      ? const Color(0xFFFFD700)
                                      : Colors.white12,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${opt['time']}s timer',
                                  style: TextStyle(
                                    color:
                                        isSel ? Colors.black : Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$c 🪙',
                                style: const TextStyle(
                                  color: Color(0xFFFFD700),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFD700),
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _dropCoinChest(selectedCoins, selectedCountdown);
                        },
                        child: Text(
                          'Drop $selectedCoins Coins Chest 🎁',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _dropCoinChest(int totalCoins, int countdown) async {
    if (_myCoinsBalance < totalCoins) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Insufficient coins. You need $totalCoins coins to drop this chest.',
            ),
            backgroundColor: const Color(0xFFFF2D55),
            action: SnackBarAction(
              label: 'Recharge',
              textColor: Colors.white,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ZevCoinsScreen()),
                );
              },
            ),
          ),
        );
      }
      return;
    }

    setState(() {
      _myCoinsBalance = (_myCoinsBalance - totalCoins).clamp(0, 999999999);
    });

    final curUser = _supabase.auth.currentUser;
    final myUid = curUser?.id ?? '';
    final myUname = (curUser?.userMetadata?['username'] ??
            curUser?.userMetadata?['full_name'] ??
            (widget.isHost ? widget.hostProfile['username'] : null) ??
            'Host')
        .toString();

    try {
      if (myUid.isNotEmpty) {
        await _supabase.from('profiles').update({
          'coins_balance': _myCoinsBalance,
        }).eq('id', myUid);
      }
    } catch (_) {}

    final chestData = {
      'id': 'chest_${DateTime.now().millisecondsSinceEpoch}',
      'sender_id': myUid,
      'sender_name': myUname,
      'coins': totalCoins,
      'countdown_seconds': countdown,
      'created_at': DateTime.now().toIso8601String(),
    };

    try {
      await _roomChannel?.sendBroadcastMessage(
        event: 'coin_chest_dropped',
        payload: chestData,
      );
    } catch (_) {}

    _handleCoinChestDropped(chestData);
  }

  Future<void> _claimActiveCoinChest() async {
    if (_activeCoinChest == null || _hasClaimedActiveChest) return;
    if (_coinChestRemainingSeconds > 0) {
      _showToast('⏳ Chest opens in $_coinChestRemainingSeconds seconds!');
      return;
    }

    final chestId = _activeCoinChest!['id']?.toString() ?? '';
    final totalCoins = (_activeCoinChest!['coins'] as num?)?.toInt() ?? 100;
    final curUser = _supabase.auth.currentUser;
    final myUid = curUser?.id ?? '';
    final myUname = (curUser?.userMetadata?['username'] ??
            curUser?.userMetadata?['full_name'] ??
            'Viewer')
        .toString();

    final maxShare = math.max(5, (totalCoins * 0.35).toInt());
    final randomPart = math.Random().nextInt(maxShare) + 5;
    final coinsWon = math.min(randomPart, totalCoins);

    setState(() {
      _hasClaimedActiveChest = true;
      _myCoinsBalance += coinsWon;
    });

    try {
      if (myUid.isNotEmpty) {
        await _supabase.from('profiles').update({
          'coins_balance': _myCoinsBalance,
        }).eq('id', myUid);
      }
    } catch (_) {}

    try {
      await _roomChannel?.sendBroadcastMessage(
        event: 'coin_chest_claimed',
        payload: {
          'chest_id': chestId,
          'winner_id': myUid,
          'winner_name': myUname,
          'coins_won': coinsWon,
        },
      );
    } catch (_) {}

    if (mounted) {
      _showChestClaimCelebration(coinsWon);
    }
  }

  Widget _buildFloatingCoinChest() {
    if (_activeCoinChest == null) return const SizedBox.shrink();
    final coins = (_activeCoinChest!['coins'] as num?)?.toInt() ?? 100;
    final isReady = _coinChestRemainingSeconds <= 0;

    return GestureDetector(
      onTap: _claimActiveCoinChest,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isReady
                ? [const Color(0xFFFFD700), const Color(0xFFFF8C00)]
                : [
                    Colors.black.withValues(alpha: 0.75),
                    const Color(0xFF1E293B)
                  ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isReady
                ? const Color(0xFFFFF7A1)
                : const Color(0xFFFFD700).withValues(alpha: 0.5),
            width: isReady ? 2 : 1,
          ),
          boxShadow: isReady
              ? [
                  BoxShadow(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.6),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 8,
                  ),
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isReady ? '🎁' : '🪙',
              style: const TextStyle(fontSize: 20),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isReady
                      ? (_hasClaimedActiveChest ? 'CLAIMED' : 'TAP TO OPEN!')
                      : '${_coinChestRemainingSeconds ~/ 60}:${(_coinChestRemainingSeconds % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(
                    color: isReady ? Colors.black : const Color(0xFFFFD700),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  '$coins Coins',
                  style: TextStyle(
                    color: isReady ? Colors.black87 : Colors.white70,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showChestClaimCelebration(int coinsWon) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: const Color(0xFFFFD700).withValues(alpha: 0.6),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.3),
                  blurRadius: 30,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🎉', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 12),
                const Text(
                  'LUCKY CHEST OPENED!',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'You won +$coinsWon Coins! 🪙',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Coins have been added to your live wallet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Awesome! ✨',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Map<String, dynamic>> _collectInRoomParticipants() {
    final myUid = _supabase.auth.currentUser?.id;
    final Map<String, Map<String, dynamic>> gathered = {};

    // 1. From comments
    for (final c in _comments) {
      final uid = c['user_id']?.toString() ?? '';
      if (uid.isNotEmpty && uid != myUid) {
        final prof = _profileCache[uid];
        gathered[uid] = {
          'id': uid,
          'user_id': uid,
          'username': prof?['username'] ?? c['username'] ?? 'User',
          'first_name': prof?['first_name'] ?? '',
          'last_name': prof?['last_name'] ?? '',
          'avatar_url': prof?['avatar_url'] ?? c['avatar_url'] ?? '',
          'is_verified': prof?['is_verified'] == true,
        };
      }
    }

    // 2. From cached profiles
    for (final entry in _profileCache.entries) {
      final uid = entry.key;
      if (uid.isNotEmpty && uid != myUid && !gathered.containsKey(uid)) {
        final prof = entry.value;
        gathered[uid] = {
          'id': uid,
          'user_id': uid,
          'username': prof['username'] ?? 'User',
          'first_name': prof['first_name'] ?? '',
          'last_name': prof['last_name'] ?? '',
          'avatar_url': prof['avatar_url'] ?? '',
          'is_verified': prof['is_verified'] == true,
        };
      }
    }

    // 3. From stage requests
    for (final req in _stageRequests) {
      final uid = req['user_id']?.toString() ?? '';
      if (uid.isNotEmpty && uid != myUid && !gathered.containsKey(uid)) {
        gathered[uid] = {
          'id': uid,
          'user_id': uid,
          'username': req['username'] ?? 'User',
          'first_name': '',
          'last_name': '',
          'avatar_url': req['avatar_url'] ?? '',
          'is_verified': false,
        };
      }
    }

    // 4. From active co-hosts on stage
    for (final uid in _remoteBroadcasters.keys) {
      final sUid = uid.toString();
      if (!gathered.containsKey(sUid) && sUid != myUid) {
        final prof = _profileCache[sUid];
        gathered[sUid] = {
          'id': sUid,
          'user_id': sUid,
          'username': prof?['username'] ?? 'Co-Host $sUid',
          'first_name': prof?['first_name'] ?? '',
          'last_name': prof?['last_name'] ?? '',
          'avatar_url': prof?['avatar_url'] ?? '',
          'is_verified': prof?['is_verified'] == true,
        };
      }
    }

    // 5. From live online Presence viewers (so viewers who haven't commented appear too)
    for (final entry in _onlinePresenceUsers.entries) {
      final uid = entry.key;
      if (uid.isNotEmpty && uid != myUid && !gathered.containsKey(uid)) {
        final p = entry.value;
        final prof = _profileCache[uid];
        gathered[uid] = {
          'id': uid,
          'user_id': uid,
          'username': prof?['username'] ?? p['username'] ?? 'Viewer',
          'first_name': prof?['first_name'] ?? '',
          'last_name': prof?['last_name'] ?? '',
          'avatar_url': prof?['avatar_url'] ?? p['avatar_url'] ?? '',
          'is_verified': prof?['is_verified'] == true,
        };
      }
    }

    return gathered.values.toList();
  }

  void _sendPkInviteToViewer(Map<String, dynamic> user) {
    final targetUid = (user['id'] ?? user['user_id'] ?? '').toString();
    if (targetUid.isEmpty) return;
    final myUid = _supabase.auth.currentUser?.id ?? '';
    final myUname =
        (_supabase.auth.currentUser?.userMetadata?['username'] ??
                _supabase.auth.currentUser?.userMetadata?['full_name'] ??
                'Host')
            .toString();
    final myAvatar =
        (_supabase.auth.currentUser?.userMetadata?['avatar_url'] ?? '')
            .toString();

    try {
      _roomChannel?.sendBroadcastMessage(
        event: 'pk_invite',
        payload: {
          'target_user_id': targetUid,
          'host_id': myUid,
          'host_username': myUname,
          'host_avatar': myAvatar,
          'stream_id': _streamId,
        },
      );
      _showToast('⚔️ PK invitation sent to @${user['username'] ?? 'user'}');
    } catch (_) {
      _showToast('Failed to send PK invite');
    }
  }

  void _showPkInviteDialog(Map<String, dynamic> payload) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    final hostName = (payload['host_username'] ?? 'Host').toString();
    final hostAvatar = (payload['host_avatar'] ?? '').toString();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: const Color(0xFFFF2D55).withValues(alpha: 0.5),
            width: 1.5,
          ),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFF2D55).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.sports_kabaddi_rounded,
                color: Color(0xFFFF2D55),
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                '⚔️ PK Battle Challenge!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ZevCachedImage.avatar(imageUrl: hostAvatar, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@$hostName',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Challenged you to a 3-min PK Battle!',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Accepting will turn on your camera and mic to join the stage and battle for coins in front of all viewers!',
              style: TextStyle(color: Colors.white54, fontSize: 11.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              try {
                _roomChannel?.sendBroadcastMessage(
                  event: 'pk_invite_declined',
                  payload: {
                    'user_id': _supabase.auth.currentUser?.id,
                    'username':
                        _supabase.auth.currentUser?.userMetadata?['username'] ??
                        'User',
                  },
                );
              } catch (_) {}
            },
            child: const Text(
              'Decline',
              style: TextStyle(color: Colors.white54),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF2D55),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final myUid = _supabase.auth.currentUser?.id ?? '';
              final myUname =
                  (_supabase.auth.currentUser?.userMetadata?['username'] ??
                          _supabase
                              .auth
                              .currentUser
                              ?.userMetadata?['full_name'] ??
                          'User')
                      .toString();
              final myAvatar =
                  (_supabase.auth.currentUser?.userMetadata?['avatar_url'] ??
                          '')
                      .toString();

              if (!_isGuestOnStage) {
                await _becomeStageGuest();
              }

              try {
                _roomChannel?.sendBroadcastMessage(
                  event: 'pk_invite_accepted',
                  payload: {
                    'id': myUid,
                    'user_id': myUid,
                    'username': myUname,
                    'avatar_url': myAvatar,
                  },
                );
              } catch (_) {}
            },
            child: const Text(
              'Accept & Battle ⚔️',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showStageInviteDialog(String hostName) {
    if (!mounted || _isGuestOnStage) return;
    HapticFeedback.heavyImpact();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFF38BDF8), width: 1.5),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mic_rounded,
                color: Color(0xFF38BDF8),
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                '🎙️ Live Stage Invitation',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The host (@$hostName) invited you to speak on the live stage.',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Upon accepting, your camera and microphone will turn on and you will be live alongside the host.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 11.5,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _showToast('Stage invitation declined');
            },
            child: const Text(
              'Decline',
              style: TextStyle(
                color: Colors.white54,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _becomeStageGuest();
            },
            child: const Text(
              'Accept & Join 🎙️',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  void _openPkMatchSheet() {
    HapticFeedback.selectionClick();
    if (_isPkMatchActive) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: const Text(
            'Live PK Battle',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'Do you want to end the current PK battle?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Continue Battle',
                style: TextStyle(color: Colors.white54),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _endPkBattle();
              },
              child: const Text('End Battle'),
            ),
          ],
        ),
      );
      return;
    }

    final inRoomUsers = _collectInRoomParticipants();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return _LivePkMatchmakingSheet(
          streamId: _streamId,
          inRoomParticipants: inRoomUsers,
          activeCoHosts: _remoteBroadcasters.keys
              .map((k) => k.toString())
              .toSet(),
          onSendPkInvite: (user) {
            _sendPkInviteToViewer(user);
          },
          onStartPkWith: (opponent) {
            Navigator.pop(ctx);
            _startRealPkBattle(opponent);
          },
        );
      },
    );
  }

  void _startRealPkBattle(Map<String, dynamic> opponent) {
    HapticFeedback.heavyImpact();
    setState(() {
      _isPkMatchActive = true;
      _pkOpponentProfile = opponent;
      _pkRedScore = 0;
      _pkBlueScore = 0;
      _pkTimeRemaining = 180;
      _pkBattleResult = null;
    });

    _startPkTimer();

    final oppUserId = (opponent['id'] ?? opponent['user_id'] ?? '').toString();
    if (oppUserId.isNotEmpty) {
      // Upsert stage request as accepted so token endpoint authorizes PUBLISHER role
      _supabase.from('live_stage_requests').upsert({
        'stream_id': _streamId,
        'user_id': oppUserId,
        'status': 'accepted',
        'is_video': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'stream_id,user_id').catchError((_) {});
    }

    try {
      _roomChannel?.sendBroadcastMessage(
        event: 'pk_battle_start',
        payload: {
          'opponent': opponent,
          'opponent_user_id': oppUserId,
          'duration': 180,
          'started_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {}

    final oppUsername = (opponent['username'] ?? 'opponent').toString();
    _showToast(
      '⚔️ PK Battle with @$oppUsername started! Send gifts to support!',
    );
  }

  void _endPkBattle() {
    _pkTimer?.cancel();
    _pkTimer = null;
    setState(() {
      _isPkMatchActive = false;
    });
    try {
      _roomChannel?.sendBroadcastMessage(
        event: 'pk_battle_ended',
        payload: {'red': _pkRedScore, 'blue': _pkBlueScore},
      );
    } catch (_) {}
    _showToast('PK Battle ended');
  }

  void _finishPkBattle() {
    _pkTimer?.cancel();
    _pkTimer = null;

    setState(() {
      if (_pkRedScore > _pkBlueScore) {
        _hostWinStreak++;
        _pkBattleResult = 'host';
        _showToast('🏆 Host Victory! Congratulations!');
      } else if (_pkBlueScore > _pkRedScore) {
        _opponentWinStreak++;
        _pkBattleResult = 'opponent';
        _showToast('🏆 Opponent won this battle!');
      } else {
        _pkBattleResult = 'draw';
        _showToast('🤝 It\'s a tie!');
      }
    });

    try {
      _roomChannel?.sendBroadcastMessage(
        event: 'pk_battle_result',
        payload: {
          'result': _pkBattleResult,
          'red': _pkRedScore,
          'blue': _pkBlueScore,
          'host_streak': _hostWinStreak,
          'opponent_streak': _opponentWinStreak,
        },
      );
    } catch (_) {}
  }

  void _openShareWithFollowersSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return _LiveShareFollowersSheet(
          streamId: _streamId,
          hostProfile: widget.hostProfile,
          roomTitle: (widget.stream['title'] ?? 'ZEV LIVE').toString(),
        );
      },
    );
  }

  Future<void> _broadcastLiveStartToFollowers() async {
    try {
      final myId = _supabase.auth.currentUser?.id;
      if (myId == null || _streamId.isEmpty) return;
      final hostName =
          (widget.hostProfile['first_name'] != null
                  ? '${widget.hostProfile['first_name']} ${widget.hostProfile['last_name'] ?? ''}'
                  : (widget.hostProfile['username'] ?? 'Host'))
              .toString()
              .trim();

      // Fetch followers of the host
      final res = await _supabase
          .from('user_follows')
          .select('follower_id')
          .eq('following_id', myId)
          .limit(80);

      if (res.isNotEmpty) {
        for (final item in res) {
          final followerId = item['follower_id']?.toString();
          if (followerId == null || followerId.isEmpty) continue;

          // 1. In-app notification
          unawaited(
            _supabase
                .from('user_notifications')
                .insert({
                  'user_id': followerId,
                  'sender_id': myId,
                  'title': '🔴 $hostName is LIVE!',
                  'message':
                      '$hostName started a live stream. Tap to join now!',
                  'type': 'live',
                  'link_url': 'https://web.zevapp.com/live/$_streamId',
                })
                .catchError((_) {}),
          );

          // 2. Push Notification via server
          unawaited(
            NotificationService().dispatchPushNotification(
              recipientUserId: followerId,
              title: '🔴 $hostName is LIVE on ZEV!',
              body: 'Join the stream and chat live.',
              notificationType: 'live',
              deepLink: 'https://web.zevapp.com/live/$_streamId',
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('[LiveRoomScreen] _broadcastLiveStartToFollowers notice: $e');
    }
  }

  void _openCommentSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A).withValues(alpha: 0.96),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Quick emojis bar
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _quickEmojis.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final emoji = _quickEmojis[idx];
                        return GestureDetector(
                          onTap: () {
                            _sendReaction(emoji);
                            _commentCtrl.text = '${_commentCtrl.text}$emoji';
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.15),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                          ),
                          child: TextField(
                            controller: _commentCtrl,
                            autofocus: true,
                            maxLength: 500,
                            maxLines: 2,
                            minLines: 1,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) {
                              Navigator.pop(ctx);
                              _sendComment();
                            },
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Say something nice...',
                              hintStyle: TextStyle(
                                fontSize: 13,
                                color: Colors.white54,
                              ),
                              border: InputBorder.none,
                              counterText: '',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          Navigator.pop(ctx);
                          _sendComment();
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: ZevColors.brandGradient,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AnimatedReactionParticle extends StatelessWidget {
  final String emoji;
  final double left;

  const _AnimatedReactionParticle({
    super.key,
    required this.emoji,
    required this.left,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 1550),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        final bottom = 110 + (t * 210);
        final opacity = t < 0.7 ? 1.0 : (1.0 - (t - 0.7) / 0.3).clamp(0.0, 1.0);
        final scale = 0.8 + (math.sin(t * math.pi) * 0.45);
        return Positioned(
          left: left,
          bottom: bottom,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.9),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: ZevColors.deepNavy.withValues(alpha: 0.1),
              blurRadius: 8,
            ),
          ],
        ),
        child: Text(emoji, style: const TextStyle(fontSize: 22)),
      ),
    );
  }
}

class _FlyingHeartWidget extends StatelessWidget {
  final _FlyingHeartItem item;

  const _FlyingHeartWidget({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final baseLeft = item.position.dx - item.size / 2;
    final baseTop = item.position.dy - item.size / 2;

    return Positioned(
      left: baseLeft,
      top: baseTop,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 1400),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          final scale = t < 0.22
              ? (t / 0.22) * 1.35
              : (1.35 - (t - 0.22) * 0.45).clamp(0.8, 1.35);

          final dx = math.sin(t * math.pi * 2.5) * item.drift;
          final dy = -(t * 290.0);
          final opacity = t < 0.65
              ? 1.0
              : (1.0 - (t - 0.65) / 0.35).clamp(0.0, 1.0);

          return Transform.translate(
            offset: Offset(dx, dy),
            child: Opacity(
              opacity: opacity,
              child: Transform.rotate(
                angle: item.angle + (math.sin(t * math.pi) * 0.15),
                child: Transform.scale(scale: scale, child: child),
              ),
            ),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: item.color.withValues(alpha: 0.55),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child:
              Icon(Icons.favorite_rounded, color: item.color, size: item.size),
        ),
      ),
    );
  }
}

class _LiveShareFollowersSheet extends StatefulWidget {
  final String streamId;
  final Map<String, dynamic> hostProfile;
  final String roomTitle;

  const _LiveShareFollowersSheet({
    required this.streamId,
    required this.hostProfile,
    required this.roomTitle,
  });

  @override
  State<_LiveShareFollowersSheet> createState() =>
      _LiveShareFollowersSheetState();
}

class _LiveShareFollowersSheetState extends State<_LiveShareFollowersSheet> {
  final _supabase = Supabase.instance.client;
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _sentUserIds = {};
  List<Map<String, dynamic>> _contacts = [];
  bool _isLoading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _fetchFollowersAndFollowing();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchFollowersAndFollowing() async {
    final myId = _supabase.auth.currentUser?.id;
    if (myId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final Map<String, Map<String, dynamic>> unique = {};

      // 1. Fetch followers
      final followers = await _supabase
          .from('user_follows')
          .select(
            'follower_id, profiles!user_follows_follower_id_fkey(id, username, first_name, last_name, avatar_url, is_verified)',
          )
          .eq('following_id', myId)
          .limit(40);

      for (final item in followers) {
        final prof = item['profiles'] as Map<String, dynamic>?;
        if (prof != null && prof['id'] != null) {
          unique[prof['id'].toString()] = prof;
        }
      }

      // 2. Fetch following
      final following = await _supabase
          .from('user_follows')
          .select(
            'following_id, profiles!user_follows_following_id_fkey(id, username, first_name, last_name, avatar_url, is_verified)',
          )
          .eq('follower_id', myId)
          .limit(40);

      for (final item in following) {
        final prof = item['profiles'] as Map<String, dynamic>?;
        if (prof != null && prof['id'] != null) {
          unique[prof['id'].toString()] = prof;
        }
      }

      // Fallback: If current user has few followers yet, populate with notable active profiles
      if (unique.length < 5) {
        final activeProfs = await _supabase
            .from('profiles')
            .select(
              'id, username, first_name, last_name, avatar_url, is_verified',
            )
            .neq('id', myId)
            .limit(20);
        for (final prof in activeProfs) {
          if (prof['id'] != null) {
            unique[prof['id'].toString()] = Map<String, dynamic>.from(prof);
          }
        }
      }

      if (mounted) {
        setState(() {
          _contacts = unique.values.toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[LiveShareSheet] fetch error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendLiveInvite(Map<String, dynamic> user) async {
    final targetId = user['id']?.toString() ?? '';
    final myId = _supabase.auth.currentUser?.id;
    if (targetId.isEmpty || myId == null || _sentUserIds.contains(targetId)) {
      return;
    }

    HapticFeedback.lightImpact();
    setState(() {
      _sentUserIds.add(targetId);
    });

    final targetName = (user['first_name'] ?? user['username'] ?? 'User')
        .toString();
    final myProfile = _supabase.auth.currentUser?.userMetadata;
    final myName = (myProfile?['full_name'] ?? myProfile?['name'] ?? 'Friend')
        .toString();
    final link = 'https://web.zevapp.com/live/${widget.streamId}';

    // 1. Send In-App notification
    unawaited(
      _supabase
          .from('user_notifications')
          .insert({
            'user_id': targetId,
            'sender_id': myId,
            'title': '🔴 $myName invited you to a LIVE!',
            'message': 'Watch the live stream "${widget.roomTitle}".',
            'type': 'live_invite',
            'link_url': link,
          })
          .catchError((_) {}),
    );

    // 2. Dispatch Push Notification via Server
    unawaited(
      NotificationService().dispatchPushNotification(
        recipientUserId: targetId,
        title: '🔴 $myName invited you to LIVE!',
        body: 'Tap to join the stream: ${widget.roomTitle}',
        notificationType: 'live_invite',
        deepLink: link,
      ),
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Invitation sent to $targetName ✓'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _contacts.where((u) {
      final name = '${u['first_name'] ?? ''} ${u['last_name'] ?? ''}'
          .toLowerCase();
      final uname = (u['username'] ?? '').toString().toLowerCase();
      final q = _query.toLowerCase();
      return name.contains(q) || uname.contains(q);
    }).toList();

    final link = 'https://web.zevapp.com/live/${widget.streamId}';

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  const Icon(
                    Icons.reply_rounded,
                    color: Color(0xFF38BDF8),
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Share LIVE Stream',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Invite followers & friends to join',
                          style: TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      color: Colors.white54,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (val) => setState(() => _query = val),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search followers or friends...',
                          hintStyle: TextStyle(
                            color: Colors.white38,
                            fontSize: 13,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Friends list
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF38BDF8),
                        strokeWidth: 2,
                      ),
                    )
                  : filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No users found',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          const Divider(color: Colors.white10, height: 1),
                      itemBuilder: (context, idx) {
                        final user = filtered[idx];
                        final id = user['id']?.toString() ?? '';
                        final name =
                            (user['first_name'] != null
                                    ? '${user['first_name']} ${user['last_name'] ?? ''}'
                                    : (user['username'] ?? 'User'))
                                .toString()
                                .trim();
                        final uname = (user['username'] ?? 'user').toString();
                        final avatar = (user['avatar_url'] ?? '').toString();
                        final isSent = _sentUserIds.contains(id);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              ZevCachedImage.avatar(imageUrl: avatar, size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Text(
                                      '@$uname',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () => _sendLiveInvite(user),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: isSent
                                        ? const LinearGradient(
                                            colors: [
                                              Color(0xFF059669),
                                              Color(0xFF10B981),
                                            ],
                                          )
                                        : const LinearGradient(
                                            colors: [
                                              Color(0xFF38BDF8),
                                              Color(0xFF2563EB),
                                            ],
                                          ),
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: [
                                      BoxShadow(
                                        color: isSent
                                            ? const Color(
                                                0xFF10B981,
                                              ).withValues(alpha: 0.3)
                                            : const Color(
                                                0xFF38BDF8,
                                              ).withValues(alpha: 0.3),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isSent
                                            ? Icons.check_rounded
                                            : Icons.send_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        isSent ? 'Sent' : 'Send',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),

            // Bottom quick actions
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.3),
                border: const Border(top: BorderSide(color: Colors.white10)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy Link'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: link));
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Live link copied to clipboard!'),
                            backgroundColor: Color(0xFF10B981),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share Link'),
                      onPressed: () {
                        Navigator.pop(context);
                        Share.share('Join my live stream on ZEV:\n$link');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LivePkMatchmakingSheet extends StatefulWidget {
  final String streamId;
  final List<Map<String, dynamic>> inRoomParticipants;
  final Set<String> activeCoHosts;
  final ValueChanged<Map<String, dynamic>>? onSendPkInvite;
  final ValueChanged<Map<String, dynamic>> onStartPkWith;

  const _LivePkMatchmakingSheet({
    required this.streamId,
    this.inRoomParticipants = const [],
    this.activeCoHosts = const {},
    this.onSendPkInvite,
    required this.onStartPkWith,
  });

  @override
  State<_LivePkMatchmakingSheet> createState() =>
      _LivePkMatchmakingSheetState();
}

class _LivePkMatchmakingSheetState extends State<_LivePkMatchmakingSheet> {
  final _supabase = Supabase.instance.client;
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _liveStreamers = [];
  List<Map<String, dynamic>> _inRoomUsers = [];
  int _selectedTab = 0; // 0 = In Room, 1 = Other Streamers
  bool _isLoading = true;
  bool _isSearchingRandom = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _fetchInRoomViewers();
    _fetchPotentialOpponents();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchInRoomViewers() async {
    final myId = _supabase.auth.currentUser?.id;
    try {
      final res = await _supabase
          .from('live_viewers')
          .select(
            'user_id, profiles:user_id(id, username, first_name, last_name, avatar_url, is_verified)',
          )
          .eq('stream_id', widget.streamId)
          .eq('is_active', true)
          .limit(100);

      final fetchedList = <Map<String, dynamic>>[];
      for (final item in res) {
        final prof = item['profiles'] as Map<String, dynamic>?;
        final uid = (item['user_id'] ?? prof?['id'])?.toString() ?? '';
        if (uid.isNotEmpty && uid != myId) {
          fetchedList.add({
            'id': uid,
            'user_id': uid,
            'username': prof?['username'] ?? 'User',
            'first_name': prof?['first_name'] ?? '',
            'last_name': prof?['last_name'] ?? '',
            'avatar_url': prof?['avatar_url'] ?? '',
            'is_verified': prof?['is_verified'] == true,
          });
        }
      }
      final existingIds = fetchedList.map((u) => u['id'].toString()).toSet();
      for (final p in widget.inRoomParticipants) {
        final uid = (p['id'] ?? p['user_id'])?.toString() ?? '';
        if (uid.isNotEmpty && uid != myId && !existingIds.contains(uid)) {
          existingIds.add(uid);
          fetchedList.add(p);
        }
      }
      if (mounted) {
        setState(() {
          _inRoomUsers = fetchedList;
        });
      }
    } catch (e) {
      debugPrint('[PkMatchmaking] error fetching room viewers: $e');
      if (mounted) {
        setState(() {
          _inRoomUsers = List.from(widget.inRoomParticipants);
        });
      }
    }
  }

  Future<void> _fetchPotentialOpponents() async {
    if (mounted) setState(() => _isLoading = true);
    final myId = _supabase.auth.currentUser?.id;
    try {
      // Fetch only active live streams (excluding self)
      final streamsRes = await _supabase
          .from('live_streams')
          .select(
            'id, title, host_id, total_coins, viewer_count, profiles!live_streams_host_id_fkey(id, username, first_name, last_name, avatar_url, is_verified)',
          )
          .eq('status', 'live')
          .neq('id', widget.streamId)
          .order('viewer_count', ascending: false)
          .limit(50);

      _liveStreamers = streamsRes
          .map((s) => Map<String, dynamic>.from(s))
          .where((s) => s['host_id'] != myId)
          .toList();

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('[PkMatchmaking] error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredInRoomUsers {
    if (_searchQuery.trim().isEmpty) return _inRoomUsers;
    final q = _searchQuery.toLowerCase().trim();
    return _inRoomUsers.where((u) {
      final uname = (u['username'] ?? '').toString().toLowerCase();
      final fname = (u['first_name'] ?? '').toString().toLowerCase();
      final lname = (u['last_name'] ?? '').toString().toLowerCase();
      return uname.contains(q) || fname.contains(q) || lname.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredLiveStreamers {
    if (_searchQuery.trim().isEmpty) return _liveStreamers;
    final q = _searchQuery.toLowerCase().trim();
    return _liveStreamers.where((s) {
      final title = (s['title'] ?? '').toString().toLowerCase();
      final p = (s['profiles'] as Map<String, dynamic>?) ?? {};
      final uname = (p['username'] ?? '').toString().toLowerCase();
      final fname = (p['first_name'] ?? '').toString().toLowerCase();
      final lname = (p['last_name'] ?? '').toString().toLowerCase();
      return uname.contains(q) ||
          fname.contains(q) ||
          lname.contains(q) ||
          title.contains(q);
    }).toList();
  }

  void _triggerRandomMatch() {
    HapticFeedback.heavyImpact();
    if (_selectedTab == 0) {
      if (_inRoomUsers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No viewers in this room yet to challenge.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
        return;
      }
      setState(() => _isSearchingRandom = true);
      Future.delayed(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        final randIdx = math.Random().nextInt(_inRoomUsers.length);
        final user = _inRoomUsers[randIdx];
        final uid = (user['id'] ?? user['user_id'] ?? '').toString();
        setState(() => _isSearchingRandom = false);
        if (widget.activeCoHosts.contains(uid)) {
          widget.onStartPkWith(user);
        } else {
          widget.onSendPkInvite?.call(user);
          Navigator.pop(context);
        }
      });
      return;
    }

    if (_liveStreamers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No other streamers are currently live for PK battle.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() => _isSearchingRandom = true);
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (!mounted) return;
      final randIdx = math.Random().nextInt(_liveStreamers.length);
      final streamer =
          _liveStreamers[randIdx]['profiles'] as Map<String, dynamic>?;
      if (streamer != null) {
        widget.onStartPkWith(streamer);
      } else {
        setState(() => _isSearchingRandom = false);
      }
    });
  }

  Widget _buildInRoomList() {
    final list = _filteredInRoomUsers;
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.people_outline_rounded,
                color: Colors.white30,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                _searchQuery.isNotEmpty
                    ? 'No matching viewers in this room'
                    : 'No Other Viewers in Room Yet',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Viewers and chatters in your live stream will appear here so you can invite them to PK battle.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      itemCount: list.length,
      separatorBuilder: (_, _) =>
          const Divider(color: Colors.white10, height: 1),
      itemBuilder: (context, idx) {
        final user = list[idx];
        final uid = (user['id'] ?? user['user_id'] ?? '').toString();
        final uname = (user['username'] ?? 'User').toString();
        final avatar = (user['avatar_url'] ?? '').toString();
        final isVerified = user['is_verified'] == true;
        final isOnStage = widget.activeCoHosts.contains(uid);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              ZevCachedImage.avatar(imageUrl: avatar, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '@$uname',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            color: Color(0xFF38BDF8),
                            size: 14,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: isOnStage
                            ? const Color(0xFF10B981).withValues(alpha: 0.2)
                            : const Color(0xFF38BDF8).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isOnStage ? 'Co-Host (On Stage)' : 'Live Room Viewer',
                        style: TextStyle(
                          color: isOnStage
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFF7DD3FC),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isOnStage
                      ? const Color(0xFF8B5CF6)
                      : const Color(0xFFFF2D55),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.sports_kabaddi_rounded, size: 14),
                label: Text(
                  isOnStage ? 'Battle Now' : 'Challenge PK',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                onPressed: () {
                  if (isOnStage) {
                    widget.onStartPkWith(user);
                  } else {
                    widget.onSendPkInvite?.call(user);
                    Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOtherStreamersList(List<Map<String, dynamic>> filtered) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: Color(0xFFFF2D55),
          strokeWidth: 2,
        ),
      );
    }

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.live_tv_rounded,
                color: Colors.white30,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                _searchQuery.isNotEmpty
                    ? 'No matching live streamers found'
                    : 'No Other Streamers Live Right Now',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _searchQuery.isNotEmpty
                    ? 'Try searching with a different username or stream title.'
                    : 'Only users who are actively streaming live can be challenged to a PK battle.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh Streamers'),
                onPressed: _fetchPotentialOpponents,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      itemCount: filtered.length,
      separatorBuilder: (_, _) =>
          const Divider(color: Colors.white10, height: 1),
      itemBuilder: (context, idx) {
        final st = filtered[idx];
        final opp = (st['profiles'] as Map<String, dynamic>?) ?? {};
        final streamTitle = (st['title'] ?? 'Live').toString();
        final viewers = (st['viewer_count'] as num?)?.toInt() ?? 0;

        final name =
            (opp['first_name'] != null
                    ? '${opp['first_name']} ${opp['last_name'] ?? ''}'
                    : (opp['username'] ?? 'Creator'))
                .toString()
                .trim();
        final uname = (opp['username'] ?? 'creator').toString();
        final avatar = (opp['avatar_url'] ?? '').toString();

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Stack(
                children: [
                  ZevCachedImage.avatar(imageUrl: avatar, size: 44),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF0F172A),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          '🔴 LIVE',
                          style: TextStyle(
                            color: Color(0xFFEF4444),
                            fontWeight: FontWeight.w900,
                            fontSize: 9.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          '@$uname',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '👥 $viewers',
                          style: const TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (streamTitle.isNotEmpty && streamTitle != 'Live') ...[
                      const SizedBox(height: 1),
                      Text(
                        streamTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF2D55),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                onPressed: () => widget.onStartPkWith(opp),
                child: const Text(
                  'Invite',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredStreamers = _filteredLiveStreamers;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  const Icon(
                    Icons.sports_kabaddi_rounded,
                    color: Color(0xFFFF2D55),
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PK Battle Matchmaking',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Challenge in-room viewers or live streamers to a PK battle',
                          style: TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Tab Selector
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedTab = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _selectedTab == 0
                                ? const Color(0xFFFF2D55)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              'In This Live Room (${_inRoomUsers.length})',
                              style: TextStyle(
                                color: _selectedTab == 0
                                    ? Colors.white
                                    : Colors.white60,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedTab = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _selectedTab == 1
                                ? const Color(0xFF6366F1)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              'Other Streamers (${_liveStreamers.length})',
                              style: TextStyle(
                                color: _selectedTab == 1
                                    ? Colors.white
                                    : Colors.white60,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Search Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: _selectedTab == 0
                        ? 'Search viewers or co-hosts in this room...'
                        : 'Search active streamers by name or @handle...',
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: Colors.white60,
                      size: 20,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white60,
                              size: 18,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Random Quick Match Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GestureDetector(
                onTap: _isSearchingRandom ? null : _triggerRandomMatch,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 11,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF2D55), Color(0xFF6366F1)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF2D55).withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _isSearchingRandom
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.shuffle_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                      const SizedBox(width: 8),
                      Text(
                        _isSearchingRandom
                            ? 'Picking matching challenger...'
                            : (_selectedTab == 0
                                  ? 'Random Challenge In Room'
                                  : 'Quick Random PK Challenge'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Content List based on selected tab
            Expanded(
              child: _selectedTab == 0
                  ? _buildInRoomList()
                  : _buildOtherStreamersList(filteredStreamers),
            ),
          ],
        ),
      ),
    );
  }
}
