import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_service.dart';

/// Data model representing a message scheduled for future delivery.
class ZevScheduledMessage {
  final String id;
  final String conversationId;
  final String messageText;
  final String messageType;
  final DateTime scheduledAt;
  final String peerId;
  final bool isGroup;
  final String? replyToId;
  final String? attachmentUrl;
  final String? attachmentType;
  final String? fileName;

  const ZevScheduledMessage({
    required this.id,
    required this.conversationId,
    required this.messageText,
    this.messageType = 'text',
    required this.scheduledAt,
    required this.peerId,
    this.isGroup = false,
    this.replyToId,
    this.attachmentUrl,
    this.attachmentType,
    this.fileName,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'conversation_id': conversationId,
      'message_text': messageText,
      'message_type': messageType,
      'scheduled_at': scheduledAt.toIso8601String(),
      'peer_id': peerId,
      'is_group': isGroup,
      'reply_to_id': replyToId,
      'attachment_url': attachmentUrl,
      'attachment_type': attachmentType,
      'file_name': fileName,
    };
  }

  factory ZevScheduledMessage.fromMap(Map<String, dynamic> map) {
    return ZevScheduledMessage(
      id: map['id']?.toString() ?? '',
      conversationId: map['conversation_id']?.toString() ?? '',
      messageText: map['message_text']?.toString() ?? '',
      messageType: map['message_type']?.toString() ?? 'text',
      scheduledAt: DateTime.tryParse(map['scheduled_at']?.toString() ?? '') ??
          DateTime.now(),
      peerId: map['peer_id']?.toString() ?? '',
      isGroup: map['is_group'] == true,
      replyToId: map['reply_to_id']?.toString(),
      attachmentUrl: map['attachment_url']?.toString(),
      attachmentType: map['attachment_type']?.toString(),
      fileName: map['file_name']?.toString(),
    );
  }
}

/// Service managing Scheduled Messages for future automated dispatch in ZEV.
/// Fully synchronized with Supabase `scheduled_messages` and PostgreSQL `dispatch_due_scheduled_messages()`
/// so messages deliver even when the app is completely closed.
class ZevScheduledMessageService {
  ZevScheduledMessageService._() {
    _startDispatchTimer();
  }
  static final ZevScheduledMessageService instance =
      ZevScheduledMessageService._();

  static const String _prefKey = 'zev_scheduled_messages_queue';

  final ValueNotifier<List<ZevScheduledMessage>> queueNotifier =
      ValueNotifier<List<ZevScheduledMessage>>([]);

  Timer? _timer;
  SupabaseClient get _supabase => Supabase.instance.client;

