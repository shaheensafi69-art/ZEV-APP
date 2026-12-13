import 'dart:io';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/cloudflare_storage_service.dart';
import '../../../core/services/user_presence_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_toast.dart';
import '../../profile/screens/profile_screen.dart';
import '../screens/chat_conversation_screen.dart';
import '../screens/chat_shared_media_screen.dart';
import '../services/chat_service.dart';
import '../services/zev_group_metadata_service.dart';
import 'chat_wallpaper_sheet.dart';
import 'new_chat_sheet.dart';

class ZevGroupInfoSheet extends StatefulWidget {
  final String conversationId;
  final VoidCallback? onGroupUpdated;
  final VoidCallback? onLeftGroup;
  final VoidCallback? onSearchChat;

  const ZevGroupInfoSheet({
    super.key,
    required this.conversationId,
    this.onGroupUpdated,
    this.onLeftGroup,
    this.onSearchChat,
  });

  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    VoidCallback? onGroupUpdated,
    VoidCallback? onLeftGroup,
    VoidCallback? onSearchChat,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ZevGroupInfoSheet(
        conversationId: conversationId,
        onGroupUpdated: onGroupUpdated,
        onLeftGroup: onLeftGroup,
        onSearchChat: onSearchChat,
      ),
    );
  }

  @override
  State<ZevGroupInfoSheet> createState() => _ZevGroupInfoSheetState();
}

class _ZevGroupInfoSheetState extends State<ZevGroupInfoSheet> {
  GroupConversationDetails? _details;
  GroupPermissions _permissions = const GroupPermissions();
  String _description = '';
  bool _loading = true;
  bool _isUploadingAvatar = false;
  bool _isMuted = false;
  int _onlineCount = 0;
  String _memberSearchQuery = '';

  final TextEditingController _memberSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _memberSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final results = await Future.wait<dynamic>([
      ChatService.instance.fetchGroupDetails(widget.conversationId),
      ZevGroupMetadataService.instance.getPermissions(widget.conversationId),
      ZevGroupMetadataService.instance.getGroupDescription(widget.conversationId),
    ]);

    final details = results[0] as GroupConversationDetails?;
    final perms = results[1] as GroupPermissions;
    final desc = results[2] as String;

