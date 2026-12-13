import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/badge_counter_service.dart';
import '../../../core/services/chat_lock_service.dart';
import '../../../core/services/cloudflare_storage_service.dart';
import '../../../core/services/media_compression_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/social_graph_service.dart';
import '../../../core/services/user_presence_service.dart';
import '../../../core/services/zev_rtc_service.dart';
import '../../../core/services/zev_text_scale_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_toast.dart';
import '../../calls/screens/call_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../models/direct_message_model.dart';
import '../services/chat_cache_service.dart';
import '../services/chat_service.dart';
import '../models/zev_sticker_model.dart';
import '../services/zev_dynamic_sticker_service.dart';
import '../services/zev_streak_service.dart';
import '../services/zev_audio_extractor_service.dart';
import '../widgets/chat_modals.dart';
import '../widgets/circular_video_note_recorder.dart';
import '../widgets/video_note_bubble.dart';
import '../widgets/view_once_bubble.dart';
import '../widgets/zev_animated_sticker_bubble.dart';
import '../widgets/zev_clearmorphic_media_picker.dart';
import '../widgets/zev_particle_dissolve.dart';
import '../widgets/zev_reaction_explosion.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart' as yt_iframe;
import 'package:video_player/video_player.dart';
import 'package:easy_compressor/easy_compressor.dart';
import '../widgets/zev_listen_together_bar.dart';
import '../widgets/zev_listen_together_sheet.dart';
import '../widgets/zev_sticker_picker_sheet.dart';
import '../widgets/zev_streak_sheet.dart';
import '../widgets/zev_telegram_animated_sticker.dart';
import 'package:dio/dio.dart';
import 'package:gal/gal.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/zev_phone_action_buttons.dart';
import 'zev_contact_picker_screen.dart';
import 'zev_location_picker_screen.dart';
import 'chat_details_screen.dart';
import '../widgets/chat_media_preview_sheet.dart';
import '../services/chat_theme_service.dart';
import '../services/chat_wallpaper_service.dart';
import '../widgets/chat_wallpaper_sheet.dart';
import '../../../core/services/zev_contact_nickname_service.dart';
import '../../../core/services/zev_ghost_mode_service.dart';
import '../../../core/services/zev_voice_player_service.dart';
import '../services/zev_pinned_messages_service.dart';
import '../services/zev_scheduled_message_service.dart';
import '../widgets/create_poll_sheet.dart';
import '../services/zev_group_metadata_service.dart';
import '../widgets/zev_group_info_sheet.dart';
import '../widgets/poll_message_bubble.dart';
import '../widgets/zev_pinned_message_banner.dart';
import '../widgets/zev_schedule_picker_sheet.dart';
import 'package:intl/intl.dart';
import '../widgets/zev_scheduled_messages_sheet.dart';
import '../widgets/zev_swipe_to_reply.dart';
import '../widgets/create_event_sheet.dart';
import 'zev_camera_screen.dart';
import '../widgets/game_invite_bubble.dart';
import '../../gifts/models/zev_gift_model.dart';
import '../../gifts/widgets/zev_gift_bubble.dart';
import '../../gifts/widgets/zev_gift_picker_sheet.dart';
import '../../gifts/widgets/zev_gift_overlay.dart';
import '../../profile/screens/zev_coins_screen.dart';

/// Light Clearmorphic Direct & Group Chat Conversation Screen for ZEV.
class ChatConversationScreen extends StatefulWidget {
  final String conversationId;
  final bool isGroup;
  final bool isChannel;
  final bool isChannelAdmin;
  final String groupTitle;
  final String groupAvatar;
  final String peerId;
  final String peerUsername;
  final String peerFullName;
  final String peerAvatar;
  final bool isPeerVerified;
  final bool isEmbedded;
  final VoidCallback? onCloseEmbedded;

  const ChatConversationScreen({
    super.key,
    this.conversationId = '',
    this.isGroup = false,
    this.isChannel = false,
    this.isChannelAdmin = false,
    this.groupTitle = '',
    this.groupAvatar = '',
    this.peerId = '',
    this.peerUsername = 'User',
    this.peerFullName = '',
    this.peerAvatar = '',
    this.isPeerVerified = false,
    this.isEmbedded = false,
    this.onCloseEmbedded,
  });

