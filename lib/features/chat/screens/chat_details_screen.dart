import 'dart:async';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/chat_lock_service.dart';
import '../../../core/services/social_graph_service.dart';
import '../../../core/services/user_presence_service.dart';
import '../../../core/services/zev_contact_nickname_service.dart';
import '../../../core/services/zev_ghost_mode_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../profile/screens/profile_screen.dart';
import '../services/chat_service.dart';
import '../services/chat_wallpaper_service.dart';
import '../services/zev_scheduled_message_service.dart';
import '../widgets/chat_wallpaper_sheet.dart';
import '../widgets/zev_scheduled_messages_sheet.dart';
import 'chat_shared_media_screen.dart';

/// Screen displaying Chat Details, Partner Profile summary, shared media,
/// and in-chat settings (Wallpaper, Schedule, Lock, Ghost Mode, Pin, Archive, Mute).
class ChatDetailsScreen extends StatefulWidget {
  final String conversationId;
  final String peerId;
  final String peerUsername;
  final String peerFullName;
  final String peerAvatar;
  final bool isPeerVerified;
  final bool isGroup;

  const ChatDetailsScreen({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.peerUsername,
    required this.peerFullName,
    required this.peerAvatar,
    this.isPeerVerified = false,
    this.isGroup = false,
  });

  static Future<T?> open<T>(
    BuildContext context, {
    required String conversationId,
    required String peerId,
    required String peerUsername,
    required String peerFullName,
    required String peerAvatar,
    bool isPeerVerified = false,
    bool isGroup = false,
  }) {
    return Navigator.of(context).push<T>(
      MaterialPageRoute(
        builder: (_) => ChatDetailsScreen(
          conversationId: conversationId,
          peerId: peerId,
          peerUsername: peerUsername,
          peerFullName: peerFullName,
          peerAvatar: peerAvatar,
          isPeerVerified: isPeerVerified,
          isGroup: isGroup,
        ),
      ),
    );
  }

  @override
  State<ChatDetailsScreen> createState() => _ChatDetailsScreenState();
}

class _ChatDetailsScreenState extends State<ChatDetailsScreen> {
  SupabaseClient get _supabase => Supabase.instance.client;
  String get _myId => _supabase.auth.currentUser?.id ?? '';
  String get _threadKey => widget.conversationId.isNotEmpty
      ? widget.conversationId
      : 'direct_${widget.peerId}';

  Map<String, dynamic>? _profile;
  bool _bioExpanded = false;

  // Media
  List<Map<String, dynamic>> _sharedMedia = [];
  int _sharedMediaCount = 0;
  bool _isLoadingMedia = true;

  // Settings state
  bool _isLocked = false;
  bool _isGhost = false;
  bool _isPinned = false;
  bool _isArchived = false;
  bool _isMuted = false;
  bool _iBlockedPeer = false;
  bool _isPeerOnline = false;
  int _scheduledCount = 0;
  String? _wallpaperUrl;
  String? _customNickname;

  @override
  void initState() {
    super.initState();
    _isLocked = ChatLockService.instance.isChatLocked(_threadKey);
    _isGhost = ZevGhostModeService.instance.isGhostModeEnabled;
    _wallpaperUrl = ChatWallpaperService.instance.getWallpaper(widget.conversationId);
    _customNickname = ZevContactNicknameService.instance.getNickname(widget.peerId);

    _loadPeerProfile();
    _loadSharedMedia();
    _loadChatSettings();
    _loadScheduledCount();
    _checkPresence();
  }

  Future<void> _checkPresence() async {
    if (widget.peerId.isNotEmpty && !widget.isGroup) {
      final map = await UserPresenceService.instance.fetchPresenceMap([widget.peerId]);
      if (mounted && map.containsKey(widget.peerId)) {
        setState(() {
          _isPeerOnline = map[widget.peerId]?.isOnline ?? false;
        });
      }
    }
  }

  Future<void> _loadPeerProfile() async {
    if (widget.peerId.isEmpty || widget.isGroup) {
      return;
    }
    try {
      final res = await _supabase
          .from('profiles')
          .select('id, username, first_name, last_name, avatar_url, is_verified, bio, category, website, phone, email')
          .eq('id', widget.peerId)
          .maybeSingle();

      if (res != null && mounted) {
        setState(() {
          _profile = Map<String, dynamic>.from(res);
        });
      }
    } catch (e) {
      debugPrint('[ChatDetailsScreen] _loadPeerProfile error: $e');
    }
  }