    int online = 0;
    if (details != null && details.members.isNotEmpty) {
      try {
        final uids = details.members.map((m) => m.userId).toList();
        final presMap =
            await UserPresenceService.instance.fetchPresenceMap(uids);
        online = presMap.values.where((p) => p.isOnline).length;
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _details = details;
        _permissions = perms;
        _description = desc;
        _onlineCount = online;
        _loading = false;
      });
    }
  }

  String get _myId => ChatService.instance.currentUserId ?? '';

  bool get _amIAdmin {
    if (_details == null || _myId.isEmpty) return false;
    return _details!.members.any((m) => m.userId == _myId && m.isAdmin);
  }

  bool get _amIOwner {
    if (_details == null || _myId.isEmpty) return false;
    return _details!.createdBy == _myId;
  }

  Future<void> _pickAndUploadAvatar() async {
    if (!_amIAdmin) {
      ZevToast.showInfo(context, 'Only group admins can update group picture.');
      return;
    }
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (picked == null) return;

    setState(() => _isUploadingAvatar = true);
    HapticFeedback.mediumImpact();

    try {
      final file = File(picked.path);
      final uploadedUrl = await CloudflareStorageService.instance.upload(
        bucket: 'avatars',
        path: 'group_${widget.conversationId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        file: file,
      );

      if (uploadedUrl.isNotEmpty) {
        await ChatService.instance.updateGroupAvatar(
          widget.conversationId,
          uploadedUrl,
        );
        widget.onGroupUpdated?.call();
        await _loadAll();
        if (mounted) {
          ZevToast.showSuccess(context, 'Group photo updated successfully!');
        }
      }
    } catch (e) {
      if (mounted) {
        ZevToast.showError(context, 'Failed to upload photo: $e');
      }
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  Future<void> _editTitle() async {
    if (!_amIAdmin || _details == null) return;
    final ctrl = TextEditingController(
      text: _details!.title == '...' ? '' : _details!.title,
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Rename Group',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            ),
          ),
          content: TextField(
            controller: ctrl,
            maxLength: 60,
            autofocus: true,
            style: TextStyle(
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              hintText: 'Enter group name',
              hintStyle: TextStyle(
                color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                final txt = ctrl.text.trim();
                if (txt.isNotEmpty && txt != '...') {
                  Navigator.pop(ctx, txt);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    ctrl.dispose();
    if (saved != null && saved.isNotEmpty && saved != _details!.title) {
      await ChatService.instance.updateGroupTitle(widget.conversationId, saved);
      widget.onGroupUpdated?.call();
      await _loadAll();
    }
  }

  Future<void> _editDescription() async {
    if (!_amIAdmin) return;
    final ctrl = TextEditingController(text: _description);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Group Description',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            ),
          ),
          content: TextField(
            controller: ctrl,
            maxLines: 4,
            maxLength: 250,
            autofocus: true,
            style: TextStyle(
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            ),
            decoration: InputDecoration(
              hintText: 'Add a description or rules for your group members...',
              hintStyle: TextStyle(
                color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    ctrl.dispose();
    if (saved != null) {
      await ZevGroupMetadataService.instance.setGroupDescription(
        widget.conversationId,
        saved,
      );
      setState(() => _description = saved);
      widget.onGroupUpdated?.call();
      if (mounted) {
        ZevToast.showSuccess(context, 'Group description saved.');
      }
    }
  }

  void _addMembers() {
    if (_details == null) return;
    final existingIds = _details!.members.map((m) => m.userId).toSet();
    NewChatSheet.showMemberPicker(
      context,
      excludeUserIds: existingIds,
      onConfirm: (selectedIds) async {
        await ChatService.instance
            .addGroupMembers(widget.conversationId, selectedIds);
        widget.onGroupUpdated?.call();
        await _loadAll();
      },
    );
  }

  void _showMuteOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131927) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mute Notifications',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.timer_outlined, color: ZevColors.secondaryBlue),
                title: const Text('For 8 hours'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ChatService.instance.muteConversation(
                    widget.conversationId,
                    duration: const Duration(hours: 8),
                  );
                  if (!mounted) return;
                  setState(() => _isMuted = true);
                  ZevToast.showSuccess(context, 'Notifications muted for 8 hours');
                },
              ),
              ListTile(
                leading: const Icon(Icons.date_range_rounded, color: ZevColors.secondaryBlue),
                title: const Text('For 1 week'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ChatService.instance.muteConversation(
                    widget.conversationId,
                    duration: const Duration(days: 7),
                  );
                  if (!mounted) return;
                  setState(() => _isMuted = true);
                  ZevToast.showSuccess(context, 'Notifications muted for 1 week');
                },
              ),
              ListTile(
                leading: const Icon(Icons.notifications_off_rounded, color: ZevColors.secondaryBlue),
                title: const Text('Always'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ChatService.instance.muteConversation(widget.conversationId);
                  if (!mounted) return;
                  setState(() => _isMuted = true);
                  ZevToast.showSuccess(context, 'Notifications muted indefinitely');
                },
              ),
              if (_isMuted)
                ListTile(
                  leading: const Icon(Icons.notifications_active_rounded, color: ZevColors.successGreen),
                  title: const Text('Unmute Notifications', style: TextStyle(color: ZevColors.successGreen, fontWeight: FontWeight.bold)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ChatService.instance.unmuteConversation(widget.conversationId);
                    if (!mounted) return;
                    setState(() => _isMuted = false);
                    ZevToast.showSuccess(context, 'Notifications unmuted');
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _showInviteSheet() {
    if (_details == null) return;
    ZevGroupInviteSheet.show(
      context,
      conversationId: widget.conversationId,
      groupTitle: _displayGroupTitle,
      groupAvatar: _details!.avatarUrl,
    );
  }

  void _openSharedMedia() {
    ChatSharedMediaScreen.open(
      context,
      conversationId: widget.conversationId,
      peerName: _displayGroupTitle,
    );
  }

  void _openThemePicker() {
    ChatWallpaperSheet.show(
      context,
      conversationId: widget.conversationId,
      initialTabIndex: 0,
      onWallpaperSelected: (_) {
        widget.onGroupUpdated?.call();
      },
    );
  }

  Future<void> _confirmLeave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Leave Group?',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            ),
          ),
          content: Text(
            'You will no longer receive updates or messages from this group.',
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.errorRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Leave Group'),
            ),
          ],
        );
      },
    );
    if (ok == true) {
      await ChatService.instance.leaveGroup(widget.conversationId);
      if (mounted) {
        Navigator.pop(context);
        widget.onLeftGroup?.call();
      }
    }
  }

  Future<void> _confirmDeleteGroup() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text(
            'Delete Group for Everyone?',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: ZevColors.errorRed,
            ),
          ),
          content: Text(
            'This action is irreversible. All messages, media, and members will be removed.',
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.errorRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete Group'),
            ),
          ],
        );
      },
    );
    if (ok == true) {
      await ChatService.instance.deleteGroup(widget.conversationId);
      if (mounted) {
        Navigator.pop(context);
        widget.onLeftGroup?.call();
      }
    }
  }

  String get _displayGroupTitle {
    if (_details == null) return 'Group Chat';
    final raw = _details!.title.trim();
    if (raw.isNotEmpty && raw != '...') return raw;
    if (_details!.members.isNotEmpty) {
      return _details!.members
          .take(3)
          .map((m) =>
              m.fullName.isNotEmpty ? m.fullName.split(' ').first : '@${m.username}')
          .join(', ');
    }
    return 'ZEV Community Group';
  }

  List<GroupMemberInfo> get _filteredMembers {
    if (_details == null) return [];
    if (_memberSearchQuery.trim().isEmpty) return _details!.members;
    final q = _memberSearchQuery.toLowerCase().trim();
    return _details!.members.where((m) {
      return m.username.toLowerCase().contains(q) ||
          m.fullName.toLowerCase().contains(q);
    }).toList();
  }

  Color _getMemberColor(String userId) {
    const colors = [
      Color(0xFF38BDF8),
      Color(0xFF34D399),
      Color(0xFFF472B6),
      Color(0xFFFBBF24),
      Color(0xFFA78BFA),
      Color(0xFFFB7185),
      Color(0xFF2DD4BF),
      Color(0xFF818CF8),
      Color(0xFFF97316),
    ];
    final hash = userId.hashCode.abs();
    return colors[hash % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.90,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.96)
                : Colors.white.withValues(alpha: 0.97),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              width: 1.5,
            ),
          ),
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: ZevColors.primaryBlue,
                  ),
                )
              : _details == null
                  ? Center(
                      child: Text(
                        'Group details unavailable',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : ZevColors.textMuted,
                        ),
                      ),
                    )
                  : CustomScrollView(
                      physics: const BouncingScrollPhysics(),
                      slivers: [
                        // Drag Handle
                        SliverToBoxAdapter(
                          child: Center(
                            child: Container(
                              margin: const EdgeInsets.only(top: 12, bottom: 8),
                              width: 44,
                              height: 5,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : ZevColors.border,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),

                        // Hero Header Card
                        SliverToBoxAdapter(
                          child: _buildHeroHeader(isDark),
                        ),

                        // Quick Actions Bar
                        SliverToBoxAdapter(
                          child: _buildQuickActions(isDark),
                        ),

                        // Group Permissions Switchboard (Admin only)
                        if (_amIAdmin)
                          SliverToBoxAdapter(
                            child: _buildPermissionsCard(isDark),
                          ),

                        // Member Section Header
                        SliverToBoxAdapter(
                          child: _buildMemberSectionHeader(isDark),
                        ),

                        // Member List
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final member = _filteredMembers[index];
                                return _buildMemberTile(member, isDark);
                              },
                              childCount: _filteredMembers.length,
                            ),
                          ),
                        ),

                        // Danger / Exit Zone
                        SliverToBoxAdapter(
                          child: _buildDangerZone(isDark),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(bool isDark) {
    final avatar = _details!.avatarUrl;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.70) : Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: isDark ? const Color(0xFF334155).withValues(alpha: 0.5) : const Color(0xFFE2E8F0),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // Avatar with Claymorphic ring & Camera Badge
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF6366F1), Color(0xFFEC4899)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(3.5),
                  child: CircleAvatar(
                    radius: 42,
                    backgroundColor: isDark ? const Color(0xFF131927) : const Color(0xFFF1F5F9),
                    backgroundImage: avatar.isNotEmpty ? CachedNetworkImageProvider(avatar) : null,
                    child: _isUploadingAvatar
                        ? const CircularProgressIndicator(color: ZevColors.primaryBlue)
                        : avatar.isEmpty
                            ? const Icon(
                                Icons.groups_rounded,
                                size: 44,
                                color: Color(0xFF38BDF8),
                              )
                            : null,
                  ),
                ),
                if (_amIAdmin)
                  GestureDetector(
                    onTap: _pickAndUploadAvatar,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: ZevColors.primaryBlue,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? const Color(0xFF131927) : Colors.white,
                          width: 2.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.4),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // Group Title with Inline Edit
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    _displayGroupTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                if (_amIAdmin) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _editTitle,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        size: 16,
                        color: ZevColors.secondaryBlue,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),

            // Description / Bio
            GestureDetector(
              onTap: _amIAdmin ? _editDescription : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.4) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _description.isNotEmpty
                            ? _description
                            : (_amIAdmin
                                ? 'Add group description or rules...'
                                : 'No group description set.'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontStyle: _description.isEmpty ? FontStyle.italic : FontStyle.normal,
                          color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                        ),
                      ),
                    ),
                    if (_amIAdmin && _description.isEmpty) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 14,
                        color: ZevColors.primaryBlue,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Chips Row: Members, Online, E2EE
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                _buildInfoChip(
                  icon: Icons.people_alt_rounded,
                  label: '${_details!.members.length} Members',
                  color: const Color(0xFF38BDF8),
                  isDark: isDark,
                ),
                if (_onlineCount > 0)
                  _buildInfoChip(
                    icon: Icons.fiber_manual_record_rounded,
                    label: '$_onlineCount Online',
                    color: ZevColors.successGreen,
                    isDark: isDark,
                  ),
                _buildInfoChip(
                  icon: Icons.lock_rounded,
                  label: 'E2EE Private',
                  color: const Color(0xFFA78BFA),
                  isDark: isDark,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildActionBtn(
            icon: Icons.search_rounded,
            label: 'Search',
            color: const Color(0xFF38BDF8),
            isDark: isDark,
            onTap: () {
              Navigator.pop(context);
              widget.onSearchChat?.call();
            },
          ),
          _buildActionBtn(
            icon: _isMuted ? Icons.notifications_off_rounded : Icons.notifications_rounded,
            label: _isMuted ? 'Muted' : 'Mute',
            color: _isMuted ? ZevColors.warningAmber : const Color(0xFF6366F1),
            isDark: isDark,
            onTap: _showMuteOptions,
          ),
          _buildActionBtn(
            icon: Icons.qr_code_rounded,
            label: 'Invite Link',
            color: const Color(0xFF10B981),
            isDark: isDark,
            onTap: _showInviteSheet,
          ),
          _buildActionBtn(
            icon: Icons.photo_library_rounded,
            label: 'Media',
            color: const Color(0xFFEC4899),
            isDark: isDark,
            onTap: _openSharedMedia,
          ),
          _buildActionBtn(
            icon: Icons.palette_rounded,
            label: 'Theme',
            color: const Color(0xFFF59E0B),
            isDark: isDark,
            onTap: _openThemePicker,
          ),
        ],
      ),
    );
  }

  Widget _buildActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155).withValues(alpha: 0.6)
                    : const Color(0xFFE2E8F0),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: isDark ? 0.22 : 0.12),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.6) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark ? const Color(0xFF334155).withValues(alpha: 0.5) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.admin_panel_settings_rounded,
                  size: 20,
                  color: Color(0xFF38BDF8),
                ),
                const SizedBox(width: 8),
                Text(
                  'Member Permissions',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildPermSwitch(
              title: 'Send Messages',
              subtitle: 'Allow regular members to send text messages',
              value: _permissions.sendMessages,
              onChanged: (v) => _updatePerm(_permissions.copyWith(sendMessages: v)),
              isDark: isDark,
            ),
            _buildPermSwitch(
              title: 'Send Media & Photos',
              subtitle: 'Allow photos, videos and attachments',
              value: _permissions.sendMedia,
              onChanged: (v) => _updatePerm(_permissions.copyWith(sendMedia: v)),
              isDark: isDark,
            ),
            _buildPermSwitch(
              title: 'Send Voice Notes',
              subtitle: 'Allow voice and audio recording',
              value: _permissions.sendVoice,
              onChanged: (v) => _updatePerm(_permissions.copyWith(sendVoice: v)),
              isDark: isDark,
            ),
            _buildPermSwitch(
              title: 'Add Other Members',
              subtitle: 'Allow members to invite friends',
              value: _permissions.addMembers,
              onChanged: (v) => _updatePerm(_permissions.copyWith(addMembers: v)),
              isDark: isDark,
            ),
            _buildPermSwitch(
              title: 'Pin Messages',
              subtitle: 'Allow pinning important announcements',
              value: _permissions.pinMessages,
              onChanged: (v) => _updatePerm(_permissions.copyWith(pinMessages: v)),
              isDark: isDark,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermSwitch({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
          ),
        ),
        value: value,
        activeTrackColor: ZevColors.primaryBlue,
        onChanged: onChanged,
      ),
    );
  }

  Future<void> _updatePerm(GroupPermissions perms) async {
    setState(() => _permissions = perms);
    await ZevGroupMetadataService.instance.setPermissions(
      widget.conversationId,
      perms,
    );
    if (!mounted) return;
    ZevToast.showSuccess(context, 'Permissions updated.');
  }

  Widget _buildMemberSectionHeader(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Members (${_details!.members.length})',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                ),
              ),
              if (_amIAdmin || _permissions.addMembers)
                TextButton.icon(
                  onPressed: _addMembers,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                  label: const Text(
                    'Add Members',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // Search box
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              controller: _memberSearchCtrl,
              onChanged: (v) => setState(() => _memberSearchQuery = v),
              style: TextStyle(
                fontSize: 13,
                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              ),
              decoration: InputDecoration(
                hintText: 'Search members...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberTile(GroupMemberInfo member, bool isDark) {
    final isMe = member.userId == _myId;
    final isOwner = member.isOwner;
    final isAdmin = member.isAdmin && !isOwner;
    final userColor = _getMemberColor(member.userId);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.6) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : const Color(0xFFE2E8F0),
        ),
      ),
      child: ListTile(
        onTap: () {
          ZevGroupMemberQuickSheet.show(
            context,
            conversationId: widget.conversationId,
            member: member,
            amIAdmin: _amIAdmin,
            isOwner: _amIOwner,
            onMemberUpdated: () async {
              widget.onGroupUpdated?.call();
              await _loadAll();
            },
          );
        },
        leading: Stack(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: userColor.withValues(alpha: 0.2),
              backgroundImage: member.avatarUrl.isNotEmpty
                  ? CachedNetworkImageProvider(member.avatarUrl)
                  : null,
              child: member.avatarUrl.isEmpty
                  ? Text(
                      member.username.isNotEmpty
                          ? member.username[0].toUpperCase()
                          : 'U',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: userColor,
                      ),
                    )
                  : null,
            ),
          ],
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                isMe ? '@${member.username} (You)' : '@${member.username}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                ),
              ),
            ),
            if (member.isVerified) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.verified_rounded,
                size: 14,
                color: ZevColors.primaryBlue,
              ),
            ],
          ],
        ),
        subtitle: member.fullName.isNotEmpty
            ? Text(
                member.fullName,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                ),
              )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isOwner)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '👑 Owner',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              )
            else if (isAdmin)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '🛡️ Admin',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDangerZone(bool isDark) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _confirmLeave,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Leave Group'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ZevColors.errorRed,
                  side: BorderSide(
                    color: ZevColors.errorRed.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            if (_amIOwner) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _confirmDeleteGroup,
                  icon: const Icon(Icons.delete_forever_rounded),
                  label: const Text('Delete Group for Everyone'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ZevColors.errorRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dedicated Invite Link & QR Code Sheet
class ZevGroupInviteSheet extends StatelessWidget {
  final String conversationId;
  final String groupTitle;
  final String groupAvatar;

  const ZevGroupInviteSheet({
    super.key,
    required this.conversationId,
    required this.groupTitle,
    required this.groupAvatar,
  });

  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    required String groupTitle,
    required String groupAvatar,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ZevGroupInviteSheet(
        conversationId: conversationId,
        groupTitle: groupTitle,
        groupAvatar: groupAvatar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inviteLink =
        ZevGroupMetadataService.instance.generateInviteLink(conversationId);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : ZevColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Group Invite Link',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              groupTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ZevColors.secondaryBlue,
              ),
            ),
            const SizedBox(height: 20),

            // QR Code Container
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: QrImageView(
                data: inviteLink,
                version: QrVersions.auto,
                size: 190,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF0F172A),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.circle,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Link Display & Copy
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link_rounded, color: ZevColors.secondaryBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      inviteLink,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: inviteLink));
                      HapticFeedback.lightImpact();
                      ZevToast.showSuccess(context, 'Invite link copied to clipboard!');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Share Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Share.share(
                    'Join our group "$groupTitle" on ZEV Messenger:\n$inviteLink',
                  );
                },
                icon: const Icon(Icons.share_rounded),
                label: const Text('Share Invite Link'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ZevColors.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Member Quick Action Modal
class ZevGroupMemberQuickSheet extends StatelessWidget {
  final String conversationId;
  final GroupMemberInfo member;
  final bool amIAdmin;
  final bool isOwner;
  final VoidCallback? onMemberUpdated;
  final ValueChanged<String>? onMention;

  const ZevGroupMemberQuickSheet({
    super.key,
    required this.conversationId,
    required this.member,
    required this.amIAdmin,
    required this.isOwner,
    this.onMemberUpdated,
    this.onMention,
  });

  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    required GroupMemberInfo member,
    required bool amIAdmin,
    required bool isOwner,
    VoidCallback? onMemberUpdated,
    ValueChanged<String>? onMention,
  }) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => ZevGroupMemberQuickSheet(
        conversationId: conversationId,
        member: member,
        amIAdmin: amIAdmin,
        isOwner: isOwner,
        onMemberUpdated: onMemberUpdated,
        onMention: onMention,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final myId = ChatService.instance.currentUserId ?? '';
    final isMe = member.userId == myId;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4.5,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : ZevColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Profile info
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: ZevColors.primaryBlue.withValues(alpha: 0.15),
                  backgroundImage: member.avatarUrl.isNotEmpty
                      ? CachedNetworkImageProvider(member.avatarUrl)
                      : null,
                  child: member.avatarUrl.isEmpty
                      ? const Icon(Icons.person, color: ZevColors.primaryBlue, size: 28)
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '@${member.username}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                              ),
                            ),
                          ),
                          if (member.isVerified) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: ZevColors.primaryBlue,
                            ),
                          ],
                        ],
                      ),
                      if (member.fullName.isNotEmpty)
                        Text(
                          member.fullName,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (member.isOwner)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('👑 Owner', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                  )
                else if (member.isAdmin)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('🛡️ Admin', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            const Divider(),

            // Actions List
            if (!isMe)
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline_rounded, color: ZevColors.secondaryBlue),
                title: const Text('Message Privately'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChatConversationScreen(
                        peerId: member.userId,
                        peerUsername: member.username,
                        peerFullName: member.fullName,
                        peerAvatar: member.avatarUrl,
                        isPeerVerified: member.isVerified,
                      ),
                    ),
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.person_outline_rounded, color: ZevColors.secondaryBlue),
              title: const Text('View Profile'),
              onTap: () {
                Navigator.pop(context);
                ProfileScreen.open(context, userId: member.userId);
              },
            ),
            if (onMention != null && !isMe)
              ListTile(
                leading: const Icon(Icons.alternate_email_rounded, color: ZevColors.secondaryBlue),
                title: const Text('Mention in Chat'),
                onTap: () {
                  Navigator.pop(context);
                  onMention?.call(member.username);
                },
              ),
            if (amIAdmin && !isMe && !member.isOwner) ...[
              ListTile(
                leading: Icon(
                  member.isAdmin ? Icons.shield_outlined : Icons.shield_rounded,
                  color: const Color(0xFF6366F1),
                ),
                title: Text(member.isAdmin ? 'Dismiss as Admin' : 'Promote to Admin'),
                onTap: () async {
                  Navigator.pop(context);
                  await ChatService.instance.setGroupMemberRole(
                    conversationId: conversationId,
                    userId: member.userId,
                    role: member.isAdmin ? 'member' : 'admin',
                  );
                  onMemberUpdated?.call();
                },
              ),
              if (isOwner)
                ListTile(
                  leading: const Icon(Icons.vpn_key_rounded, color: Color(0xFFF59E0B)),
                  title: const Text('Transfer Group Ownership'),
                  onTap: () async {
                    Navigator.pop(context);
                    await ChatService.instance.transferGroupOwnership(
                      conversationId: conversationId,
                      newOwnerId: member.userId,
                    );
                    onMemberUpdated?.call();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.person_remove_rounded, color: ZevColors.errorRed),
                title: const Text('Remove from Group', style: TextStyle(color: ZevColors.errorRed, fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(context);
                  await ChatService.instance.removeGroupMember(
                    conversationId,
                    member.userId,
                  );
                  onMemberUpdated?.call();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
