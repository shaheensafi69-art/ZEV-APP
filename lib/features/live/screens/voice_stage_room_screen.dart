import 'dart:async';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/zev_theme.dart';
import '../../profile/screens/profile_screen.dart';
import '../models/voice_stage_model.dart';
import '../services/voice_stage_service.dart';

/// Clubhouse / Twitter Spaces style Live Voice Stage Room.
/// Provides an audio-only stage with Host, Speakers, and Listeners,
/// Agora RTC audio broadcasting, pulsating speaker volume indicators,
/// hand-raising queue moderation, and live emoji reactions.
class VoiceStageRoomScreen extends StatefulWidget {
  final VoiceStageRoom room;
  final bool isHost;

  const VoiceStageRoomScreen({
    super.key,
    required this.room,
    this.isHost = false,
  });

  static Future<void> open(
    BuildContext context, {
    required VoiceStageRoom room,
    bool isHost = false,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VoiceStageRoomScreen(
          room: room,
          isHost: isHost,
        ),
      ),
    );
  }

  @override
  State<VoiceStageRoomScreen> createState() => _VoiceStageRoomScreenState();
}

class _VoiceStageRoomScreenState extends State<VoiceStageRoomScreen>
    with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final VoiceStageService _stageService = VoiceStageService.instance;

  String? get _myId => _supabase.auth.currentUser?.id;

  bool _isConnecting = true;
  bool _isMuted = false;
  VoiceStageRole _myRole = VoiceStageRole.listener;
  bool _hasRaisedHand = false;

  // Real-time participants list
  final Map<String, VoiceStageParticipant> _participants = {};
  RealtimeChannel? _roomChannel;

  // Volume indicator for active speakers
  final Map<int, int> _audioVolumes = {}; // agoraUid -> volume (0..255)

  // Floating reaction animations
  final List<_FloatingReaction> _activeReactions = [];
  Timer? _reactionCleanupTimer;

  @override
  void initState() {
    super.initState();
    _myRole = widget.isHost ? VoiceStageRole.host : VoiceStageRole.listener;
    _isMuted = !widget.isHost;

    _initializeStage();
  }

  @override
  void dispose() {
    _reactionCleanupTimer?.cancel();
    unawaited(_stageService.leaveVoiceStage());
    _roomChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _initializeStage() async {
    final myId = _myId;
    if (myId == null) return;

    // 1. Fetch current user profile
    final profileRes = await _supabase
        .from('profiles')
        .select('id, full_name, username, avatar_url')
        .eq('id', myId)
        .maybeSingle();

    final myDisplayName = profileRes?['full_name']?.toString() ??
        profileRes?['username']?.toString() ??
        'User';
    final myUsername = profileRes?['username']?.toString() ?? '';
    final myAvatar = profileRes?['avatar_url']?.toString();
    final myAgoraUid = _stageService.deriveAgoraUid(myId);

    // 2. Add Host or Self to participants
    if (widget.isHost) {
      _participants[myId] = VoiceStageParticipant(
        userId: myId,
        displayName: myDisplayName,
        username: myUsername,
        avatarUrl: myAvatar,
        role: VoiceStageRole.host,
        isMuted: _isMuted,
        agoraUid: myAgoraUid,
      );
    } else {
      // Add Host
      _participants[widget.room.hostId] = VoiceStageParticipant(
        userId: widget.room.hostId,
        displayName: widget.room.hostName,
        username: widget.room.hostName.toLowerCase().replaceAll(' ', '_'),
        avatarUrl: widget.room.hostAvatar,
        role: VoiceStageRole.host,
        isMuted: false,
        agoraUid: _stageService.deriveAgoraUid(widget.room.hostId),
      );

      // Add Self as listener
      _participants[myId] = VoiceStageParticipant(
        userId: myId,
        displayName: myDisplayName,
        username: myUsername,
        avatarUrl: myAvatar,
        role: VoiceStageRole.listener,
        isMuted: true,
        agoraUid: myAgoraUid,
      );
    }

    if (mounted) setState(() {});

    // 3. Connect Supabase Realtime Channel
    _setupRealtimeChannel();

    // 4. Initialize Agora Audio Engine
    try {
      await _stageService.initializeAgoraAudio(
        channelName: widget.room.channelName,
        isSpeakerOrHost: widget.isHost,
        onSpeakerVolume: (uid, volume) {
          if (!mounted) return;
          setState(() {
            _audioVolumes[uid] = volume;
          });
        },
        onJoinedSuccess: () {
          if (!mounted) return;
          setState(() {
            _isConnecting = false;
          });
        },
      );
    } catch (e) {
      debugPrint('[VoiceStageRoomScreen] Agora init error: $e');
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  void _setupRealtimeChannel() {
    final channelName = 'voice_stage_${widget.room.id}';
    _roomChannel = _supabase.channel(channelName);

    _roomChannel!
        .onBroadcast(
          event: 'participant_joined',
          callback: (payload) {
            final data = payload['participant'] as Map<String, dynamic>?;
            if (data != null && mounted) {
              final participant = VoiceStageParticipant.fromJson(data);
              setState(() {
                _participants[participant.userId] = participant;
              });
            }
          },
        )
        .onBroadcast(
          event: 'participant_left',
          callback: (payload) {
            final userId = payload['user_id']?.toString();
            if (userId != null && mounted) {
              setState(() {
                _participants.remove(userId);
              });
            }
          },
        )
        .onBroadcast(
          event: 'hand_raised',
          callback: (payload) {
            final userId = payload['user_id']?.toString();
            if (userId != null && _participants.containsKey(userId) && mounted) {
              setState(() {
                _participants[userId] = _participants[userId]!.copyWith(
                  handRaisedAt: DateTime.now(),
                );
              });
            }
          },
        )
        .onBroadcast(
          event: 'hand_lowered',
          callback: (payload) {
            final userId = payload['user_id']?.toString();
            if (userId != null && _participants.containsKey(userId) && mounted) {
              setState(() {
                _participants[userId] = _participants[userId]!.copyWith(
                  clearHandRaised: true,
                );
              });
            }
          },
        )
        .onBroadcast(
          event: 'promoted_to_speaker',
          callback: (payload) {
            final userId = payload['user_id']?.toString();
            if (userId == _myId && mounted) {
              _onPromotedToSpeakerByHost();
            } else if (userId != null && _participants.containsKey(userId) && mounted) {
              setState(() {
                _participants[userId] = _participants[userId]!.copyWith(
                  role: VoiceStageRole.speaker,
                  isMuted: false,
                  clearHandRaised: true,
                );
              });
            }
          },
        )
        .onBroadcast(
          event: 'demoted_to_listener',
          callback: (payload) {
            final userId = payload['user_id']?.toString();
            if (userId == _myId && mounted) {
              _onDemotedToListenerByHost();
            } else if (userId != null && _participants.containsKey(userId) && mounted) {
              setState(() {
                _participants[userId] = _participants[userId]!.copyWith(
                  role: VoiceStageRole.listener,
                  isMuted: true,
                );
              });
            }
          },
        )
        .onBroadcast(
          event: 'mute_state_changed',
          callback: (payload) {
            final userId = payload['user_id']?.toString();
            final isMuted = payload['is_muted'] == true;
            if (userId != null && _participants.containsKey(userId) && mounted) {
              setState(() {
                _participants[userId] = _participants[userId]!.copyWith(
                  isMuted: isMuted,
                );
              });
            }
          },
        )
        .onBroadcast(
          event: 'emoji_reaction',
          callback: (payload) {
            final emoji = payload['emoji']?.toString() ?? '❤️';
            _spawnReaction(emoji);
          },
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            final myParticipant = _participants[_myId];
            if (myParticipant != null) {
              _roomChannel?.sendBroadcastMessage(
                event: 'participant_joined',
                payload: {'participant': myParticipant.toJson()},
              );
            }
          }
        });
  }

  void _spawnReaction(String emoji) {
    if (!mounted) return;
    setState(() {
      _activeReactions.add(_FloatingReaction(
        emoji: emoji,
        leftOffset: 0.15 + (math.Random().nextDouble() * 0.7),
        duration: Duration(milliseconds: 1800 + math.Random().nextInt(600)),
      ));
    });
  }

  Future<void> _toggleMute() async {
    HapticFeedback.lightImpact();
    final newMuted = !_isMuted;
    setState(() => _isMuted = newMuted);

    await _stageService.toggleMicrophone(newMuted);

    final myId = _myId;
    if (myId != null && _participants.containsKey(myId)) {
      setState(() {
        _participants[myId] = _participants[myId]!.copyWith(isMuted: newMuted);
      });
      _roomChannel?.sendBroadcastMessage(
        event: 'mute_state_changed',
        payload: {'user_id': myId, 'is_muted': newMuted},
      );
    }
  }

  Future<void> _toggleRaiseHand() async {
    HapticFeedback.mediumImpact();
    final newRaised = !_hasRaisedHand;
    setState(() => _hasRaisedHand = newRaised);

    final myId = _myId;
    if (myId == null) return;

    if (newRaised) {
      _roomChannel?.sendBroadcastMessage(
        event: 'hand_raised',
        payload: {'user_id': myId},
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✋ You raised your hand! The host has been notified.'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      _roomChannel?.sendBroadcastMessage(
        event: 'hand_lowered',
        payload: {'user_id': myId},
      );
    }
  }

  void _onPromotedToSpeakerByHost() async {
    HapticFeedback.heavyImpact();
    setState(() {
      _myRole = VoiceStageRole.speaker;
      _hasRaisedHand = false;
      _isMuted = false;
    });

    final myId = _myId;
    if (myId != null && _participants.containsKey(myId)) {
      _participants[myId] = _participants[myId]!.copyWith(
        role: VoiceStageRole.speaker,
        isMuted: false,
        clearHandRaised: true,
      );
    }

    await _stageService.updateClientRole(isSpeaker: true, isMuted: false);

    if (mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Text('🎉', style: TextStyle(fontSize: 24)),
              SizedBox(width: 8),
              Text(
                'Welcome to the Stage!',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ],
          ),
          content: const Text(
            'The host invited you to speak. Your mic is now active!',
            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 14),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.successGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Start Speaking'),
            ),
          ],
        ),
      );
    }
  }

  void _onDemotedToListenerByHost() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _myRole = VoiceStageRole.listener;
      _isMuted = true;
    });

    final myId = _myId;
    if (myId != null && _participants.containsKey(myId)) {
      _participants[myId] = _participants[myId]!.copyWith(
        role: VoiceStageRole.listener,
        isMuted: true,
      );
    }

    await _stageService.updateClientRole(isSpeaker: false, isMuted: true);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You are now a listener in the audience.'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _promoteParticipantToSpeaker(VoiceStageParticipant participant) {
    HapticFeedback.mediumImpact();
    setState(() {
      _participants[participant.userId] = participant.copyWith(
        role: VoiceStageRole.speaker,
        isMuted: false,
        clearHandRaised: true,
      );
    });

    _roomChannel?.sendBroadcastMessage(
      event: 'promoted_to_speaker',
      payload: {'user_id': participant.userId},
    );
  }

  void _demoteParticipantToListener(VoiceStageParticipant participant) {
    HapticFeedback.mediumImpact();
    setState(() {
      _participants[participant.userId] = participant.copyWith(
        role: VoiceStageRole.listener,
        isMuted: true,
      );
    });

    _roomChannel?.sendBroadcastMessage(
      event: 'demoted_to_listener',
      payload: {'user_id': participant.userId},
    );
  }

  void _showRaisedHandsSheet() {
    final raisedHands = _participants.values
        .where((p) => p.hasHandRaised && p.isListener)
        .toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('✋', style: TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Text(
                    'Raised Hands Queue (${raisedHands.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (raisedHands.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(
                    child: Text(
                      'No one has their hand raised right now.',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  itemCount: raisedHands.length,
                  separatorBuilder: (_, _) => const Divider(
                    color: Colors.white12,
                    height: 1,
                  ),
                  itemBuilder: (context, index) {
                    final p = raisedHands[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundImage: (p.avatarUrl != null && p.avatarUrl!.isNotEmpty)
                                ? CachedNetworkImageProvider(p.avatarUrl!)
                                : null,
                            child: (p.avatarUrl == null || p.avatarUrl!.isEmpty)
                                ? Text(p.displayName.isNotEmpty ? p.displayName[0] : 'U')
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.displayName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '@${p.username}',
                                  style: const TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _promoteParticipantToSpeaker(p);
                            },
                            icon: const Icon(Icons.mic_rounded, size: 16),
                            label: const Text('Invite to Speak'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ZevColors.successGreen,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _sendEmojiReaction(String emoji) {
    HapticFeedback.lightImpact();
    _spawnReaction(emoji);
    _roomChannel?.sendBroadcastMessage(
      event: 'emoji_reaction',
      payload: {'emoji': emoji},
    );
  }

  void _leaveRoom() {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final speakers = _participants.values.where((p) => p.isHost || p.isSpeaker).toList();
    final listeners = _participants.values.where((p) => p.isListener).toList();
    final raisedHandsCount = _participants.values.where((p) => p.hasHandRaised).length;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Gradient Ambience
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF0F172A),
                    Color(0xFF0B0F19),
                    Color(0xFF030712),
                  ],
                ),
              ),
            ),
          ),

          // Main Content
          SafeArea(
            child: Column(
              children: [
                // Top Header Bar
                _buildHeaderBar(listenersCount: listeners.length),

                const SizedBox(height: 10),

                // Connecting Indicator
                if (_isConnecting)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: ZevColors.primaryBlue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ZevColors.primaryBlue,
                          ),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Connecting to live audio stage...',
                          style: TextStyle(
                            color: ZevColors.primaryBlue,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Scrollable Stage & Audience
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Section: Stage (Speakers)
                        Row(
                          children: [
                            const Text('🎙', style: TextStyle(fontSize: 16)),
                            const SizedBox(width: 6),
                            Text(
                              'STAGE (${speakers.length})',
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Speakers Grid (Wrap)
                        Wrap(
                          spacing: 16,
                          runSpacing: 20,
                          children: speakers
                              .map((speaker) => _buildSpeakerItem(speaker))
                              .toList(),
                        ),

                        const SizedBox(height: 28),
                        const Divider(color: Colors.white10),
                        const SizedBox(height: 14),

                        // Section: Audience (Listeners)
                        Row(
                          children: [
                            const Text('👥', style: TextStyle(fontSize: 16)),
                            const SizedBox(width: 6),
                            Text(
                              'AUDIENCE (${listeners.length})',
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Listeners Grid (Wrap)
                        if (listeners.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                'Audience members will appear here as they join.',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          )
                        else
                          Wrap(
                            spacing: 14,
                            runSpacing: 16,
                            children: listeners
                                .map((listener) => _buildListenerItem(listener))
                                .toList(),
                          ),

                        const SizedBox(height: 100), // padding for bottom controls
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Floating Reaction Particles
          ..._activeReactions.map((reaction) => _buildFloatingReactionWidget(reaction)),

          // Bottom Controls Bar
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _buildBottomControlsBar(raisedHandsCount: raisedHandsCount),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBar({required int listenersCount}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // Leave quietly button
          GestureDetector(
            onTap: _leaveRoom,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white12),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('✌️', style: TextStyle(fontSize: 14)),
                  SizedBox(width: 6),
                  Text(
                    'Leave quietly',
                    style: TextStyle(
                      color: Color(0xFFF87171),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 12),

          // Title & Topic
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.room.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if ((widget.room.topic ?? '').isNotEmpty)
                  Text(
                    widget.room.topic!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),

          // Listeners / Participant Count Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: ZevColors.primaryBlue.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: ZevColors.primaryBlue.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.headphones_rounded,
                  color: ZevColors.secondaryBlue,
                  size: 14,
                ),
                const SizedBox(width: 5),
                Text(
                  '${_participants.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeakerItem(VoiceStageParticipant speaker) {
    final vol = _audioVolumes[speaker.agoraUid] ?? 0;
    final isSpeaking = vol > 15;

    return GestureDetector(
      onTap: () {
        if (speaker.userId != _myId) {
          _showSpeakerActionsModal(speaker);
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              // Pulsating Green Glowing Ring if Speaking
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSpeaking
                        ? ZevColors.successGreen
                        : (speaker.isHost
                            ? const Color(0xFFFBBF24)
                            : Colors.transparent),
                    width: isSpeaking ? 3.5 : (speaker.isHost ? 2.0 : 0.0),
                  ),
                  boxShadow: isSpeaking
                      ? [
                          BoxShadow(
                            color: ZevColors.successGreen.withValues(alpha: 0.5),
                            blurRadius: 14,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                ),
              ),

              // Avatar
              CircleAvatar(
                radius: 34,
                backgroundColor: const Color(0xFF1E293B),
                backgroundImage: (speaker.avatarUrl != null && speaker.avatarUrl!.isNotEmpty)
                    ? CachedNetworkImageProvider(speaker.avatarUrl!)
                    : null,
                child: (speaker.avatarUrl == null || speaker.avatarUrl!.isEmpty)
                    ? Text(
                        speaker.displayName.isNotEmpty ? speaker.displayName[0] : 'U',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : null,
              ),

              // Mic Muted Badge in Corner
              Positioned(
                bottom: 2,
                right: 2,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: speaker.isMuted
                      ? const Color(0xFFEF4444)
                      : ZevColors.successGreen,
                  child: Icon(
                    speaker.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Display Name
          SizedBox(
            width: 78,
            child: Text(
              speaker.displayName,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

          // Role Badge: Host or Speaker
          if (speaker.isHost)
            Container(
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: const Text(
                'Host 👑',
                style: TextStyle(
                  color: Color(0xFFFBBF24),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else
            const Text(
              'Speaker',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildListenerItem(VoiceStageParticipant listener) {
    return GestureDetector(
      onTap: () {
        if (listener.userId != _myId) {
          _showListenerActionsModal(listener);
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: const Color(0xFF1E293B),
                backgroundImage: (listener.avatarUrl != null && listener.avatarUrl!.isNotEmpty)
                    ? CachedNetworkImageProvider(listener.avatarUrl!)
                    : null,
                child: (listener.avatarUrl == null || listener.avatarUrl!.isEmpty)
                    ? Text(
                        listener.displayName.isNotEmpty ? listener.displayName[0] : 'U',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
              ),

              // Raised Hand ✋ Badge
              if (listener.hasHandRaised)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF59E0B),
                      shape: BoxShape.circle,
                    ),
                    child: const Text(
                      '✋',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),

          // Display Name
          SizedBox(
            width: 62,
            child: Text(
              listener.displayName,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFCBD5E1),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControlsBar({required int raisedHandsCount}) {
    final isSpeakerOrHost = _myRole == VoiceStageRole.host || _myRole == VoiceStageRole.speaker;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.95),
        border: const Border(top: BorderSide(color: Colors.white10)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          // If Speaker or Host: Mic Toggle
          if (isSpeakerOrHost) ...[
            GestureDetector(
              onTap: _toggleMute,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: _isMuted
                      ? const Color(0xFFEF4444).withValues(alpha: 0.2)
                      : ZevColors.successGreen.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _isMuted ? const Color(0xFFEF4444) : ZevColors.successGreen,
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  color: _isMuted ? const Color(0xFFEF4444) : ZevColors.successGreen,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],

          // If Listener: "Raise Hand ✋" Button
          if (!isSpeakerOrHost) ...[
            Expanded(
              child: GestureDetector(
                onTap: _toggleRaiseHand,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 48,
                  decoration: BoxDecoration(
                    color: _hasRaisedHand
                        ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _hasRaisedHand ? const Color(0xFFF59E0B) : Colors.white12,
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _hasRaisedHand ? '✋ Hand Raised' : '✋ Raise Hand',
                        style: TextStyle(
                          color: _hasRaisedHand ? const Color(0xFFFBBF24) : Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],

          // If Host: Raised Hands Queue Button with Badge
          if (widget.isHost) ...[
            Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onTap: _showRaisedHandsSheet,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white12),
                    ),
                    child: const Center(
                      child: Text('✋', style: TextStyle(fontSize: 20)),
                    ),
                  ),
                ),
                if (raisedHandsCount > 0)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: CircleAvatar(
                      radius: 10,
                      backgroundColor: const Color(0xFFEF4444),
                      child: Text(
                        '$raisedHandsCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
          ],

          // Emoji Reactions Quick Bar
          Row(
            mainAxisSize: MainAxisSize.min,
            children: ['❤️', '👏', '🔥', '🚀', '😂'].map((emoji) {
              return GestureDetector(
                onTap: () => _sendEmojiReaction(emoji),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      emoji,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  void _showSpeakerActionsModal(VoiceStageParticipant speaker) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: const BoxDecoration(
          color: Color(0xFF0F172A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_rounded, color: Colors.white),
              title: Text('View @${speaker.username}\'s Profile',
                  style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileScreen(userId: speaker.userId),
                  ),
                );
              },
            ),
            if (widget.isHost && !speaker.isHost)
              ListTile(
                leading: const Icon(Icons.arrow_downward_rounded, color: Color(0xFFEF4444)),
                title: const Text('Move to Audience',
                    style: TextStyle(color: Color(0xFFEF4444))),
                onTap: () {
                  Navigator.pop(ctx);
                  _demoteParticipantToListener(speaker);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showListenerActionsModal(VoiceStageParticipant listener) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: const BoxDecoration(
          color: Color(0xFF0F172A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_rounded, color: Colors.white),
              title: Text('View @${listener.username}\'s Profile',
                  style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileScreen(userId: listener.userId),
                  ),
                );
              },
            ),
            if (widget.isHost)
              ListTile(
                leading: const Icon(Icons.mic_rounded, color: ZevColors.successGreen),
                title: const Text('Invite to Speak on Stage',
                    style: TextStyle(color: ZevColors.successGreen)),
                onTap: () {
                  Navigator.pop(ctx);
                  _promoteParticipantToSpeaker(listener);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingReactionWidget(_FloatingReaction reaction) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(reaction.id),
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: reaction.duration,
      onEnd: () {
        if (mounted) {
          setState(() {
            _activeReactions.removeWhere((r) => r.id == reaction.id);
          });
        }
      },
      builder: (context, progress, child) {
        final screenHeight = MediaQuery.of(context).size.height;
        final screenWidth = MediaQuery.of(context).size.width;

        final bottom = 90.0 + (progress * (screenHeight * 0.5));
        final left = (screenWidth * reaction.leftOffset) +
            (math.sin(progress * 6) * 20);
        final opacity = (1.0 - progress).clamp(0.0, 1.0);
        final scale = 0.8 + (progress * 0.5);

        return Positioned(
          bottom: bottom,
          left: left,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: Text(
                reaction.emoji,
                style: const TextStyle(fontSize: 28),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FloatingReaction {
  final String id;
  final String emoji;
  final double leftOffset;
  final Duration duration;

  _FloatingReaction({
    required this.emoji,
    required this.leftOffset,
    required this.duration,
  }) : id = '${DateTime.now().microsecondsSinceEpoch}_${math.Random().nextInt(9999)}';
}
