import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/direct_message_model.dart';

/// Service managing Pinned Messages in Direct & Group Conversations for ZEV.
/// Persists pinned message IDs locally via SharedPreferences and syncs with Supabase.
class ZevPinnedMessagesService {
  ZevPinnedMessagesService._();
  static final ZevPinnedMessagesService instance = ZevPinnedMessagesService._();

  static const String _prefPrefix = 'zev_pinned_msgs_';

  /// Conversation ID -> List of Pinned Message IDs (ordered most recent pin first)
  final ValueNotifier<Map<String, List<String>>> pinnedNotifier =
      ValueNotifier<Map<String, List<String>>>({});

  /// Fetches pinned message IDs for a specific conversation.
  Future<List<String>> getPinnedMessageIds(String conversationId) async {
    if (conversationId.isEmpty) return [];

    // Check memory cache first
    final mem = pinnedNotifier.value[conversationId];
    if (mem != null) return List.unmodifiable(mem);

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefPrefix$conversationId';
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          final list = decoded.map((e) => e.toString()).toList();
          _updateMemory(conversationId, list);
          return list;
        }
      }
    } catch (_) {}

    return [];
  }

  /// Fetches pinned messages as models by filtering current message list.
  Future<List<DirectMessageModel>> getPinnedMessages(
    String conversationId, {
    List<DirectMessageModel>? currentMessages,
  }) async {
    final ids = await getPinnedMessageIds(conversationId);
    if (ids.isEmpty || currentMessages == null || currentMessages.isEmpty) {
      return [];
    }
    final map = {for (final m in currentMessages) m.id: m};
    return ids
        .where((id) => map.containsKey(id))
        .map((id) => map[id]!)
        .toList();
  }

  /// Checks if a message is pinned.
  bool isPinned(String conversationId, String messageId) {
    final list = pinnedNotifier.value[conversationId] ?? [];
    return list.contains(messageId);
  }

  /// Pins a message at the top of the conversation.
  Future<void> pinMessage(String conversationId, dynamic message) async {
    final String messageId =
        message is DirectMessageModel ? message.id : message.toString();
    if (conversationId.isEmpty || messageId.isEmpty) return;

    final current = List<String>.from(await getPinnedMessageIds(conversationId));
    if (!current.contains(messageId)) {
      current.insert(0, messageId); // Latest pinned at start
      await _persist(conversationId, current);
      _syncToRemote(conversationId, messageId, isPinned: true);
    }
  }

  /// Unpins a message.
  Future<void> unpinMessage(String conversationId, String messageId) async {
    if (conversationId.isEmpty || messageId.isEmpty) return;

    final current = List<String>.from(await getPinnedMessageIds(conversationId));
    if (current.remove(messageId)) {
      await _persist(conversationId, current);
      _syncToRemote(conversationId, messageId, isPinned: false);
    }
  }

  /// Clears all pinned messages for a conversation.
  Future<void> clearAllPinned(String conversationId) async {
    if (conversationId.isEmpty) return;
    await _persist(conversationId, []);
  }

  Future<void> _persist(String conversationId, List<String> list) async {
    _updateMemory(conversationId, list);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefPrefix$conversationId';
      if (list.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(list));
      }
    } catch (_) {}
  }

  void _updateMemory(String conversationId, List<String> list) {
    final copy = Map<String, List<String>>.from(pinnedNotifier.value);
    copy[conversationId] = List.unmodifiable(list);
    pinnedNotifier.value = copy;
  }

  /// Syncs pin state with remote Supabase database if column/table is available.
  Future<void> _syncToRemote(
    String conversationId,
    String messageId, {
    required bool isPinned,
  }) async {
    try {
      final client = Supabase.instance.client;
      await client
          .from('direct_messages')
          .update({
            'is_pinned': isPinned,
            'pinned_at': isPinned ? DateTime.now().toUtc().toIso8601String() : null,
          })
          .eq('id', messageId);
    } catch (_) {
      // Supabase table might not have is_pinned column yet; local persistence remains rock-solid.
    }
  }
}
