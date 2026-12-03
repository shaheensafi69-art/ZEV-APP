import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/zev_theme.dart';
import '../services/zev_scheduled_message_service.dart';

/// Interactive Sheet displaying pending Scheduled Messages for a conversation.
class ZevScheduledMessagesSheet extends StatelessWidget {
  final String conversationId;

  final Function(ZevScheduledMessage msg)? onSendNow;
  final Function(ZevScheduledMessage msg)? onDelete;

  const ZevScheduledMessagesSheet({
    super.key,
    required this.conversationId,
    this.onSendNow,
    this.onDelete,
  });

  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    Function(ZevScheduledMessage msg)? onSendNow,
    Function(ZevScheduledMessage msg)? onDelete,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      isScrollControlled: true,
      builder: (ctx) => ZevScheduledMessagesSheet(
        conversationId: conversationId,
        onSendNow: onSendNow,
        onDelete: onDelete,
      ),
    );
  }

  String _formatScheduledTime(DateTime dt) {
    final now = DateTime.now();
    final diff = dt.difference(now);
    final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    final timeStr = '$hour:$minute $ampm';

    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      if (diff.inMinutes > 0 && diff.inMinutes < 60) {
        return 'Today at $timeStr (in ${diff.inMinutes}m)';
      }
      return 'Today at $timeStr';
    } else if (dt.day == now.day + 1 && dt.month == now.month && dt.year == now.year) {
      return 'Tomorrow at $timeStr';
    } else {
      return '${dt.day}/${dt.month}/${dt.year} at $timeStr';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<List<ZevScheduledMessage>>(
      valueListenable: ZevScheduledMessageService.instance.queueNotifier,
      builder: (context, queue, _) {
        final items = queue
            .where((m) => m.conversationId == conversationId)
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.75,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A).withValues(alpha: 0.94)
                    : Colors.white.withValues(alpha: 0.96),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.9),
                  width: 1.5,
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Pull Handle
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
                    const SizedBox(height: 16),

                    // Header
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.schedule_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Scheduled Messages',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? Colors.white
                                      : ZevColors.deepNavy,
                                ),
                              ),
                              Text(
                                '${items.length} pending automated dispatch',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : ZevColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : ZevColors.textMuted,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: Column(
                          children: [
                            Icon(
                              Icons.alarm_off_rounded,
                              size: 48,
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFCBD5E1),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No scheduled messages for this chat',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : ZevColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: items.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final m = items[i];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E293B)
                                        .withValues(alpha: 0.6)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.messageText.isNotEmpty
                                              ? m.messageText
                                              : (m.fileName ??
                                                  'Scheduled attachment'),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: isDark
                                                ? Colors.white
                                                : ZevColors.deepNavy,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.access_time_rounded,
                                              size: 13,
                                              color: isDark
                                                  ? const Color(0xFF38BDF8)
                                                  : ZevColors.primaryBlue,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              _formatScheduledTime(
                                                  m.scheduledAt),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : ZevColors.primaryBlue,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Send Now button
                                  IconButton(
                                    icon: const Icon(Icons.send_rounded,
                                        size: 19),
                                    color: const Color(0xFF10B981),
                                    tooltip: 'Send Now',
                                    onPressed: () async {
                                      HapticFeedback.lightImpact();
                                      await ZevScheduledMessageService
                                          .instance
                                          .sendNow(m.id);
                                    },
                                  ),
                                  // Cancel button
                                  IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 19),
                                    color: ZevColors.errorRed,
                                    tooltip: 'Cancel',
                                    onPressed: () async {
                                      HapticFeedback.lightImpact();
                                      await ZevScheduledMessageService
                                          .instance
                                          .cancelMessage(m.id);
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
