import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/zev_theme.dart';

/// Real-time Live Support Chat screen synced with `support_conversations`,
/// `support_messages`, ZEV Admin Console, and the Telegram Support Bot.
class ZevLiveSupportScreen extends StatefulWidget {
  final String source;
  const ZevLiveSupportScreen({super.key, this.source = 'app'});

  static Future<void> open(BuildContext context, {String source = 'app'}) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ZevLiveSupportScreen(source: source)),
    );
  }

  @override
  State<ZevLiveSupportScreen> createState() => _ZevLiveSupportScreenState();
}

class _ZevLiveSupportScreenState extends State<ZevLiveSupportScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.payBaseUrl,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 18),
    ),
  );
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String? _conversationId;
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadSupportChat();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadSupportChat() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final res = await _dio.get(
        '/api/v1/support/chat',
        queryParameters: {'userId': user.id},
      );
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : {};
      if (data['success'] == true) {
        final convId = data['conversationId']?.toString();
        final msgs = List<Map<String, dynamic>>.from(
          (data['messages'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        if (mounted) {
          setState(() {
            _conversationId = convId;
            _messages = msgs;
            _loading = false;
          });
          _scrollToBottom();
        }
        if (convId != null && convId.isNotEmpty) {
          _subscribeRealtime(convId);
        }
      } else {
        if (mounted) setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _subscribeRealtime(String convId) {
    _channel?.unsubscribe();
    _channel = _client
        .channel('app-live-support-$convId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'support_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: convId,
          ),
          callback: (payload) {
            final row = Map<String, dynamic>.from(payload.newRecord);
            if (!mounted) return;
            final exists = _messages.any((m) => m['id'] == row['id']);
            if (!exists) {
              setState(() => _messages.add(row));
              _scrollToBottom();
            }
          },
        )
        .subscribe();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    final user = _client.auth.currentUser;
    if (text.isEmpty || _sending || user == null) return;

    HapticFeedback.selectionClick();
    final clientMsgId =
        'sup_${DateTime.now().microsecondsSinceEpoch}_${user.id.substring(0, 6)}';
    final optimistic = <String, dynamic>{
      'id': clientMsgId,
      'sender_type': 'user',
      'sender_name': user.email ?? 'You',
      'content': text,
      'created_at': DateTime.now().toIso8601String(),
    };

    setState(() {
      _messages.add(optimistic);
      _controller.clear();
      _sending = true;
    });
    _scrollToBottom();

    try {
      final profile = await _client
          .from('profiles')
          .select('username, first_name, last_name')
          .eq('id', user.id)
          .maybeSingle();

      final senderName = profile?['username'] != null
          ? '@${profile!['username']}'
          : (user.email ?? 'ZEV User');

      final res = await _dio.post(
        '/api/v1/support/chat',
        data: {
          'conversationId': _conversationId,
          'userId': user.id,
          'guestName': senderName,
          'guestEmail': user.email,
          'source': widget.source,
          'message': text,
          'clientMessageId': clientMsgId,
        },
      );

      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : {};
      if (data['success'] == true) {
        final convId = data['conversationId']?.toString();
        if (convId != null && convId.isNotEmpty && _conversationId != convId) {
          _conversationId = convId;
          _subscribeRealtime(convId);
        }
        final savedMsg = data['message'];
        if (savedMsg is Map && mounted) {
          setState(() {
            final idx = _messages.indexWhere((m) => m['id'] == clientMsgId);
            if (idx != -1) {
              _messages[idx] = Map<String, dynamic>.from(savedMsg);
            }
          });
        }
      }
    } catch (_) {
      // Keep optimistic bubble; user can retry if needed
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF5F8FC),
      appBar: AppBar(
        backgroundColor: isDark ? ZevColors.darkCard : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ZEV Live Support',
              style: TextStyle(
                color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Instant Telegram & Admin Support Sync',
              style: TextStyle(
                color: isDark ? ZevColors.darkTextMuted : ZevColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: isDark ? ZevColors.darkCard : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isDark ? ZevColors.darkBorder : ZevColors.border,
                              ),
                            ),
                            child: Text(
                              'Need help with Coins, Billing, or your Account?\nSend a message below and our support team will receive an instant notification and reply here in real time.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.5,
                                color: isDark ? ZevColors.darkTextSecondary : ZevColors.deepNavy,
                              ),
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          if (msg['sender_type'] == 'system') {
                            return Center(
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: ZevColors.primaryBlue.withValues(alpha: 0.30),
                                  ),
                                ),
                                child: Text(
                                  (msg['content'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: ZevColors.primaryBlue,
                                  ),
                                ),
                              ),
                            );
                          }
                          final isUser = msg['sender_type'] == 'user';
                          return Align(
                            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.78,
                              ),
                              decoration: BoxDecoration(
                                color: isUser
                                    ? ZevColors.primaryBlue
                                    : (isDark ? ZevColors.darkCard : Colors.white),
                                borderRadius: BorderRadius.circular(16),
                                border: isUser
                                    ? null
                                    : Border.all(
                                        color: isDark ? ZevColors.darkBorder : ZevColors.border,
                                      ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!isUser)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        (msg['sender_name'] ?? 'ZEV Support').toString(),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: ZevColors.primaryBlue,
                                        ),
                                      ),
                                    ),
                                  Text(
                                    (msg['content'] ?? '').toString(),
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: isUser
                                          ? Colors.white
                                          : (isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: isDark ? ZevColors.darkCard : Colors.white,
                border: Border(
                  top: BorderSide(color: isDark ? ZevColors.darkBorder : ZevColors.border),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Write a message to ZEV Support...',
                        filled: true,
                        fillColor: isDark ? ZevColors.darkCard : ZevColors.softSurface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    style: IconButton.styleFrom(
                      backgroundColor: ZevColors.primaryBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