  static Future<void> open(
    BuildContext context, {
    String conversationId = '',
    bool isGroup = false,
    bool isChannel = false,
    bool isChannelAdmin = false,
    String groupTitle = '',
    String groupAvatar = '',
    String peerId = '',
    String peerUsername = 'User',
    String peerFullName = '',
    String peerAvatar = '',
    bool isPeerVerified = false,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          conversationId: conversationId.trim(),
          isGroup: isGroup,
          isChannel: isChannel,
          isChannelAdmin: isChannelAdmin,
          groupTitle: groupTitle,
          groupAvatar: groupAvatar,
          peerId: peerId.trim(),
          peerUsername: peerUsername,
          peerFullName: peerFullName,
          peerAvatar: peerAvatar,
          isPeerVerified: isPeerVerified,
        ),
      ),
    );
  }

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen> {
  final _supabase = Supabase.instance.client;
  final TextEditingController _textCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _textFocusNode = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  bool _isRecordingPaused = false;
  final List<String> _recordedVoiceParts = [];
  String? _currentVoicePartPath;
  String? _recordedVoiceFilePath;
  bool _isVoiceViewOnce = false;
  AudioPlayer? _voicePreviewPlayer;
  bool _isPlayingVoicePreview = false;
  Duration _previewPlaybackPosition = Duration.zero;
  StreamSubscription? _previewPosSub;
  StreamSubscription? _previewStateSub;
  bool _isMuted = false;
  Duration _recordingDuration = Duration.zero;
  Timer? _recordingTimer;

  String _conversationId = '';
  bool _isGroup = false;
  String _groupTitle = '';
  String _groupAvatar = '';
  String _peerId = '';
  String _peerUsername = 'User';
  String _peerFullName = '';
  String _peerAvatar = '';
  bool _isPeerVerified = false;
  GroupConversationDetails? _groupDetails;
  Map<String, GroupMemberInfo> _memberById = {};
  GroupPermissions _groupPermissions = const GroupPermissions();

  String get _effectivePeerId {
    if (_peerId.trim().isNotEmpty) return _peerId.trim();
    if (widget.peerId.trim().isNotEmpty) return widget.peerId.trim();
    return '';
  }

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMoreOlder = true;
  bool _isSending = false;

  List<DirectMessageModel> _messages = [];
  Map<String, List<MessageReactionSummary>> _reactions = {};
  final Set<String> _dissolvingMessageIds = {};
  final GlobalKey<ZevReactionExplosionOverlayState> _explosionKey = GlobalKey();
  DirectMessageModel? _replyingTo;
  DirectMessageModel? _editingMessage;

  // Multi-message selection mode
  bool _isSelectionMode = false;
  final Set<String> _selectedMessageIds = {};

  // Virtual Gift & Romance Economy
  ZevGiftModel? _activeGiftExplosion;
  String? _activeGiftLoveNote;
  String _activeGiftSenderName = '';

  void _triggerGiftExplosion(
    ZevGiftModel gift, {
    String? loveNote,
    required String senderName,
  }) {
    if (!mounted) return;
    setState(() {
      _activeGiftExplosion = gift;
      _activeGiftLoveNote = loveNote;
      _activeGiftSenderName = senderName;
    });
  }

  // Pinned Messages & Scheduled Messages
  List<DirectMessageModel> _pinnedMessages = [];
  int _scheduledCount = 0;

  // Search bar within conversation
  bool _showSearchBar = false;
  List<DirectMessageModel> _searchHits = [];
  bool _isSearching = false;
  String? _highlightedMsgId;
  Timer? _searchDebounce;

  // Message Request & Block / Privacy Policy state
  bool _hasPendingRequest = false;
  bool _isBlocked = false;
  bool _iBlockedPeer = false;
  bool _canMessage = true;

  // Presence + Typing indicator
  bool _isPeerOnline = false;
  String _peerStatusText = '';
  bool _peerIsTyping = false;
  bool _peerIsRecordingAudio = false;
  String _typingUsername = '';
  DateTime? _lastTypingSentAt;
  Timer? _typingClearTimer;
  Timer? _recordingActionClearTimer;

  RealtimeChannel? _chatChannel;
  Timer? _statusTimer;
  Timer? _webSyncTimer;
  StreamSubscription<DirectMessageModel>? _incomingMessageSub;

  // Listen Together (Synchronized Audio Player)
  AudioPlayer? _listenPlayer;
  yt_iframe.YoutubePlayerController? _ytListenCtrl;
  VideoPlayerController? _videoListenCtrl;
  bool _isListenActive = false;
  bool _isListenPlaying = false;
  bool _isListenLoading = false;
  bool _isListenExpanded = true;
  String _listenTitle = '';
  String _listenArtist = '';
  String _listenUrl = '';
  String? _listenYoutubeId;
  String? _listenThumbnailUrl;
  String? _customNickname;
  Duration _listenPos = Duration.zero;
  Duration _listenDur = Duration.zero;
  StreamSubscription? _listenPlayerStateSub;
  StreamSubscription? _listenPosSub;
  StreamSubscription? _listenDurSub;
  StreamSubscription? _ytVideoStateSub;
  StreamSubscription? _ytPlayerStateSub;
  RealtimeChannel? _wallpaperSub;
  RealtimeChannel? _themeSub;

  @override
  void initState() {
    super.initState();
    ZevTextScaleService.instance.addListener(_onTextScaleChanged);
    unawaited(ZevRtcService.instance.ensureCallPermissionsUpfront(isVideo: true));
    _conversationId = widget.conversationId.trim();
    _isGroup = widget.isGroup;
    _groupTitle = widget.groupTitle;
    _groupAvatar = widget.groupAvatar;
    _peerId = widget.peerId.trim();
    _peerUsername = widget.peerUsername;
    _peerFullName = widget.peerFullName;
    _peerAvatar = widget.peerAvatar;
    _isPeerVerified = widget.isPeerVerified;
    _customNickname = ZevContactNicknameService.instance.getNickname(_peerId);
    ZevContactNicknameService.instance.changeNotifier.addListener(_onNicknameChanged);

    if (_conversationId.isNotEmpty) {
      NotificationService.activeChatConversationId = _conversationId;
    }
    if (!_isGroup && _peerId.isNotEmpty) {
      NotificationService.activeChatPeerId = _peerId;
    }

    final myId = ChatService.instance.currentUserId;
    _incomingMessageSub = ChatService.instance.onIncomingMessage.listen((msg) {
      if (!mounted) return;
      final msgConvId = msg.conversationId ?? '';
      final matchesConv =
          _conversationId.isNotEmpty && msgConvId == _conversationId;
      final matchesPeer = widget.peerId.isNotEmpty &&
          (msg.senderId == widget.peerId || msg.receiverId == widget.peerId);

      if (matchesConv || matchesPeer) {
        if (_conversationId.isEmpty && msgConvId.isNotEmpty) {
          _conversationId = msgConvId;
          NotificationService.activeChatConversationId = _conversationId;
        }
        final existingIdx = _messages.indexWhere((m) => m.id == msg.id);
        if (existingIdx == -1) {
          HapticFeedback.lightImpact();
          setState(() {
            _messages.insert(0, msg);
            if (msg.senderId != myId) {
              _peerIsTyping = false;
              _peerIsRecordingAudio = false;
            }
          });
          if (msg.isGift && msg.senderId != myId) {
            final data = msg.giftData;
            if (data != null) {
              final giftId = data['gift_id']?.toString() ?? '';
              final gift = ZevGiftCatalog.findById(giftId);
              if (gift != null) {
                _triggerGiftExplosion(
                  gift,
                  loveNote: data['love_note']?.toString(),
                  senderName: _peerFullName.isNotEmpty ? _peerFullName : '@$_peerUsername',
                );
              }
            }
          }
          ChatCacheService.instance.addMessage(_conversationId, msg);
          _scrollToBottom();
          if (msg.senderId != myId) {
            _markIncomingMessagesAsRead();
          }
        }
      }
    });

    _loadFromCacheFirst();
    _scrollCtrl.addListener(_onScrollPagination);
    _bootstrapConversation();
  }

  void _onTextScaleChanged() {
    if (mounted) setState(() {});
  }

  void _onNicknameChanged() {
    if (!mounted) return;
    setState(() {
      _customNickname = ZevContactNicknameService.instance.getNickname(_peerId);
    });
  }

  @override
  void dispose() {
    ZevContactNicknameService.instance.changeNotifier.removeListener(_onNicknameChanged);
    ZevTextScaleService.instance.removeListener(_onTextScaleChanged);
    _incomingMessageSub?.cancel();
    if (_conversationId.isNotEmpty &&
        NotificationService.activeChatConversationId == _conversationId) {
      NotificationService.activeChatConversationId = null;
    }
    if (widget.peerId.trim().isNotEmpty &&
        NotificationService.activeChatPeerId == widget.peerId.trim()) {
      NotificationService.activeChatPeerId = null;
    }
    _textCtrl.dispose();
    _searchCtrl.dispose();
    _textFocusNode.dispose();
    _scrollCtrl.removeListener(_onScrollPagination);
    _scrollCtrl.dispose();
    _chatChannel?.unsubscribe();
    _statusTimer?.cancel();
    _webSyncTimer?.cancel();
    _recordingTimer?.cancel();
    _typingClearTimer?.cancel();
    _recordingActionClearTimer?.cancel();
    _searchDebounce?.cancel();
    _listenPlayerStateSub?.cancel();
    _listenPosSub?.cancel();
    _listenDurSub?.cancel();
    _ytVideoStateSub?.cancel();
    _ytPlayerStateSub?.cancel();
    _ytListenCtrl?.close();
    _videoListenCtrl?.dispose();
    _listenPlayer?.dispose();
    _previewPosSub?.cancel();
    _previewStateSub?.cancel();
    _voicePreviewPlayer?.dispose();
    _audioRecorder.dispose();
    _wallpaperSub?.unsubscribe();
    _themeSub?.unsubscribe();
    super.dispose();
  }

  void _onScrollPagination() {
    if (_isLoadingMore || !_hasMoreOlder || _messages.isEmpty) return;
    if (_scrollCtrl.hasClients &&
        _scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 160) {
      _loadOlderMessages();
    }
  }

  void _loadFromCacheFirst() {
    final myId = ChatService.instance.currentUserId;
    final key =
        _conversationId.isNotEmpty ? _conversationId : widget.peerId;
    final cached = ChatCacheService.instance.getThread(key);
    if (cached.isNotEmpty) {
      if (myId != null) {
        _messages = cached.where((m) => !m.isDeletedForUser(myId)).toList();
      } else {
        _messages = List.from(cached);
      }
      _isLoading = false;
    }

    if (!_isGroup && widget.peerId.isNotEmpty) {
      final cachedProfile =
          ChatCacheService.instance.getCachedProfile(widget.peerId);
      if (cachedProfile != null) {
        final presence = UserPresenceService.computePresence(cachedProfile);
        _isPeerOnline = presence.isOnline;
        _peerStatusText = presence.statusText;
      }
    }
  }

  Future<void> _bootstrapConversation() async {
    if (_conversationId.isEmpty && _peerId.isNotEmpty) {
      final resolved = await ChatService.instance
          .ensureDirectConversation(_peerId);
      if (resolved != null && resolved.isNotEmpty) {
        _conversationId = resolved;
        if (mounted) {
          NotificationService.activeChatConversationId = _conversationId;
        }
      }
    }

    if (_conversationId.isNotEmpty &&
        ((_isGroup && _groupTitle.isEmpty) || (!_isGroup && _peerId.isEmpty))) {
      try {
        final conv = await _supabase
            .from('conversations')
            .select('title, avatar_url, is_group')
            .eq('id', _conversationId)
            .maybeSingle();
        if (conv != null && mounted) {
          final isGrp = conv['is_group'] == true;
          setState(() {
            _isGroup = isGrp;
            if (isGrp) {
              _groupTitle = conv['title']?.toString() ?? 'Group Chat';
              _groupAvatar = conv['avatar_url']?.toString() ?? '';
            }
          });
          if (!isGrp && _peerId.isEmpty) {
            final myId = _supabase.auth.currentUser?.id ?? '';
            final member = await _supabase
                .from('conversation_members')
                .select('user_id')
                .eq('conversation_id', _conversationId)
                .neq('user_id', myId)
                .limit(1)
                .maybeSingle();
            if (member != null && mounted) {
              setState(() {
                _peerId = member['user_id']?.toString() ?? '';
              });
              if (_peerId.isNotEmpty) {
                NotificationService.activeChatPeerId = _peerId;
              }
            }
          }
        }
      } catch (_) {}
    }

    if (!_isGroup &&
        _peerId.isNotEmpty &&
        (_peerUsername == 'User' || _peerUsername.isEmpty)) {
      try {
        final profile = await _supabase
            .from('profiles')
            .select('username, first_name, last_name, avatar_url, is_verified')
            .eq('id', _peerId)
            .maybeSingle();

        if (profile != null && mounted) {
          setState(() {
            _peerUsername = profile['username']?.toString() ?? 'User';
            _peerFullName =
                '${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'
                    .trim();
            _peerAvatar = profile['avatar_url']?.toString() ?? '';
            _isPeerVerified = profile['is_verified'] == true;
          });
        }
      } catch (_) {}
    }

    _subscribeToLiveChat();

    await Future.wait([
      _fetchMessages(),
      if (_isGroup && _conversationId.isNotEmpty) _fetchGroupDetails(),
      if (!_isGroup && _peerId.isNotEmpty) _fetchPolicyAndRequestState(),
      if (!_isGroup && _peerId.isNotEmpty) _fetchPeerStatus(),
    ]);

    await _markIncomingMessagesAsRead();
    await _flushPendingOutbox();

    final effectivePeerId = _peerId.isNotEmpty ? _peerId : widget.peerId;
    if (_conversationId.isNotEmpty) {
      unawaited(ChatWallpaperService.instance.loadWallpaper(_conversationId, peerId: effectivePeerId));
      unawaited(ChatThemeService.instance.loadTheme(_conversationId, peerId: effectivePeerId));
      _wallpaperSub?.unsubscribe();
      _wallpaperSub = ChatWallpaperService.instance.subscribeToUpdates(
        _conversationId,
        (wp) {
          if (mounted) setState(() {});
        },
      );
      _themeSub?.unsubscribe();
      _themeSub = ChatThemeService.instance.subscribeToUpdates(
        _conversationId,
        (themeId) {
          if (mounted) setState(() {});
        },
      );
    } else if (effectivePeerId.isNotEmpty) {
      unawaited(ChatWallpaperService.instance.loadWallpaper('', peerId: effectivePeerId));
      unawaited(ChatThemeService.instance.loadTheme('', peerId: effectivePeerId));
    }

    if (!_isGroup && _peerId.isNotEmpty) {
      _statusTimer?.cancel();
      _statusTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (mounted) _fetchPeerStatus();
      });
    }

    if (kIsWeb) {
      _webSyncTimer?.cancel();
      _webSyncTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (mounted && _conversationId.isNotEmpty) {
          _fetchLatestMessagesSilently();
        }
      });
    }
  }

  Future<void> _fetchLatestMessagesSilently() async {
    if (_conversationId.isEmpty || !mounted) return;
    try {
      final latestTimestamp = _messages.isNotEmpty
          ? _messages.first.createdAt.toUtc().toIso8601String()
          : null;

      var filterBuilder = _supabase
          .from('direct_messages')
          .select('*')
          .eq('conversation_id', _conversationId)
          .filter('deleted_at', 'is', 'null');

      if (latestTimestamp != null) {
        filterBuilder = filterBuilder.gt('created_at', latestTimestamp);
      }

      final res = await filterBuilder
          .order('created_at', ascending: false)
          .limit(15);
      if (!mounted || res.isEmpty) return;

      final myId = _supabase.auth.currentUser?.id;
      final newItems = <DirectMessageModel>[];
      for (final r in res) {
        final m = DirectMessageModel.fromMap(Map<String, dynamic>.from(r));
        if (myId != null && m.isDeletedForUser(myId)) continue;
        if (!_messages.any((x) => x.id == m.id)) {
          newItems.add(m);
        }
      }

      if (newItems.isNotEmpty && mounted) {
        setState(() {
          _messages.insertAll(0, newItems);
        });
        _markIncomingMessagesAsRead();
      }
    } catch (_) {}
  }

  Future<void> _fetchGroupDetails() async {
    final details =
        await ChatService.instance.fetchGroupDetails(_conversationId);
    if (details != null && mounted) {
      final perms = await ZevGroupMetadataService.instance
          .getPermissions(_conversationId);
      if (mounted) {
        setState(() {
          _groupDetails = details;
          _groupTitle = details.title;
          _groupAvatar = details.avatarUrl;
          _memberById = {for (final m in details.members) m.userId: m};
          _groupPermissions = perms;
        });
      }
    }
  }

  Future<void> _fetchPolicyAndRequestState() async {
    final myId = ChatService.instance.currentUserId;
    if (myId == null) return;
    try {
      final policy = await SocialGraphService.instance
          .getInteractionPolicy(widget.peerId);
      final isBlocked = policy['is_blocked'] == true;
      bool iBlocked = false;
      if (isBlocked) {
        final blk = await _supabase
            .from('user_blocks')
            .select('blocked_id')
            .eq('blocker_id', myId)
            .eq('blocked_id', widget.peerId)
            .maybeSingle();
        iBlocked = blk != null;
      }

      bool pendingReq = false;
      if (_conversationId.isNotEmpty) {
        final req = await _supabase
            .from('message_requests')
            .select('status')
            .eq('conversation_id', _conversationId)
            .eq('recipient_id', myId)
            .eq('status', 'pending')
            .maybeSingle();
        pendingReq = req != null;
      }

      if (mounted) {
        setState(() {
          _isBlocked = isBlocked;
          _iBlockedPeer = iBlocked;
          _canMessage = policy['can_message'] != false && !isBlocked;
          _hasPendingRequest = pendingReq;
        });
      }
    } catch (_) {}
  }

  Future<void> _flushPendingOutbox() async {
    if (_conversationId.isEmpty) return;
    final retried = await ChatService.instance.flushOutboxForThread(
      conversationId: _conversationId,
      isGroup: _isGroup,
      peerId: widget.peerId,
    );
    if (retried.isNotEmpty && mounted) {
      await _fetchMessages();
    }
  }

  void _subscribeToLiveChat() {
    final myId = _supabase.auth.currentUser?.id;
    if (myId == null || _conversationId.isEmpty) return;

    try {
      var ch = _supabase.channel('chat:conv:$_conversationId');

      ch = ch
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'direct_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: _conversationId,
            ),
            callback: _handleRealtimeMessageEvent,
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'message_reactions',
            callback: (_) => _fetchReactions(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'conversations',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: _conversationId,
            ),
            callback: (payload) {
              if (!mounted) return;
              final rec = payload.newRecord;
              if (_isGroup && rec['title'] != null) {
                setState(() => _groupTitle = rec['title'].toString());
              }
            },
          );

      if (_isGroup) {
        ch = ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversation_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: _conversationId,
          ),
          callback: (_) => _fetchGroupDetails(),
        );
      } else if (widget.peerId.isNotEmpty) {
        ch = ch.onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'profiles',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.peerId,
          ),
          callback: (_) => _fetchPeerStatus(),
        );
      }

      ch = ch.onBroadcast(
        event: 'peer_action',
        callback: (raw) {
          final inner = raw['payload'] is Map
              ? Map<String, dynamic>.from(raw['payload'] as Map)
              : raw;
          final sender = inner['user_id']?.toString() ?? '';
          if (sender.isEmpty || sender == myId) return;
          final action = inner['action']?.toString() ?? '';
          final uname = inner['username']?.toString() ?? '';
          if (!mounted) return;

          _typingClearTimer?.cancel();
          _recordingActionClearTimer?.cancel();

          setState(() {
            _peerIsTyping = action == 'typing';
            _peerIsRecordingAudio = action == 'recording_audio';
            if (action == 'typing') _typingUsername = uname;
          });

          if (action == 'typing') {
            _typingClearTimer = Timer(const Duration(milliseconds: 3500), () {
              if (mounted) setState(() => _peerIsTyping = false);
            });
          } else if (action == 'recording_audio') {
            _recordingActionClearTimer =
                Timer(const Duration(milliseconds: 4500), () {
              if (mounted) setState(() => _peerIsRecordingAudio = false);
            });
          }
        },
      ).onBroadcast(
        event: 'typing',
        callback: (raw) {
          final inner = raw['payload'] is Map
              ? Map<String, dynamic>.from(raw['payload'] as Map)
              : raw;
          final sender = inner['user_id']?.toString() ?? '';
          if (sender.isEmpty || sender == myId) return;
          final isTyping = inner['is_typing'] == true;
          final uname = inner['username']?.toString() ?? '';
          if (!mounted) return;
          _typingClearTimer?.cancel();
          setState(() {
            _peerIsTyping = isTyping;
            _typingUsername = uname;
          });
          if (isTyping) {
            _typingClearTimer = Timer(const Duration(milliseconds: 3500), () {
              if (mounted) setState(() => _peerIsTyping = false);
            });
          }
        },
      ).onBroadcast(
        event: 'read_receipt',
        callback: (raw) {
          final inner = raw['payload'] is Map
              ? Map<String, dynamic>.from(raw['payload'] as Map)
              : raw;
          final readerId = inner['reader_id']?.toString() ?? '';
          if (readerId.isEmpty || readerId == myId) return;
          if (!mounted) return;
          bool changed = false;
          final now = DateTime.now();
          for (int i = 0; i < _messages.length; i++) {
            if (_messages[i].senderId == myId && !_messages[i].isRead) {
              _messages[i] = _messages[i].copyWith(
                isRead: true,
                isDelivered: true,
                readAt: _messages[i].readAt ?? now,
              );
              changed = true;
            }
          }
          if (changed && mounted) {
            setState(() {});
          }
        },
      ).onBroadcast(
        event: 'delivered_receipt',
        callback: (raw) {
          final inner = raw['payload'] is Map
              ? Map<String, dynamic>.from(raw['payload'] as Map)
              : raw;
          final sender = inner['user_id']?.toString() ?? '';
          if (sender.isEmpty || sender == myId) return;
          if (!mounted) return;
          bool changed = false;
          for (int i = 0; i < _messages.length; i++) {
            if (_messages[i].senderId == myId && !_messages[i].isDelivered) {
              _messages[i] = _messages[i].copyWith(isDelivered: true);
              changed = true;
            }
          }
          if (mounted && (changed || !_isPeerOnline)) {
            setState(() {
              _isPeerOnline = true;
            });
          }
        },
      ).onBroadcast(
        event: 'listen_together_sync',
        callback: (raw) {
          final inner = raw['payload'] is Map
              ? Map<String, dynamic>.from(raw['payload'] as Map)
              : raw;
          _handleListenTogetherSync(inner);
        },
      ).onBroadcast(
        event: 'poll_vote_sync',
        callback: (raw) {
          final inner = raw['payload'] is Map
              ? Map<String, dynamic>.from(raw['payload'] as Map)
              : raw;
          final messageId = inner['message_id']?.toString() ?? '';
          final pollDataStr = inner['poll_data']?.toString() ?? '';
          if (messageId.isEmpty || pollDataStr.isEmpty) return;
          if (!mounted) return;
          final idx = _messages.indexWhere((m) => m.id == messageId);
          if (idx != -1) {
            setState(() {
              _messages[idx] = _messages[idx].copyWith(attachmentUrl: pollDataStr);
            });
            ChatCacheService.instance.addMessage(_conversationId, _messages[idx]);
          }
        },
      );

      _chatChannel = ch
        ..subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            try {
              _chatChannel?.sendBroadcastMessage(
                event: 'delivered_receipt',
                payload: {
                  'user_id': myId,
                  'conversation_id': _conversationId,
                },
              );
            } catch (_) {}
          } else if (status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.channelError) {
            debugPrint('[Chat] Realtime channel $status, re-subscribing...');
            Future.delayed(const Duration(seconds: 2), () {
              if (mounted) _subscribeToLiveChat();
            });
          }
        });
    } catch (e) {
      debugPrint('[ChatConversationScreen] Realtime notice: $e');
    }
  }

  void _broadcastPeerAction(String action) {
    if (ZevGhostModeService.instance.isGhostModeEnabled) {
      // In Ghost Mode: never broadcast typing or recording presence to peers
      return;
    }
    final myId = ChatService.instance.currentUserId;
    if (myId == null || _conversationId.isEmpty) return;
    final myProfile = ChatCacheService.instance.getCachedProfile(myId);
    final myName = myProfile?['username']?.toString() ?? '';

    final payload = {
      'user_id': myId,
      'username': myName,
      'conversation_id': _conversationId,
      'action': action,
      'is_typing': action == 'typing',
    };

    if (_chatChannel != null) {
      unawaited(
        _chatChannel!.sendBroadcastMessage(
          event: 'peer_action',
          payload: payload,
        ),
      );
      unawaited(
        _chatChannel!.sendBroadcastMessage(
          event: 'typing',
          payload: payload,
        ),
      );
    }

    if (widget.peerId.isNotEmpty) {
      try {
        unawaited(
          _supabase.channel('inbox:${widget.peerId}').sendBroadcastMessage(
            event: 'peer_action',
            payload: payload,
          ),
        );
      } catch (_) {}
    }
  }

  void _broadcastTyping(bool isTyping) {
    final myId = ChatService.instance.currentUserId;
    if (myId == null || _conversationId.isEmpty) {
      return;
    }
    final now = DateTime.now();
    if (isTyping &&
        _lastTypingSentAt != null &&
        now.difference(_lastTypingSentAt!).inMilliseconds < 1200) {
      return;
    }
    _lastTypingSentAt = now;
    _broadcastPeerAction(isTyping ? 'typing' : 'idle');
  }

  // --- Listen Together Methods ---
  void _initListenPlayerIfNeeded() {
    if (_listenPlayer != null) return;
    _listenPlayer = AudioPlayer();
    _listenPlayerStateSub = _listenPlayer!.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _isListenPlaying = state == PlayerState.playing;
      });
    });
    _listenPosSub = _listenPlayer!.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() {
        _listenPos = pos;
      });
    });
    _listenDurSub = _listenPlayer!.onDurationChanged.listen((dur) {
      if (!mounted) return;
      setState(() {
        _listenDur = dur;
      });
    });
  }

  void _setupYouTubeController({
    required String videoId,
    int startPositionMs = 0,
    bool autoPlay = true,
    bool broadcastOnPlay = true,
  }) {
    // 1. Cancel previous stream listeners
    _ytVideoStateSub?.cancel();
    _ytVideoStateSub = null;
    _ytPlayerStateSub?.cancel();
    _ytPlayerStateSub = null;

    if (_ytListenCtrl != null) {
      try {
        _ytListenCtrl!.close();
      } catch (_) {}
      _ytListenCtrl = null;
    }

    // 2. Fresh controller with privacyEnhancedMode & nocookie origin to eliminate YouTube 152-4 embed error
    final ctrl = yt_iframe.YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: autoPlay,
      startSeconds: startPositionMs > 0 ? (startPositionMs / 1000.0) : null,
      params: const yt_iframe.YoutubePlayerParams(
        mute: false,
        showControls: true,
        showFullscreenButton: true,
        loop: false,
        showVideoAnnotations: false,
        enableCaption: false,
        playsInline: true,
        strictRelatedVideos: false,
        privacyEnhancedMode: true,
      ),
    );
    if (mounted) {
      setState(() {
        _ytListenCtrl = ctrl;
      });
    } else {
      _ytListenCtrl = ctrl;
    }

    // 3. Listen for video playback position
    _ytVideoStateSub = ctrl.videoStateStream.listen((state) {
      if (!mounted || _ytListenCtrl != ctrl) return;
      setState(() {
        _listenPos = state.position;
      });
    });

    // 4. Listen for player state & auto-dismiss loading state
    _ytPlayerStateSub = ctrl.stream.listen((val) {
      if (!mounted || _ytListenCtrl != ctrl) return;

      // Handle player errors gracefully - unfreeze loading immediately
      if (val.hasError) {
        setState(() {
          _isListenLoading = false;
          _isListenPlaying = false;
        });
        return;
      }

      final isPlaying = val.playerState == yt_iframe.PlayerState.playing;
      final isPaused = val.playerState == yt_iframe.PlayerState.paused;
      final isEnded = val.playerState == yt_iframe.PlayerState.ended;
      final isCued = val.playerState == yt_iframe.PlayerState.cued;
      final isUnstarted = val.playerState == yt_iframe.PlayerState.unStarted;
      final dur = val.metaData.duration;

      if (autoPlay && (isCued || isUnstarted)) {
        try {
          ctrl.playVideo();
        } catch (_) {}
      }

      setState(() {
        _isListenPlaying = isPlaying;
        // Dismiss loading spinner as soon as video plays, is cued, is paused, or metadata/duration is known
        if (isPlaying || dur > Duration.zero || isCued || isPaused) {
          _isListenLoading = false;
        }
        if (dur > Duration.zero) {
          _listenDur = dur;
        }
        if (val.metaData.title.isNotEmpty &&
            (_listenTitle.isEmpty ||
                _listenTitle == 'YouTube Video' ||
                _listenTitle == 'YouTube Track')) {
          _listenTitle = val.metaData.title;
        }
        if (val.metaData.author.isNotEmpty &&
            (_listenArtist.isEmpty || _listenArtist == 'YouTube Stream')) {
          _listenArtist = val.metaData.author;
        }
      });

      if (isPlaying && broadcastOnPlay) {
        _broadcastListenSync(
          action: 'play',
          url: _listenUrl,
          title: _listenTitle,
          artist: _listenArtist,
          youtubeId: videoId,
          thumbnailUrl: _listenThumbnailUrl,
          positionMs: _listenPos.inMilliseconds,
        );
      }

      if (isEnded) {
        _nextListenTogether();
      }
    });

    // Safety timeout: Never keep loading spinner spinning longer than 1200ms
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _isListenLoading && _ytListenCtrl == ctrl) {
        setState(() {
          _isListenLoading = false;
        });
      }
    });

    // Proactive play triggers to bypass mobile gesture constraints
    if (autoPlay) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted && _ytListenCtrl == ctrl) {
          try {
            ctrl.playVideo();
          } catch (_) {}
        }
      });
      Future.delayed(const Duration(milliseconds: 650), () {
        if (mounted && _ytListenCtrl == ctrl) {
          try {
            ctrl.playVideo();
          } catch (_) {}
        }
      });
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted && _ytListenCtrl == ctrl) {
          try {
            ctrl.playVideo();
          } catch (_) {}
        }
      });
    }
  }

  Future<void> _startListenTogether({
    required String title,
    required String artist,
    required String url,
    String? youtubeId,
    String? thumbnailUrl,
    int startPositionMs = 0,
    bool broadcast = true,
    Duration? initialDuration,
  }) async {
    // 1. If YouTube track, set up controller first so that when setState triggers build,
    // _ytListenCtrl is already present and ZevListenTogetherExpandedCard mounts YoutubePlayer immediately!
    if (youtubeId != null && youtubeId.isNotEmpty) {
      if (_listenPlayer != null) {
        try {
          unawaited(_listenPlayer!.stop());
        } catch (_) {}
      }
      if (_videoListenCtrl != null) {
        try {
          _videoListenCtrl!.pause();
          _videoListenCtrl!.dispose();
          _videoListenCtrl = null;
        } catch (_) {}
      }
      _setupYouTubeController(
        videoId: youtubeId,
        startPositionMs: startPositionMs,
        autoPlay: true,
        broadcastOnPlay: broadcast,
      );
    }

    // 2. Instantly activate Listen Together in this frame so AppBar MiniPill and ExpandedCard mount immediately!
    setState(() {
      _isListenActive = true;
      _isListenLoading = true;
      _isListenPlaying = false;
      _isListenExpanded = true;
      _listenTitle = title;
      _listenArtist = artist;
      _listenUrl = url;
      _listenYoutubeId = youtubeId;
      _listenThumbnailUrl = thumbnailUrl;
      _listenPos = Duration(milliseconds: startPositionMs);
      _listenDur = initialDuration ?? Duration.zero;
    });

    // Broadcast 'loading' immediately to peer so their player also shows loading synchronously!
    if (broadcast) {
      _broadcastListenSync(
        action: 'loading',
        url: url,
        title: title,
        artist: artist,
        youtubeId: youtubeId,
        thumbnailUrl: thumbnailUrl,
        positionMs: startPositionMs,
      );
    }

    if (youtubeId != null && youtubeId.isNotEmpty) {
      return;
    }

    final isVid = ZevAudioExtractorService.instance.isDirectVideo(url);
    if (isVid) {
      try {
        if (_ytListenCtrl != null) {
          try {
            await _ytListenCtrl!.stopVideo();
          } catch (_) {}
        }
        if (_listenPlayer != null) {
          try {
            await _listenPlayer!.stop();
          } catch (_) {}
        }
        if (_videoListenCtrl != null) {
          try {
            await _videoListenCtrl!.pause();
            _videoListenCtrl!.dispose();
            _videoListenCtrl = null;
          } catch (_) {}
        }

        final vCtrl = VideoPlayerController.networkUrl(Uri.parse(url));
        _videoListenCtrl = vCtrl;
        await vCtrl.initialize();
        if (startPositionMs > 0) {
          await vCtrl.seekTo(Duration(milliseconds: startPositionMs));
        }
        await vCtrl.play();
        vCtrl.addListener(() {
          if (!mounted || _videoListenCtrl != vCtrl) return;
          final isPlay = vCtrl.value.isPlaying;
          final pos = vCtrl.value.position;
          final dur = vCtrl.value.duration;
          setState(() {
            _isListenPlaying = isPlay;
            _listenPos = pos;
            if (dur > Duration.zero) _listenDur = dur;
            _isListenLoading = false;
          });
          if (dur > Duration.zero && pos >= dur) {
            _nextListenTogether();
          }
        });

        if (mounted) {
          setState(() {
            _isListenLoading = false;
            _isListenPlaying = true;
            if (vCtrl.value.duration > Duration.zero) {
              _listenDur = vCtrl.value.duration;
            }
          });
        }
        if (broadcast) {
          _broadcastListenSync(
            action: 'play',
            url: url,
            title: title,
            artist: artist,
            youtubeId: null,
            thumbnailUrl: thumbnailUrl,
            positionMs: startPositionMs,
          );
        }
      } catch (e) {
        debugPrint('[ListenTogether] Error playing direct video: $e');
        if (mounted) setState(() => _isListenLoading = false);
      }
      return;
    }

    try {
      // 3. Direct MP3/Audio stream
      if (_ytListenCtrl != null) {
        try {
          await _ytListenCtrl!.stopVideo();
        } catch (_) {}
      }
      if (_videoListenCtrl != null) {
        try {
          await _videoListenCtrl!.pause();
          _videoListenCtrl!.dispose();
          _videoListenCtrl = null;
        } catch (_) {}
      }

      _initListenPlayerIfNeeded();
      await _listenPlayer!.stop();
      if (startPositionMs > 0) {
        await _listenPlayer!.seek(Duration(milliseconds: startPositionMs));
      }
      await _listenPlayer!.play(UrlSource(url));
      if (!mounted) return;
      setState(() {
        _isListenLoading = false;
        _isListenPlaying = true;
      });
      if (broadcast) {
        _broadcastListenSync(
          action: 'play',
          url: url,
          title: title,
          artist: artist,
          youtubeId: null,
          thumbnailUrl: thumbnailUrl,
          positionMs: startPositionMs,
        );
      }
    } catch (e) {
      debugPrint('[ListenTogether] Error playing: $e');
      if (mounted) {
        setState(() => _isListenLoading = false);
      }
    }
  }

  Future<void> _toggleListenPlayPause() async {
    if (!_isListenActive) return;

    if (_listenYoutubeId != null) {
      if (_ytListenCtrl == null) {
        _setupYouTubeController(
          videoId: _listenYoutubeId!,
          startPositionMs: _listenPos.inMilliseconds,
          autoPlay: true,
          broadcastOnPlay: true,
        );
      } else {
        if (_isListenPlaying) {
          await _ytListenCtrl!.pauseVideo();
          if (!mounted) return;
          setState(() => _isListenPlaying = false);
          _broadcastListenSync(
            action: 'pause',
            url: _listenUrl,
            title: _listenTitle,
            artist: _listenArtist,
            youtubeId: _listenYoutubeId,
            thumbnailUrl: _listenThumbnailUrl,
            positionMs: _listenPos.inMilliseconds,
          );
        } else {
          await _ytListenCtrl!.playVideo();
          if (!mounted) return;
          setState(() => _isListenPlaying = true);
          _broadcastListenSync(
            action: 'play',
            url: _listenUrl,
            title: _listenTitle,
            artist: _listenArtist,
            youtubeId: _listenYoutubeId,
            thumbnailUrl: _listenThumbnailUrl,
            positionMs: _listenPos.inMilliseconds,
          );
        }
      }
      return;
    }

    if (_videoListenCtrl != null) {
      if (_isListenPlaying) {
        await _videoListenCtrl!.pause();
        if (!mounted) return;
        setState(() => _isListenPlaying = false);
        _broadcastListenSync(
          action: 'pause',
          url: _listenUrl,
          title: _listenTitle,
          artist: _listenArtist,
          youtubeId: null,
          thumbnailUrl: _listenThumbnailUrl,
          positionMs: _listenPos.inMilliseconds,
        );
      } else {
        await _videoListenCtrl!.play();
        if (!mounted) return;
        setState(() => _isListenPlaying = true);
        _broadcastListenSync(
          action: 'play',
          url: _listenUrl,
          title: _listenTitle,
          artist: _listenArtist,
          youtubeId: null,
          thumbnailUrl: _listenThumbnailUrl,
          positionMs: _listenPos.inMilliseconds,
        );
      }
      return;
    }

    if (_listenPlayer == null) return;
    if (_isListenPlaying) {
      await _listenPlayer!.pause();
      if (!mounted) return;
      setState(() => _isListenPlaying = false);
      _broadcastListenSync(
        action: 'pause',
        url: _listenUrl,
        title: _listenTitle,
        artist: _listenArtist,
        youtubeId: null,
        thumbnailUrl: _listenThumbnailUrl,
        positionMs: _listenPos.inMilliseconds,
      );
    } else {
      await _listenPlayer!.resume();
      if (!mounted) return;
      setState(() => _isListenPlaying = true);
      _broadcastListenSync(
        action: 'play',
        url: _listenUrl,
        title: _listenTitle,
        artist: _listenArtist,
        youtubeId: null,
        thumbnailUrl: _listenThumbnailUrl,
        positionMs: _listenPos.inMilliseconds,
      );
    }
  }

  Future<void> _seekListenTogether(Duration pos, {bool broadcast = true}) async {
    if (!_isListenActive) return;

    if (_listenYoutubeId != null && _ytListenCtrl != null) {
      await _ytListenCtrl!.seekTo(seconds: pos.inSeconds.toDouble(), allowSeekAhead: true);
      if (!mounted) return;
      setState(() => _listenPos = pos);
      if (broadcast) {
        _broadcastListenSync(
          action: 'seek',
          url: _listenUrl,
          title: _listenTitle,
          artist: _listenArtist,
          youtubeId: _listenYoutubeId,
          thumbnailUrl: _listenThumbnailUrl,
          positionMs: pos.inMilliseconds,
        );
      }
      return;
    }

    if (_videoListenCtrl != null) {
      await _videoListenCtrl!.seekTo(pos);
      if (!mounted) return;
      setState(() => _listenPos = pos);
      if (broadcast) {
        _broadcastListenSync(
          action: 'seek',
          url: _listenUrl,
          title: _listenTitle,
          artist: _listenArtist,
          youtubeId: null,
          thumbnailUrl: _listenThumbnailUrl,
          positionMs: pos.inMilliseconds,
        );
      }
      return;
    }

    if (_listenPlayer == null) return;
    await _listenPlayer!.seek(pos);
    if (!mounted) return;
    setState(() => _listenPos = pos);
    if (broadcast) {
      _broadcastListenSync(
        action: 'seek',
        url: _listenUrl,
        title: _listenTitle,
        artist: _listenArtist,
        youtubeId: null,
        thumbnailUrl: _listenThumbnailUrl,
        positionMs: pos.inMilliseconds,
      );
    }
  }

  Future<void> _previousListenTogether() async {
    if (!_isListenActive) return;
    if (_listenPos.inSeconds > 4) {
      await _seekListenTogether(Duration.zero);
      return;
    }
    final prevTrack = ZevAudioExtractorService.instance.getRandomTrack(excludeYtId: _listenYoutubeId);
    await _startListenTogether(
      title: prevTrack.title,
      artist: prevTrack.artist,
      url: prevTrack.audioUrl,
      youtubeId: prevTrack.youtubeId,
      thumbnailUrl: prevTrack.thumbnailUrl,
      broadcast: true,
    );
  }

  Future<void> _nextListenTogether() async {
    if (!_isListenActive) return;
    final nextTrack = ZevAudioExtractorService.instance.getRandomTrack(excludeYtId: _listenYoutubeId);
    await _startListenTogether(
      title: nextTrack.title,
      artist: nextTrack.artist,
      url: nextTrack.audioUrl,
      youtubeId: nextTrack.youtubeId,
      thumbnailUrl: nextTrack.thumbnailUrl,
      broadcast: true,
    );
  }

  Future<void> _closeListenTogether({bool broadcast = true}) async {
    if (_ytListenCtrl != null) {
      try {
        await _ytListenCtrl!.stopVideo();
      } catch (_) {}
    }
    if (_videoListenCtrl != null) {
      try {
        await _videoListenCtrl!.pause();
        _videoListenCtrl!.dispose();
        _videoListenCtrl = null;
      } catch (_) {}
    }
    if (_listenPlayer != null) {
      try {
        await _listenPlayer!.stop();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _isListenActive = false;
      _isListenPlaying = false;
      _isListenLoading = false;
      _isListenExpanded = false;
      _listenTitle = '';
      _listenArtist = '';
      _listenUrl = '';
      _listenYoutubeId = null;
      _listenThumbnailUrl = null;
      _listenPos = Duration.zero;
      _listenDur = Duration.zero;
    });
    if (broadcast) {
      _broadcastListenSync(
        action: 'stop',
        url: '',
        title: '',
        artist: '',
        youtubeId: null,
        thumbnailUrl: null,
        positionMs: 0,
      );
    }
  }

  void _broadcastListenSync({
    required String action,
    required String url,
    required String title,
    required String artist,
    String? youtubeId,
    String? thumbnailUrl,
    required int positionMs,
  }) {
    final myId = ChatService.instance.currentUserId;
    if (myId == null) return;
    final payload = {
      'sender_id': myId,
      'action': action,
      'url': url,
      'title': title,
      'artist': artist,
      'youtube_id': youtubeId,
      'thumbnail_url': thumbnailUrl,
      'position_ms': positionMs,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    if (_chatChannel != null) {
      unawaited(
        _chatChannel!.sendBroadcastMessage(
          event: 'listen_together_sync',
          payload: payload,
        ),
      );
    }
    if (widget.peerId.isNotEmpty) {
      try {
        unawaited(
          _supabase.channel('inbox:${widget.peerId}').sendBroadcastMessage(
            event: 'listen_together_sync',
            payload: payload,
          ),
        );
      } catch (_) {}
    }
  }

  void _handleListenTogetherSync(Map<String, dynamic> payload) async {
    final senderId = payload['sender_id']?.toString() ?? '';
    final myId = ChatService.instance.currentUserId;
    if (senderId == myId || !mounted) return;

    final action = payload['action']?.toString() ?? '';
    final url = payload['url']?.toString() ?? '';
    final title = payload['title']?.toString() ?? '';
    final artist = payload['artist']?.toString() ?? '';
    final ytId = payload['youtube_id']?.toString();
    final thumb = payload['thumbnail_url']?.toString();
    final posMs = (payload['position_ms'] as num?)?.toInt() ?? 0;

    if (action == 'stop') {
      await _closeListenTogether(broadcast: false);
    } else if (action == 'loading') {
      if (ytId != null && ytId.isNotEmpty) {
        _setupYouTubeController(
          videoId: ytId,
          startPositionMs: posMs,
          autoPlay: false,
          broadcastOnPlay: false,
        );
      }
      setState(() {
        _isListenActive = true;
        _isListenLoading = true;
        _isListenPlaying = false;
        _isListenExpanded = true;
        _listenTitle = title.isNotEmpty ? title : 'Loading shared track...';
        _listenArtist = artist.isNotEmpty ? artist : 'Synchronizing...';
        _listenUrl = url;
        _listenYoutubeId = ytId;
        _listenThumbnailUrl = thumb;
        _listenPos = Duration(milliseconds: posMs);
      });
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted && _isListenLoading) {
          setState(() => _isListenLoading = false);
        }
      });
    } else if (action == 'play') {
      final isNewTrack = !_isListenActive ||
          (ytId != null && ytId.isNotEmpty && (ytId != _listenYoutubeId || _ytListenCtrl == null)) ||
          ((ytId == null || ytId.isEmpty) && (_listenUrl != url || (_listenPlayer == null && _videoListenCtrl == null)));

      if (isNewTrack) {
        await _startListenTogether(
          title: title,
          artist: artist,
          url: url,
          youtubeId: ytId,
          thumbnailUrl: thumb,
          startPositionMs: posMs,
          broadcast: false,
        );
      } else {
        if (ytId != null && ytId.isNotEmpty && _ytListenCtrl != null) {
          if (posMs > 0) {
            await _ytListenCtrl!.seekTo(seconds: posMs / 1000.0, allowSeekAhead: true);
          }
          await _ytListenCtrl!.playVideo();
        } else if (_videoListenCtrl != null) {
          if (posMs > 0) {
            await _videoListenCtrl!.seekTo(Duration(milliseconds: posMs));
          }
          await _videoListenCtrl!.play();
        } else if (_listenPlayer != null) {
          if (posMs > 0) {
            await _listenPlayer!.seek(Duration(milliseconds: posMs));
          }
          await _listenPlayer!.resume();
        }
        if (mounted) setState(() => _isListenPlaying = true);
      }
    } else if (action == 'pause') {
      if (_listenYoutubeId != null && _ytListenCtrl != null) {
        await _ytListenCtrl!.pauseVideo();
      } else if (_videoListenCtrl != null) {
        await _videoListenCtrl!.pause();
      } else if (_listenPlayer != null) {
        await _listenPlayer!.pause();
      }
      if (mounted) setState(() => _isListenPlaying = false);
    } else if (action == 'seek') {
      if (_listenYoutubeId != null && _ytListenCtrl != null) {
        await _ytListenCtrl!.seekTo(seconds: posMs / 1000.0, allowSeekAhead: true);
      } else if (_videoListenCtrl != null) {
        await _videoListenCtrl!.seekTo(Duration(milliseconds: posMs));
      } else if (_listenPlayer != null) {
        await _listenPlayer!.seek(Duration(milliseconds: posMs));
      }
      if (mounted) setState(() => _listenPos = Duration(milliseconds: posMs));
    }
  }

  void _openListenTogetherSelector() {
    HapticFeedback.lightImpact();
    ZevListenTogetherSheet.show(
      context,
      peerUsername: _peerFullName.isNotEmpty ? _peerFullName : _peerUsername,
      onTrackSelected: (track) {
        _startListenTogether(
          title: track.title,
          artist: track.artist,
          url: track.audioUrl,
          youtubeId: track.youtubeId,
          thumbnailUrl: track.thumbnailUrl,
          initialDuration: track.duration,
          broadcast: true,
        );
      },
    );
  }

  void _handleRealtimeMessageEvent(PostgresChangePayload payload) {
    final myId = _supabase.auth.currentUser?.id;
    if (myId == null) return;

    if (payload.eventType == PostgresChangeEvent.insert) {
      final rec = Map<String, dynamic>.from(payload.newRecord);
      final msg = DirectMessageModel.fromMap(rec);
      if (msg.isDeletedForUser(myId)) return;

      final matchesConv =
          _conversationId.isNotEmpty && msg.conversationId == _conversationId;
      final matchesPeer = widget.peerId.isNotEmpty &&
          (msg.senderId == widget.peerId || msg.receiverId == widget.peerId);
      if (!matchesConv && !matchesPeer) return;

      final existingIdx = _messages.indexWhere((m) => m.id == msg.id);
      if (existingIdx == -1) {
        HapticFeedback.lightImpact();
        setState(() {
          _messages.insert(0, msg);
          if (msg.senderId != myId) {
            _peerIsTyping = false;
            _peerIsRecordingAudio = false;
          }
        });
        if (msg.isGift && msg.senderId != myId) {
          final data = msg.giftData;
          if (data != null) {
            final giftId = data['gift_id']?.toString() ?? '';
            final gift = ZevGiftCatalog.findById(giftId);
            if (gift != null) {
              _triggerGiftExplosion(
                gift,
                loveNote: data['love_note']?.toString(),
                senderName: _peerFullName.isNotEmpty ? _peerFullName : '@$_peerUsername',
              );
            }
          }
        }
        ChatCacheService.instance.addMessage(_conversationId, msg);
        _scrollToBottom();
      }
      if (msg.senderId != myId) {
        _markIncomingMessagesAsRead();
      }
    } else if (payload.eventType == PostgresChangeEvent.update) {
      final rec = Map<String, dynamic>.from(payload.newRecord);
      final updated = DirectMessageModel.fromMap(rec);

      if (updated.isDeletedForUser(myId)) {
        if (mounted) {
          setState(() => _messages.removeWhere((m) => m.id == updated.id));
        }
        ChatCacheService.instance.removeMessage(_conversationId, updated.id);
        return;
      }

      final idx = _messages.indexWhere((m) => m.id == updated.id);
      if (idx != -1 && mounted) {
        setState(() => _messages[idx] = updated);
        ChatCacheService.instance.updateMessage(_conversationId, updated);
      }
    } else if (payload.eventType == PostgresChangeEvent.delete) {
      final oldId = payload.oldRecord['id']?.toString() ?? '';
      if (oldId.isNotEmpty && mounted) {
        setState(() => _messages.removeWhere((m) => m.id == oldId));
        ChatCacheService.instance.removeMessage(_conversationId, oldId);
      }
    }
  }

  Future<void> _markIncomingMessagesAsRead() async {
    if (ZevGhostModeService.instance.isGhostModeEnabled) {
      // In Ghost Mode: never mark messages as read or broadcast read receipts
      return;
    }
    final myId = ChatService.instance.currentUserId;
    if (myId == null || _conversationId.isEmpty) return;

    bool changed = false;
    for (int i = 0; i < _messages.length; i++) {
      if (_messages[i].senderId != myId && !_messages[i].isRead) {
        _messages[i] = _messages[i].copyWith(isRead: true, isDelivered: true);
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});

    await ChatService.instance.markConversationRead(
      conversationId: _conversationId,
      peerId: widget.peerId,
    );
    BadgeCounterService.instance.scheduleRefresh();

    // Broadcast instant read receipt so peer screen turns ticks double blue in real time!
    try {
      _chatChannel?.sendBroadcastMessage(
        event: 'read_receipt',
        payload: {
          'reader_id': myId,
          'conversation_id': _conversationId,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _fetchMessages() async {
    if (_conversationId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final list = await ChatService.instance.fetchMessages(
        conversationId: _conversationId,
        limit: 80,
      );
      if (mounted) {
        setState(() {
          _messages = list;
          _hasMoreOlder = list.length >= 80;
          _isLoading = false;
        });
        await _fetchReactions();
        await _loadPinnedMessages();
        await _refreshScheduledCount();
      }
    } catch (e) {
      debugPrint('[ChatConversationScreen] _fetchMessages error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadPinnedMessages() async {
    if (_conversationId.isEmpty) return;
    try {
      final list = await ZevPinnedMessagesService.instance.getPinnedMessages(
        _conversationId,
        currentMessages: _messages,
      );
      if (mounted) {
        setState(() {
          _pinnedMessages = list;
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshScheduledCount() async {
    if (_conversationId.isEmpty) return;
    try {
      final count = await ZevScheduledMessageService.instance
          .getPendingCountForConversation(_conversationId);
      if (mounted) {
        setState(() {
          _scheduledCount = count;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadOlderMessages() async {
    if (_isLoadingMore || !_hasMoreOlder || _messages.isEmpty) return;
    setState(() => _isLoadingMore = true);
    try {
      final oldest = _messages.last.createdAt;
      final older = await ChatService.instance.fetchMessages(
        conversationId: _conversationId,
        limit: 60,
        before: oldest,
      );
      if (mounted) {
        final existingIds = _messages.map((m) => m.id).toSet();
        final fresh = older.where((m) => !existingIds.contains(m.id)).toList();
        setState(() {
          _messages.addAll(fresh);
          _hasMoreOlder = older.length >= 60;
          _isLoadingMore = false;
        });
        await _fetchReactions();
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _fetchPeerStatus() async {
    if (_isGroup || widget.peerId.isEmpty) return;
    final map = await UserPresenceService.instance
        .fetchPresenceMap([widget.peerId]);
    final info = map[widget.peerId];
    if (info != null && mounted) {
      setState(() {
        _isPeerOnline = info.isOnline;
        _peerStatusText = info.isHidden ? '' : info.statusText;
      });
    }
  }

  Future<void> _fetchReactions() async {
    if (_messages.isEmpty) return;
    final ids = _messages.map((m) => m.id).take(80).toList();
    final map = await ChatService.instance.fetchReactionsSummary(ids);
    if (mounted) {
      setState(() => _reactions = map);
    }
  }

  Future<void> _sendTextOrEdit() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;

    if (_editingMessage != null) {
      final target = _editingMessage!;
      _textCtrl.clear();
      setState(() {
        _editingMessage = null;
        _isSending = true;
      });
      _broadcastTyping(false);

      try {
        final updated = await ChatService.instance.editMessage(
          conversationId: _conversationId,
          messageId: target.id,
          newText: text,
        );
        if (mounted) {
          setState(() {
            final idx = _messages.indexWhere((m) => m.id == updated.id);
            if (idx != -1) _messages[idx] = updated;
            _isSending = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isSending = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Edit failed: $e')),
          );
        }
      }
      return;
    }

    await _sendAttachmentOrText(messageText: text);
  }

  Future<void> _sendAttachmentOrText({
    String messageText = '',
    String messageType = 'text',
    String? attachmentType,
    String? attachmentUrl,
    String? fileName,
    int? fileSize,
    String? mimeType,
    String? localFilePath,
  }) async {
    final effectivePeer = _effectivePeerId;
    if (_conversationId.isEmpty && effectivePeer.isNotEmpty) {
      final resolved = await ChatService.instance
          .ensureDirectConversation(effectivePeer);
      if (resolved != null) _conversationId = resolved;
    }
    if (_conversationId.isEmpty) return;

    if (messageType == 'text') {
      _textCtrl.clear();
      _broadcastTyping(false);
    }
    final replyId = _replyingTo?.id;
    setState(() {
      _replyingTo = null;
    });

    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final myId = ChatService.instance.currentUserId ?? '';
    final optimistic = DirectMessageModel(
      id: tempId,
      conversationId: _conversationId,
      senderId: myId,
      receiverId: _isGroup ? '' : effectivePeer,
      messageText: messageText,
      messageType: messageType,
      attachmentType: attachmentType,
      attachmentUrl: attachmentUrl,
      fileName: fileName,
      fileSize: fileSize,
      mimeType: mimeType,
      replyToMessageId: replyId,
      createdAt: DateTime.now().toUtc(),
      localSendState: 'sending',
      localFilePath: localFilePath,
    );

    setState(() => _messages.insert(0, optimistic));
    _scrollToBottom();
    HapticFeedback.lightImpact();

    final result = await ChatService.instance.sendMessage(
      conversationId: _conversationId,
      isGroup: _isGroup,
      peerId: effectivePeer,
      messageText: messageText,
      messageType: messageType,
      attachmentType: attachmentType,
      attachmentUrl: attachmentUrl,
      fileName: fileName,
      fileSize: fileSize,
      mimeType: mimeType,
      replyToMessageId: replyId,
      localFilePath: localFilePath,
      existingTempId: tempId,
      isPeerOnline: _isPeerOnline,
    );

    if (mounted) {
      setState(() {
        _messages.removeWhere((m) => m.id == tempId || m.id == result.id);
        _messages.insert(0, result);
        _isSending = false;
      });
    }
  }

  static String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<File?> _processAndCompressChatFile(
    File file, {
    bool isVideo = false,
    bool isImage = false,
  }) async {
    const int maxBytes = 30 * 1024 * 1024; // 30 MB strict ceiling
    File current = file;
    int size = await current.length();

    if (isImage) {
      try {
        final bytes = await current.readAsBytes();
        final compressed =
            await MediaCompressionService.instance.compressImageBytes(
          bytes,
          originalContentType: 'image/jpeg',
          originalFileName: 'chat.jpg',
          maxDimension: 1920,
          quality: size > maxBytes ? 65 : 82,
        );
        if (compressed.wasCompressed) {
          final tempPath =
              '${Directory.systemTemp.path}/compressed_chat_${DateTime.now().millisecondsSinceEpoch}.jpg';
          current = await File(tempPath).writeAsBytes(compressed.bytes);
          size = await current.length();
        }
      } catch (e) {
        debugPrint('[Chat] Image compression fallback: $e');
      }
    } else if (isVideo) {
      try {
        final compResult = await EasyCompressor().compressVideo(
          current.path,
          config: CompressionConfig(
            quality: size > maxBytes ? 60 : 75,
            maxHeight: 1080,
          ),
        );
        if (compResult.status == CompressionStatus.success &&
            compResult.outputPath.isNotEmpty) {
          final compFile = File(compResult.outputPath);
          if (await compFile.exists()) {
            current = compFile;
            size = await current.length();
          }
        }
      } catch (e) {
        debugPrint('[Chat] Video compression fallback: $e');
      }
    }

    if (size > maxBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'File size (${_formatFileSize(size)}) exceeds the 30MB limit.',
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return null;
    }

    return current;
  }

  Future<void> _retryFailedMessage(DirectMessageModel failedMsg) async {
    HapticFeedback.lightImpact();
    setState(() {
      final idx = _messages.indexWhere((m) => m.id == failedMsg.id);
      if (idx != -1) {
        _messages[idx] = failedMsg.copyWith(localSendState: 'sending');
      }
    });

    final retried = await ChatService.instance.sendMessage(
      conversationId: _conversationId,
      isGroup: _isGroup,
      peerId: _effectivePeerId.isNotEmpty ? _effectivePeerId : failedMsg.receiverId,
      messageText: failedMsg.messageText,
      messageType: failedMsg.messageType,
      attachmentUrl: failedMsg.attachmentUrl,
      attachmentType: failedMsg.attachmentType,
      fileName: failedMsg.fileName,
      fileSize: failedMsg.fileSize,
      mimeType: failedMsg.mimeType,
      replyToMessageId: failedMsg.replyToMessageId,
      forwardedFromId: failedMsg.forwardedFromId,
      localFilePath: failedMsg.localFilePath,
      existingTempId: failedMsg.id,
      isPeerOnline: _isPeerOnline,
    );

    if (mounted) {
      setState(() {
        _messages.removeWhere(
          (m) => m.id == failedMsg.id || m.id == retried.id,
        );
        _messages.insert(0, retried);
      });
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1920,
      );
      if (picked == null) return;
      final file = File(picked.path);
      final processed = await _processAndCompressChatFile(file, isImage: true);
      if (processed == null) return;

      if (!mounted) return;
      final options = await ChatMediaPreviewSheet.show(
        context,
        file: processed,
        isVideo: false,
        recipientName: _isGroup ? _groupTitle : (_peerFullName.isNotEmpty ? _peerFullName : _peerUsername),
      );
      if (options == null) return;

      final size = await processed.length();

      await _sendAttachmentOrText(
        messageText: options.caption,
        messageType: options.isViewOnce ? 'view_once' : 'image',
        attachmentType: options.isViewOnce ? 'view_once' : 'image',
        fileName: options.isViewOnce
            ? 'view_once_${DateTime.now().millisecondsSinceEpoch}.jpg'
            : 'chat_${DateTime.now().millisecondsSinceEpoch}.jpg',
        fileSize: size,
        mimeType: 'image/jpeg',
        localFilePath: processed.path,
      );
    } catch (e) {
      debugPrint('[ChatConversationScreen] Image pick notice: $e');
    }
  }

  Future<void> _pickAndSendGalleryMedia() async {
    try {
      final XFile? picked = await _imagePicker.pickMedia();
      if (picked == null) return;
      final pathLower = picked.path.toLowerCase();
      final isVideo = pathLower.endsWith('.mp4') ||
          pathLower.endsWith('.mov') ||
          pathLower.endsWith('.m4v') ||
          (picked.mimeType != null && picked.mimeType!.startsWith('video/'));
      final file = File(picked.path);
      final processed = await _processAndCompressChatFile(
        file,
        isVideo: isVideo,
        isImage: !isVideo,
      );
      if (processed == null) return;

      if (!mounted) return;
      final options = await ChatMediaPreviewSheet.show(
        context,
        file: processed,
        isVideo: isVideo,
        recipientName: _isGroup ? _groupTitle : (_peerFullName.isNotEmpty ? _peerFullName : _peerUsername),
      );
      if (options == null) return;

      final size = await processed.length();

      if (isVideo) {
        await _sendAttachmentOrText(
          messageText: options.caption,
          messageType: options.isViewOnce ? 'view_once' : 'video',
          attachmentType: options.isViewOnce ? 'view_once' : 'video',
          fileName: options.isViewOnce
              ? 'view_once_${DateTime.now().millisecondsSinceEpoch}.mp4'
              : 'video_${DateTime.now().millisecondsSinceEpoch}.mp4',
          fileSize: size,
          mimeType: 'video/mp4',
          localFilePath: processed.path,
        );
      } else {
        await _sendAttachmentOrText(
          messageText: options.caption,
          messageType: options.isViewOnce ? 'view_once' : 'image',
          attachmentType: options.isViewOnce ? 'view_once' : 'image',
          fileName: options.isViewOnce
              ? 'view_once_${DateTime.now().millisecondsSinceEpoch}.jpg'
              : 'chat_${DateTime.now().millisecondsSinceEpoch}.jpg',
          fileSize: size,
          mimeType: 'image/jpeg',
          localFilePath: processed.path,
        );
      }
    } catch (_) {
      await _pickAndSendImage(ImageSource.gallery);
    }
  }

  Future<void> _pickAndSendFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'pdf',
          'txt',
          'csv',
          'json',
          'zip',
          'doc',
          'docx',
          'xls',
          'xlsx',
          'ppt',
          'pptx',
        ],
        withData: false,
      );
      final picked = result?.files.firstOrNull;
      final path = picked?.path;
      if (picked == null || path == null || path.isEmpty) return;

      final file = File(path);
      final processed = await _processAndCompressChatFile(file);
      if (processed == null) return;
      final size = await processed.length();

      await _sendAttachmentOrText(
        messageType: 'file',
        attachmentType: 'file',
        fileName: picked.name,
        fileSize: size,
        mimeType: CloudflareStorageService.inferMimeType(processed.path),
        localFilePath: processed.path,
      );
    } catch (e) {
      debugPrint('[ChatConversationScreen] File pick notice: $e');
    }
  }

  Future<void> _recordVideoNote() async {
    HapticFeedback.mediumImpact();
    try {
      await CircularVideoNoteRecorder.show(
        context,
        onVideoRecorded: (videoPath) async {
          if (kIsWeb) {
            Uint8List bytes = Uint8List(0);
            try {
              bytes = await XFile(videoPath).readAsBytes();
            } catch (_) {
              final res = await http.get(Uri.parse(videoPath));
              bytes = res.bodyBytes;
            }
            if (bytes.isEmpty) return;

            final fileName = 'videonote_${DateTime.now().millisecondsSinceEpoch}.mp4';
            final uploadedUrl = await CloudflareStorageService.instance.upload(
              bucket: 'direct_messages',
              path: 'zev/chat/video/$fileName',
              bytes: bytes,
              contentType: 'video/mp4',
            );

            await _sendAttachmentOrText(
              messageType: 'video_note',
              attachmentType: 'video_note',
              attachmentUrl: uploadedUrl,
              fileName: fileName,
              fileSize: bytes.length,
              mimeType: 'video/mp4',
              localFilePath: videoPath,
            );
            return;
          }

          final file = File(videoPath);
          final processed = await _processAndCompressChatFile(file, isVideo: true);
          if (processed == null) return;
          final size = await processed.length();
          await _sendAttachmentOrText(
            messageType: 'video_note',
            attachmentType: 'video_note',
            fileName: 'videonote_${DateTime.now().millisecondsSinceEpoch}.mp4',
            fileSize: size,
            mimeType: 'video/mp4',
            localFilePath: processed.path,
          );
        },
      );
    } catch (e) {
      debugPrint('[ChatConversationScreen] Video note record error: $e');
    }
  }

  // ignore: unused_element
  Future<void> _pickAndSendViewOnce() async {
    HapticFeedback.lightImpact();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      isScrollControlled: true,
      builder: (ctx) {
        int activeDuration = 0; // 0 = 1x view, 5 = 5s, 10 = 10s, 30 = 30s
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isVideoAllowed = activeDuration == 0;
            return SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFEC4899),
                            Color(0xFFF43F5E),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFF43F5E).withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.timer_outlined,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Disappearing View-Once',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Media self-destructs after viewing. Sender is locked, screenshots watermarked.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        _buildDurationChip(
                          label: '1x View',
                          subtitle: 'Single view',
                          icon: Icons.looks_one_rounded,
                          isSelected: activeDuration == 0,
                          isDark: isDark,
                          onTap: () => setSheetState(() => activeDuration = 0),
                        ),
                        const SizedBox(width: 8),
                        _buildDurationChip(
                          label: '5s Timer',
                          subtitle: '5 seconds',
                          icon: Icons.timer_outlined,
                          isSelected: activeDuration == 5,
                          isDark: isDark,
                          onTap: () => setSheetState(() => activeDuration = 5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildDurationChip(
                          label: '10s Timer',
                          subtitle: '10 seconds',
                          icon: Icons.timer_outlined,
                          isSelected: activeDuration == 10,
                          isDark: isDark,
                          onTap: () => setSheetState(() => activeDuration = 10),
                        ),
                        const SizedBox(width: 8),
                        _buildDurationChip(
                          label: '30s Timer',
                          subtitle: '30 seconds',
                          icon: Icons.timer_outlined,
                          isSelected: activeDuration == 30,
                          isDark: isDark,
                          onTap: () => setSheetState(() => activeDuration = 30),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.pop(ctx, {
                              'duration': activeDuration,
                              'type': 'photo',
                              'source': ImageSource.gallery,
                            }),
                            icon: const Icon(Icons.photo_library_rounded,
                                size: 20),
                            label: const Text('Photo'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Opacity(
                            opacity: isVideoAllowed ? 1.0 : 0.35,
                            child: OutlinedButton.icon(
                              onPressed: isVideoAllowed
                                  ? () => Navigator.pop(ctx, {
                                        'duration': activeDuration,
                                        'type': 'video',
                                        'source': ImageSource.gallery,
                                      })
                                  : () {
                                      HapticFeedback.selectionClick();
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Row(
                                            children: const [
                                              Icon(Icons.info_outline_rounded,
                                                  color: Color(0xFF38BDF8),
                                                  size: 18),
                                              SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  'Videos are only supported in 1x View mode.',
                                                  style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w600),
                                                ),
                                              ),
                                            ],
                                          ),
                                          backgroundColor:
                                              const Color(0xFF0F172A),
                                          behavior: SnackBarBehavior.floating,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                    },
                              icon: Icon(
                                isVideoAllowed
                                    ? Icons.video_library_rounded
                                    : Icons.videocam_off_rounded,
                                size: 20,
                              ),
                              label: const Text('Video'),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => Navigator.pop(ctx, {
                              'duration': activeDuration,
                              'type': 'camera',
                              'source': ImageSource.camera,
                            }),
                            icon: const Icon(Icons.camera_alt_rounded,
                                size: 20, color: Colors.white),
                            label: const Text('Camera',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF43F5E),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (activeDuration > 0) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.info_outline_rounded,
                              size: 13,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B)),
                          const SizedBox(width: 5),
                          Text(
                            'Timer modes (5s, 10s, 30s) are photo-only.',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (result == null) return;
    final type = result['type'] as String;
    final duration = type == 'video' ? 0 : (result['duration'] as int);
    final source = result['source'] as ImageSource;

    try {
      XFile? picked;
      bool isVideo = false;
      if (type == 'video') {
        picked = await _imagePicker.pickVideo(source: source);
        isVideo = true;
      } else {
        picked = await _imagePicker.pickImage(source: source, imageQuality: 82);
      }
      if (picked == null) return;

      final file = File(picked.path);
      final processed = await _processAndCompressChatFile(
        file,
        isImage: !isVideo,
        isVideo: isVideo,
      );
      if (processed == null) return;
      final size = await processed.length();

      final durTag = duration > 0 ? '${duration}s' : '1x';
      final ext = isVideo ? 'mp4' : 'jpg';
      final fileName =
          'view_once_${durTag}_${DateTime.now().millisecondsSinceEpoch}.$ext';

      await _sendAttachmentOrText(
        messageType: isVideo ? 'video' : 'image',
        attachmentType: 'view_once',
        fileName: fileName,
        fileSize: size,
        mimeType: isVideo ? 'video/mp4' : 'image/jpeg',
        localFilePath: processed.path,
      );
    } catch (e) {
      debugPrint('[ChatConversationScreen] View once error: $e');
    }
  }

  Widget _buildDurationChip({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                    ? const Color(0xFFF43F5E).withValues(alpha: 0.18)
                    : const Color(0xFFFFF1F2))
                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFF43F5E)
                  : (isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0)),
              width: isSelected ? 1.8 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected
                    ? const Color(0xFFF43F5E)
                    : (isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w600,
                        color: isSelected
                            ? (isDark ? Colors.white : const Color(0xFFBE123C))
                            : (isDark
                                ? const Color(0xFFE2E8F0)
                                : const Color(0xFF1E293B)),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark
                            ? const Color(0xFF64748B)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startVoiceRecording() async {
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Microphone permission is required to record voice messages.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      await _cancelVoiceRecording();

      if (kIsWeb) {
        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.opus,
            bitRate: 128000,
            sampleRate: 44100,
          ),
          path: '',
        );
        _currentVoicePartPath = '';
      } else {
        final tempDir = await getTemporaryDirectory();
        final filePath =
            '${tempDir.path}/zev_voice_part_${DateTime.now().millisecondsSinceEpoch}.m4a';

        HapticFeedback.heavyImpact();
        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
            bitRate: 128000,
            sampleRate: 44100,
          ),
          path: filePath,
        );

        _currentVoicePartPath = filePath;
      }

      setState(() {
        _isRecording = true;
        _isRecordingPaused = false;
        _isVoiceViewOnce = false;
        _recordedVoiceParts.clear();
        _recordedVoiceFilePath = null;
        _recordingDuration = Duration.zero;
        _previewPlaybackPosition = Duration.zero;
      });

      _broadcastPeerAction('recording_audio');

      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() => _recordingDuration += const Duration(seconds: 1));
        }
      });
    } catch (e) {
      debugPrint('[ChatConversationScreen] Voice start error: $e');
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordingTimer?.cancel();
    HapticFeedback.mediumImpact();
    await _cleanupVoicePreviewPlayer();

    try {
      if (await _audioRecorder.isRecording() || await _audioRecorder.isPaused()) {
        final path = await _audioRecorder.stop();
        if (!kIsWeb && path != null) {
          final f = File(path);
          if (await f.exists()) await f.delete();
        }
      }
      if (!kIsWeb) {
        if (_currentVoicePartPath != null) {
          final f = File(_currentVoicePartPath!);
          if (await f.exists()) await f.delete();
        }
        for (final p in _recordedVoiceParts) {
          final f = File(p);
          if (await f.exists()) await f.delete();
        }
        if (_recordedVoiceFilePath != null) {
          final f = File(_recordedVoiceFilePath!);
          if (await f.exists()) await f.delete();
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isRecording = false;
        _isRecordingPaused = false;
        _isVoiceViewOnce = false;
        _recordedVoiceParts.clear();
        _currentVoicePartPath = null;
        _recordedVoiceFilePath = null;
        _recordingDuration = Duration.zero;
        _previewPlaybackPosition = Duration.zero;
      });
      _broadcastPeerAction('idle');
    }
  }

  Future<void> _pauseVoiceRecording() async {
    if (!_isRecording || _isRecordingPaused) return;
    _recordingTimer?.cancel();
    HapticFeedback.mediumImpact();

    try {
      if (kIsWeb) {
        final path = await _audioRecorder.stop();
        if (path != null && path.isNotEmpty) {
          _recordedVoiceParts.add(path);
          _recordedVoiceFilePath = path;
          await _initVoicePreviewPlayer(path);
        }
      } else {
        // Native pause keeps the recorder thread alive and ready to resume immediately
        await _audioRecorder.pause();
        _recordedVoiceFilePath = _currentVoicePartPath;
      }

      if (mounted) {
        setState(() {
          _isRecordingPaused = true;
          _isPlayingVoicePreview = false;
          _previewPlaybackPosition = Duration.zero;
        });
      }
      _broadcastPeerAction('idle');
    } catch (e) {
      debugPrint('[ChatConversationScreen] Voice pause error: $e');
    }
  }

  Future<void> _resumeVoiceRecording() async {
    if (!_isRecording || !_isRecordingPaused) return;
    HapticFeedback.mediumImpact();
    await _cleanupVoicePreviewPlayer();

    try {
      if (kIsWeb) {
        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.opus,
            bitRate: 128000,
            sampleRate: 44100,
          ),
          path: '',
        );
        _currentVoicePartPath = '';
      } else {
        final isPaused = await _audioRecorder.isPaused();
        if (isPaused) {
          await _audioRecorder.resume();
        } else {
          // If recorder was stopped for preview playback, allow 150ms before restarting
          await Future.delayed(const Duration(milliseconds: 150));
          final tempDir = await getTemporaryDirectory();
          final filePath =
              '${tempDir.path}/zev_voice_part_${DateTime.now().millisecondsSinceEpoch}.m4a';

          await _audioRecorder.start(
            const RecordConfig(
              encoder: AudioEncoder.aacLc,
              bitRate: 128000,
              sampleRate: 44100,
            ),
            path: filePath,
          );

          _currentVoicePartPath = filePath;
        }
      }

      if (mounted) {
        setState(() {
          _isRecordingPaused = false;
          _isPlayingVoicePreview = false;
          _previewPlaybackPosition = Duration.zero;
        });
      }

      _broadcastPeerAction('recording_audio');

      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() => _recordingDuration += const Duration(seconds: 1));
        }
      });
    } catch (e) {
      debugPrint('[ChatConversationScreen] Voice resume error: $e');
    }
  }

  Future<String> _mergeVoiceParts(List<String> parts) async {
    if (kIsWeb) {
      return parts.isNotEmpty ? parts.last : '';
    }
    final validParts = parts.where((p) => File(p).existsSync()).toList();
    if (validParts.isEmpty) return '';
    if (validParts.length == 1) return validParts.first;

    try {
      final tempDir = await getTemporaryDirectory();
      final outputPath =
          '${tempDir.path}/zev_voice_merged_${DateTime.now().millisecondsSinceEpoch}.m4a';

      final inputArgs = validParts.map((p) => '-i "$p"').join(' ');
      final filterInputs =
          List.generate(validParts.length, (i) => '[$i:a]').join('');
      final filter =
          '$filterInputs concat=n=${validParts.length}:v=0:a=1 [outa]';
      final cmd =
          '-y $inputArgs -filter_complex "$filter" -map "[outa]" -c:a aac -b:a 128k "$outputPath"';

      final session = await FFmpegKit.execute(cmd);
      final returnCode = await session.getReturnCode();
      if (ReturnCode.isSuccess(returnCode) && File(outputPath).existsSync()) {
        return outputPath;
      }
    } catch (e) {
      debugPrint('[ChatConversationScreen] Voice parts merge error: $e');
    }

    return validParts.first;
  }

  Future<void> _initVoicePreviewPlayer(String path) async {
    await _cleanupVoicePreviewPlayer();
    _voicePreviewPlayer = AudioPlayer();
    _previewPosSub = _voicePreviewPlayer!.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _previewPlaybackPosition = pos);
    });
    _previewStateSub = _voicePreviewPlayer!.onPlayerStateChanged.listen((st) {
      if (mounted) {
        setState(() {
          _isPlayingVoicePreview = st == PlayerState.playing;
          if (st == PlayerState.completed) {
            _isPlayingVoicePreview = false;
            _previewPlaybackPosition = Duration.zero;
          }
        });
      }
    });
  }

  Future<void> _cleanupVoicePreviewPlayer() async {
    _previewPosSub?.cancel();
    _previewPosSub = null;
    _previewStateSub?.cancel();
    _previewStateSub = null;
    if (_voicePreviewPlayer != null) {
      try {
        await _voicePreviewPlayer!.stop();
        await _voicePreviewPlayer!.dispose();
      } catch (_) {}
      _voicePreviewPlayer = null;
    }
    _isPlayingVoicePreview = false;
  }

  Future<void> _togglePreviewPlayPause() async {
    HapticFeedback.selectionClick();

    if (_isPlayingVoicePreview) {
      await _voicePreviewPlayer?.pause();
      return;
    }

    if (kIsWeb) {
      final webPath = _recordedVoiceFilePath ?? _recordedVoiceParts.lastOrNull;
      if (webPath == null || webPath.isEmpty) return;
      if (_voicePreviewPlayer == null) {
        await _initVoicePreviewPlayer(webPath);
      }
      if (_previewPlaybackPosition >= _recordingDuration &&
          _recordingDuration > Duration.zero) {
        await _voicePreviewPlayer!.seek(Duration.zero);
      }
      await _voicePreviewPlayer!.play(UrlSource(webPath));
      return;
    }

    // Native: if recorder was still natively paused, stop it now so moov atom is written for playback
    if (await _audioRecorder.isPaused()) {
      final path = await _audioRecorder.stop();
      if (path != null && File(path).existsSync()) {
        _recordedVoiceParts.add(path);
      } else if (_currentVoicePartPath != null &&
          File(_currentVoicePartPath!).existsSync()) {
        _recordedVoiceParts.add(_currentVoicePartPath!);
      }
      _currentVoicePartPath = null;
      _recordedVoiceFilePath = await _mergeVoiceParts(_recordedVoiceParts);
    }

    if (_recordedVoiceFilePath == null ||
        !File(_recordedVoiceFilePath!).existsSync()) {
      _recordedVoiceFilePath = await _mergeVoiceParts(_recordedVoiceParts);
    }

    if (_recordedVoiceFilePath == null ||
        !File(_recordedVoiceFilePath!).existsSync()) {
      return;
    }

    if (_voicePreviewPlayer == null) {
      await _initVoicePreviewPlayer(_recordedVoiceFilePath!);
    }

    if (_previewPlaybackPosition >= _recordingDuration &&
        _recordingDuration > Duration.zero) {
      await _voicePreviewPlayer!.seek(Duration.zero);
    }

    await _voicePreviewPlayer!.play(DeviceFileSource(_recordedVoiceFilePath!));
  }

  Future<void> _seekVoicePreview(double progress) async {
    if (_recordedVoiceParts.isEmpty && _recordedVoiceFilePath == null) return;
    if (_recordingDuration <= Duration.zero) return;

    if (kIsWeb) {
      final webPath = _recordedVoiceFilePath ?? _recordedVoiceParts.lastOrNull;
      if (webPath == null || webPath.isEmpty) return;
      if (_voicePreviewPlayer == null) {
        await _initVoicePreviewPlayer(webPath);
      }
      final totalMs = _recordingDuration.inMilliseconds;
      final targetMs = (progress * totalMs).round();
      final newPos = Duration(milliseconds: targetMs);
      setState(() => _previewPlaybackPosition = newPos);
      await _voicePreviewPlayer?.seek(newPos);
      return;
    }

    if (_recordedVoiceFilePath == null ||
        !File(_recordedVoiceFilePath!).existsSync()) {
      _recordedVoiceFilePath = await _mergeVoiceParts(_recordedVoiceParts);
    }

    if (_voicePreviewPlayer == null && _recordedVoiceFilePath != null) {
      await _initVoicePreviewPlayer(_recordedVoiceFilePath!);
    }

    final totalMs = _recordingDuration.inMilliseconds;
    final targetMs = (progress * totalMs).round();
    final newPos = Duration(milliseconds: targetMs);
    setState(() => _previewPlaybackPosition = newPos);
    await _voicePreviewPlayer?.seek(newPos);
  }

  Future<void> _stopAndSendVoiceRecording() async {
    _recordingTimer?.cancel();
    HapticFeedback.mediumImpact();
    await _cleanupVoicePreviewPlayer();

    try {
      if (await _audioRecorder.isRecording() || await _audioRecorder.isPaused()) {
        final path = await _audioRecorder.stop();
        if (kIsWeb) {
          if (path != null && path.isNotEmpty) {
            _recordedVoiceParts.add(path);
          }
        } else {
          if (path != null && File(path).existsSync()) {
            _recordedVoiceParts.add(path);
          } else if (_currentVoicePartPath != null &&
              File(_currentVoicePartPath!).existsSync()) {
            _recordedVoiceParts.add(_currentVoicePartPath!);
          }
        }
      }
      _currentVoicePartPath = null;

      final recordedSeconds = _recordingDuration.inSeconds;
      final isViewOnce = _isVoiceViewOnce;

      final finalParts = List<String>.from(_recordedVoiceParts);
      final finalFilePath = _recordedVoiceFilePath;

      setState(() {
        _isRecording = false;
        _isRecordingPaused = false;
        _isVoiceViewOnce = false;
        _recordedVoiceParts.clear();
        _currentVoicePartPath = null;
        _recordedVoiceFilePath = null;
        _recordingDuration = Duration.zero;
        _previewPlaybackPosition = Duration.zero;
      });
      _broadcastPeerAction('idle');

      if ((finalParts.isEmpty && finalFilePath == null) || recordedSeconds < 1) {
        if (!kIsWeb) {
          for (final p in finalParts) {
            final f = File(p);
            if (await f.exists()) await f.delete();
          }
          if (finalFilePath != null) {
            final f = File(finalFilePath);
            if (await f.exists()) await f.delete();
          }
        }
        return;
      }

      if (kIsWeb) {
        final blobUrl = finalParts.last;
        Uint8List audioBytes = Uint8List(0);
        try {
          audioBytes = await XFile(blobUrl).readAsBytes();
        } catch (_) {
          final res = await http.get(Uri.parse(blobUrl));
          audioBytes = res.bodyBytes;
        }

        if (audioBytes.isEmpty) return;

        final fileName = isViewOnce
            ? 'voice_once_${DateTime.now().millisecondsSinceEpoch}.webm'
            : 'voice_${DateTime.now().millisecondsSinceEpoch}.webm';

        final uploadedUrl = await CloudflareStorageService.instance.upload(
          bucket: 'direct_messages',
          path: 'zev/chat/voice/$fileName',
          bytes: audioBytes,
          contentType: 'audio/webm',
        );

        final durationText =
            '${recordedSeconds ~/ 60}:${(recordedSeconds % 60).toString().padLeft(2, '0')}';

        await _sendAttachmentOrText(
          messageText: durationText,
          messageType: isViewOnce ? 'view_once' : 'audio',
          attachmentType: isViewOnce ? 'view_once' : 'audio',
          attachmentUrl: uploadedUrl,
          fileName: fileName,
          fileSize: audioBytes.length,
          mimeType: 'audio/webm',
          localFilePath: blobUrl,
        );
        return;
      }

      String? pathToSend = finalFilePath;
      if (pathToSend == null || !File(pathToSend).existsSync()) {
        pathToSend = await _mergeVoiceParts(finalParts);
      }

      if (pathToSend.isEmpty || !File(pathToSend).existsSync()) {
        return;
      }

      final file = File(pathToSend);
      final size = await file.length();
      final durationText =
          '${recordedSeconds ~/ 60}:${(recordedSeconds % 60).toString().padLeft(2, '0')}';

      await _sendAttachmentOrText(
        messageText: durationText,
        messageType: isViewOnce ? 'view_once' : 'audio',
        attachmentType: isViewOnce ? 'view_once' : 'audio',
        fileName: isViewOnce
            ? 'voice_once_${DateTime.now().millisecondsSinceEpoch}.m4a'
            : 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
        fileSize: size,
        mimeType: 'audio/m4a',
        localFilePath: pathToSend,
      );

      // Clean up part files
      for (final p in finalParts) {
        if (p != pathToSend) {
          final f = File(p);
          if (await f.exists()) await f.delete();
        }
      }
    } catch (e) {
      debugPrint('[ChatConversationScreen] Voice send error: $e');
    }
  }

  Future<void> _toggleReaction(
    DirectMessageModel msg,
    String emoji,
  ) async {
    if (msg.isDeletedForEveryone || msg.id.startsWith('temp_')) return;
    HapticFeedback.lightImpact();

    final currentList = List<MessageReactionSummary>.from(
      _reactions[msg.id] ?? const [],
    );
    final idx = currentList.indexWhere((r) => r.emoji == emoji);
    final currentlyReacted = idx != -1 && currentList[idx].reactedByMe;

    setState(() {
      if (currentlyReacted) {
        final existing = currentList[idx];
        if (existing.count <= 1) {
          currentList.removeAt(idx);
        } else {
          currentList[idx] = MessageReactionSummary(
            emoji: emoji,
            count: existing.count - 1,
            reactedByMe: false,
          );
        }
      } else {
        // Trigger screen explosion particle fireworks for added reaction
        _explosionKey.currentState?.triggerExplosion(emoji);

        if (idx != -1) {
          currentList[idx] = MessageReactionSummary(
            emoji: emoji,
            count: currentList[idx].count + 1,
            reactedByMe: true,
          );
        } else {
          currentList.add(
            MessageReactionSummary(
              emoji: emoji,
              count: 1,
              reactedByMe: true,
            ),
          );
        }
      }
      _reactions[msg.id] = currentList;
    });

    try {
      await ChatService.instance.toggleReaction(
        messageId: msg.id,
        emoji: emoji,
        currentlyReacted: currentlyReacted,
      );
    } catch (_) {
      await _fetchReactions();
    }
  }

  void _showAttachmentMenu() {
    ZevClearmorphicMediaPicker.show(
      context,
      onActionSelected: (action) {
        switch (action) {
          case ZevMediaAction.gallery:
            _pickAndSendGalleryMedia();
            break;
          case ZevMediaAction.camera:
            _openCameraScreen();
            break;
          case ZevMediaAction.location:
            _promptAndSendLocation();
            break;
          case ZevMediaAction.contact:
            _promptAndSendContact();
            break;
          case ZevMediaAction.document:
            _pickAndSendFile();
            break;
          case ZevMediaAction.audio:
            _pickAndSendAudioFile();
            break;
          case ZevMediaAction.poll:
            _showCreatePollSheet();
            break;
          case ZevMediaAction.event:
            _showCreateEventSheet();
            break;
          case ZevMediaAction.gift:
            _showGiftPickerSheet();
            break;
          case ZevMediaAction.coins:
            ZevCoinsScreen.open(context, initialTab: 0);
            break;
        }
      },
    );
  }

  void _openCameraScreen() {
    HapticFeedback.lightImpact();
    ZevCameraScreen.open(
      context,
      recipientName: widget.peerFullName.isNotEmpty
          ? widget.peerFullName
          : widget.peerUsername,
      onSelectVideoNote: _recordVideoNote,
      onMediaCaptured: (xFile, isVideo, caption, isViewOnce) async {
        if (kIsWeb) {
          final bytes = await xFile.readAsBytes();
          final fileName = xFile.name.isNotEmpty
              ? xFile.name
              : (isVideo
                  ? 'video_${DateTime.now().millisecondsSinceEpoch}.mp4'
                  : 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
          final mime = isVideo ? 'video/mp4' : 'image/jpeg';
          final uploadedUrl = await CloudflareStorageService.instance.upload(
            bucket: 'direct_messages',
            path: 'zev/chat/${isVideo ? "video" : "images"}/$fileName',
            bytes: bytes,
            contentType: mime,
          );

          await _sendAttachmentOrText(
            messageType: isViewOnce ? 'view_once' : (isVideo ? 'video' : 'image'),
            attachmentType: isViewOnce ? 'view_once' : (isVideo ? 'video' : 'image'),
            attachmentUrl: uploadedUrl,
            fileName: fileName,
            fileSize: bytes.length,
            mimeType: mime,
            messageText: caption,
          );
          return;
        }

        final file = File(xFile.path);
        final processed = await _processAndCompressChatFile(file, isVideo: isVideo);
        if (processed == null) return;
        final size = await processed.length();

        await _sendAttachmentOrText(
          messageType: isViewOnce ? 'view_once' : (isVideo ? 'video' : 'image'),
          attachmentType: isViewOnce ? 'view_once' : (isVideo ? 'video' : 'image'),
          fileName: xFile.name,
          fileSize: size,
          mimeType: CloudflareStorageService.inferMimeType(processed.path),
          localFilePath: processed.path,
          messageText: caption,
        );
      },
    );
  }

  Future<void> _pickAndSendAudioFile() async {
    HapticFeedback.lightImpact();
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: kIsWeb,
      );
      final picked = result?.files.firstOrNull;
      if (picked == null) return;

      if (kIsWeb) {
        final bytes = picked.bytes;
        if (bytes == null || bytes.isEmpty) return;
        final fileName = picked.name;
        final mimeType = picked.extension != null
            ? 'audio/${picked.extension}'
            : 'audio/mpeg';

        final uploadedUrl = await CloudflareStorageService.instance.upload(
          bucket: 'direct_messages',
          path: 'zev/chat/audio/${DateTime.now().millisecondsSinceEpoch}_$fileName',
          bytes: bytes,
          contentType: mimeType,
        );

        await _sendAttachmentOrText(
          messageType: 'audio',
          attachmentType: 'audio',
          attachmentUrl: uploadedUrl,
          fileName: fileName,
          fileSize: bytes.length,
          mimeType: mimeType,
        );
        return;
      }

      final path = picked.path;
      if (path == null || path.isEmpty) return;

      final file = File(path);
      final processed = await _processAndCompressChatFile(file);
      if (processed == null) return;
      final size = await processed.length();

      await _sendAttachmentOrText(
        messageType: 'audio',
        attachmentType: 'audio',
        fileName: picked.name,
        fileSize: size,
        mimeType: CloudflareStorageService.inferMimeType(processed.path),
        localFilePath: processed.path,
      );
    } catch (e) {
      debugPrint('[ChatConversationScreen] Audio pick error: $e');
    }
  }

  void _showCreateEventSheet() {
    CreateEventSheet.show(
      context,
      onEventCreated: (eventData) => _sendEvent(eventData),
    );
  }

  Future<void> _sendEvent(Map<String, dynamic> eventData) async {
    final title = eventData['title']?.toString() ?? 'Event';
    final dtStr = eventData['date_time']?.toString() ?? '';
    final locStr = eventData['location']?.toString() ?? '';
    final eventJson = jsonEncode(eventData);

    String summary = '📅 $title';
    if (dtStr.isNotEmpty) {
      try {
        final dt = DateTime.parse(dtStr);
        final dateFormatted = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
        summary += ' • $dateFormatted';
      } catch (_) {}
    }
    if (locStr.isNotEmpty) {
      summary += '\n📍 $locStr';
    }

    await _sendAttachmentOrText(
      messageType: 'event',
      attachmentType: 'event',
      attachmentUrl: eventJson,
      fileName: title,
      messageText: summary,
    );
  }

  Future<void> _promptAndSendLocation() async {
    HapticFeedback.lightImpact();
    final loc = await ZevLocationPickerScreen.pickLocation(context);
    if (loc == null || !mounted) return;

    final title = loc['title'] as String? ?? 'Location';
    final address = loc['address'] as String? ?? '';
    final url = loc['url'] as String? ?? '';
    final isLive = loc['isLive'] as bool? ?? false;

    _sendAttachmentOrText(
      messageType: 'location',
      attachmentType: 'location',
      attachmentUrl: url,
      fileName: title,
      messageText: isLive
          ? 'Live Location: $title'
          : (address.isNotEmpty ? '$title ($address)' : title),
    );
  }

  Future<void> _promptAndSendContact() async {
    HapticFeedback.lightImpact();
    final contact = await ZevContactPickerScreen.pickContact(context);
    if (contact == null || !mounted) return;

    final name = contact['name']?.trim() ?? 'Contact';
    final phone = contact['phone']?.trim() ?? '';
    if (phone.isEmpty) return;

    _sendAttachmentOrText(
      messageType: 'contact',
      attachmentType: 'contact',
      attachmentUrl: phone,
      fileName: name.isNotEmpty ? name : 'Contact',
      messageText: '$name: $phone',
    );
  }

  Future<void> _saveMessageMediaToDevice(DirectMessageModel msg) async {
    HapticFeedback.lightImpact();
    final url = msg.attachmentUrl ?? '';
    final localPath = msg.localFilePath ?? '';
    final type = msg.effectiveType;

    if (url.isEmpty && localPath.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No file found to save'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text('Saving to device...'),
          ],
        ),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );

    try {
      if (type == 'image') {
        if (localPath.isNotEmpty && File(localPath).existsSync()) {
          await Gal.putImage(localPath);
        } else {
          final tempDir = await getTemporaryDirectory();
          final ext = url.contains('.') ? '.${url.split('.').last.split('?').first}' : '.jpg';
          final filePath = '${tempDir.path}/zev_img_${DateTime.now().millisecondsSinceEpoch}$ext';
          await Dio().download(url, filePath);
          await Gal.putImage(filePath);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Photo saved to gallery successfully ✅'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else if (type == 'video' || type == 'video_note') {
        if (localPath.isNotEmpty && File(localPath).existsSync()) {
          await Gal.putVideo(localPath);
        } else {
          final tempDir = await getTemporaryDirectory();
          final ext = url.contains('.') ? '.${url.split('.').last.split('?').first}' : '.mp4';
          final filePath = '${tempDir.path}/zev_vid_${DateTime.now().millisecondsSinceEpoch}$ext';
          await Dio().download(url, filePath);
          await Gal.putVideo(filePath);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Video saved to gallery successfully ✅'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        final appDir = await getApplicationDocumentsDirectory();
        final rawName = msg.fileName ??
            (type == 'audio'
                ? 'voice_note_${DateTime.now().millisecondsSinceEpoch}.m4a'
                : 'document_${DateTime.now().millisecondsSinceEpoch}');
        final safeName = rawName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        final targetPath = '${appDir.path}/$safeName';

        if (localPath.isNotEmpty && File(localPath).existsSync()) {
          await File(localPath).copy(targetPath);
        } else {
          await Dio().download(url, targetPath);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('File saved to device: $safeName ✅'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving file: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: ZevColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _downloadAndSaveImageToGallery(String imageUrl, [BuildContext? targetContext]) async {
    final ctx = targetContext ?? context;
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(ctx).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text('Saving to gallery...'),
          ],
        ),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );

    try {
      final tempDir = await getTemporaryDirectory();
      final ext = imageUrl.contains('.') ? '.${imageUrl.split('.').last.split('?').first}' : '.jpg';
      final filePath = '${tempDir.path}/zev_img_${DateTime.now().millisecondsSinceEpoch}$ext';
      await Dio().download(imageUrl, filePath);
      await Gal.putImage(filePath);
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(
            content: Text('Photo saved to gallery ✅'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text('Error saving photo: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: ZevColors.errorRed,
          ),
        );
      }
    }
  }

  List<String> _extractPhoneNumbers(String text) {
    if (text.isEmpty) return const [];
    final reg = RegExp(r'(\+?[0-9]{1,4}[\s-]?)?(\(?[0-9]{2,4}\)?[\s-]?)?[0-9]{3,4}[\s-]?[0-9]{3,4}');
    final matches = reg.allMatches(text);
    final results = <String>[];
    for (final m in matches) {
      final str = m.group(0)?.trim() ?? '';
      final digits = str.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 7 && digits.length <= 15) {
        if (!results.contains(str)) {
          results.add(str);
        }
      }
    }
    return results;
  }

  Widget _buildLocationBubbleCard(DirectMessageModel msg, bool isMine, bool isDark) {
    final title = msg.fileName ?? 'Location';
    final mapUrl = msg.attachmentUrl ?? '';

    return Container(
      width: kIsWeb ? 320.0 : 260.0,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.white.withValues(alpha: 0.16)
            : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMine
              ? Colors.white.withValues(alpha: 0.25)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFFEF4444),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: isMine
                            ? Colors.white
                            : (isDark ? Colors.white : ZevColors.deepNavy),
                      ),
                    ),
                    Text(
                      'Google Maps Location',
                      style: TextStyle(
                        fontSize: 11,
                        color: isMine
                            ? Colors.white70
                            : (isDark ? Colors.white54 : ZevColors.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (mapUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 34,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.map_rounded, size: 15),
                label: const Text(
                  'View on Map',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                onPressed: () async {
                  HapticFeedback.lightImpact();
                  try {
                    final uri = Uri.parse(mapUrl);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  } catch (_) {}
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContactBubbleCard(DirectMessageModel msg, bool isMine, bool isDark) {
    final contactName = msg.fileName ?? 'ZEV Contact';
    final phone = msg.attachmentUrl ?? msg.messageText;

    return Container(
      width: kIsWeb ? 320.0 : 270.0,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.white.withValues(alpha: 0.16)
            : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMine
              ? Colors.white.withValues(alpha: 0.25)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.2),
                child: const Icon(
                  Icons.person_rounded,
                  color: Color(0xFF10B981),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contactName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: isMine
                            ? Colors.white
                            : (isDark ? Colors.white : ZevColors.deepNavy),
                      ),
                    ),
                    Text(
                      phone,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isMine
                            ? Colors.white70
                            : (isDark ? Colors.white54 : ZevColors.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 10),
            ZevPhoneActionButtons(
              phoneNumber: phone,
              isDark: isDark,
              isMine: isMine,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEventBubbleCard(DirectMessageModel msg, bool isMine, bool isDark) {
    Map<String, dynamic> eventData = {};
    try {
      if ((msg.attachmentUrl ?? '').isNotEmpty) {
        eventData = jsonDecode(msg.attachmentUrl!) as Map<String, dynamic>;
      }
    } catch (_) {}

    final title = eventData['title']?.toString() ?? (msg.fileName ?? 'Event');
    final dtStr = eventData['date_time']?.toString() ?? '';
    final locStr = eventData['location']?.toString() ?? '';
    final descStr = eventData['description']?.toString() ?? '';

    String formattedDt = '';
    if (dtStr.isNotEmpty) {
      try {
        final dt = DateTime.parse(dtStr);
        formattedDt = DateFormat('EEEE, MMMM d • h:mm a').format(dt);
      } catch (_) {
        formattedDt = dtStr;
      }
    }

    return Container(
      width: kIsWeb ? 320.0 : 260.0,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.white.withValues(alpha: 0.16)
            : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMine
              ? Colors.white.withValues(alpha: 0.25)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF43F5E).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.calendar_month_rounded,
                  color: Color(0xFFF43F5E),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isMine
                        ? Colors.white
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ),
            ],
          ),
          if (formattedDt.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: isMine
                      ? Colors.white.withValues(alpha: 0.8)
                      : (isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    formattedDt,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isMine
                          ? Colors.white.withValues(alpha: 0.9)
                          : (isDark ? Colors.white70 : Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (locStr.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: isMine
                      ? Colors.white.withValues(alpha: 0.8)
                      : (isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    locStr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isMine
                          ? Colors.white.withValues(alpha: 0.85)
                          : (isDark ? Colors.white70 : Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (descStr.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              descStr,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: isMine
                    ? Colors.white.withValues(alpha: 0.75)
                    : (isDark ? Colors.white60 : Colors.black54),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showStickerPicker() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => ZevStickerPickerSheet(
        onStickerSelected: (sticker) {
          _sendSticker(sticker);
        },
      ),
    );
  }

  Future<void> _sendSticker(ZevSticker sticker) async {
    // Record into user's recent sticker history (capped at 30)
    ZevDynamicStickerService.instance.recordUsedSticker(sticker).ignore();

    final effectivePeer = _effectivePeerId;
    if (_conversationId.isEmpty && effectivePeer.isNotEmpty) {
      final resolved = await ChatService.instance
          .ensureDirectConversation(effectivePeer);
      if (resolved != null) _conversationId = resolved;
    }
    if (_conversationId.isEmpty) return;

    final replyId = _replyingTo?.id;
    setState(() => _replyingTo = null);

    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final myId = ChatService.instance.currentUserId ?? '';
    final optimistic = DirectMessageModel(
      id: tempId,
      conversationId: _conversationId,
      senderId: myId,
      receiverId: _isGroup ? '' : effectivePeer,
      messageText: sticker.emoji,
      messageType: 'sticker',
      attachmentType: 'sticker',
      attachmentUrl: sticker.animationUrl,
      fileName: sticker.name,
      replyToMessageId: replyId,
      createdAt: DateTime.now().toUtc(),
      localSendState: 'sending',
    );

    setState(() => _messages.insert(0, optimistic));
    _scrollToBottom();
    HapticFeedback.lightImpact();

    try {
      final result = await ChatService.instance.sendMessage(
        conversationId: _conversationId,
        isGroup: _isGroup,
        peerId: effectivePeer,
        messageText: sticker.emoji,
        messageType: 'sticker',
        attachmentType: 'sticker',
        attachmentUrl: sticker.animationUrl,
        fileName: sticker.name,
        replyToMessageId: replyId,
        existingTempId: tempId,
        isPeerOnline: _isPeerOnline,
      );

      if (mounted) {
        setState(() {
          _messages.removeWhere((m) => m.id == tempId || m.id == result.id);
          _messages.insert(0, result);
        });
      }
    } catch (e) {
      debugPrint('[Chat] Error sending sticker: $e');
      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == tempId);
          if (idx != -1) {
            _messages[idx] = optimistic.copyWith(localSendState: 'failed');
          }
        });
      }
    }
  }

  void _showStickerDetailsModal(DirectMessageModel msg) {
    HapticFeedback.mediumImpact();
    final stickerUrl = msg.attachmentUrl ?? '';
    final matchedSticker =
        ZevDynamicStickerService.instance.findByIdOrUrl(stickerUrl);
    final parentPack =
        ZevDynamicStickerService.instance.findPackForSticker(stickerUrl);

    final stickerName = matchedSticker?.name ??
        (msg.fileName?.isNotEmpty == true ? msg.fileName! : 'Sticker');
    final stickerEmoji = matchedSticker?.emoji ??
        (msg.messageText.isNotEmpty ? msg.messageText : '✨');

    final isDark = ZevColors.isThemeDark(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          final currentlySaved =
              ZevDynamicStickerService.instance.isStickerSaved(stickerUrl);

          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: EdgeInsets.only(
                  top: 14,
                  left: 20,
                  right: 20,
                  bottom: MediaQuery.of(context).viewPadding.bottom + 20,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF131927).withValues(alpha: 0.98)
                      : Colors.white.withValues(alpha: 0.96),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : Colors.white.withValues(alpha: 0.8),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.15),
                      blurRadius: 30,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Handle pill
                    Container(
                      width: 40,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Animated Sticker Preview (Large 130px)
                    Center(
                      child: Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A2234)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFE2E8F0),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: ZevTelegramAnimatedSticker(
                            sticker: matchedSticker,
                            emoji: stickerEmoji,
                            animStyle: matchedSticker?.animStyle ??
                                TelegramAnimStyle.levitateFloat,
                            lottieUrl: matchedSticker?.lottieUrl ?? stickerUrl,
                            localAsset: matchedSticker?.localAsset ??
                                (stickerUrl.startsWith('assets/')
                                    ? stickerUrl
                                    : null),
                            size: 110,
                            isInteractive: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Sticker Title & Emoji
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(stickerEmoji, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 8),
                        Text(
                          stickerName,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? const Color(0xFFF8FAFC)
                                : ZevColors.deepNavy,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    if (parentPack != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${parentPack.iconEmoji} ${parentPack.title} • ${parentPack.stickers.length} stickers',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Action: Add to Stickers / Already in collection
                    if (currentlySaved) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFA7F3D0),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.check_circle_rounded,
                                color: Color(0xFF10B981), size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Already in your stickers collection ✓',
                              style: TextStyle(
                                color: Color(0xFF047857),
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFEF4444),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text(
                          'Remove from Saved Stickers',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          await ZevDynamicStickerService.instance
                              .removeSavedSticker(stickerUrl);
                          setModalState(() {});
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Removed from your stickers'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      ),
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6366F1),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.star_rounded, size: 20),
                          label: const Text(
                            'Add to Stickers ⭐',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onPressed: () async {
                            HapticFeedback.mediumImpact();
                            final newSticker = matchedSticker ??
                                ZevSticker(
                                  id: 'saved_${DateTime.now().millisecondsSinceEpoch}',
                                  name: stickerName,
                                  emoji: stickerEmoji,
                                  lottieUrl: stickerUrl,
                                  localAsset: stickerUrl.startsWith('assets/')
                                      ? stickerUrl
                                      : null,
                                  packId: parentPack?.id ?? 'saved',
                                );
                            await ZevDynamicStickerService.instance
                                .saveSticker(newSticker);
                            setModalState(() {});
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Sticker added to your collection ⭐'),
                                  backgroundColor: Color(0xFF10B981),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ],

                    // Action: Add entire pack (if sticker belongs to a pack)
                    if (parentPack != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF334155),
                            side: const BorderSide(
                              color: Color(0xFFCBD5E1),
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.all_inclusive_rounded, size: 18),
                          label: Text(
                            'Add Entire Pack (${parentPack.title} • ${parentPack.stickers.length})',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () async {
                            HapticFeedback.mediumImpact();
                            await ZevDynamicStickerService.instance
                                .saveFullPack(parentPack);
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Added entire "${parentPack.title}" pack to your stickers 📦'),
                                  backgroundColor: const Color(0xFF10B981),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _onSwipeReply(DirectMessageModel msg) {
    if (msg.isCallLog || msg.isDeletedForEveryone) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _editingMessage = null;
      _replyingTo = msg;
    });
    if (!_textFocusNode.hasFocus) {
      _textFocusNode.requestFocus();
    }
  }

  void _showMessageActionMenu(DirectMessageModel msg, bool isMine) {
    HapticFeedback.selectionClick();
    final canEdit = isMine &&
        !msg.isDeletedForEveryone &&
        !msg.id.startsWith('temp_') &&
        msg.effectiveType == 'text' &&
        msg.messageText.isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      isScrollControlled: true,
      builder: (ctx) {
        Widget buildMenuTile({
          required IconData icon,
          required Color iconColor,
          required Color iconBg,
          required String title,
          required VoidCallback onTap,
          Color? textColor,
          bool isDestructive = false,
        }) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9.5,
                  ),
                  decoration: BoxDecoration(
                    color: isDestructive
                        ? const Color(0xFFEF4444).withValues(alpha: 0.06)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    border: isDestructive
                        ? Border.all(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.16),
                          )
                        : null,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(icon, color: iconColor, size: 19),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: textColor ??
                                (isDark ? Colors.white : ZevColors.deepNavy),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: (textColor ??
                                (isDark ? Colors.white38 : ZevColors.textMuted))
                            .withValues(alpha: 0.35),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                    : Colors.white.withValues(alpha: 0.94),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.95),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.16),
                    blurRadius: 36,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.25)
                              : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (!msg.isDeletedForEveryone && !msg.id.startsWith('temp_'))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : const Color(0xFFF1F5F9).withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.15)
                                  : Colors.white,
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              '🔥',
                              '❤️',
                              '😂',
                              '👏',
                              '🚀',
                              '😮',
                              '🎉'
                            ].map((em) {
                              return GestureDetector(
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _toggleReaction(msg, em);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    em,
                                    style: const TextStyle(fontSize: 24),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      const SizedBox(height: 10),
                      if (msg.isFailed && isMine)
                        buildMenuTile(
                          icon: Icons.refresh_rounded,
                          iconColor: ZevColors.secondaryBlue,
                          iconBg: const Color(0xFF0284C7).withValues(alpha: 0.12),
                          title: 'Retry Send',
                          onTap: () {
                            Navigator.pop(ctx);
                            _retryFailedMessage(msg);
                          },
                        ),
                      if (!msg.isDeletedForEveryone && !msg.id.startsWith('temp_')) ...[
                        buildMenuTile(
                          icon: Icons.reply_rounded,
                          iconColor: const Color(0xFF6366F1),
                          iconBg: const Color(0xFF6366F1).withValues(alpha: 0.12),
                          title: 'Reply',
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _editingMessage = null;
                              _replyingTo = msg;
                            });
                          },
                        ),
                        buildMenuTile(
                          icon: Icons.forward_rounded,
                          iconColor: const Color(0xFF0EA5E9),
                          iconBg: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                          title: 'Forward',
                          onTap: () {
                            Navigator.pop(ctx);
                            ForwardPickerSheet.show(context, message: msg);
                          },
                        ),
                        buildMenuTile(
                          icon: Icons.checklist_rounded,
                          iconColor: const Color(0xFF38BDF8),
                          iconBg: const Color(0xFF38BDF8).withValues(alpha: 0.12),
                          title: 'Select',
                          onTap: () {
                            Navigator.pop(ctx);
                            _enterSelectionMode(initialMessageId: msg.id);
                          },
                        ),
                      ],
                      if (!msg.isDeletedForEveryone && !msg.id.startsWith('temp_'))
                        buildMenuTile(
                          icon: _pinnedMessages.any((p) => p.id == msg.id)
                              ? Icons.push_pin_outlined
                              : Icons.push_pin_rounded,
                          iconColor: const Color(0xFFF59E0B),
                          iconBg: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                          title: _pinnedMessages.any((p) => p.id == msg.id)
                              ? 'Unpin Message'
                              : 'Pin Message',
                          onTap: () async {
                            Navigator.pop(ctx);
                            final isPinned =
                                _pinnedMessages.any((p) => p.id == msg.id);
                            if (isPinned) {
                              await ZevPinnedMessagesService.instance
                                  .unpinMessage(_conversationId, msg.id);
                            } else {
                              await ZevPinnedMessagesService.instance
                                  .pinMessage(_conversationId, msg);
                            }
                            await _loadPinnedMessages();
                          },
                        ),
                      if (canEdit)
                        buildMenuTile(
                          icon: Icons.edit_outlined,
                          iconColor: const Color(0xFF8B5CF6),
                          iconBg: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                          title: 'Edit Message',
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _replyingTo = null;
                              _editingMessage = msg;
                              _textCtrl.text = msg.messageText;
                            });
                          },
                        ),
                      if (!msg.isDeletedForEveryone &&
                          msg.messageText.isNotEmpty &&
                          msg.effectiveType != 'audio')
                        buildMenuTile(
                          icon: Icons.copy_rounded,
                          iconColor: const Color(0xFF10B981),
                          iconBg: const Color(0xFF10B981).withValues(alpha: 0.12),
                          title: 'Copy Text',
                          onTap: () {
                            Navigator.pop(ctx);
                            Clipboard.setData(ClipboardData(text: msg.messageText));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Copied to clipboard'),
                                duration: Duration(seconds: 1),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                        ),
                      if (!msg.isDeletedForEveryone &&
                          ((msg.attachmentUrl ?? '').isNotEmpty ||
                           (msg.localFilePath ?? '').isNotEmpty) &&
                          (msg.effectiveType == 'image' ||
                           msg.effectiveType == 'video' ||
                           msg.effectiveType == 'video_note' ||
                           msg.effectiveType == 'audio' ||
                           msg.effectiveType == 'file' ||
                           msg.effectiveType == 'document'))
                        buildMenuTile(
                          icon: Icons.download_rounded,
                          iconColor: const Color(0xFF0EA5E9),
                          iconBg: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                          title: 'Save to Device',
                          onTap: () {
                            Navigator.pop(ctx);
                            _saveMessageMediaToDevice(msg);
                          },
                        ),
                      if (isMine && !msg.isDeletedForEveryone && !msg.id.startsWith('temp_'))
                        buildMenuTile(
                          icon: Icons.info_outline_rounded,
                          iconColor: const Color(0xFF0284C7),
                          iconBg: const Color(0xFF0284C7).withValues(alpha: 0.12),
                          title: 'Message Info',
                          onTap: () {
                            Navigator.pop(ctx);
                            _showMessageInfoSheet(msg);
                          },
                        ),
                      if (!isMine && !msg.isDeletedForEveryone && !msg.id.startsWith('temp_'))
                        buildMenuTile(
                          icon: Icons.flag_outlined,
                          iconColor: ZevColors.errorRed,
                          iconBg: ZevColors.errorRed.withValues(alpha: 0.12),
                          title: 'Report Message',
                          isDestructive: true,
                          textColor: ZevColors.errorRed,
                          onTap: () {
                            Navigator.pop(ctx);
                            SocialGraphService.instance.showReportSheet(
                              context,
                              targetType: 'message',
                              targetId: msg.id,
                              reportedUserId: msg.senderId,
                              targetLabel: 'Message',
                            );
                          },
                        ),
                      buildMenuTile(
                        icon: Icons.delete_outline_rounded,
                        iconColor: const Color(0xFF64748B),
                        iconBg: const Color(0xFF64748B).withValues(alpha: 0.12),
                        title: 'Delete for Me',
                        onTap: () async {
                          Navigator.pop(ctx);
                          HapticFeedback.mediumImpact();
                          setState(() => _dissolvingMessageIds.add(msg.id));
                          await Future.delayed(const Duration(milliseconds: 850));
                          if (mounted) {
                            setState(() {
                              _dissolvingMessageIds.remove(msg.id);
                              _messages.removeWhere((m) => m.id == msg.id);
                            });
                          }
                          await ChatService.instance.deleteMessageForMe(
                            conversationId: _conversationId,
                            messageId: msg.id,
                          );
                        },
                      ),
                      if (isMine && !msg.isDeletedForEveryone)
                        buildMenuTile(
                          icon: Icons.delete_forever_rounded,
                          iconColor: ZevColors.errorRed,
                          iconBg: ZevColors.errorRed.withValues(alpha: 0.12),
                          title: 'Delete for Everyone',
                          isDestructive: true,
                          textColor: ZevColors.errorRed,
                          onTap: () async {
                            Navigator.pop(ctx);
                            HapticFeedback.heavyImpact();
                            setState(() => _dissolvingMessageIds.add(msg.id));
                            await Future.delayed(const Duration(milliseconds: 850));
                            await ChatService.instance.deleteMessageForEveryone(
                              conversationId: _conversationId,
                              message: msg,
                            );
                            if (mounted) {
                              setState(() {
                                _dissolvingMessageIds.remove(msg.id);
                                final idx =
                                    _messages.indexWhere((m) => m.id == msg.id);
                                if (idx != -1) {
                                  if (msg.id.startsWith('temp_')) {
                                    _messages.removeAt(idx);
                                  } else {
                                    _messages[idx] = _messages[idx].copyWith(
                                      deletedAt: DateTime.now().toUtc(),
                                      messageText: '',
                                      attachmentUrl: null,
                                    );
                                  }
                                }
                              });
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _onSearchQueryChanged(String q) {
    _searchDebounce?.cancel();
    final trimmed = q.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchHits = [];
        _isSearching = false;
      });
      return;
    }
    setState(() => _isSearching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      final hits = await ChatService.instance.searchInConversation(
        conversationId: _conversationId,
        query: trimmed,
      );
      if (mounted) {
        setState(() {
          _searchHits = hits;
          _isSearching = false;
        });
      }
    });
  }

  void _jumpToMessage(String targetId) {
    final idx = _messages.indexWhere((m) => m.id == targetId);
    if (idx == -1) return;
    setState(() {
      _highlightedMsgId = targetId;
      _showSearchBar = false;
    });
    if (_scrollCtrl.hasClients) {
      final approxOffset = (idx * 76.0)
          .clamp(0.0, _scrollCtrl.position.maxScrollExtent);
      _scrollCtrl.animateTo(
        approxOffset,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _highlightedMsgId == targetId) {
        setState(() => _highlightedMsgId = null);
      }
    });
  }

  void _scrollToBottom() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutQuad,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = _supabase.auth.currentUser?.id ?? '';
    final msgById = {for (final m in _messages) m.id: m};
    final isDark = ZevColors.isThemeDark(context);

    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSelectionMode) {
          _exitSelectionMode();
        }
      },
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : ZevColors.softSurface,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: ValueListenableBuilder<Map<String, String?>>(
            valueListenable: ChatWallpaperService.instance.wallpapersNotifier,
            builder: (context, _, child) {
              return ValueListenableBuilder<Map<String, String?>>(
                valueListenable: ChatThemeService.instance.themesNotifier,
                builder: (context, _, child2) => _buildChatAppBar(),
              );
            },
          ),
        ),
        body: ValueListenableBuilder<Map<String, String?>>(
          valueListenable: ChatWallpaperService.instance.wallpapersNotifier,
          builder: (context, wallpapers, _) {
            return ValueListenableBuilder<Map<String, String?>>(
              valueListenable: ChatThemeService.instance.themesNotifier,
              builder: (context, themes, _) {
                final effectivePeerId = _peerId.isNotEmpty ? _peerId : widget.peerId;
                final activeWp = wallpapers[_conversationId] ??
                    wallpapers['direct_$effectivePeerId'] ??
                    wallpapers[effectivePeerId] ??
                    wallpapers[widget.conversationId];
            final hasWallpaper = activeWp != null && activeWp.isNotEmpty;
            return Stack(
              children: [
                if (hasWallpaper) ...[
                  Positioned.fill(
                    child: activeWp.startsWith('assets/')
                        ? Image.asset(
                            activeWp,
                            fit: BoxFit.cover,
                          )
                        : CachedNetworkImage(
                            imageUrl: activeWp,
                            fit: BoxFit.cover,
                          ),
                  ),
                  Positioned.fill(
                    child: Container(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.38 : 0.08,
                      ),
                    ),
                  ),
                ],
                Positioned.fill(
                  child: ZevReactionExplosionOverlay(
                    key: _explosionKey,
                    child: Column(
          children: [
            if (_showSearchBar) _buildInChatSearchBar(),
            if (_hasPendingRequest) _buildMessageRequestBanner(),
            if (_pinnedMessages.isNotEmpty)
              ZevPinnedMessageBanner(
                pinnedMessages: _pinnedMessages,
                currentUserId: myId,
                onTapMessage: (msgId) => _jumpToMessage(msgId),
                onUnpinMessage: (msgId) async {
                  await ZevPinnedMessagesService.instance
                      .unpinMessage(_conversationId, msgId);
                  await _loadPinnedMessages();
                },
              ),
            ValueListenableBuilder<bool>(
              valueListenable: ZevGhostModeService.instance.ghostModeNotifier,
              builder: (context, isGhost, _) {
                if (!isGhost) return const SizedBox.shrink();
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('👻', style: TextStyle(fontSize: 14)),
                      const SizedBox(width: 8),
                      Text(
                        'Ghost Mode Active • Read receipts and typing status hidden',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFFA5B4FC)
                              : const Color(0xFF4F46E5),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (_isListenActive && _isListenExpanded)
              ZevListenTogetherExpandedCard(
                title: _listenTitle,
                artist: _listenArtist,
                thumbnailUrl: _listenThumbnailUrl,
                youtubeId: _listenYoutubeId,
                ytController: _ytListenCtrl,
                videoController: _videoListenCtrl,
                isPlaying: _isListenPlaying,
                isLoading: _isListenLoading,
                position: _listenPos,
                duration: _listenDur,
                onTogglePlayPause: _toggleListenPlayPause,
                onPrevious: _previousListenTogether,
                onNext: _nextListenTogether,
                onMinimize: () => setState(() => _isListenExpanded = false),
                onClose: () => _closeListenTogether(broadcast: true),
                onSeek: (pos) => _seekListenTogether(pos),
              ),
            Expanded(
              child: _isLoading && _messages.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: ZevColors.primaryBlue,
                      ),
                    )
                  : _messages.isEmpty
                      ? _buildEmptyConversationView()
                      : ListView.builder(
                          controller: _scrollCtrl,
                          reverse: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          itemCount:
                              _messages.length + (_isLoadingMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (_isLoadingMore && index == _messages.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ZevColors.primaryBlue,
                                    ),
                                  ),
                                ),
                              );
                            }

                            final msg = _messages[index];
                            final isMine = msg.isMine(myId);
                            final reactions = _reactions[msg.id] ?? const [];
                            final parentMsg = msg.replyToMessageId != null
                                ? msgById[msg.replyToMessageId!]
                                : null;

                            final showDate = index == _messages.length - 1 ||
                                !_isSameDay(
                                  msg.createdAt,
                                  _messages[index + 1].createdAt,
                                );

                            final isSameSenderBelow = index > 0 &&
                                index - 1 < _messages.length &&
                                _messages[index - 1].senderId == msg.senderId &&
                                !_messages[index - 1].isCallLog &&
                                !showDate;

                            return Column(
                              key: ValueKey(msg.id),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (showDate) _buildDateSeparator(msg.createdAt),
                                ZevDissolveWrapper(
                                  key: ValueKey('dissolve_${msg.id}'),
                                  isDissolving:
                                      _dissolvingMessageIds.contains(msg.id),
                                  child: _buildSelectableMessageBubble(
                                    msg,
                                    isMine,
                                    reactions,
                                    parentMsg,
                                    isSameSenderBelow: isSameSenderBelow,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
            ),
            if (!_isSelectionMode) ...[
              if (_peerIsTyping) _buildTypingRow(),
              if (_replyingTo != null) _buildReplyOrEditBanner(isEdit: false),
              if (_editingMessage != null) _buildReplyOrEditBanner(isEdit: true),
              if (!_canMessage)
                _buildBlockedOrRestrictedFooter()
              else if (widget.isChannel && !widget.isChannelAdmin)
                _buildBroadcastChannelFooter()
              else
                ValueListenableBuilder<Map<String, String?>>(
                  valueListenable: ChatWallpaperService.instance.wallpapersNotifier,
                  builder: (context, _, child) {
                    return ValueListenableBuilder<Map<String, String?>>(
                      valueListenable: ChatThemeService.instance.themesNotifier,
                      builder: (context, _, child2) {
                        return _isRecording
                            ? _buildRecordingInputBar()
                            : _buildBottomInputBar();
                      },
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    ),
    if (_activeGiftExplosion != null)
      Positioned.fill(
        child: ZevGiftExplosionOverlay(
          gift: _activeGiftExplosion!,
          loveNote: _activeGiftLoveNote,
          senderName: _activeGiftSenderName,
          onDismissed: () {
            if (mounted) {
              setState(() {
                _activeGiftExplosion = null;
                _activeGiftLoveNote = null;
                _activeGiftSenderName = '';
              });
            }
          },
        ),
      ),
  ],
);
},
);
},
),
),
);
  }

  void _enterSelectionMode({String? initialMessageId}) {
    HapticFeedback.selectionClick();
    setState(() {
      _isSelectionMode = true;
      _selectedMessageIds.clear();
      if (initialMessageId != null) {
        _selectedMessageIds.add(initialMessageId);
      }
    });
  }

  void _exitSelectionMode() {
    HapticFeedback.selectionClick();
    setState(() {
      _isSelectionMode = false;
      _selectedMessageIds.clear();
    });
  }

  void _toggleMessageSelection(String messageId) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedMessageIds.contains(messageId)) {
        _selectedMessageIds.remove(messageId);
        if (_selectedMessageIds.isEmpty) {
          _isSelectionMode = false;
        }
      } else {
        _selectedMessageIds.add(messageId);
      }
    });
  }

  void _toggleSelectAll() {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedMessageIds.length == _messages.length) {
        _selectedMessageIds.clear();
        _isSelectionMode = false;
      } else {
        _selectedMessageIds.addAll(_messages.map((m) => m.id));
      }
    });
  }

  void _copySelectedMessages() {
    final selected = _messages
        .where((m) => _selectedMessageIds.contains(m.id))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final texts = selected
        .map((m) => m.messageText.trim())
        .where((t) => t.isNotEmpty)
        .join('\n\n');
    if (texts.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: texts));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${selected.length} message(s) copied to clipboard'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    _exitSelectionMode();
  }

  void _forwardSelectedMessages() {
    final selected = _messages
        .where((m) => _selectedMessageIds.contains(m.id))
        .toList();
    if (selected.isNotEmpty) {
      _exitSelectionMode();
      ForwardPickerSheet.show(context, message: selected.first);
    }
  }

  Future<void> _deleteSelectedMessages() async {
    final myId = ChatService.instance.currentUserId ?? '';
    final selected = _messages
        .where((m) => _selectedMessageIds.contains(m.id))
        .toList();
    if (selected.isEmpty) return;

    final allMine = selected.every((m) => m.isMine(myId) && !m.isDeletedForEveryone);
    final count = selected.length;
    final isDark = ZevColors.isThemeDark(context);

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Text(
                'Delete $count Message${count > 1 ? 's' : ''}?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : ZevColors.deepNavy,
                ),
              ),
              const SizedBox(height: 18),
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF64748B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: Color(0xFF64748B)),
                ),
                title: Text(
                  'Delete for Me ($count)',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : ZevColors.deepNavy,
                  ),
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                tileColor: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _executeBulkDeleteForMe(selected);
                },
              ),
              if (allMine) ...[
                const SizedBox(height: 10),
                ListTile(
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: ZevColors.errorRed.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.delete_forever_rounded, color: ZevColors.errorRed),
                  ),
                  title: Text(
                    'Delete for Everyone ($count)',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: ZevColors.errorRed,
                    ),
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  tileColor: ZevColors.errorRed.withValues(alpha: 0.08),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _executeBulkDeleteForEveryone(selected);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _executeBulkDeleteForMe(List<DirectMessageModel> msgs) async {
    final ids = msgs.map((m) => m.id).toSet();
    HapticFeedback.mediumImpact();
    setState(() {
      _dissolvingMessageIds.addAll(ids);
    });
    await Future.delayed(const Duration(milliseconds: 850));
    if (mounted) {
      setState(() {
        _dissolvingMessageIds.removeAll(ids);
        _messages.removeWhere((m) => ids.contains(m.id));
        _isSelectionMode = false;
        _selectedMessageIds.clear();
      });
    }
    for (final msg in msgs) {
      unawaited(ChatService.instance.deleteMessageForMe(
        conversationId: _conversationId,
        messageId: msg.id,
      ));
    }
  }

  Future<void> _executeBulkDeleteForEveryone(List<DirectMessageModel> msgs) async {
    final ids = msgs.map((m) => m.id).toSet();
    HapticFeedback.heavyImpact();
    setState(() {
      _dissolvingMessageIds.addAll(ids);
    });
    await Future.delayed(const Duration(milliseconds: 850));
    for (final msg in msgs) {
      unawaited(ChatService.instance.deleteMessageForEveryone(
        conversationId: _conversationId,
        message: msg,
      ));
    }
    if (mounted) {
      setState(() {
        _dissolvingMessageIds.removeAll(ids);
        for (int i = 0; i < _messages.length; i++) {
          if (ids.contains(_messages[i].id)) {
            if (_messages[i].id.startsWith('temp_')) {
              _messages.removeAt(i);
              i--;
            } else {
              _messages[i] = _messages[i].copyWith(
                deletedAt: DateTime.now().toUtc(),
                messageText: '',
                attachmentUrl: null,
              );
            }
          }
        }
        _isSelectionMode = false;
        _selectedMessageIds.clear();
      });
    }
  }

  PreferredSizeWidget _buildSelectionAppBar() {
    final effectivePeerId = _peerId.isNotEmpty ? _peerId : widget.peerId;
    final convKey = _conversationId.isNotEmpty ? _conversationId : widget.conversationId;
    final activeChatTheme = ChatThemeService.instance.getTheme(
      convKey,
      peerId: effectivePeerId,
    );
    final count = _selectedMessageIds.length;
    final isAllSelected = count > 0 && count == _messages.length;

    return AppBar(
      systemOverlayStyle: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      backgroundColor: Color.alphaBlend(
        activeChatTheme.primaryAccent.withValues(alpha: 0.18),
        activeChatTheme.incomingBgDark.withValues(alpha: 0.95),
      ),
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.0),
        child: Container(
          height: 1.0,
          color: activeChatTheme.primaryAccent.withValues(alpha: 0.22),
        ),
      ),
      leading: IconButton(
        icon: const Icon(
          Icons.close_rounded,
          color: Colors.white,
          size: 22,
        ),
        tooltip: 'Close',
        onPressed: _exitSelectionMode,
      ),
      titleSpacing: 0,
      title: Text(
        '$count Selected',
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      actions: [
        IconButton(
          icon: Icon(
            isAllSelected
                ? Icons.deselect_rounded
                : Icons.select_all_rounded,
            color: activeChatTheme.primaryAccent,
            size: 22,
          ),
          tooltip: isAllSelected ? 'Deselect All' : 'Select All',
          onPressed: _toggleSelectAll,
        ),
        IconButton(
          icon: const Icon(
            Icons.copy_rounded,
            color: Colors.white70,
            size: 21,
          ),
          tooltip: 'Copy',
          onPressed: count > 0 ? _copySelectedMessages : null,
        ),
        IconButton(
          icon: const Icon(
            Icons.forward_rounded,
            color: Colors.white70,
            size: 22,
          ),
          tooltip: 'Forward',
          onPressed: count > 0 ? _forwardSelectedMessages : null,
        ),
        IconButton(
          icon: const Icon(
            Icons.delete_outline_rounded,
            color: ZevColors.errorRed,
            size: 22,
          ),
          tooltip: 'Delete',
          onPressed: count > 0 ? _deleteSelectedMessages : null,
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildSelectableMessageBubble(
    DirectMessageModel msg,
    bool isMine,
    List<MessageReactionSummary> reactions,
    DirectMessageModel? parentMsg, {
    bool isSameSenderBelow = false,
  }) {
    final bubble = _buildMessageBubble(
      msg,
      isMine,
      reactions,
      parentMsg,
      isSameSenderBelow: isSameSenderBelow,
    );
    if (!_isSelectionMode) {
      final canReply = !msg.isCallLog && !msg.isDeletedForEveryone;
      if (!canReply) return bubble;
      return ZevSwipeToReply(
        key: ValueKey('swipe_${msg.id}'),
        onReply: () => _onSwipeReply(msg),
        isMine: isMine,
        child: bubble,
      );
    }

    final isSelected = _selectedMessageIds.contains(msg.id);
    final isDark = ZevColors.isThemeDark(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleMessageSelection(msg.id),
      child: Container(
        color: isSelected
            ? (isDark
                ? ZevColors.primaryBlue.withValues(alpha: 0.18)
                : ZevColors.primaryBlue.withValues(alpha: 0.10))
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8, left: 4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? ZevColors.primaryBlue
                      : Colors.transparent,
                  border: Border.all(
                    color: isSelected
                        ? ZevColors.primaryBlue
                        : (isDark ? Colors.white38 : Colors.black26),
                    width: 2,
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 15,
                      )
                    : null,
              ),
            ),
            Expanded(child: IgnorePointer(ignoring: true, child: bubble)),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildChatAppBar() {
    if (_isSelectionMode) {
      return _buildSelectionAppBar();
    }
    final isDark = ZevColors.isThemeDark(context);
    final effectivePeerId = _peerId.isNotEmpty ? _peerId : widget.peerId;
    final convKey = _conversationId.isNotEmpty ? _conversationId : widget.conversationId;
    final activeChatTheme = ChatThemeService.instance.getTheme(
      convKey,
      peerId: effectivePeerId,
    );
    final isCustomTheme = !activeChatTheme.isDefault;

    final appBarBg = isCustomTheme
        ? Color.alphaBlend(
            activeChatTheme.primaryAccent.withValues(alpha: 0.16),
            (isDark
                    ? activeChatTheme.incomingBgDark
                    : activeChatTheme.incomingBgLight)
                .withValues(alpha: 0.94),
          )
        : (isDark ? const Color(0xFF0F172A) : Colors.white);

    final appBarTextColor = isCustomTheme
        ? const Color(0xFFF8FAFC)
        : (isDark ? Colors.white : ZevColors.deepNavy);

    final appBarIconColor = isCustomTheme
        ? const Color(0xFFF8FAFC)
        : (isDark ? Colors.white : ZevColors.deepNavy);

    final appBarBorderColor = isCustomTheme
        ? activeChatTheme.primaryAccent.withValues(alpha: 0.22)
        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0));

    final cleanGroupTitle = _groupTitle.trim();
    final bool isBadGroupTitle = cleanGroupTitle.isEmpty ||
        cleanGroupTitle.replaceAll('.', '').trim().isEmpty;
    final titleText = _isGroup
        ? (!isBadGroupTitle
            ? cleanGroupTitle
            : (_groupDetails?.title.trim().isNotEmpty == true &&
                    _groupDetails!.title.replaceAll('.', '').trim().isNotEmpty
                ? _groupDetails!.title.trim()
                : (_groupDetails != null && _groupDetails!.members.isNotEmpty
                    ? _groupDetails!.members
                        .take(3)
                        .map((m) => m.name.isNotEmpty ? m.name : m.username)
                        .join(', ')
                    : 'ZEV Group')))
        : (_customNickname != null && _customNickname!.trim().isNotEmpty
            ? _customNickname!.trim()
            : (_peerFullName.isNotEmpty
                ? _peerFullName
                : '@$_peerUsername'));

    int groupOnlineCount = 0;
    if (_isGroup && _groupDetails != null) {
      final presence = UserPresenceService.instance;
      groupOnlineCount = _groupDetails!.members
          .where((m) => presence.isUserOnlineSync(m.userId))
          .length;
    }

    final subtitleText = _peerIsRecordingAudio
        ? (_isGroup && _typingUsername.isNotEmpty
            ? '@$_typingUsername is recording audio...'
            : 'recording audio...')
        : (_peerIsTyping
            ? (_isGroup && _typingUsername.isNotEmpty
                ? '@$_typingUsername is typing...'
                : 'typing...')
            : (_isGroup
                ? '${_groupDetails?.members.length ?? 0} members${groupOnlineCount > 0 ? " • $groupOnlineCount online" : ""}'
                : _peerStatusText));

    final avatar = _isGroup ? _groupAvatar : _peerAvatar;

    return AppBar(
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            (isCustomTheme || isDark) ? Brightness.light : Brightness.dark,
        statusBarBrightness:
            (isCustomTheme || isDark) ? Brightness.dark : Brightness.light,
      ),
      backgroundColor: appBarBg,
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.0),
        child: Container(
          height: 1.0,
          color: appBarBorderColor,
        ),
      ),
      automaticallyImplyLeading: !widget.isEmbedded,
      leadingWidth: widget.isEmbedded ? 14 : 38,
      leading: widget.isEmbedded
          ? const SizedBox(width: 14)
          : IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: appBarIconColor,
                size: 20,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
      title: GestureDetector(
        onTap: () async {
          if (_isGroup && _conversationId.isNotEmpty) {
            ZevGroupInfoSheet.show(
              context,
              conversationId: _conversationId,
              onGroupUpdated: _fetchGroupDetails,
              onLeftGroup: () {
                if (widget.isEmbedded) {
                  widget.onCloseEmbedded?.call();
                } else if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
              },
            );
          } else if (_peerId.isNotEmpty || _conversationId.isNotEmpty) {
            final res = await ChatDetailsScreen.open(
              context,
              conversationId: _conversationId,
              peerId: _peerId,
              peerUsername: _peerUsername,
              peerFullName: _peerFullName,
              peerAvatar: _peerAvatar,
              isPeerVerified: _isPeerVerified,
              isGroup: _isGroup,
            );
            if (res == 'search') {
              if (mounted) setState(() => _showSearchBar = true);
            } else if (res == 'cleared') {
              if (mounted) {
                setState(() => _messages.clear());
                _fetchMessages();
              }
            }
          }
        },
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: _isGroup
                      ? ZevColors.primaryBlue.withValues(alpha: 0.14)
                      : (isDark ? const Color(0xFF1E293B) : ZevColors.border),
                  backgroundImage: avatar.isNotEmpty
                      ? CachedNetworkImageProvider(avatar)
                      : null,
                  child: avatar.isEmpty
                      ? Icon(
                          _isGroup
                              ? Icons.groups_rounded
                              : Icons.person_rounded,
                          color: _isGroup
                              ? ZevColors.secondaryBlue
                              : ZevColors.textMuted,
                          size: 20,
                        )
                      : null,
                ),
                if (!_isGroup && _isPeerOnline)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: ZevColors.successGreen,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF131927)
                              : Colors.white,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          titleText,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: appBarTextColor,
                          ),
                        ),
                      ),
                      if (!_isGroup && _isPeerVerified) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: ZevColors.primaryBlue,
                        ),
                      ],
                      if (!_isGroup && (widget.peerId.isNotEmpty || _peerId.isNotEmpty)) ...[
                        const SizedBox(width: 6),
                        Builder(
                          builder: (ctx) {
                            final threadKey = _conversationId.isNotEmpty
                                ? _conversationId
                                : 'direct_$_effectivePeerId';
                            final streak = ZevStreakService.instance.getStreakSync(threadKey);
                            if (!streak.isActive && !streak.canRestore) {
                              return const SizedBox.shrink();
                            }
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                ZevStreakSheet.show(
                                  ctx,
                                  threadKey: threadKey,
                                  peerName: _peerFullName.isNotEmpty
                                      ? _peerFullName
                                      : _peerUsername,
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  gradient: streak.canRestore
                                      ? const LinearGradient(
                                          colors: [
                                            Color(0xFFEAB308),
                                            Color(0xFFF97316),
                                          ],
                                        )
                                      : const LinearGradient(
                                          colors: [
                                            Color(0xFFFF5E3A),
                                            Color(0xFFFF2A68),
                                          ],
                                        ),
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (streak.canRestore
                                              ? Colors.amber
                                              : Colors.red)
                                          .withValues(alpha: 0.3),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      streak.canRestore ? '⏳' : '🔥',
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      streak.canRestore
                                          ? 'RESTORE'
                                          : '${streak.count}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                  if (subtitleText.isNotEmpty)
                    Text(
                      subtitleText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _peerIsRecordingAudio
                            ? const Color(0xFFE11D48)
                            : ((_peerIsTyping || _isPeerOnline)
                                ? ZevColors.successGreen
                                : const Color(0xFF94A3B8)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (ZevRtcService.isCallSystemActive &&
            !_isGroup &&
            widget.peerId.isNotEmpty &&
            !_isBlocked) ...[
          IconButton(
            tooltip: 'Voice Call',
            icon: Icon(
              Icons.call_rounded,
              color: appBarIconColor,
              size: 20,
            ),
            onPressed: () => _startCallWithPeer(isVideo: false),
          ),
          IconButton(
            tooltip: 'Video Call',
            icon: Icon(
              Icons.videocam_rounded,
              color: appBarIconColor,
              size: 22,
            ),
            onPressed: () => _startCallWithPeer(isVideo: true),
          ),
        ],
        if (_isListenActive) ...[
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ZevListenTogetherMiniPill(
              title: _listenTitle,
              isPlaying: _isListenPlaying,
              isLoading: _isListenLoading,
              onTap: () {
                setState(() => _isListenExpanded = !_isListenExpanded);
              },
              onTogglePlayPause: _toggleListenPlayPause,
            ),
          ),
        ] else ...[
          IconButton(
            tooltip: 'Listen Together',
            icon: Icon(
              Icons.headphones_rounded,
              color: isCustomTheme
                  ? activeChatTheme.primaryAccent
                  : (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue),
              size: 22,
            ),
            onPressed: _openListenTogetherSelector,
          ),
          IconButton(
            tooltip: 'Search Messages',
            icon: Icon(
              Icons.search_rounded,
              color: appBarIconColor,
              size: 21,
            ),
            onPressed: () {
              setState(() {
                _showSearchBar = !_showSearchBar;
                if (!_showSearchBar) {
                  _searchCtrl.clear();
                  _searchHits = [];
                }
              });
            },
          ),
          if (_isGroup)
            IconButton(
              tooltip: 'Group Info',
              icon: Icon(
                Icons.info_outline_rounded,
                color: appBarIconColor,
                size: 21,
              ),
              onPressed: () {
                if (_conversationId.isNotEmpty) {
                  ZevGroupInfoSheet.show(
                    context,
                    conversationId: _conversationId,
                    onGroupUpdated: _fetchGroupDetails,
                    onLeftGroup: () {
                      if (widget.isEmbedded) {
                        widget.onCloseEmbedded?.call();
                      } else if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                  );
                }
              },
            )
          else
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                color: appBarIconColor,
              ),
              color: isCustomTheme
                  ? Color.alphaBlend(
                      activeChatTheme.primaryAccent.withValues(alpha: 0.12),
                      (isDark ? const Color(0xFF0F172A) : Colors.white).withValues(alpha: 0.94),
                    )
                  : (isDark
                      ? const Color(0xFF1E293B).withValues(alpha: 0.94)
                      : Colors.white.withValues(alpha: 0.96)),
              elevation: 20,
              shadowColor: isCustomTheme
                  ? activeChatTheme.primaryAccent.withValues(alpha: 0.35)
                  : Colors.black.withValues(alpha: 0.30),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(
                  color: isCustomTheme
                      ? activeChatTheme.primaryAccent.withValues(alpha: 0.35)
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : const Color(0xFFE2E8F0)),
                  width: 1.2,
                ),
              ),
              onSelected: (val) async {
                final threadKey = widget.conversationId.isNotEmpty ? widget.conversationId : 'direct_${widget.peerId}';
                if (val == 'lock') {
                  final isLocked = ChatLockService.instance.isChatLocked(threadKey);
                  final allowed = await ChatLockService.instance.authenticate(
                    context,
                    reason: isLocked ? 'Authenticate to unlock chat' : 'Authenticate to lock chat',
                  );
                  if (allowed) {
                    await ChatLockService.instance.setChatLock(threadKey, !isLocked);
                    if (mounted) {
                      ZevToast.showSuccess(
                        context,
                        !isLocked
                            ? 'Chat is now locked with Biometrics / PIN.'
                            : 'Chat lock removed.',
                      );
                      setState(() {});
                    }
                  }
                } else if (val == 'ghost_mode') {
                  final enabled =
                      await ZevGhostModeService.instance.toggleGhostMode();
                  if (mounted) {
                    setState(() {});
                    ZevToast.showInfo(
                      context,
                      enabled
                          ? 'Ghost Mode Enabled: Read receipts and typing status are hidden.'
                          : 'Ghost Mode Disabled.',
                    );
                  }
                } else if (val == 'scheduled') {
                  ZevScheduledMessagesSheet.show(
                    context,
                    conversationId: _conversationId,
                    onSendNow: (msg) async {
                      await ZevScheduledMessageService.instance
                          .dispatchNow(msg.id);
                      await _refreshScheduledCount();
                    },
                    onDelete: (msg) async {
                      await ZevScheduledMessageService.instance
                          .cancelScheduled(msg.id);
                      await _refreshScheduledCount();
                    },
                  );
                } else if (val == 'details') {
                  final res = await ChatDetailsScreen.open(
                    context,
                    conversationId: _conversationId,
                    peerId: _peerId,
                    peerUsername: _peerUsername,
                    peerFullName: _peerFullName,
                    peerAvatar: _peerAvatar,
                    isPeerVerified: _isPeerVerified,
                    isGroup: _isGroup,
                  );
                  if (res == 'search') {
                    if (mounted) setState(() => _showSearchBar = true);
                  } else if (res == 'cleared') {
                    if (mounted) {
                      setState(() => _messages.clear());
                      _fetchMessages();
                    }
                  }
                } else if (val == 'theme') {
                  ChatWallpaperSheet.show(
                    context,
                    conversationId: _conversationId,
                    peerId: _peerId.isNotEmpty ? _peerId : widget.peerId,
                    initialTabIndex: 0,
                  );
                } else if (val == 'wallpaper') {
                  ChatWallpaperSheet.show(
                    context,
                    conversationId: _conversationId,
                    peerId: _peerId.isNotEmpty ? _peerId : widget.peerId,
                    initialTabIndex: 1,
                  );
                } else if (val == 'profile') {
                  ProfileScreen.open(context, userId: widget.peerId);
                } else if (val == 'block') {
                  final ok = _iBlockedPeer
                      ? await SocialGraphService.instance
                          .unblockUser(widget.peerId)
                      : await SocialGraphService.instance
                          .blockUser(widget.peerId);
                  if (ok) await _fetchPolicyAndRequestState();
                } else if (val == 'report') {
                  await SocialGraphService.instance.showReportSheet(
                    context,
                    targetType: 'user',
                    targetId: widget.peerId,
                    reportedUserId: widget.peerId,
                    targetLabel: '@${widget.peerUsername}',
                  );
                }
              },
              itemBuilder: (_) {
                final threadKey = widget.conversationId.isNotEmpty
                    ? widget.conversationId
                    : 'direct_${widget.peerId}';
                final isLocked =
                    ChatLockService.instance.isChatLocked(threadKey);
                final itemTextColor =
                    isDark ? Colors.white : ZevColors.deepNavy;

                Widget buildMenuRow(
                  IconData icon,
                  String title,
                  Color color, {
                  bool isEmoji = false,
                  String emoji = '',
                  Color? customTextColor,
                }) {
                  return Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: color.withValues(alpha: 0.30),
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: isEmoji
                              ? Text(emoji, style: const TextStyle(fontSize: 14))
                              : Icon(icon, size: 16, color: color),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        title,
                        style: TextStyle(
                          color: customTextColor ?? itemTextColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  );
                }

                return [
                  PopupMenuItem(
                    value: 'details',
                    child: buildMenuRow(
                      Icons.info_outline_rounded,
                      'Chat Details & Settings',
                      isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'theme',
                    child: buildMenuRow(
                      Icons.palette_rounded,
                      'Chat Theme & Colors',
                      isCustomTheme ? activeChatTheme.primaryAccent : const Color(0xFF8B5CF6),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'wallpaper',
                    child: buildMenuRow(
                      Icons.wallpaper_rounded,
                      'Chat Wallpaper',
                      const Color(0xFF06B6D4),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'ghost_mode',
                    child: buildMenuRow(
                      Icons.visibility_off_rounded,
                      ZevGhostModeService.instance.isGhostModeEnabled
                          ? 'Disable Ghost Mode'
                          : 'Ghost Mode (Incognito)',
                      const Color(0xFF6366F1),
                      isEmoji: true,
                      emoji: '👻',
                      customTextColor: ZevGhostModeService.instance.isGhostModeEnabled
                          ? const Color(0xFF6366F1)
                          : null,
                    ),
                  ),
                  if (_scheduledCount > 0)
                    PopupMenuItem(
                      value: 'scheduled',
                      child: buildMenuRow(
                        Icons.schedule_rounded,
                        'Scheduled Messages ($_scheduledCount)',
                        const Color(0xFF38BDF8),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'lock',
                    child: buildMenuRow(
                      isLocked ? Icons.lock_open_rounded : Icons.lock_rounded,
                      isLocked ? 'Unlock Chat' : 'Lock Chat (Face ID / PIN)',
                      ZevColors.primaryBlue,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'profile',
                    child: buildMenuRow(
                      Icons.person_outline_rounded,
                      'View Profile',
                      isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                  PopupMenuDivider(
                    height: 1,
                  ),
                  PopupMenuItem(
                    value: 'block',
                    child: buildMenuRow(
                      Icons.block_rounded,
                      _iBlockedPeer ? 'Unblock User' : 'Block User',
                      _iBlockedPeer ? ZevColors.secondaryBlue : ZevColors.errorRed,
                      customTextColor: _iBlockedPeer ? ZevColors.secondaryBlue : ZevColors.errorRed,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'report',
                    child: buildMenuRow(
                      Icons.flag_outlined,
                      'Report User',
                      ZevColors.errorRed,
                      customTextColor: ZevColors.errorRed,
                    ),
                  ),
                ];
              },
          ),
        ],
        if (widget.onCloseEmbedded != null)
          IconButton(
            tooltip: 'Close Chat',
            icon: const Icon(
              Icons.close_rounded,
              color: ZevColors.textMuted,
              size: 22,
            ),
            onPressed: widget.onCloseEmbedded,
          ),
      ],
    );
  }

  Widget _buildInChatSearchBar() {
    final isDark = ZevColors.isThemeDark(context);
    return Container(
      color: isDark ? const Color(0xFF131927) : Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A2234) : ZevColors.softSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: ZevColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _onSearchQueryChanged,
                    autofocus: true,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search in conversation...',
                      hintStyle: TextStyle(
                        color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                if (_isSearching)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: isDark ? const Color(0xFF94A3B8) : null,
                    ),
                    onPressed: () {
                      setState(() {
                        _showSearchBar = false;
                        _searchCtrl.clear();
                        _searchHits = [];
                      });
                    },
                  ),
              ],
            ),
          ),
          if (_searchHits.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 6),
                itemCount: _searchHits.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final hit = _searchHits[idx];
                  return ActionChip(
                    backgroundColor:
                        isDark ? const Color(0xFF1A2234) : ZevColors.softSurface,
                    label: Text(
                      hit.messageText.isNotEmpty
                          ? hit.messageText
                          : (hit.fileName ?? 'Attachment'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                      ),
                    ),
                    onPressed: () => _jumpToMessage(hit.id),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMessageRequestBanner() {
    final isDark = ZevColors.isThemeDark(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ZevColors.primaryBlue.withValues(alpha: isDark ? 0.6 : 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '@${widget.peerUsername} wants to send you a message',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'They will only see that you read their message once you accept or reply.',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    await ChatService.instance.respondMessageRequest(
                      conversationId: _conversationId,
                      accept: false,
                    );
                    if (mounted) {
                      if (widget.isEmbedded) {
                        widget.onCloseEmbedded?.call();
                      } else if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ZevColors.errorRed,
                  ),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () async {
                    await ChatService.instance.respondMessageRequest(
                      conversationId: _conversationId,
                      accept: true,
                    );
                    if (mounted) setState(() => _hasPendingRequest = false);
                  },
                  child: const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTypingRow() {
    final isDark = ZevColors.isThemeDark(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131927) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
            ),
          ),
          child: Text(
            _isGroup && _typingUsername.isNotEmpty
                ? '@$_typingUsername is typing...'
                : 'Typing...',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: ZevColors.secondaryBlue,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBlockedOrRestrictedFooter() {
    final isDark = ZevColors.isThemeDark(context);
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        color: isDark ? const Color(0xFF131927) : Colors.white,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _iBlockedPeer
                  ? 'You blocked @${widget.peerUsername}. Unblock to message.'
                  : (_isBlocked
                      ? 'You cannot reply to this conversation.'
                      : 'This account limits who can send direct messages.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
              ),
            ),
            if (_iBlockedPeer) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final ok = await SocialGraphService.instance
                      .unblockUser(widget.peerId);
                  if (ok) await _fetchPolicyAndRequestState();
                },
                child: const Text('Unblock'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBroadcastChannelFooter() {
    final isDark = ZevColors.isThemeDark(context);
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          border: Border(
            top: BorderSide(
              color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
            ),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.campaign_rounded,
              color: ZevColors.secondaryBlue,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Broadcast Channel • Only administrators can post',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _isMuted = !_isMuted);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _isMuted
                          ? 'Notifications muted for this channel'
                          : 'Notifications enabled for this channel',
                    ),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1A2234) : ZevColors.softSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isMuted
                          ? Icons.notifications_off_rounded
                          : Icons.notifications_active_rounded,
                      size: 15,
                      color: _isMuted
                          ? (isDark ? const Color(0xFF64748B) : ZevColors.textMuted)
                          : ZevColors.primaryBlue,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isMuted ? 'Muted' : 'Mute',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _isMuted
                            ? (isDark ? const Color(0xFF64748B) : ZevColors.textMuted)
                            : ZevColors.primaryBlue,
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
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _buildDateSeparator(DateTime date) {
    final isDark = ZevColors.isThemeDark(context);
    final now = DateTime.now();
    String text;
    if (_isSameDay(date, now)) {
      text = 'Today';
    } else if (_isSameDay(date, now.subtract(const Duration(days: 1)))) {
      text = 'Yesterday';
    } else {
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      text =
          '${date.day} ${months[date.month - 1]}${date.year != now.year ? ' ${date.year}' : ''}';
    }

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1A2234) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            width: 1.5,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
          ),
        ),
      ),
    );
  }

  void _startCallWithPeer({required bool isVideo}) {
    if (!ZevRtcService.isCallSystemActive) {
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: const [
              Icon(Icons.hourglass_top_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Calling is undergoing infrastructure upgrades and will return soon! 🚀',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
          backgroundColor: ZevColors.deepNavy,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    if (widget.peerId.isEmpty) return;
    HapticFeedback.lightImpact();
    unawaited(ZevRtcService.instance.ensureCallPermissionsUpfront(isVideo: isVideo));
    CallScreen.startOutgoing(
      context,
      peerId: widget.peerId,
      peerUsername: widget.peerUsername,
      peerFullName: widget.peerFullName,
      peerAvatar: widget.peerAvatar,
      isPeerVerified: widget.isPeerVerified,
      conversationId: _conversationId.isNotEmpty ? _conversationId : null,
      isVideo: isVideo,
    );
  }

  Widget _buildCallLogBubble(DirectMessageModel msg, bool isMine) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isVideo = msg.isVideoCall;
    final isMissed = msg.isMissedCall;
    final isDeclined = msg.isDeclinedCall;
    final durationSec = msg.callDurationSeconds;

    final Color badgeBg;
    final Color iconColor;
    final IconData callIcon;
    final String titleText;
    final String subtitleText;

    if (isMissed) {
      badgeBg = isDark ? const Color(0xFF451A1A) : const Color(0xFFFEE2E2);
      iconColor = const Color(0xFFEF4444);
      callIcon = isVideo
          ? Icons.missed_video_call_rounded
          : (isMine ? Icons.call_made_rounded : Icons.phone_missed_rounded);
      titleText = isMine
          ? (isVideo ? 'Unanswered Video Call' : 'Unanswered Audio Call')
          : (isVideo ? 'Missed Video Call' : 'Missed Audio Call');
      subtitleText = isMine ? 'No answer' : 'Tap to call back';
    } else if (isDeclined) {
      badgeBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      iconColor = isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted;
      callIcon = isVideo ? Icons.videocam_off_rounded : Icons.call_end_rounded;
      titleText = isVideo ? 'Declined Video Call' : 'Declined Audio Call';
      subtitleText = 'Declined';
    } else if (durationSec > 0) {
      badgeBg = isVideo
          ? (isDark ? const Color(0xFF1E1B4B) : const Color(0xFFEEF2FF))
          : (isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5));
      iconColor = isVideo ? const Color(0xFF818CF8) : const Color(0xFF10B981);
      callIcon = isVideo
          ? Icons.videocam_rounded
          : (isMine ? Icons.call_made_rounded : Icons.call_received_rounded);
      titleText = isVideo ? 'Video Call' : 'Audio Call';
      final m = durationSec ~/ 60;
      final s = durationSec % 60;
      final durStr = m > 0 ? '${m}m ${s}s' : '${s}s';
      subtitleText = '$durStr • ${isMine ? "Outgoing" : "Incoming"}';
    } else {
      badgeBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      iconColor = isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted;
      callIcon = isVideo ? Icons.videocam_off_rounded : Icons.call_end_rounded;
      titleText = isVideo ? 'Cancelled Video Call' : 'Cancelled Audio Call';
      subtitleText = 'Cancelled';
    }

    final timeStr = _formatTime(msg.createdAt);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: Center(
        child: GestureDetector(
          onLongPress: () => _showMessageActionMenu(msg, isMine),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 340),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF131927) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isMissed
                    ? (isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFECACA))
                    : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _startCallWithPeer(isVideo: isVideo),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Icon(callIcon, color: iconColor, size: 21),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              titleText,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: isMissed
                                    ? const Color(0xFFEF4444)
                                    : (isDark
                                        ? const Color(0xFFF8FAFC)
                                        : ZevColors.deepNavy),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    subtitleText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isMissed
                                          ? (isDark
                                              ? const Color(0xFFF87171)
                                              : const Color(0xFFDC2626))
                                          : (isDark
                                              ? const Color(0xFF94A3B8)
                                              : ZevColors.textSecondary),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '• $timeStr',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: isDark
                                        ? const Color(0xFF64748B)
                                        : ZevColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _startCallWithPeer(isVideo: isVideo),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5.5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF00D4FF).withValues(alpha: 0.15)
                                : ZevColors.primaryBlue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isVideo
                                    ? Icons.videocam_rounded
                                    : Icons.call_rounded,
                                size: 13,
                                color: isDark
                                    ? const Color(0xFF38BDF8)
                                    : ZevColors.primaryBlue,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Call back',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : ZevColors.primaryBlue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReactionChips(
    DirectMessageModel msg,
    List<MessageReactionSummary> reactions,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 7,
        vertical: 2.5,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2234) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: reactions.map((r) {
          return GestureDetector(
            onTap: () => _toggleReaction(msg, r.emoji),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5),
              child: Text(
                r.count > 1 ? '${r.emoji} ${r.count}' : r.emoji,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight:
                      r.reactedByMe ? FontWeight.w800 : FontWeight.w600,
                  color: r.reactedByMe
                      ? (isDark ? const Color(0xFF38BDF8) : ZevColors.secondaryBlue)
                      : (isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _showGiftPickerSheet() {
    final effectivePeer = _isGroup ? '' : _peerId;
    if (effectivePeer.isEmpty && !_isGroup) return;

    ZevGiftPickerSheet.show(
      context,
      peerId: effectivePeer,
      peerUsername: _peerUsername,
      peerFullName: _peerFullName,
      peerAvatar: _peerAvatar,
      conversationId: _conversationId,
      onGiftSent: (gift, loveNote) {
        _sendGiftMessage(gift, loveNote);
      },
    );
  }

  Future<void> _sendGiftMessage(ZevGiftModel gift, String? loveNote) async {
    final myId = ChatService.instance.currentUserId;
    if (myId == null) return;

    final giftPayload = {
      'gift_id': gift.id,
      'gift_name': gift.name,
      'gift_name_fa': gift.nameFa,
      'icon_emoji': gift.iconEmoji,
      'coins': gift.coinPrice,
      'receiver_coins': gift.creatorEarnedCoins,
      'love_note': loveNote,
      'animation_type': gift.animationType,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    final giftJson = jsonEncode(giftPayload);

    final replyId = _replyingTo?.id;
    if (_replyingTo != null) {
      setState(() => _replyingTo = null);
    }

    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final effectivePeer = _isGroup ? '' : _peerId;

    final optimistic = DirectMessageModel(
      id: tempId,
      conversationId: _conversationId,
      senderId: myId,
      receiverId: effectivePeer,
      messageText: '🎁 Gift: ${gift.name} (${gift.coinPrice} coins)',
      messageType: 'gift',
      attachmentType: 'gift',
      attachmentUrl: giftJson,
      replyToMessageId: replyId,
      createdAt: DateTime.now().toUtc(),
      localSendState: 'sending',
    );

    setState(() => _messages.insert(0, optimistic));
    _scrollToBottom();
    _triggerGiftExplosion(gift, loveNote: loveNote, senderName: 'You');
    HapticFeedback.heavyImpact();

    try {
      final result = await ChatService.instance.sendMessage(
        conversationId: _conversationId,
        isGroup: _isGroup,
        peerId: effectivePeer,
        messageText: '🎁 Gift: ${gift.name} (${gift.coinPrice} coins)',
        messageType: 'gift',
        attachmentType: 'gift',
        attachmentUrl: giftJson,
        replyToMessageId: replyId,
        existingTempId: tempId,
        isPeerOnline: _isPeerOnline,
      );

      if (mounted) {
        setState(() {
          _messages.removeWhere((m) => m.id == tempId || m.id == result.id);
          _messages.insert(0, result);
        });
      }
    } catch (e) {
      debugPrint('[Chat] Error sending gift message: $e');
      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == tempId);
          if (idx != -1) {
            _messages[idx] = optimistic.copyWith(localSendState: 'failed');
          }
        });
      }
    }
  }

  void _showCreatePollSheet() {
    CreatePollSheet.show(
      context,
      onPollCreated: (pollData) => _sendPoll(pollData),
    );
  }

  Future<void> _sendPoll(Map<String, dynamic> pollData) async {
    final myId = ChatService.instance.currentUserId;
    if (myId == null) return;

    final question = pollData['question']?.toString() ?? 'Poll';
    final pollJson = jsonEncode(pollData);

    final replyId = _replyingTo?.id;
    if (_replyingTo != null) {
      setState(() => _replyingTo = null);
    }

    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final effectivePeer = _isGroup ? '' : _peerId;

    final optimistic = DirectMessageModel(
      id: tempId,
      conversationId: _conversationId,
      senderId: myId,
      receiverId: effectivePeer,
      messageText: '📊 $question',
      messageType: 'poll',
      attachmentType: 'poll',
      attachmentUrl: pollJson,
      replyToMessageId: replyId,
      createdAt: DateTime.now().toUtc(),
      localSendState: 'sending',
    );

    setState(() => _messages.insert(0, optimistic));
    _scrollToBottom();
    HapticFeedback.lightImpact();

    try {
      final result = await ChatService.instance.sendMessage(
        conversationId: _conversationId,
        isGroup: _isGroup,
        peerId: effectivePeer,
        messageText: '📊 $question',
        messageType: 'poll',
        attachmentType: 'poll',
        attachmentUrl: pollJson,
        replyToMessageId: replyId,
        existingTempId: tempId,
        isPeerOnline: _isPeerOnline,
      );

      if (mounted) {
        setState(() {
          _messages.removeWhere((m) => m.id == tempId || m.id == result.id);
          _messages.insert(0, result);
        });
      }
    } catch (e) {
      debugPrint('[Chat] Error sending poll: $e');
      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == tempId);
          if (idx != -1) {
            _messages[idx] = optimistic.copyWith(localSendState: 'failed');
          }
        });
      }
    }
  }

  Future<void> _votePoll(DirectMessageModel msg, int optionIndex) async {
    final myId = ChatService.instance.currentUserId;
    if (myId == null) return;

    final pollData = msg.pollData;
    if (pollData == null) return;

    final allowMultiple = pollData['allow_multiple'] == true;
    final options = List<Map<String, dynamic>>.from(
      (pollData['options'] as List).map((o) => Map<String, dynamic>.from(o as Map)),
    );

    if (optionIndex < 0 || optionIndex >= options.length) return;

    final targetOption = options[optionIndex];
    final voters = List<String>.from(targetOption['voter_ids'] ?? []);

    if (voters.contains(myId)) {
      voters.remove(myId);
    } else {
      if (!allowMultiple) {
        for (final opt in options) {
          final optVoters = List<String>.from(opt['voter_ids'] ?? []);
          optVoters.remove(myId);
          opt['voter_ids'] = optVoters;
        }
      }
      voters.add(myId);
    }
    targetOption['voter_ids'] = voters;
    pollData['options'] = options;

    final updatedJson = jsonEncode(pollData);

    // Update locally immediately
    final idx = _messages.indexWhere((m) => m.id == msg.id);
    if (idx != -1) {
      setState(() {
        _messages[idx] = _messages[idx].copyWith(attachmentUrl: updatedJson);
      });
      ChatCacheService.instance.addMessage(_conversationId, _messages[idx]);
    }

    // Broadcast in realtime
    try {
      _chatChannel?.sendBroadcastMessage(
        event: 'poll_vote_sync',
        payload: {
          'message_id': msg.id,
          'poll_data': updatedJson,
        },
      );
    } catch (_) {}

    // Persist to Supabase
    try {
      await Supabase.instance.client
          .from('direct_messages')
          .update({'attachment_url': updatedJson})
          .eq('id', msg.id);
    } catch (e) {
      debugPrint('[Poll] Supabase vote persist notice: $e');
    }
  }

  void _showGroupMemberActions(String userId, GroupMemberInfo? member) {
    if (member == null) {
      if (userId.isNotEmpty) ProfileScreen.open(context, userId: userId);
      return;
    }
    final myId = ChatService.instance.currentUserId ?? '';
    final myMember = _groupDetails?.members.firstWhere(
      (m) => m.userId == myId,
      orElse: () => GroupMemberInfo(
        userId: myId,
        username: '',
        fullName: '',
        avatarUrl: '',
        isVerified: false,
        role: 'member',
        joinedAt: DateTime.now(),
      ),
    );
    final isMeAdmin = myMember?.isAdmin == true;
    final isMeOwner = myMember?.isOwner == true;

    ZevGroupMemberQuickSheet.show(
      context,
      conversationId: _conversationId,
      member: member,
      amIAdmin: isMeAdmin,
      isOwner: isMeOwner,
      onMemberUpdated: () {
        _fetchGroupDetails();
      },
      onMention: (mention) {
        final text = _textCtrl.text;
        final sel = _textCtrl.selection;
        if (sel.isValid && sel.start >= 0) {
          final newText = text.replaceRange(sel.start, sel.end, mention);
          _textCtrl.value = TextEditingValue(
            text: newText,
            selection:
                TextSelection.collapsed(offset: sel.start + mention.length),
          );
        } else {
          _textCtrl.value = TextEditingValue(
            text: text + mention,
            selection:
                TextSelection.collapsed(offset: text.length + mention.length),
          );
        }
        _textFocusNode.requestFocus();
      },
    );
  }

  Widget _buildGroupSenderHeader(
    DirectMessageModel msg,
    GroupMemberInfo? senderInfo,
    bool isDark,
  ) {
    if (senderInfo == null) return const SizedBox.shrink();

    final colors = [
      const Color(0xFF38BDF8),
      const Color(0xFF34D399),
      const Color(0xFFF472B6),
      const Color(0xFFA78BFA),
      const Color(0xFFFB923C),
      const Color(0xFFFBBF24),
      const Color(0xFF2DD4BF),
      const Color(0xFF60A5FA),
    ];
    final colorIdx = msg.senderId.hashCode.abs() % colors.length;
    final nameColor = colors[colorIdx];

    final displayName = senderInfo.name.trim().isNotEmpty
        ? senderInfo.name.trim()
        : (senderInfo.username.trim().isNotEmpty
            ? '@${senderInfo.username.trim()}'
            : 'Member');

    final bool isOwner = senderInfo.isOwner;
    final bool isAdmin = senderInfo.isAdmin;

    return GestureDetector(
      onTap: () => _showGroupMemberActions(msg.senderId, senderInfo),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                  color: nameColor,
                ),
              ),
            ),
            if (isOwner) ...[
              const SizedBox(width: 5),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.amber.withValues(alpha: 0.35),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('👑', style: TextStyle(fontSize: 9)),
                    SizedBox(width: 2.5),
                    Text(
                      'Owner',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (isAdmin) ...[
              const SizedBox(width: 5),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF2563EB)],
                  ),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.blue.withValues(alpha: 0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_rounded, size: 9, color: Colors.white),
                    SizedBox(width: 2.5),
                    Text(
                      'Admin',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPollBubble(
    DirectMessageModel msg,
    bool isMine,
    List<MessageReactionSummary> reactions,
    bool isSameSenderBelow,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final senderInfo = _isGroup ? _memberById[msg.senderId] : null;
    final senderAvatar =
        _isGroup ? (senderInfo?.avatarUrl ?? '') : widget.peerAvatar;

    return Padding(
      padding: EdgeInsets.only(
          bottom: reactions.isNotEmpty ? 22 : (isSameSenderBelow ? 3 : 7)),
      child: GestureDetector(
        onLongPress: () => _showMessageActionMenu(msg, isMine),
        onDoubleTap: () => _toggleReaction(msg, '❤️'),
        child: Row(
          mainAxisAlignment:
              isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_isGroup && !isMine) ...[
              GestureDetector(
                onTap: () => _showGroupMemberActions(msg.senderId, senderInfo),
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor:
                      isDark ? const Color(0xFF1E293B) : ZevColors.border,
                  backgroundImage: senderAvatar.isNotEmpty
                      ? CachedNetworkImageProvider(senderAvatar)
                      : null,
                  child: senderAvatar.isEmpty
                      ? Icon(
                          Icons.person,
                          size: 14,
                          color: isDark
                              ? const Color(0xFF64748B)
                              : ZevColors.textMuted,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Stack(
              clipBehavior: Clip.none,
              children: [
                PollMessageBubble(
                  pollData: msg.pollData!,
                  currentUserId: ChatService.instance.currentUserId ?? '',
                  isMe: isMine,
                  timeText: _formatTime(msg.createdAt),
                  statusIcon: isMine ? _buildTickStatus(msg) : null,
                  onVote: (optIdx) => _votePoll(msg, optIdx),
                ),
                if (reactions.isNotEmpty)
                  Positioned(
                    bottom: -10,
                    right: isMine ? 8 : null,
                    left: isMine ? null : 8,
                    child: _buildReactionChips(msg, reactions, isDark),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGiftBubble(
    DirectMessageModel msg,
    bool isMine,
    List<MessageReactionSummary> reactions,
    bool isSameSenderBelow,
  ) {
    final data = msg.giftData!;
    final giftId = data['gift_id']?.toString() ?? '';
    final giftModel = ZevGiftCatalog.findById(giftId);

    return Padding(
      padding: EdgeInsets.only(
        bottom: reactions.isNotEmpty ? 22 : (isSameSenderBelow ? 3 : 7),
      ),
      child: Row(
        mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          ZevGiftBubble(
            giftData: data,
            isMine: isMine,
            createdAt: msg.createdAt,
            status: msg.status,
            onReplayAnimation: () {
              if (giftModel != null) {
                _triggerGiftExplosion(
                  giftModel,
                  loveNote: data['love_note']?.toString(),
                  senderName: isMine
                      ? 'You'
                      : (_peerFullName.isNotEmpty ? _peerFullName : '@$_peerUsername'),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
    DirectMessageModel msg,
    bool isMine,
    List<MessageReactionSummary> reactions,
    DirectMessageModel? parentMsg, {
    bool isSameSenderBelow = false,
  }) {
    if (msg.isCallLog) {
      return _buildCallLogBubble(msg, isMine);
    }
    if (msg.isPoll && msg.pollData != null) {
      return _buildPollBubble(msg, isMine, reactions, isSameSenderBelow);
    }
    if (msg.isGift && msg.giftData != null) {
      return _buildGiftBubble(msg, isMine, reactions, isSameSenderBelow);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeChatTheme = ChatThemeService.instance.getTheme(
      _conversationId,
      peerId: _peerId.isNotEmpty ? _peerId : widget.peerId,
    );
    final type = msg.effectiveType;
    final isSticker = type == 'sticker' ||
        msg.messageType == 'sticker' ||
        msg.attachmentType == 'sticker' ||
        (msg.attachmentUrl != null &&
            (msg.attachmentUrl!.toLowerCase().endsWith('.tgs') ||
                msg.attachmentUrl!.contains('/stikers/') ||
                msg.attachmentUrl!.contains('/stickers/') ||
                msg.attachmentUrl!.startsWith('telegram://')));
    final isVideoNote = type == 'video_note' ||
        msg.messageType == 'video_note' ||
        msg.attachmentType == 'video_note' ||
        (msg.fileName != null &&
            msg.fileName!.toLowerCase().startsWith('videonote'));
    final isViewOnce = msg.attachmentType == 'view_once' ||
        (msg.fileName != null && msg.fileName!.startsWith('view_once'));
    final bool isMediaOnly = (type == 'image' || type == 'video') &&
        ((msg.attachmentUrl ?? '').isNotEmpty || (msg.localFilePath ?? '').isNotEmpty) &&
        msg.messageText.trim().isEmpty &&
        !msg.isDeletedForEveryone;
    final bool isShortTextInline = (msg.attachmentUrl == null || msg.attachmentUrl!.isEmpty) &&
        (msg.localFilePath == null || msg.localFilePath!.isEmpty) &&
        !msg.isDeletedForEveryone &&
        parentMsg == null &&
        !msg.isForwarded &&
        (type == 'text' || type.isEmpty) &&
        !msg.messageText.contains('\n') &&
        msg.messageText.length <= 40 &&
        _extractPhoneNumbers(msg.messageText).isEmpty;
    final isTransparentMedia = isSticker || isVideoNote || isViewOnce || isMediaOnly;
    final isAudio = type == 'audio';
    final isHighlighted = _highlightedMsgId == msg.id;
    final senderInfo = _isGroup ? _memberById[msg.senderId] : null;
    final senderAvatar =
        _isGroup ? (senderInfo?.avatarUrl ?? '') : widget.peerAvatar;

    // Dedicated clean layout for live animated stickers without container constraints
    if (isSticker) {
      return Padding(
        padding: EdgeInsets.only(
            bottom: reactions.isNotEmpty ? 22 : (isSameSenderBelow ? 3 : 7)),
        child: GestureDetector(
          onLongPress: () => _showMessageActionMenu(msg, isMine),
          onDoubleTap: () => _toggleReaction(msg, '❤️'),
          child: Row(
            mainAxisAlignment:
                isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_isGroup && !isMine) ...[
                GestureDetector(
                  onTap: () =>
                      _showGroupMemberActions(msg.senderId, senderInfo),
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                    backgroundImage: senderAvatar.isNotEmpty
                        ? CachedNetworkImageProvider(senderAvatar)
                        : null,
                    child: senderAvatar.isEmpty
                        ? Icon(
                            Icons.person,
                            size: 14,
                            color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ZevAnimatedStickerBubble(
                    stickerUrl: msg.attachmentUrl ?? '',
                    emojiFallback: msg.messageText.isNotEmpty
                        ? msg.messageText
                        : '⚡',
                    isMine: isMine,
                    timeText: _formatTime(msg.createdAt),
                    sendState: msg.localSendState,
                    isRead: msg.isRead,
                    isDelivered: msg.isDelivered,
                    isPeerOnline: _isPeerOnline,
                    onTap: () => _showStickerDetailsModal(msg),
                  ),
                  if (reactions.isNotEmpty)
                    Positioned(
                      bottom: -10,
                      right: isMine ? 8 : null,
                      left: isMine ? null : 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1A2234) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: reactions.map((r) {
                            return GestureDetector(
                              onTap: () => _toggleReaction(msg, r.emoji),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 2.5),
                                child: Text(
                                  r.count > 1
                                      ? '${r.emoji} ${r.count}'
                                      : r.emoji,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: r.reactedByMe
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: r.reactedByMe
                                        ? (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                                        : (isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // Dedicated clean layout for circular video notes (Telegram style)
    if (isVideoNote) {
      return Padding(
        padding: EdgeInsets.only(
            bottom: reactions.isNotEmpty ? 22 : (isSameSenderBelow ? 3 : 7)),
        child: GestureDetector(
          onLongPress: () => _showMessageActionMenu(msg, isMine),
          onDoubleTap: () => _toggleReaction(msg, '❤️'),
          child: Row(
            mainAxisAlignment:
                isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_isGroup && !isMine) ...[
                GestureDetector(
                  onTap: () {
                    if (msg.senderId.isNotEmpty) {
                      ProfileScreen.open(context, userId: msg.senderId);
                    }
                  },
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                    backgroundImage: senderAvatar.isNotEmpty
                        ? CachedNetworkImageProvider(senderAvatar)
                        : null,
                    child: senderAvatar.isEmpty
                        ? Icon(
                            Icons.person,
                            size: 14,
                            color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Column(
                crossAxisAlignment:
                    isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: VideoNoteBubblePlayer(
                      videoUrl: msg.attachmentUrl ?? '',
                      localFilePath: msg.localFilePath,
                      isMine: isMine,
                      messageId: msg.id,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatTime(msg.createdAt),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                        ),
                      ),
                      if (isMine && !msg.isDeletedForEveryone) ...[
                        const SizedBox(width: 4),
                        _buildTickStatus(msg),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
          bottom: reactions.isNotEmpty ? 16 : (isSameSenderBelow ? 2.5 : 7)),
      child: GestureDetector(
        onLongPress: () => _showMessageActionMenu(msg, isMine),
        onDoubleTap: () => _toggleReaction(msg, '❤️'),
        child: Row(
          mainAxisAlignment:
              isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_isGroup && !isMine) ...[
              GestureDetector(
                onTap: () => _showGroupMemberActions(msg.senderId, senderInfo),
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                  backgroundImage: senderAvatar.isNotEmpty
                      ? CachedNetworkImageProvider(senderAvatar)
                      : null,
                  child: senderAvatar.isEmpty
                      ? Icon(
                          Icons.person,
                          size: 14,
                          color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  constraints: isTransparentMedia
                      ? BoxConstraints(
                          maxWidth: isSticker
                              ? (kIsWeb ? 190.0 : 175.0)
                              : (isViewOnce ? 250.0 : (kIsWeb ? 340.0 : 280.0)),
                        )
                      : (isShortTextInline
                          ? BoxConstraints(
                              maxWidth: kIsWeb
                                  ? 360.0
                                  : MediaQuery.of(context).size.width * 0.78,
                              minWidth: 0,
                            )
                          : BoxConstraints(
                              maxWidth: kIsWeb
                                  ? 360.0
                                  : (MediaQuery.of(context).size.width * 0.76).clamp(200.0, 340.0),
                              minWidth: isAudio ? 240 : 0,
                            )),
                  padding: isTransparentMedia
                      ? EdgeInsets.zero
                      : (isAudio
                          ? const EdgeInsets.fromLTRB(10, 8, 10, 8)
                          : (isShortTextInline
                              ? const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                )
                              : (msg.attachmentUrl != null && !msg.isDeletedForEveryone
                                  ? const EdgeInsets.all(5)
                                  : const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    )))),
                  decoration: isTransparentMedia
                      ? const BoxDecoration(color: Colors.transparent)
                      : (isMine
                          ? BoxDecoration(
                              gradient: msg.isDeletedForEveryone
                                  ? null
                                  : (isDark
                                      ? activeChatTheme.outgoingGradientDark
                                      : activeChatTheme.outgoingGradientLight),
                              color: msg.isDeletedForEveryone
                                  ? (isDark
                                      ? const Color(0xFF1A2234)
                                      : Colors.white.withValues(alpha: 0.75))
                                  : null,
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(18),
                                topRight: const Radius.circular(18),
                                bottomLeft: const Radius.circular(18),
                                bottomRight: Radius.circular(isSameSenderBelow ? 18 : 4),
                              ),
                              border: Border.all(
                                color: isHighlighted
                                    ? ZevColors.warningAmber
                                    : (isDark
                                        ? activeChatTheme.bubbleBorderDark
                                        : activeChatTheme.bubbleBorderLight),
                                width: isHighlighted ? 2.0 : 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: isDark
                                      ? Colors.black.withValues(alpha: 0.25)
                                      : activeChatTheme.primaryAccent.withValues(alpha: 0.2),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            )
                          : BoxDecoration(
                              color: isDark
                                  ? activeChatTheme.incomingBgDark
                                  : activeChatTheme.incomingBgLight,
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(18),
                                topRight: const Radius.circular(18),
                                bottomLeft: Radius.circular(isSameSenderBelow ? 18 : 4),
                                bottomRight: const Radius.circular(18),
                              ),
                              border: Border.all(
                                color: isHighlighted
                                    ? ZevColors.warningAmber
                                    : (isDark
                                        ? activeChatTheme.bubbleBorderDark
                                        : activeChatTheme.bubbleBorderLight),
                                width: isHighlighted ? 2.0 : 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                      alpha: isDark ? 0.3 : 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            )),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: isMine
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      if (_isGroup && !isMine)
                        _buildGroupSenderHeader(msg, senderInfo, isDark),
                      if (msg.isForwarded && !msg.isDeletedForEveryone)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.forward_rounded,
                                size: 12,
                                color: isMine
                                    ? Colors.white.withValues(alpha: 0.85)
                                    : (isDark
                                        ? const Color(0xFF64748B)
                                        : ZevColors.textMuted),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Forwarded',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontStyle: FontStyle.italic,
                                  color: isMine
                                      ? Colors.white.withValues(alpha: 0.85)
                                      : (isDark
                                          ? const Color(0xFF64748B)
                                          : ZevColors.textMuted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (parentMsg != null && !msg.isDeletedForEveryone)
                        GestureDetector(
                          onTap: () => _jumpToMessage(parentMsg.id),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? Colors.white.withValues(alpha: 0.18)
                                  : (isDark
                                      ? const Color(0xFF1A2234)
                                      : ZevColors.softSurface),
                              borderRadius: BorderRadius.circular(10),
                              border: Border(
                                left: BorderSide(
                                  color: isMine
                                      ? Colors.white
                                      : (isDark
                                          ? const Color(0xFF38BDF8)
                                          : ZevColors.primaryBlue),
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Text(
                              parentMsg.messageText.isNotEmpty
                                  ? parentMsg.messageText
                                  : (parentMsg.fileName ?? 'Attachment'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize:
                                    ZevTextScaleService.instance.scale(11.5),
                                color: isMine
                                    ? Colors.white.withValues(alpha: 0.92)
                                    : (isDark
                                        ? const Color(0xFF94A3B8)
                                        : ZevColors.textSecondary),
                              ),
                            ),
                          ),
                        ),

                      if (msg.isDeletedForEveryone)
                        Text(
                          'This message was deleted',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontStyle: FontStyle.italic,
                            color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                          ),
                        )
                      else ...[
                        if (msg.attachmentType == 'view_once' ||
                            (msg.fileName != null &&
                                msg.fileName!.startsWith('view_once'))) ...[
                          ViewOnceMessageCard(
                            message: msg,
                            isMine: isMine,
                            onOpened: () {
                              if (mounted) {
                                setState(() {
                                  _messages.removeWhere((m) => m.id == msg.id);
                                });
                              }
                            },
                          ),
                        ] else if (type == 'video_note' &&
                            ((msg.attachmentUrl ?? '').isNotEmpty ||
                                (msg.localFilePath ?? '').isNotEmpty)) ...[
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: 220,
                            ),
                            child: VideoNoteBubblePlayer(
                              videoUrl: msg.attachmentUrl ?? '',
                              localFilePath: msg.localFilePath,
                              isMine: isMine,
                              messageId: msg.id,
                            ),
                          ),
                        ] else if (type == 'sticker' &&
                            (msg.attachmentUrl ?? '').isNotEmpty) ...[
                          ZevAnimatedStickerBubble(
                            stickerUrl: msg.attachmentUrl!,
                            emojiFallback: msg.messageText.isNotEmpty
                                ? msg.messageText
                                : '⚡',
                            isMine: isMine,
                            timeText: _formatTime(msg.createdAt),
                            sendState: msg.localSendState,
                            isRead: msg.isRead,
                            isDelivered: msg.isDelivered,
                            isPeerOnline: _isPeerOnline,
                            onTap: () => _showStickerDetailsModal(msg),
                          ),
                        ] else if (type == 'image' &&
                            ((msg.attachmentUrl ?? '').isNotEmpty ||
                             (msg.localFilePath ?? '').isNotEmpty)) ...[
                          GestureDetector(
                            onTap: () {
                              if ((msg.attachmentUrl ?? '').isNotEmpty) {
                                _openFullScreenImage(msg.attachmentUrl!);
                              }
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: kIsWeb ? 340.0 : 280.0,
                                  maxHeight: 340.0,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if ((msg.attachmentUrl ?? '').isNotEmpty)
                                      CachedNetworkImage(
                                        imageUrl: msg.attachmentUrl!,
                                        fit: BoxFit.cover,
                                        memCacheWidth: 680,
                                        memCacheHeight: 680,
                                        placeholder: (_, _) => Container(
                                          width: kIsWeb ? 340.0 : 280.0,
                                          height: 200,
                                          color: ZevColors.border,
                                          child: const Center(
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        ),
                                        errorWidget: (context, url, error) =>
                                            Container(
                                          width: kIsWeb ? 340.0 : 280.0,
                                          height: 180,
                                          color: ZevColors.border,
                                          child: const Center(
                                            child: Icon(
                                              Icons.broken_image_rounded,
                                              color: ZevColors.textMuted,
                                            ),
                                          ),
                                        ),
                                      )
                                    else if (!kIsWeb &&
                                        msg.localFilePath != null &&
                                        File(msg.localFilePath!).existsSync())
                                      Image.file(
                                        File(msg.localFilePath!),
                                        fit: BoxFit.cover,
                                        width: kIsWeb ? 340.0 : 280.0,
                                        height: 220,
                                      )
                                    else
                                      Container(
                                        width: kIsWeb ? 340.0 : 280.0,
                                        height: 180,
                                        color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                                      ),
                                    if (msg.localSendState == 'sending')
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.55),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const SizedBox(
                                          width: 26,
                                          height: 26,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                          ),
                                        ),
                                      ),
                                    if (isMediaOnly)
                                      Positioned(
                                        bottom: 7,
                                        right: isMine ? 7 : null,
                                        left: isMine ? null : 7,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.54),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                _formatTime(msg.createdAt),
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              if (isMine && !msg.isDeletedForEveryone) ...[
                                                const SizedBox(width: 4),
                                                _buildTickStatus(msg, forceWhite: true),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (msg.messageText.isNotEmpty)
                            const SizedBox(height: 6),
                        ] else if (type == 'video' &&
                            ((msg.attachmentUrl ?? '').isNotEmpty ||
                             (msg.localFilePath ?? '').isNotEmpty)) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: kIsWeb ? 340.0 : 280.0,
                                    maxHeight: 260.0,
                                  ),
                                  child: VideoMessageBubblePlayer(
                                    videoUrl: msg.attachmentUrl ?? '',
                                    localFilePath: msg.localFilePath,
                                    isMine: isMine,
                                    isUploading: msg.localSendState == 'sending',
                                    fileSize: msg.fileSize,
                                  ),
                                ),
                                if (isMediaOnly)
                                  Positioned(
                                    bottom: 7,
                                    right: isMine ? 7 : null,
                                    left: isMine ? null : 7,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.54),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _formatTime(msg.createdAt),
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                          if (isMine && !msg.isDeletedForEveryone) ...[
                                            const SizedBox(width: 4),
                                            _buildTickStatus(msg, forceWhite: true),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (msg.messageText.isNotEmpty)
                            const SizedBox(height: 6),
                        ] else if (type == 'audio' &&
                            ((msg.attachmentUrl ?? '').isNotEmpty ||
                             (msg.localFilePath ?? '').isNotEmpty)) ...[
                          VoiceMessageBubblePlayer(
                            audioUrl: (msg.attachmentUrl != null && msg.attachmentUrl!.isNotEmpty)
                                ? msg.attachmentUrl!
                                : (msg.localFilePath ?? ''),
                            durationText: msg.messageText.isNotEmpty
                                ? msg.messageText
                                : '0:05',
                            isMine: isMine,
                            messageId: msg.id,
                            senderName: isMine
                                ? 'You'
                                : (widget.peerUsername.isNotEmpty
                                    ? widget.peerUsername
                                    : 'Peer'),
                            senderAvatar:
                                isMine ? '' : widget.peerAvatar,
                            conversationId: _conversationId,
                          ),
                        ] else if (type == 'file') ...[
                          FileMessageCard(
                            fileName: msg.fileName ?? 'Document',
                            fileSize: msg.fileSize,
                            url: msg.attachmentUrl,
                            isMine: isMine,
                            isUploading: msg.localSendState == 'sending',
                          ),
                        ] else if (type == 'location') ...[
                          _buildLocationBubbleCard(msg, isMine, isDark),
                        ] else if (type == 'contact') ...[
                          _buildContactBubbleCard(msg, isMine, isDark),
                        ] else if (type == 'event') ...[
                          _buildEventBubbleCard(msg, isMine, isDark),
                        ] else if (type == 'game_invite') ...[
                          GameInviteBubble(
                            message: msg,
                            isMine: isMine,
                            peerName: _peerFullName.isNotEmpty
                                ? _peerFullName
                                : _peerUsername,
                          ),
                        ] else if (type == 'post_share' ||
                            type == 'reel_share') ...[
                          SharedContentMessageCard(
                            message: msg,
                            isMine: isMine,
                          ),
                        ],

                        if (msg.messageText.isNotEmpty &&
                            !isAudio &&
                            type != 'sticker' &&
                            type != 'post_share' &&
                            type != 'reel_share' &&
                            type != 'location' &&
                            type != 'contact' &&
                            type != 'event' &&
                            type != 'game_invite')
                          if (isShortTextInline)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: Text(
                                    msg.messageText,
                                    style: TextStyle(
                                      fontSize: ZevTextScaleService.instance
                                          .scale(14.5),
                                      fontWeight: FontWeight.w600,
                                      color: isMine
                                          ? (isDark
                                              ? activeChatTheme.outgoingTextColorDark
                                              : activeChatTheme.outgoingTextColorLight)
                                          : (isDark
                                              ? activeChatTheme.incomingTextColorDark
                                              : activeChatTheme.incomingTextColorLight),
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 1.5),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (msg.isEdited) ...[
                                        Text(
                                          'Edited • ',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w600,
                                            color: isMine
                                                ? Colors.white.withValues(alpha: 0.75)
                                                : (isDark
                                                    ? const Color(0xFF64748B)
                                                    : ZevColors.textMuted),
                                          ),
                                        ),
                                      ],
                                      Text(
                                        _formatTime(msg.createdAt),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: isMine
                                              ? Colors.white.withValues(alpha: 0.8)
                                              : (isDark
                                                  ? const Color(0xFF64748B)
                                                  : ZevColors.textMuted),
                                        ),
                                      ),
                                      if (isMine) ...[
                                        const SizedBox(width: 3.5),
                                        _buildTickStatus(msg),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            )
                          else
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: msg.attachmentUrl != null ? 6 : 0,
                                vertical: msg.attachmentUrl != null ? 4 : 0,
                              ),
                              child: Text(
                                msg.messageText,
                                style: TextStyle(
                                  fontSize:
                                      ZevTextScaleService.instance.scale(14.5),
                                  fontWeight: FontWeight.w600,
                                  color: isMine
                                      ? (isDark
                                          ? activeChatTheme.outgoingTextColorDark
                                          : activeChatTheme.outgoingTextColorLight)
                                      : (isDark
                                          ? activeChatTheme.incomingTextColorDark
                                          : activeChatTheme.incomingTextColorLight),
                                  height: 1.35,
                                ),
                              ),
                            ),

                        if (msg.messageText.isNotEmpty &&
                            (type == 'text' || type == 'image' || type == 'video') &&
                            _extractPhoneNumbers(msg.messageText).isNotEmpty) ...[
                          const SizedBox(height: 6),
                          ZevPhoneActionButtons(
                            phoneNumber: _extractPhoneNumbers(msg.messageText).first,
                            isDark: isDark,
                            isMine: isMine,
                          ),
                        ],
                      ],

                      if (msg.isFailed && isMine) ...[
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () => _retryFailedMessage(msg),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: ZevColors.errorRed,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.refresh_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Failed • Tap to Retry',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      if (!isSticker && !isViewOnce && !isMediaOnly && !isShortTextInline) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (msg.isEdited && !msg.isDeletedForEveryone) ...[
                              Text(
                                'Edited • ',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isMine
                                      ? Colors.white.withValues(alpha: 0.82)
                                      : (isDark
                                          ? const Color(0xFF64748B)
                                          : ZevColors.textMuted),
                                ),
                              ),
                            ],
                            Text(
                              _formatTime(msg.createdAt),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isMine && !msg.isDeletedForEveryone
                                    ? Colors.white.withValues(alpha: 0.85)
                                    : (isDark
                                        ? const Color(0xFF64748B)
                                        : ZevColors.textMuted),
                              ),
                            ),
                            if (isMine && !msg.isDeletedForEveryone) ...[
                              const SizedBox(width: 4),
                              _buildTickStatus(msg),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                if (reactions.isNotEmpty)
                  Positioned(
                    bottom: -12,
                    right: isMine ? 8 : null,
                    left: isMine ? null : 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1A2234) : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : ZevColors.border,
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                                alpha: isDark ? 0.3 : 0.1),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: reactions.map((r) {
                          return GestureDetector(
                            onTap: () => _toggleReaction(msg, r.emoji),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2.5),
                              child: Text(
                                r.count > 1
                                    ? '${r.emoji} ${r.count}'
                                    : r.emoji,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: r.reactedByMe
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: r.reactedByMe
                                      ? (isDark
                                          ? const Color(0xFF38BDF8)
                                          : ZevColors.secondaryBlue)
                                      : (isDark
                                          ? const Color(0xFFF8FAFC)
                                          : ZevColors.deepNavy),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final isToday =
        local.year == now.year && local.month == now.month && local.day == now.day;
    final timeStr = _formatTime(dt);
    if (isToday) return 'Today at $timeStr';
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday = local.year == yesterday.year &&
        local.month == yesterday.month &&
        local.day == yesterday.day;
    if (isYesterday) return 'Yesterday at $timeStr';
    return '${local.month}/${local.day}/${local.year} at $timeStr';
  }

  void _showMessageInfoSheet(DirectMessageModel msg) {
    HapticFeedback.selectionClick();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      isScrollControlled: true,
      builder: (ctx) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(context).viewPadding.bottom + 24,
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                  : Colors.white.withValues(alpha: 0.94),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.95),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                  blurRadius: 36,
                  offset: const Offset(0, -10),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.22)
                            : Colors.black.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          color: Color(0xFF6366F1),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Message Info',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : ZevColors.deepNavy,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Message preview card with claymorphic border
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                          : ZevColors.softSurface.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : ZevColors.border.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            msg.messageText.isNotEmpty
                                ? msg.messageText
                                : (msg.fileName ??
                                    (msg.effectiveType == 'sticker'
                                        ? '🎨 Sticker'
                                        : 'Attachment')),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : ZevColors.deepNavy,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatTime(msg.createdAt),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : ZevColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Read Tile (2 Blue ticks)
                  _buildClearmorphicStatusRow(
                    icon: Icons.done_all_rounded,
                    iconColor: const Color(0xFF0284C7),
                    iconBg: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                    title: 'Read',
                    subtitle: msg.isRead
                        ? (msg.readAt != null
                            ? _formatDateTime(msg.readAt!)
                            : 'Read by recipient')
                        : 'Not read yet',
                    subtitleColor: msg.isRead
                        ? const Color(0xFF0284C7)
                        : (isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary),
                    isDark: isDark,
                  ),
                  const SizedBox(height: 8),
                  // Delivered Tile (2 Grey ticks)
                  _buildClearmorphicStatusRow(
                    icon: Icons.done_all_rounded,
                    iconColor: const Color(0xFF64748B),
                    iconBg: const Color(0xFF94A3B8).withValues(alpha: 0.15),
                    title: 'Delivered',
                    subtitle: msg.deliveredAt != null
                        ? _formatDateTime(msg.deliveredAt!)
                        : (msg.isDelivered || _isPeerOnline
                            ? 'Delivered to device'
                            : 'Pending delivery'),
                    subtitleColor: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 8),
                  // Sent Tile (1 Grey tick)
                  _buildClearmorphicStatusRow(
                    icon: Icons.done_rounded,
                    iconColor: const Color(0xFF64748B),
                    iconBg: const Color(0xFF94A3B8).withValues(alpha: 0.15),
                    title: 'Sent',
                    subtitle: _formatDateTime(msg.createdAt),
                    subtitleColor: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClearmorphicStatusRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required Color subtitleColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.04),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : ZevColors.deepNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: subtitleColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTickStatus(DirectMessageModel msg, {bool forceWhite = false}) {
    Widget icon;
    if (msg.isFailed) {
      icon = const Icon(
        Icons.error_outline_rounded,
        size: 14,
        color: Color(0xFFEF4444),
      );
    } else if (msg.isPending) {
      icon = Icon(
        Icons.schedule_rounded,
        size: 13,
        color: Colors.white.withValues(alpha: 0.75),
      );
    } else if (msg.isRead) {
      icon = const Icon(
        Icons.done_all_rounded,
        size: 16,
        color: Color(0xFF38BDF8),
      );
    } else if (msg.isDelivered || _isPeerOnline) {
      icon = Icon(
        Icons.done_all_rounded,
        size: 16,
        color: forceWhite
            ? Colors.white.withValues(alpha: 0.88)
            : const Color(0xFF94A3B8),
      );
    } else {
      icon = Icon(
        Icons.done_rounded,
        size: 16,
        color: forceWhite
            ? Colors.white.withValues(alpha: 0.88)
            : const Color(0xFF94A3B8),
      );
    }

    final myId = Supabase.instance.client.auth.currentUser?.id;
    final isMine = myId != null && msg.isMine(myId);
    if (isMine && !msg.isPending && !msg.isFailed) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showMessageInfoSheet(msg),
        child: icon,
      );
    }
    return icon;
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }

  Widget _buildReplyOrEditBanner({required bool isEdit}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final target = isEdit ? _editingMessage! : _replyingTo!;
    final preview = target.effectiveType == 'audio'
        ? '🎙️ Voice message (${target.messageText})'
        : (target.messageText.isNotEmpty
            ? target.messageText
            : (target.fileName ?? 'Attachment'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: isDark ? const Color(0xFF131927) : Colors.white,
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 34,
            decoration: BoxDecoration(
              color: isEdit ? ZevColors.secondaryBlue : ZevColors.primaryBlue,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isEdit ? 'Editing message' : 'Replying to',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isEdit
                        ? ZevColors.secondaryBlue
                        : ZevColors.primaryBlue,
                  ),
                ),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : ZevColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
            ),
            onPressed: () {
              setState(() {
                if (isEdit) {
                  _editingMessage = null;
                  _textCtrl.clear();
                } else {
                  _replyingTo = null;
                }
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildViewOnceButton(bool isDark, {Color accentColor = const Color(0xFF00A884)}) {
    final active = _isVoiceViewOnce;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _isVoiceViewOnce = !_isVoiceViewOnce);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? accentColor
              : (isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.05)),
          border: Border.all(
            color: active
                ? accentColor
                : (isDark ? Colors.white38 : Colors.black26),
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          '1',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: active
                ? Colors.white
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  Widget _buildRecordingInputBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalSeconds = _recordingDuration.inSeconds;
    final totalDurationStr =
        '${_recordingDuration.inMinutes}:${(totalSeconds % 60).toString().padLeft(2, '0')}';
    final previewSeconds = _previewPlaybackPosition.inSeconds;
    final previewDurationStr =
        '${_previewPlaybackPosition.inMinutes}:${(previewSeconds % 60).toString().padLeft(2, '0')}';

    final activeChatTheme = ChatThemeService.instance.getTheme(
      _conversationId,
      peerId: _peerId.isNotEmpty ? _peerId : widget.peerId,
    );
    final isThemed = !activeChatTheme.isDefault;

    final themeGradient = isDark
        ? activeChatTheme.outgoingGradientDark
        : activeChatTheme.outgoingGradientLight;
    final accentColor = activeChatTheme.primaryAccent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isThemed
            ? Color.alphaBlend(
                accentColor.withValues(alpha: 0.12),
                activeChatTheme.incomingBgDark.withValues(alpha: 0.90),
              )
            : (isDark ? const Color(0xFF0B141A) : const Color(0xFFF0F2F5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isThemed ? 0.35 : (isDark ? 0.4 : 0.08)),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // --- TOP ROW: Waveform & Details (WhatsApp Style) ---
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isThemed
                    ? Color.alphaBlend(accentColor.withValues(alpha: 0.15), const Color(0xFF1F2C34))
                    : (isDark ? const Color(0xFF1F2C34) : Colors.white),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: accentColor.withValues(alpha: isThemed ? 0.40 : (isDark ? 0.35 : 0.25)),
                ),
              ),
              child: _isRecordingPaused
                  ? Row(
                      children: [
                        // Play / Pause preview toggle
                        GestureDetector(
                          onTap: _togglePreviewPlayPause,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _isPlayingVoicePreview
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: isThemed
                                  ? Colors.white
                                  : (isDark ? Colors.white : const Color(0xFF0F172A)),
                              size: 28,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Scrubber waveform with themed dot
                        Expanded(
                          child: _VoicePreviewScrubberWaveform(
                            playbackPosition: _previewPlaybackPosition,
                            totalDuration: _recordingDuration,
                            onSeek: _seekVoicePreview,
                            isDark: isDark || isThemed,
                            accentColor: accentColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Duration text
                        Text(
                          _isPlayingVoicePreview
                                  ? previewDurationStr
                                  : totalDurationStr,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isThemed
                                ? Colors.white70
                                : (isDark ? Colors.white70 : const Color(0xFF475569)),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 10),
                        // View once (1)
                        _buildViewOnceButton(isDark || isThemed, accentColor: accentColor),
                      ],
                    )
                  : Row(
                      children: [
                        // Duration text
                        Text(
                          totalDurationStr,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isThemed
                                ? Colors.white
                                : (isDark ? Colors.white : const Color(0xFF0F172A)),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Live animated waveform
                        const Expanded(child: _LiveRecordingWaveform()),
                        const SizedBox(width: 12),
                        // View once (1)
                        _buildViewOnceButton(isDark || isThemed),
                      ],
                    ),
            ),
            const SizedBox(height: 10),

            // --- BOTTOM ROW: Trash, Pause/Resume Pill, Send (WhatsApp Style) ---
            Row(
              children: [
                // Trash Button
                GestureDetector(
                  onTap: _cancelVoiceRecording,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isThemed
                          ? const Color(0xFF1F2C34).withValues(alpha: 0.9)
                          : (isDark ? const Color(0xFF1F2C34) : const Color(0xFFE2E8F0)),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFEF4444),
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Middle: Wide Pause or Resume Pill
                Expanded(
                  child: GestureDetector(
                    onTap: _isRecordingPaused
                        ? _resumeVoiceRecording
                        : _pauseVoiceRecording,
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: isThemed
                            ? const Color(0xFF1F2C34).withValues(alpha: 0.9)
                            : (isDark ? const Color(0xFF1F2C34) : const Color(0xFFE2E8F0)),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _isRecordingPaused
                                ? Icons.mic_rounded
                                : Icons.pause_rounded,
                            color: _isRecordingPaused
                                ? accentColor
                                : (isThemed || isDark ? Colors.white : const Color(0xFF0F172A)),
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isRecordingPaused ? 'Resume' : 'Pause',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: isThemed || isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Right: Themed Send Button
                GestureDetector(
                  onTap: _stopAndSendVoiceRecording,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: themeGradient,
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.38),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomInputBar() {
    final hasText = _textCtrl.text.trim().isNotEmpty;
    final effectivePeerId = _peerId.isNotEmpty ? _peerId : widget.peerId;
    final convKey = _conversationId.isNotEmpty ? _conversationId : widget.conversationId;
    final activeChatTheme = ChatThemeService.instance.getTheme(
      convKey,
      peerId: effectivePeerId,
    );

    final isCustomTheme = !activeChatTheme.isDefault;
    final isDark = ZevColors.isThemeDark(context);

    final Color inputCapsuleBg;
    final Color inputBorderColor;
    final Color inputIconColor;
    final Color inputTextColor;
    final Color inputHintColor;
    final LinearGradient themeGradient;
    final Color accentColor;
    final List<BoxShadow> capsuleShadows;

    if (isCustomTheme) {
      accentColor = activeChatTheme.primaryAccent;
      themeGradient = isDark
          ? activeChatTheme.outgoingGradientDark
          : activeChatTheme.outgoingGradientLight;
      inputCapsuleBg = Color.alphaBlend(
        accentColor.withValues(alpha: 0.16),
        (isDark ? activeChatTheme.incomingBgDark : activeChatTheme.incomingBgLight).withValues(alpha: 0.90),
      );
      inputBorderColor = accentColor.withValues(alpha: 0.45);
      inputIconColor = Colors.white;
      inputTextColor = Colors.white;
      inputHintColor = Colors.white.withValues(alpha: 0.60);
      capsuleShadows = [
        BoxShadow(
          color: accentColor.withValues(alpha: 0.28),
          blurRadius: 12,
          offset: const Offset(0, 2),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.40),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];
    } else {
      accentColor = ZevColors.primaryBlue;
      themeGradient = const LinearGradient(
        colors: [ZevColors.primaryBlue, Color(0xFF0284C7)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
      if (isDark) {
        inputCapsuleBg = const Color(0xFF1E293B);
        inputBorderColor = const Color(0xFF334155);
        inputIconColor = const Color(0xFF94A3B8);
        inputTextColor = Colors.white;
        inputHintColor = const Color(0xFF64748B);
        capsuleShadows = [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ];
      } else {
        inputCapsuleBg = Colors.white;
        inputBorderColor = const Color(0xFFE2E8F0);
        inputIconColor = const Color(0xFF64748B);
        inputTextColor = ZevColors.deepNavy;
        inputHintColor = const Color(0xFF94A3B8);
        capsuleShadows = [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ];
      }
    }

    final myId = ChatService.instance.currentUserId ?? '';
    final myMember = _isGroup ? _memberById[myId] : null;
    final isMeAdminOrOwner =
        myMember?.isAdmin == true || myMember?.isOwner == true;
    final canSendMsg =
        !_isGroup || isMeAdminOrOwner || _groupPermissions.sendMessages;

    if (!canSendMsg) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
                const SizedBox(width: 8),
                Text(
                  'Only admins can send messages in this group',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Floating Pill Capsule (Input box + Sticker + Paperclip + Camera)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: inputCapsuleBg,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: inputBorderColor,
                    width: 1.2,
                  ),
                  boxShadow: capsuleShadows,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Sticker / Emoji Button
                    IconButton(
                      icon: Icon(
                        Icons.emoji_emotions_outlined,
                        color: inputIconColor,
                        size: 25,
                      ),
                      tooltip: 'Stickers & Emojis',
                      onPressed: _showStickerPicker,
                      splashRadius: 20,
                    ),

                    // Text Field
                    Expanded(
                      child: TextField(
                        focusNode: _textFocusNode,
                        controller: _textCtrl,
                        onChanged: (val) {
                          setState(() {});
                          _broadcastTyping(val.trim().isNotEmpty);
                        },
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: 5,
                        minLines: 1,
                        cursorColor: accentColor,
                        style: TextStyle(
                          fontSize: ZevTextScaleService.instance.scale(15.5),
                          fontWeight: FontWeight.w500,
                          color: inputTextColor,
                        ),
                        decoration: InputDecoration(
                          hintText: _editingMessage != null
                              ? 'Edit message...'
                              : 'Message',
                          hintStyle: TextStyle(
                            color: inputHintColor,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w400,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 2,
                          ),
                        ),
                      ),
                    ),

                    // Paperclip Attachment Button
                    IconButton(
                      icon: Transform.rotate(
                        angle: -0.6,
                        child: Icon(
                          Icons.attach_file_rounded,
                          color: inputIconColor,
                          size: 24,
                        ),
                      ),
                      tooltip: 'Attachments',
                      onPressed: _showAttachmentMenu,
                      splashRadius: 20,
                    ),

                    // Camera Button: Tap -> Camera Screen, Swipe Up -> Video Note
                    GestureDetector(
                      onTap: _openCameraScreen,
                      onVerticalDragUpdate: (details) {
                        if (details.delta.dy < -8) {
                          _recordVideoNote();
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        child: Icon(
                          Icons.camera_alt_outlined,
                          color: inputIconColor,
                          size: 24,
                        ),
                      ),
                    ),

                    if (_scheduledCount > 0)
                      GestureDetector(
                        onTap: () {
                          ZevScheduledMessagesSheet.show(
                            context,
                            conversationId: _conversationId,
                            onSendNow: (msg) async {
                              await ZevScheduledMessageService.instance
                                  .dispatchNow(msg.id);
                              await _refreshScheduledCount();
                            },
                            onDelete: (msg) async {
                              await ZevScheduledMessageService.instance
                                  .cancelScheduled(msg.id);
                              await _refreshScheduledCount();
                            },
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0284C7).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                color: Color(0xFF38BDF8),
                                size: 14,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '$_scheduledCount',
                                style: const TextStyle(
                                  color: Color(0xFF38BDF8),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 6),

            // Themed Action Button (Send / Mic / Progress)
            if (_isSending)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: themeGradient,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.38),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(12),
                child: const CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            else if (hasText)
              GestureDetector(
                onTap: _sendTextOrEdit,
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  final textToSchedule = _textCtrl.text.trim();
                  if (textToSchedule.isEmpty) return;
                  ZevSchedulePickerSheet.show(
                    context,
                    onSendNow: () {
                      Navigator.pop(context);
                      _sendTextOrEdit();
                    },
                    onSendSilently: () async {
                      Navigator.pop(context);
                      final text = _textCtrl.text.trim();
                      if (text.isEmpty) return;
                      _textCtrl.clear();
                      setState(() {});
                      final replyId = _replyingTo?.id;
                      setState(() => _replyingTo = null);
                      await ChatService.instance.sendMessage(
                        conversationId: _conversationId,
                        peerId: widget.peerId,
                        isGroup: widget.isGroup,
                        messageText: text,
                        messageType: 'silent',
                        replyToMessageId: replyId,
                      );
                      if (mounted) {
                        ZevToast.showInfo(
                          context,
                          'Message sent silently (without sound)',
                          icon: Icons.volume_off_rounded,
                        );
                      }
                    },
                    onSchedule: (scheduledTime) async {
                      Navigator.pop(context);
                      final text = _textCtrl.text.trim();
                      if (text.isEmpty) return;
                      _textCtrl.clear();
                      setState(() {});
                      final replyId = _replyingTo?.id;
                      setState(() => _replyingTo = null);
                      await ZevScheduledMessageService.instance.scheduleMessage(
                        conversationId: _conversationId,
                        peerId: widget.peerId,
                        isGroup: widget.isGroup,
                        messageText: text,
                        scheduledAt: scheduledTime,
                        messageType: 'text',
                        replyToId: replyId,
                      );
                      await _refreshScheduledCount();
                      if (mounted) {
                        ZevToast.showSuccess(
                          context,
                          'Message scheduled for delivery',
                          icon: Icons.schedule_rounded,
                        );
                      }
                    },
                    onSendWhenOnline: () async {
                      Navigator.pop(context);
                      final text = _textCtrl.text.trim();
                      if (text.isEmpty) return;
                      _textCtrl.clear();
                      setState(() {});
                      final replyId = _replyingTo?.id;
                      setState(() => _replyingTo = null);
                      if (_isPeerOnline) {
                        await ChatService.instance.sendMessage(
                          conversationId: _conversationId,
                          peerId: widget.peerId,
                          isGroup: widget.isGroup,
                          messageText: text,
                          replyToMessageId: replyId,
                        );
                        if (mounted) {
                          ZevToast.showSuccess(
                            context,
                            'Recipient is online — message sent!',
                            icon: Icons.done_all_rounded,
                          );
                        }
                      } else {
                        await ZevScheduledMessageService.instance.scheduleMessage(
                          conversationId: _conversationId,
                          peerId: widget.peerId,
                          isGroup: widget.isGroup,
                          messageText: text,
                          scheduledAt: DateTime.now().add(const Duration(days: 2)),
                          messageType: 'when_online',
                          replyToId: replyId,
                        );
                        await _refreshScheduledCount();
                        if (mounted) {
                          ZevToast.showInfo(
                            context,
                            'Will send automatically when recipient comes online ⚡',
                            icon: Icons.offline_bolt_rounded,
                          );
                        }
                      }
                    },
                  );
                },
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: themeGradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.38),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    _editingMessage != null
                        ? Icons.check_rounded
                        : Icons.send_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              )
            else
              GestureDetector(
                onTap: () {
                  HapticFeedback.mediumImpact();
                  _startVoiceRecording();
                },
                onLongPressStart: (_) {
                  HapticFeedback.heavyImpact();
                  _startVoiceRecording();
                },
                onLongPressMoveUpdate: (details) {
                  if (details.offsetFromOrigin.dx < -70) {
                    _cancelVoiceRecording();
                  }
                },
                onLongPressEnd: (_) {
                  if (_isRecording) {
                    _stopAndSendVoiceRecording();
                  }
                },
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: themeGradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.38),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openFullScreenImage(String imageUrl) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (fullCtx) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.download_rounded, color: Colors.white),
                tooltip: 'Save to Gallery',
                onPressed: () => _downloadAndSaveImageToGallery(imageUrl, fullCtx),
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4.0,
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyConversationView() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final avatar = _isGroup ? _groupAvatar : _peerAvatar;
    final title = _isGroup
        ? (_groupTitle.isNotEmpty ? _groupTitle : 'Group Chat')
        : (_customNickname != null && _customNickname!.trim().isNotEmpty
            ? _customNickname!.trim()
            : (_peerFullName.isNotEmpty
                ? _peerFullName
                : '@$_peerUsername'));

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 42,
              backgroundColor: _isGroup
                  ? ZevColors.primaryBlue.withValues(alpha: 0.14)
                  : (isDark ? const Color(0xFF1E293B) : ZevColors.border),
              backgroundImage:
                  avatar.isNotEmpty ? CachedNetworkImageProvider(avatar) : null,
              child: avatar.isEmpty
                  ? Icon(
                      _isGroup ? Icons.groups_rounded : Icons.person_rounded,
                      color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                      size: 42,
                    )
                  : null,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Say hi, share a file, or send a voice message to start chatting.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulsingRedDot extends StatefulWidget {
  const _PulsingRedDot();

  @override
  State<_PulsingRedDot> createState() => _PulsingRedDotState();
}

class _PulsingRedDotState extends State<_PulsingRedDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
  }

  void _onTextScaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ZevTextScaleService.instance.removeListener(_onTextScaleChanged);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: ZevColors.errorRed
                .withValues(alpha: 0.4 + (_ctrl.value * 0.6)),
            shape: BoxShape.circle,
          ),
        );
      },
    );
  }
}

class _LiveRecordingWaveform extends StatefulWidget {
  const _LiveRecordingWaveform();

  @override
  State<_LiveRecordingWaveform> createState() => _LiveRecordingWaveformState();
}

class _LiveRecordingWaveformState extends State<_LiveRecordingWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const List<double> _baseHeights = [
    6, 12, 18, 10, 16, 24, 14, 8,
    20, 26, 12, 16, 22, 14, 8, 18,
    24, 16, 20, 12, 16, 10, 14, 8,
    12, 20, 16, 10,
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.white70 : const Color(0xFF64748B);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SizedBox(
          height: 32,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(_baseHeights.length, (i) {
              final t = (_controller.value + (i * 0.08)) % 1.0;
              final factor = 0.4 + (0.6 * (0.5 - (t - 0.5).abs()) * 2.0);
              final height = (_baseHeights[i] * factor).clamp(4.0, 28.0);
              return Container(
                width: 2.2,
                height: height,
                decoration: BoxDecoration(
                  color: baseColor.withValues(alpha: 0.5 + (0.5 * factor)),
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

/// WhatsApp-style Scrubber Waveform for Paused Voice Note Preview
class _VoicePreviewScrubberWaveform extends StatelessWidget {
  final Duration playbackPosition;
  final Duration totalDuration;
  final ValueChanged<double> onSeek;
  final bool isDark;
  final Color accentColor;

  const _VoicePreviewScrubberWaveform({
    required this.playbackPosition,
    required this.totalDuration,
    required this.onSeek,
    required this.isDark,
    this.accentColor = const Color(0xFF00A884),
  });

  static const List<double> _waveformHeights = [
    6, 12, 18, 10, 16, 24, 14, 8,
    20, 26, 12, 16, 22, 14, 8, 18,
    24, 16, 20, 12, 16, 10, 14, 8,
    12, 20, 16, 10,
  ];

  @override
  Widget build(BuildContext context) {
    final totalMs = totalDuration.inMilliseconds;
    final posMs = playbackPosition.inMilliseconds;
    final progress = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final scrubberX = (availableWidth * progress).clamp(0.0, availableWidth);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box != null && box.hasSize && box.size.width > 0) {
              final local = box.globalToLocal(details.globalPosition);
              final frac = (local.dx / box.size.width).clamp(0.0, 1.0);
              onSeek(frac);
            }
          },
          onTapDown: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box != null && box.hasSize && box.size.width > 0) {
              final local = box.globalToLocal(details.globalPosition);
              final frac = (local.dx / box.size.width).clamp(0.0, 1.0);
              onSeek(frac);
            }
          },
          child: SizedBox(
            height: 36,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                // Waveform Bars
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(_waveformHeights.length, (i) {
                    final barProgress = (i + 0.5) / _waveformHeights.length;
                    final isPlayed = barProgress <= progress;
                    final barColor = isPlayed
                        ? (isDark ? Colors.white : const Color(0xFF1F2937))
                        : (isDark ? Colors.white24 : const Color(0xFFCBD5E1));

                    return Container(
                      width: 2.2,
                      height: _waveformHeights[i],
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                ),

                // Themed Scrubber Dot
                Positioned(
                  left: (scrubberX - 6).clamp(0.0, (availableWidth - 12).clamp(0.0, double.infinity)),
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.4),
                          blurRadius: 4,
                          spreadRadius: 1,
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
  }
}


/// In-Bubble Voice Message Player
/// In-Bubble Voice Message Player with Global Mini-Player sync & Speech-to-Text Transcription.
class VoiceMessageBubblePlayer extends StatefulWidget {
  final String audioUrl;
  final String durationText;
  final bool isMine;
  final String? messageId;
  final String? senderName;
  final String? senderAvatar;
  final String? conversationId;

  const VoiceMessageBubblePlayer({
    super.key,
    required this.audioUrl,
    required this.durationText,
    required this.isMine,
    this.messageId,
    this.senderName,
    this.senderAvatar,
    this.conversationId,
  });

  @override
  State<VoiceMessageBubblePlayer> createState() =>
      _VoiceMessageBubblePlayerState();
}

class _VoiceMessageBubblePlayerState extends State<VoiceMessageBubblePlayer> {
  Duration _totalDuration = Duration.zero;
  double _localSpeed = 1.0;

  static const List<double> _waveBars = [
    0.35, 0.65, 0.90, 0.45, 0.75, 1.00, 0.60, 0.40,
    0.80, 0.95, 0.50, 0.70, 0.85, 0.55, 0.35, 0.70,
    0.90, 0.60, 0.80, 0.50, 0.65, 0.40, 0.55, 0.30,
  ];

  @override
  void initState() {
    super.initState();
    _parseInitialDuration();
  }

  void _parseInitialDuration() {
    final parts = widget.durationText.split(':');
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]) ?? 0;
      final s = int.tryParse(parts[1]) ?? 0;
      _totalDuration = Duration(minutes: m, seconds: s);
    }
  }

  Future<void> _togglePlayPause() async {
    HapticFeedback.selectionClick();
    final effectiveMsgId = widget.messageId ?? widget.audioUrl;
    final effectiveSender = widget.senderName ??
        (widget.isMine ? 'You' : 'Voice Message');
    final effectiveAvatar = widget.senderAvatar ?? '';
    final effectiveConvId = widget.conversationId ?? '';

    await ZevVoicePlayerService.instance.playVoice(
      audioUrl: widget.audioUrl,
      messageId: effectiveMsgId,
      senderName: effectiveSender,
      senderAvatar: effectiveAvatar,
      conversationId: effectiveConvId,
      initialDuration: _totalDuration,
    );
  }

  void _toggleSpeed() {
    HapticFeedback.selectionClick();
    final effectiveMsgId = widget.messageId ?? widget.audioUrl;
    final active = ZevVoicePlayerService.instance.activeStateNotifier.value;
    if (active != null && active.messageId == effectiveMsgId) {
      ZevVoicePlayerService.instance.cycleSpeed();
    } else {
      setState(() {
        if (_localSpeed == 1.0) {
          _localSpeed = 1.5;
        } else if (_localSpeed == 1.5) {
          _localSpeed = 2.0;
        } else {
          _localSpeed = 1.0;
        }
      });
    }
  }

  void _seekToRatio(double ratio) {
    final effectiveMsgId = widget.messageId ?? widget.audioUrl;
    final active = ZevVoicePlayerService.instance.activeStateNotifier.value;
    final isThisActive = active != null && active.messageId == effectiveMsgId;
    final total = isThisActive && active.totalDuration.inMilliseconds > 0
        ? active.totalDuration
        : _totalDuration;
    if (total.inMilliseconds > 0) {
      final targetMs = (total.inMilliseconds * ratio).round();
      if (isThisActive) {
        ZevVoicePlayerService.instance.seek(Duration(milliseconds: targetMs));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveMsgId = widget.messageId ?? widget.audioUrl;

    return ValueListenableBuilder<ZevVoicePlaybackState?>(
      valueListenable: ZevVoicePlayerService.instance.activeStateNotifier,
      builder: (context, activeState, _) {
        final isThisActive =
            activeState != null && activeState.messageId == effectiveMsgId;
        final isPlaying = isThisActive && activeState.isPlaying;
        final currMs =
            isThisActive ? activeState.currentPosition.inMilliseconds : 0;
        final totalMs = isThisActive &&
                activeState.totalDuration.inMilliseconds > 0
            ? activeState.totalDuration.inMilliseconds
            : _totalDuration.inMilliseconds;
        final progressRatio =
            totalMs > 0 ? (currMs / totalMs).clamp(0.0, 1.0) : 0.0;
        final speed =
            isThisActive ? activeState.playbackSpeed : _localSpeed;

        final displayTime = isThisActive
            ? '${activeState.currentPosition.inMinutes}:${(activeState.currentPosition.inSeconds % 60).toString().padLeft(2, '0')}'
            : widget.durationText;

        final activeColor = widget.isMine
            ? Colors.white
            : (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue);
        final inactiveColor = widget.isMine
            ? Colors.white.withValues(alpha: 0.4)
            : (isDark ? const Color(0xFF334155) : ZevColors.border);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: _togglePlayPause,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: widget.isMine
                            ? Colors.white
                            : (isDark
                                ? const Color(0xFF38BDF8)
                                : ZevColors.primaryBlue),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: widget.isMine
                            ? ZevColors.secondaryBlue
                            : (isDark
                                ? const Color(0xFF0B0F19)
                                : Colors.white),
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragUpdate: (details) {
                            final box =
                                context.findRenderObject() as RenderBox?;
                            if (box != null) {
                              final ratio =
                                  (details.localPosition.dx / box.size.width)
                                      .clamp(0.0, 1.0);
                              _seekToRatio(ratio);
                            }
                          },
                          onTapDown: (details) {
                            final box =
                                context.findRenderObject() as RenderBox?;
                            if (box != null) {
                              final ratio =
                                  (details.localPosition.dx / box.size.width)
                                      .clamp(0.0, 1.0);
                              _seekToRatio(ratio);
                            }
                          },
                          child: SizedBox(
                            height: 26,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: List.generate(_waveBars.length, (idx) {
                                final barRatio = idx / _waveBars.length;
                                final isPassed = barRatio <= progressRatio;
                                final barHeight =
                                    6.0 + (18.0 * _waveBars[idx]);

                                return Container(
                                  width: 2.6,
                                  height: barHeight,
                                  decoration: BoxDecoration(
                                    color:
                                        isPassed ? activeColor : inactiveColor,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          displayTime,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: widget.isMine
                                ? Colors.white.withValues(alpha: 0.9)
                                : (isDark
                                    ? const Color(0xFF94A3B8)
                                    : ZevColors.textMuted),
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Speed toggle
                  GestureDetector(
                    onTap: _toggleSpeed,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: widget.isMine
                            ? Colors.white.withValues(alpha: 0.25)
                            : (isDark
                                ? const Color(0xFF1E293B)
                                : ZevColors.softSurface),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${speed == 1.0 ? '1' : speed}x',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: widget.isMine
                              ? Colors.white
                              : (isDark
                                  ? const Color(0xFFF8FAFC)
                                  : ZevColors.deepNavy),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
