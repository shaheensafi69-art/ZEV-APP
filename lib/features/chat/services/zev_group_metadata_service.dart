import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GroupPermissions {
  final bool sendMessages;
  final bool sendMedia;
  final bool sendVoice;
  final bool sendStickers;
  final bool addMembers;
  final bool pinMessages;
  final bool changeGroupInfo;

  const GroupPermissions({
    this.sendMessages = true,
    this.sendMedia = true,
    this.sendVoice = true,
    this.sendStickers = true,
    this.addMembers = true,
    this.pinMessages = true,
    this.changeGroupInfo = false,
  });

  GroupPermissions copyWith({
    bool? sendMessages,
    bool? sendMedia,
    bool? sendVoice,
    bool? sendStickers,
    bool? addMembers,
    bool? pinMessages,
    bool? changeGroupInfo,
  }) {
    return GroupPermissions(
      sendMessages: sendMessages ?? this.sendMessages,
      sendMedia: sendMedia ?? this.sendMedia,
      sendVoice: sendVoice ?? this.sendVoice,
      sendStickers: sendStickers ?? this.sendStickers,
      addMembers: addMembers ?? this.addMembers,
      pinMessages: pinMessages ?? this.pinMessages,
      changeGroupInfo: changeGroupInfo ?? this.changeGroupInfo,
    );
  }

  Map<String, dynamic> toJson() => {
        'sendMessages': sendMessages,
        'sendMedia': sendMedia,
        'sendVoice': sendVoice,
        'sendStickers': sendStickers,
        'addMembers': addMembers,
        'pinMessages': pinMessages,
        'changeGroupInfo': changeGroupInfo,
      };

  factory GroupPermissions.fromJson(Map<String, dynamic> json) {
    return GroupPermissions(
      sendMessages: json['sendMessages'] ?? true,
      sendMedia: json['sendMedia'] ?? true,
      sendVoice: json['sendVoice'] ?? true,
      sendStickers: json['sendStickers'] ?? true,
      addMembers: json['addMembers'] ?? true,
      pinMessages: json['pinMessages'] ?? true,
      changeGroupInfo: json['changeGroupInfo'] ?? false,
    );
  }
}

class ZevGroupMetadataService {
  ZevGroupMetadataService._();
  static final ZevGroupMetadataService instance = ZevGroupMetadataService._();

  final _supabase = Supabase.instance.client;
  final Map<String, GroupPermissions> _permissionsCache = {};
  final Map<String, String> _descriptionCache = {};

  Future<GroupPermissions> getPermissions(String conversationId) async {
    if (conversationId.isEmpty) return const GroupPermissions();
    if (_permissionsCache.containsKey(conversationId)) {
      return _permissionsCache[conversationId]!;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('zev_group_perms_$conversationId');
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final perms = GroupPermissions.fromJson(map);
        _permissionsCache[conversationId] = perms;
        return perms;
      }
    } catch (e) {
      debugPrint('[ZevGroupMetadataService] getPermissions error: $e');
    }
    const fallback = GroupPermissions();
    _permissionsCache[conversationId] = fallback;
    return fallback;
  }

  Future<void> setPermissions(
    String conversationId,
    GroupPermissions perms,
  ) async {
    if (conversationId.isEmpty) return;
    _permissionsCache[conversationId] = perms;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'zev_group_perms_$conversationId',
        jsonEncode(perms.toJson()),
      );

      // Broadcast change to peers
      final channel = _supabase.channel('chat:conv:$conversationId');
      await channel.sendBroadcastMessage(
        event: 'group_permissions_updated',
        payload: perms.toJson(),
      );
    } catch (e) {
      debugPrint('[ZevGroupMetadataService] setPermissions error: $e');
    }
  }

  Future<String> getGroupDescription(String conversationId) async {
    if (conversationId.isEmpty) return '';
    if (_descriptionCache.containsKey(conversationId)) {
      return _descriptionCache[conversationId]!;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('zev_group_desc_$conversationId');
      if (cached != null) {
        _descriptionCache[conversationId] = cached;
        return cached;
      }
    } catch (_) {}
    return '';
  }

  Future<void> setGroupDescription(
    String conversationId,
    String description,
  ) async {
    if (conversationId.isEmpty) return;
    final clean = description.trim();
    _descriptionCache[conversationId] = clean;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('zev_group_desc_$conversationId', clean);

      // Attempt update in Supabase (if description column exists)
      try {
        await _supabase
            .from('conversations')
            .update({
              'description': clean,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', conversationId);
      } catch (_) {}

      // Broadcast update
      final channel = _supabase.channel('chat:conv:$conversationId');
      await channel.sendBroadcastMessage(
        event: 'group_description_updated',
        payload: {'description': clean},
      );
    } catch (e) {
      debugPrint('[ZevGroupMetadataService] setGroupDescription error: $e');
    }
  }

  String generateInviteLink(String conversationId) {
    return 'https://zevapp.com/g/$conversationId';
  }
}