  Future<void> _loadSharedMedia() async {
    if (widget.conversationId.isEmpty) {
      if (mounted) setState(() => _isLoadingMedia = false);
      return;
    }
    try {
      final rows = await _supabase
          .from('direct_messages')
          .select('id, attachment_url, attachment_type, file_name, message_type, message_text, created_at')
          .eq('conversation_id', widget.conversationId)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false)
          .limit(80);

      final List<Map<String, dynamic>> allRows =
          List<Map<String, dynamic>>.from(rows as List);

      final mediaList = allRows.where((m) {
        final url = m['attachment_url']?.toString() ?? '';
        final type = (m['attachment_type']?.toString() ??
                m['message_type']?.toString() ??
                '')
            .toLowerCase();
        return url.isNotEmpty &&
            (type == 'image' ||
                type == 'video' ||
                url.endsWith('.jpg') ||
                url.endsWith('.png') ||
                url.endsWith('.webp') ||
                url.endsWith('.mp4'));
      }).toList();

      int totalCount = mediaList.length;
      final RegExp urlRegex = RegExp(r'(https?:\/\/[^\s]+|www\.[^\s]+)', caseSensitive: false);
      for (final m in allRows) {
        final type = (m['attachment_type']?.toString() ?? m['message_type']?.toString() ?? '').toLowerCase();
        final text = m['message_text']?.toString() ?? '';
        if (type == 'file' ||
            type == 'post_share' ||
            type == 'reel_share' ||
            (text.isNotEmpty && urlRegex.hasMatch(text))) {
          totalCount++;
        }
      }

      if (mounted) {
        setState(() {
          _sharedMedia = mediaList;
          _sharedMediaCount = totalCount;
          _isLoadingMedia = false;
        });
      }
    } catch (e) {
      debugPrint('[ChatDetailsScreen] _loadSharedMedia error: $e');
      if (mounted) setState(() => _isLoadingMedia = false);
    }
  }

  Future<void> _loadChatSettings() async {
    if (_myId.isEmpty) return;

    // Check blocked status
    if (widget.peerId.isNotEmpty && !widget.isGroup) {
      try {
        final b = await _supabase
            .from('user_blocks')
            .select('id')
            .eq('blocker_id', _myId)
            .eq('blocked_id', widget.peerId)
            .maybeSingle();
        if (mounted) setState(() => _iBlockedPeer = b != null);
      } catch (_) {}
    }

    // Check pin & archive
    if (widget.conversationId.isNotEmpty) {
      try {
        final conv = await _supabase
            .from('conversations')
            .select('pinned_by, is_archived, wallpaper_url')
            .eq('id', widget.conversationId)
            .maybeSingle();

        if (conv != null && mounted) {
          final pinnedBy = List<String>.from(conv['pinned_by'] ?? []);
          setState(() {
            _isPinned = pinnedBy.contains(_myId);
            if (conv['wallpaper_url'] != null) {
              _wallpaperUrl = conv['wallpaper_url'].toString();
            }
          });
        }
      } catch (_) {}

      // Check archives table
      try {
        final arch = await _supabase
            .from('conversation_archives')
            .select('id')
            .eq('conversation_id', widget.conversationId)
            .eq('user_id', _myId)
            .maybeSingle();
        if (arch != null && mounted) {
          setState(() => _isArchived = true);
        }
      } catch (_) {}
    }
  }

  Future<void> _loadScheduledCount() async {
    if (widget.conversationId.isEmpty) return;
    try {
      final count = await ZevScheduledMessageService.instance
          .getPendingCountForConversation(widget.conversationId);
      if (mounted) setState(() => _scheduledCount = count);
    } catch (_) {}
  }

  Future<void> _toggleLock(bool target) async {
    final allowed = await ChatLockService.instance.authenticate(
      context,
      reason: target ? 'Authenticate to lock chat' : 'Authenticate to unlock chat',
    );
    if (!allowed) return;

    await ChatLockService.instance.setChatLock(_threadKey, target);
    if (mounted) {
      setState(() => _isLocked = target);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            target
                ? 'Chat is now locked with Face ID / Fingerprint / PIN.'
                : 'Chat lock removed.',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          backgroundColor: ZevColors.deepNavy,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _toggleGhost(bool target) async {
    final enabled = await ZevGhostModeService.instance.toggleGhostMode();
    if (mounted) {
      setState(() => _isGhost = enabled);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enabled
                ? 'Ghost Mode Enabled: Read receipts & typing status are hidden'
                : 'Ghost Mode Disabled',
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _togglePin(bool target) async {
    if (widget.conversationId.isEmpty) return;
    await ChatService.instance.togglePinConversation(widget.conversationId, target);
    if (mounted) setState(() => _isPinned = target);
  }

  Future<void> _toggleArchive(bool target) async {
    if (widget.conversationId.isEmpty) return;
    await ChatService.instance.toggleArchiveConversation(widget.conversationId, target);
    if (mounted) {
      setState(() => _isArchived = target);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            target ? 'Chat moved to Archived' : 'Chat unarchived',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  void _showMuteDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131927) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Mute Notifications',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.access_time_rounded),
                title: const Text('8 Hours'),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await ChatService.instance.muteConversation(
                    widget.conversationId,
                    duration: const Duration(hours: 8),
                  );
                  if (mounted) setState(() => _isMuted = true);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.date_range_rounded),
                title: const Text('1 Week'),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await ChatService.instance.muteConversation(
                    widget.conversationId,
                    duration: const Duration(days: 7),
                  );
                  if (mounted) setState(() => _isMuted = true);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_off_rounded),
                title: const Text('Always'),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await ChatService.instance.muteConversation(
                    widget.conversationId,
                    duration: const Duration(days: 3650),
                  );
                  if (mounted) setState(() => _isMuted = true);
                },
              ),
              if (_isMuted)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_active_rounded, color: ZevColors.primaryBlue),
                  title: const Text('Unmute Notifications', style: TextStyle(color: ZevColors.primaryBlue)),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await ChatService.instance.unmuteConversation(widget.conversationId);
                    if (mounted) setState(() => _isMuted = false);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _showEditNicknameDialog() {
    final textCtrl = TextEditingController(text: _customNickname ?? '');
    showDialog(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Contact Nickname'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Set a private nickname for this contact. Only you will see it.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textCtrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'e.g. Shaheen, Bestie, Bro',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newName = textCtrl.text.trim();
              Navigator.pop(dlgCtx);
              await ZevContactNicknameService.instance.setNickname(widget.peerId, newName);
              if (mounted) {
                setState(() {
                  _customNickname = newName.isNotEmpty ? newName : null;
                });
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmClearChat() {
    showDialog(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Clear Chat?'),
        content: const Text(
          'All messages in this chat will be deleted for you. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ZevColors.errorRed),
            onPressed: () async {
              Navigator.pop(dlgCtx);
              if (widget.conversationId.isNotEmpty) {
                await ChatService.instance.deleteConversationForMe(widget.conversationId);
              }
              if (mounted) {
                Navigator.of(context).pop('cleared');
              }
            },
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmBlockUser() {
    final willBlock = !_iBlockedPeer;
    showDialog(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(willBlock ? 'Block User?' : 'Unblock User?'),
        content: Text(
          willBlock
              ? 'Blocked contacts will no longer be able to call you or send you messages.'
              : 'You will be able to receive messages and calls from this user again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: willBlock ? ZevColors.errorRed : ZevColors.primaryBlue,
            ),
            onPressed: () async {
              Navigator.pop(dlgCtx);
              final ok = willBlock
                  ? await SocialGraphService.instance.blockUser(widget.peerId)
                  : await SocialGraphService.instance.unblockUser(widget.peerId);
              if (ok && mounted) {
                setState(() => _iBlockedPeer = willBlock);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(willBlock ? 'User blocked.' : 'User unblocked.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Text(
              willBlock ? 'Block' : 'Unblock',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _reportUser() {
    SocialGraphService.instance.showReportSheet(
      context,
      targetType: 'user',
      targetId: widget.peerId,
      reportedUserId: widget.peerId,
      targetLabel: '@${widget.peerUsername}',
    );
  }

  void _openThemePicker({int initialTab = 0}) {
    ChatWallpaperSheet.show(
      context,
      conversationId: widget.conversationId,
      peerId: widget.peerId,
      initialTabIndex: initialTab,
      onWallpaperSelected: (wp) {
        if (mounted) setState(() => _wallpaperUrl = wp);
      },
    );
  }

  void _openWallpaperPicker() => _openThemePicker(initialTab: 1);

  void _openScheduledMessages() {
    ZevScheduledMessagesSheet.show(
      context,
      conversationId: widget.conversationId,
      onSendNow: (msg) async {
        await ZevScheduledMessageService.instance.dispatchNow(msg.id);
        await _loadScheduledCount();
      },
      onDelete: (msg) async {
        await ZevScheduledMessageService.instance.cancelScheduled(msg.id);
        await _loadScheduledCount();
      },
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMe = widget.peerId == _myId;

    final avatar = (_profile?['avatar_url']?.toString().isNotEmpty ?? false)
        ? _profile!['avatar_url'].toString()
        : widget.peerAvatar;

    final fullName = (_profile != null &&
            (_profile!['first_name'] != null || _profile!['last_name'] != null))
        ? '${_profile!['first_name'] ?? ''} ${_profile!['last_name'] ?? ''}'.trim()
        : widget.peerFullName;

    final username = (_profile?['username']?.toString().isNotEmpty ?? false)
        ? _profile!['username'].toString()
        : widget.peerUsername;

    final isVerified = (_profile?['is_verified'] == true) || widget.isPeerVerified;
    final bio = (_profile?['bio']?.toString() ?? '').trim();
    final category = (_profile?['category']?.toString() ?? '').trim();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
      extendBodyBehindAppBar: false,
      appBar: AppBar(
        backgroundColor: isDark
            ? const Color(0xFF0B0F19).withValues(alpha: 0.72)
            : const Color(0xFFF8FAFC).withValues(alpha: 0.82),
        foregroundColor: isDark ? Colors.white : ZevColors.deepNavy,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(color: Colors.transparent),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (val) {
              if (val == 'profile') {
                ProfileScreen.open(context, userId: widget.peerId);
              } else if (val == 'report') {
                _reportUser();
              } else if (val == 'block') {
                _confirmBlockUser();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'profile',
                child: Text('View Public Profile'),
              ),
              PopupMenuItem(
                value: 'block',
                child: Text(_iBlockedPeer ? 'Unblock User' : 'Block User'),
              ),
              const PopupMenuItem(
                value: 'report',
                child: Text('Report User', style: TextStyle(color: ZevColors.errorRed)),
              ),
            ],
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
          gradient: isDark
              ? const RadialGradient(
                  center: Alignment(0, -0.85),
                  radius: 1.35,
                  colors: [
                    Color(0xFF142138),
                    Color(0xFF0C1220),
                    Color(0xFF080D17),
                  ],
                )
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFEFF6FF),
                    Color(0xFFF8FAFC),
                  ],
                ),
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 40),
          child: Column(
            children: [
            // ================= 1. Top Profile Banner =================
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () {
                      if (avatar.isNotEmpty) _openFullScreenImage(avatar);
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: ZevColors.primaryBlue.withValues(alpha: 0.35),
                              width: 3,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 48,
                            backgroundColor: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFE2E8F0),
                            backgroundImage: avatar.isNotEmpty
                                ? CachedNetworkImageProvider(avatar)
                                : null,
                            child: avatar.isEmpty
                                ? Icon(
                                    widget.isGroup
                                        ? Icons.groups_rounded
                                        : Icons.person_rounded,
                                    size: 46,
                                    color: isDark
                                        ? const Color(0xFF64748B)
                                        : const Color(0xFF94A3B8),
                                  )
                                : null,
                          ),
                        ),
                        if (!widget.isGroup && _isPeerOnline)
                          Positioned(
                            bottom: 4,
                            right: 4,
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF0B0F19)
                                      : const Color(0xFFF8FAFC),
                                  width: 3.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          (_customNickname != null && _customNickname!.isNotEmpty)
                              ? _customNickname!
                              : (fullName.isNotEmpty ? fullName : '@$username'),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : ZevColors.deepNavy,
                            letterSpacing: -0.3,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isVerified) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.verified_rounded,
                          size: 19,
                          color: ZevColors.primaryBlue,
                        ),
                      ],
                      if (isMe) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'You',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: ZevColors.primaryBlue,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (username.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '@$username',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : ZevColors.textSecondary,
                      ),
                    ),
                  ],
                  if (category.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        category,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                  if (bio.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () => setState(() => _bioExpanded = !_bioExpanded),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF131D2E).withValues(alpha: 0.65)
                                  : Colors.white.withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.white.withValues(alpha: 0.70),
                                width: 1.0,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  bio,
                                  maxLines: _bioExpanded ? 20 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: isDark
                                        ? const Color(0xFFE2E8F0)
                                        : const Color(0xFF334155),
                                  ),
                                ),
                                if (bio.length > 80) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _bioExpanded ? 'Show less' : 'See more',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: ZevColors.primaryBlue,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ================= 2. Action Buttons Row =================
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildQuickActionBtn(
                    context,
                    icon: Icons.person_outline_rounded,
                    label: 'Profile',
                    onTap: () => ProfileScreen.open(context, userId: widget.peerId),
                  ),
                  _buildQuickActionBtn(
                    context,
                    icon: Icons.search_rounded,
                    label: 'Search',
                    onTap: () => Navigator.of(context).pop('search'),
                  ),
                  _buildQuickActionBtn(
                    context,
                    icon: Icons.palette_rounded,
                    label: 'Theme',
                    onTap: () => _openThemePicker(initialTab: 0),
                  ),
                  _buildQuickActionBtn(
                    context,
                    icon: _isMuted
                        ? Icons.notifications_off_rounded
                        : Icons.notifications_none_rounded,
                    label: _isMuted ? 'Muted' : 'Mute',
                    iconColor: _isMuted ? const Color(0xFFEF4444) : null,
                    onTap: _showMuteDialog,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ================= 3. Media, links and docs =================
            _buildGlassCard(
              context: context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () {
                      ChatSharedMediaScreen.open(
                        context,
                        conversationId: widget.conversationId,
                        peerName: fullName.isNotEmpty ? fullName : widget.peerUsername,
                      );
                    },
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Media, links and docs',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                '$_sharedMediaCount',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : ZevColors.textMuted,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 13,
                                color: isDark
                                    ? const Color(0xFF64748B)
                                    : const Color(0xFF94A3B8),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_isLoadingMedia)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (_sharedMedia.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Text(
                        'No shared media yet in this chat.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark
                              ? const Color(0xFF64748B)
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 84,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _sharedMedia.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final item = _sharedMedia[idx];
                          final url = item['attachment_url']?.toString() ?? '';
                          final isVid = (item['attachment_type'] ?? item['message_type']) == 'video';

                          return GestureDetector(
                            onTap: () {
                              if (url.isNotEmpty) _openFullScreenImage(url);
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(
                                children: [
                                  CachedNetworkImage(
                                    imageUrl: url,
                                    width: 74,
                                    height: 70,
                                    fit: BoxFit.cover,
                                    placeholder: (_, _) => Container(
                                      width: 74,
                                      height: 70,
                                      color: isDark
                                          ? const Color(0xFF1E293B)
                                          : const Color(0xFFE2E8F0),
                                    ),
                                    errorWidget: (context, url, error) => Container(
                                      width: 74,
                                      height: 70,
                                      color: isDark
                                          ? const Color(0xFF1E293B)
                                          : const Color(0xFFE2E8F0),
                                      child: const Icon(Icons.broken_image_rounded, size: 20),
                                    ),
                                  ),
                                  if (isVid)
                                    Positioned.fill(
                                      child: Container(
                                        color: Colors.black.withValues(alpha: 0.3),
                                        child: const Center(
                                          child: Icon(
                                            Icons.play_circle_fill_rounded,
                                            color: Colors.white,
                                            size: 24,
                                          ),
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

            const SizedBox(height: 16),

            // ================= 4. Chat Settings & Features =================
            _buildGlassCard(
              context: context,
              child: Column(
                children: [
                  if (!widget.isGroup && widget.peerId.isNotEmpty && !isMe) ...[
                    _buildSettingTile(
                      icon: Icons.edit_note_rounded,
                      title: 'Contact Nickname',
                      subtitle: _customNickname != null && _customNickname!.isNotEmpty
                          ? _customNickname!
                          : 'Set custom nickname for this contact',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _showEditNicknameDialog,
                    ),
                    _buildDivider(isDark),
                  ],
                  _buildSettingTile(
                    icon: Icons.palette_rounded,
                    title: 'Chat Theme & Colors',
                    subtitle: '21 Luxury themes & custom chat bubbles',
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openThemePicker(initialTab: 0),
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: Icons.wallpaper_rounded,
                    title: 'Chat Wallpaper',
                    subtitle: _wallpaperUrl != null
                        ? 'Custom wallpaper active'
                        : 'Default wallpaper',
                    trailing: _wallpaperUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: _wallpaperUrl!.startsWith('assets/')
                                ? Image.asset(
                                    _wallpaperUrl!,
                                    width: 28,
                                    height: 28,
                                    fit: BoxFit.cover,
                                  )
                                : CachedNetworkImage(
                                    imageUrl: _wallpaperUrl!,
                                    width: 28,
                                    height: 28,
                                    fit: BoxFit.cover,
                                  ),
                          )
                        : const Icon(Icons.chevron_right_rounded),
                    onTap: _openWallpaperPicker,
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: Icons.schedule_rounded,
                    title: 'Scheduled Messages',
                    subtitle: _scheduledCount > 0
                        ? '$_scheduledCount scheduled message(s)'
                        : 'Send messages at a scheduled date & time',
                    trailing: _scheduledCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF38BDF8),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$_scheduledCount',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : const Icon(Icons.chevron_right_rounded),
                    onTap: _openScheduledMessages,
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: Icons.lock_outline_rounded,
                    title: 'Chat Lock',
                    subtitle: 'Require Face ID / PIN to open this chat',
                    trailing: Switch.adaptive(
                      value: _isLocked,
                      activeTrackColor: ZevColors.primaryBlue,
                      onChanged: (v) => _toggleLock(v),
                    ),
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: Icons.visibility_off_outlined,
                    title: 'Ghost Mode',
                    subtitle: 'Hide read receipts & typing status',
                    trailing: Switch.adaptive(
                      value: _isGhost,
                      activeTrackColor: const Color(0xFF6366F1),
                      onChanged: (v) => _toggleGhost(v),
                    ),
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: _isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    title: 'Pin Chat',
                    subtitle: 'Keep this chat pinned to the top of inbox',
                    trailing: Switch.adaptive(
                      value: _isPinned,
                      activeTrackColor: ZevColors.primaryBlue,
                      onChanged: (v) => _togglePin(v),
                    ),
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: _isArchived
                        ? Icons.archive_rounded
                        : Icons.archive_outlined,
                    title: 'Archive Chat',
                    subtitle: 'Move chat to Archived section',
                    trailing: Switch.adaptive(
                      value: _isArchived,
                      activeTrackColor: ZevColors.primaryBlue,
                      onChanged: (v) => _toggleArchive(v),
                    ),
                  ),
                  _buildDivider(isDark),
                  _buildSettingTile(
                    icon: _isMuted
                        ? Icons.notifications_off_rounded
                        : Icons.notifications_none_rounded,
                    title: 'Mute Notifications',
                    subtitle: _isMuted ? 'Muted' : 'Sound & notifications on',
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _showMuteDialog,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ================= 5. Danger / Privacy Zone =================
            _buildGlassCard(
              context: context,
              child: Column(
                children: [
                  _buildSettingTile(
                    icon: Icons.delete_outline_rounded,
                    title: 'Clear Chat',
                    subtitle: 'Delete messages from this chat for me',
                    titleColor: ZevColors.errorRed,
                    iconColor: ZevColors.errorRed,
                    onTap: _confirmClearChat,
                  ),
                  if (!widget.isGroup && widget.peerId.isNotEmpty) ...[
                    _buildDivider(isDark),
                    _buildSettingTile(
                      icon: Icons.block_rounded,
                      title: _iBlockedPeer ? 'Unblock User' : 'Block User',
                      subtitle: _iBlockedPeer
                          ? 'Allow calls and messages again'
                          : 'Stop receiving calls and messages',
                      titleColor: _iBlockedPeer ? ZevColors.primaryBlue : ZevColors.errorRed,
                      iconColor: _iBlockedPeer ? ZevColors.primaryBlue : ZevColors.errorRed,
                      onTap: _confirmBlockUser,
                    ),
                    _buildDivider(isDark),
                    _buildSettingTile(
                      icon: Icons.flag_outlined,
                      title: 'Report User',
                      subtitle: 'Report inappropriate behavior or spam',
                      titleColor: ZevColors.errorRed,
                      iconColor: ZevColors.errorRed,
                      onTap: _reportUser,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _buildGlassCard({
    required BuildContext context,
    required Widget child,
    EdgeInsetsGeometry? margin,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF131D2E).withValues(alpha: 0.65)
                  : Colors.white.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.75),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionBtn(
    BuildContext context, {
    required IconData icon,
    required String label,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            width: 76,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF142033).withValues(alpha: 0.65)
                  : Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.70),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: iconColor ?? ZevColors.primaryBlue,
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? const Color(0xFFE2E8F0) : ZevColors.deepNavy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    Color? titleColor,
    Color? iconColor,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (iconColor ?? ZevColors.primaryBlue).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 20,
                color: iconColor ?? ZevColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor ??
                          (isDark ? Colors.white : ZevColors.deepNavy),
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : ZevColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 58,
      endIndent: 16,
      color: isDark
          ? Colors.white.withValues(alpha: 0.06)
          : const Color(0xFF0F172A).withValues(alpha: 0.06),
    );
  }
}