  void _startDispatchTimer() {
    _loadQueue();
    _syncWithSupabase();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _checkAndDispatch());
  }

  Future<void> _loadQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(_prefKey);
      if (str != null && str.isNotEmpty) {
        final decoded = jsonDecode(str);
        if (decoded is List) {
          queueNotifier.value = decoded
              .map((e) => ZevScheduledMessage.fromMap(Map<String, dynamic>.from(e)))
              .toList();
          return;
        }
      }
    } catch (_) {}
    queueNotifier.value = [];
  }

  Future<void> _saveQueue(List<ZevScheduledMessage> list) async {
    queueNotifier.value = List.unmodifiable(list);
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(list.map((e) => e.toMap()).toList());
      await prefs.setString(_prefKey, jsonStr);
    } catch (_) {}
  }

  /// Sync pending scheduled messages from Supabase server
  Future<void> _syncWithSupabase() async {
    try {
      final myId = _supabase.auth.currentUser?.id;
      if (myId == null) return;

      final res = await _supabase
          .from('scheduled_messages')
          .select()
          .eq('sender_id', myId)
          .eq('is_dispatched', false);

      if (res.isNotEmpty) {
        final remoteItems = res.map((row) {
          return ZevScheduledMessage(
            id: row['id']?.toString() ?? '',
            conversationId: row['conversation_id']?.toString() ?? '',
            peerId: row['receiver_id']?.toString() ?? '',
            isGroup: row['is_group'] == true,
            messageText: row['message_text']?.toString() ?? '',
            messageType: row['message_type']?.toString() ?? 'text',
            scheduledAt: DateTime.tryParse(row['scheduled_at']?.toString() ?? '') ??
                DateTime.now(),
            replyToId: row['reply_to_message_id']?.toString(),
            attachmentUrl: row['attachment_url']?.toString(),
            attachmentType: row['attachment_type']?.toString(),
            fileName: row['file_name']?.toString(),
          );
        }).toList();

        // Merge keeping remote + local
        final map = <String, ZevScheduledMessage>{};
        for (final m in queueNotifier.value) {
          map[m.id] = m;
        }
        for (final r in remoteItems) {
          map[r.id] = r;
        }
        await _saveQueue(map.values.toList());
      }
    } catch (_) {}
  }

  /// Returns scheduled messages for a given conversation.
  List<ZevScheduledMessage> getForConversation(String conversationId) {
    return queueNotifier.value
        .where((m) => m.conversationId == conversationId)
        .toList();
  }

  /// Returns count of pending scheduled messages for a conversation.
  Future<int> getPendingCountForConversation(String conversationId) async {
    return getForConversation(conversationId).length;
  }

  /// Schedules a message for future automated delivery.
  /// Writes to both local cache and Supabase backend.
  Future<void> scheduleMessage({
    required String conversationId,
    required String peerId,
    required bool isGroup,
    required String messageText,
    required DateTime scheduledAt,
    String messageType = 'text',
    String? replyToId,
    String? attachmentUrl,
    String? attachmentType,
    String? fileName,
  }) async {
    final localId = 'sched_${DateTime.now().microsecondsSinceEpoch}';
    final item = ZevScheduledMessage(
      id: localId,
      conversationId: conversationId,
      peerId: peerId,
      isGroup: isGroup,
      messageText: messageText,
      messageType: messageType,
      scheduledAt: scheduledAt,
      replyToId: replyToId,
      attachmentUrl: attachmentUrl,
      attachmentType: attachmentType,
      fileName: fileName,
    );

    final updated = List<ZevScheduledMessage>.from(queueNotifier.value)..add(item);
    await _saveQueue(updated);

    // Sync to Supabase table `scheduled_messages`
    try {
      final myId = _supabase.auth.currentUser?.id;
      if (myId != null) {
        final inserted = await _supabase.from('scheduled_messages').insert({
          'conversation_id': conversationId,
          'sender_id': myId,
          'receiver_id': isGroup ? null : (peerId.isNotEmpty ? peerId : null),
          'is_group': isGroup,
          'message_text': messageText,
          'message_type': messageType,
          'attachment_url': attachmentUrl,
          'attachment_type': attachmentType,
          'file_name': fileName,
          'reply_to_message_id': replyToId,
          'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        }).select().maybeSingle();

        if (inserted != null && inserted['id'] != null) {
          final serverId = inserted['id'].toString();
          // Update local item with server UUID
          final fixedList = queueNotifier.value.map((m) {
            if (m.id == localId) {
              return ZevScheduledMessage(
                id: serverId,
                conversationId: m.conversationId,
                messageText: m.messageText,
                messageType: m.messageType,
                scheduledAt: m.scheduledAt,
                peerId: m.peerId,
                isGroup: m.isGroup,
                replyToId: m.replyToId,
                attachmentUrl: m.attachmentUrl,
                attachmentType: m.attachmentType,
                fileName: m.fileName,
              );
            }
            return m;
          }).toList();
          await _saveQueue(fixedList);
        }
      }
    } catch (e) {
      debugPrint('[ZevScheduledMessageService] Remote insert note: $e');
    }
  }

  /// Cancels a scheduled message.
  Future<void> cancelMessage(String id) async {
    final updated = List<ZevScheduledMessage>.from(queueNotifier.value)
      ..removeWhere((m) => m.id == id);
    await _saveQueue(updated);

    try {
      final myId = _supabase.auth.currentUser?.id;
      if (myId != null) {
        await _supabase
            .from('scheduled_messages')
            .delete()
            .eq('id', id)
            .eq('sender_id', myId);
      }
    } catch (_) {}
  }

  /// Alias for cancelling a scheduled message.
  Future<void> cancelScheduled(String id) => cancelMessage(id);

  /// Sends a scheduled message right now.
  Future<void> sendNow(String id) async {
    final match = queueNotifier.value.where((m) => m.id == id).firstOrNull;
    if (match != null) {
      await _dispatchItem(match);
      await cancelMessage(id);
    }
  }

  /// Alias for dispatching immediately.
  Future<void> dispatchNow(String id) => sendNow(id);

  /// Checks and dispatches due messages both locally and via server RPC
  Future<void> _checkAndDispatch() async {
    // 1. Invoke server-side dispatch RPC to deliver any messages processed in background
    try {
      await _supabase.rpc('dispatch_due_scheduled_messages');
    } catch (_) {}

    // 2. Dispatch local queue items if due
    final now = DateTime.now();
    final current = List<ZevScheduledMessage>.from(queueNotifier.value);
    final due = current.where((m) => m.scheduledAt.isBefore(now)).toList();

    for (final item in due) {
      try {
        await _dispatchItem(item);
        current.removeWhere((m) => m.id == item.id);
        // Mark dispatched in Supabase if exists
        unawaited(_supabase
            .from('scheduled_messages')
            .update({
              'is_dispatched': true,
              'dispatched_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', item.id)
            .catchError((_) => {}));
      } catch (_) {}
    }

    if (due.isNotEmpty) {
      await _saveQueue(current);
    }
  }

  Future<void> _dispatchItem(ZevScheduledMessage item) async {
    await ChatService.instance.sendMessage(
      conversationId: item.conversationId,
      peerId: item.peerId,
      isGroup: item.isGroup,
      messageText: item.messageText,
      messageType: item.messageType,
      attachmentType: item.attachmentType,
      attachmentUrl: item.attachmentUrl,
      fileName: item.fileName,
      replyToMessageId: item.replyToId,
    );
  }

  void dispose() {
    _timer?.cancel();
  }
}
