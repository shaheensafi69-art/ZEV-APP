import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/utils/web_url_helper.dart';
import '../../main_navigation/screens/zev_main_layout.dart';
import '../models/chat_conversation_item.dart';
import '../services/chat_service.dart';
import 'chat_conversation_screen.dart';

/// Screen displaying all archived conversations with quick unarchive options.
class ArchivedChatsScreen extends StatefulWidget {
  final List<ChatConversationItem>? archivedItems;
  final VoidCallback? onRefreshNeeded;

  const ArchivedChatsScreen({
    super.key,
    this.archivedItems,
    this.onRefreshNeeded,
  });

  static Future<void> open(
    BuildContext context, {
    List<ChatConversationItem>? archivedItems,
    VoidCallback? onRefreshNeeded,
  }) {
    if (kIsWeb) setBrowserUrl('/messages/archived');
    if (ZevMainLayout.desktopContentNavKey.currentState != null) {
      return ZevMainLayout.desktopContentNavKey.currentState!.push(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/messages/archived'),
          builder: (_) => ArchivedChatsScreen(
            archivedItems: archivedItems,
            onRefreshNeeded: onRefreshNeeded,
          ),
        ),
      );
    }
    return Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/messages/archived'),
        builder: (_) => ArchivedChatsScreen(
          archivedItems: archivedItems,
          onRefreshNeeded: onRefreshNeeded,
        ),
      ),
    );
  }

  @override
  State<ArchivedChatsScreen> createState() => _ArchivedChatsScreenState();
}

class _ArchivedChatsScreenState extends State<ArchivedChatsScreen> {
  late List<ChatConversationItem> _items;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.archivedItems != null) {
      _items = List.from(widget.archivedItems!);
    } else {
      _items = [];
      _loadArchivedChats();
    }
  }

  Future<void> _loadArchivedChats() async {
    setState(() => _isLoading = true);
    try {
      final snapshot = await ChatService.instance.fetchInbox();
      if (mounted) {
        setState(() {
          _items = snapshot.conversations.where((c) => c.isArchived).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _unarchive(ChatConversationItem item) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _items.removeWhere((i) => i.threadKey == item.threadKey);
    });
    await ChatService.instance
        .toggleArchiveConversation(item.conversationId, false);
    widget.onRefreshNeeded?.call();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Chat unarchived: ${item.displayTitle}'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0A0F1D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.95)
            : Colors.white.withValues(alpha: 0.95),
        elevation: 0,
        centerTitle: false,
        title: Row(
          children: [
            Text(
              'Archived Chats',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isDark ? Colors.white : ZevColors.deepNavy,
              ),
            ),
            if (_items.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_items.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF6366F1),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6366F1)),
            )
          : _items.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFEEF2FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.archive_outlined,
                      size: 48,
                      color: Color(0xFF6366F1),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Archived Chats',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : ZevColors.deepNavy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Chats you archive will appear here.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : ZevColors.textMuted,
                    ),
                  ),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _items.length,
              separatorBuilder: (context, index) => Divider(
                height: 1,
                indent: 72,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.05),
              ),
              itemBuilder: (context, index) {
                final item = _items[index];
                return Dismissible(
                  key: Key(item.threadKey),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: const Color(0xFF6366F1),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    child: const Icon(
                      Icons.unarchive_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  onDismissed: (_) => _unarchive(item),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: CircleAvatar(
                      radius: 24,
                      backgroundColor: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE2E8F0),
                      backgroundImage: item.displayAvatar.isNotEmpty
                          ? NetworkImage(item.displayAvatar)
                          : null,
                      child: item.displayAvatar.isEmpty
                          ? Icon(
                              item.isGroup
                                  ? Icons.groups_rounded
                                  : Icons.person_rounded,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                            )
                          : null,
                    ),
                    title: Text(
                      item.displayTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : ZevColors.deepNavy,
                      ),
                    ),
                    subtitle: Text(
                      item.lastMessageText.isNotEmpty
                          ? item.lastMessageText
                          : 'No messages yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : ZevColors.textMuted,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.unarchive_outlined),
                      tooltip: 'Unarchive Chat',
                      color: const Color(0xFF6366F1),
                      onPressed: () => _unarchive(item),
                    ),
                    onTap: () async {
                      await ChatConversationScreen.open(
                        context,
                        conversationId: item.conversationId,
                        peerId: item.peerId,
                        peerUsername: item.peerUsername,
                        peerFullName: item.peerFullName,
                        peerAvatar: item.peerAvatar,
                        isPeerVerified: item.isPeerVerified,
                        isGroup: item.isGroup,
                        groupTitle: item.groupTitle,
                        groupAvatar: item.groupAvatar,
                      );
                      widget.onRefreshNeeded?.call();
                    },
                  ),
                );
              },
            ),
    );
  }
}
