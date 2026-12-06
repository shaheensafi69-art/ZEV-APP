import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// WhatsApp / Telegram grade Interactive Poll Message Bubble for ZEV.
class PollMessageBubble extends StatelessWidget {
  final Map<String, dynamic> pollData;
  final String currentUserId;
  final bool isMe;
  final String timeText;
  final Widget? statusIcon;
  final Function(int optionIndex) onVote;

  const PollMessageBubble({
    super.key,
    required this.pollData,
    required this.currentUserId,
    required this.isMe,
    required this.timeText,
    this.statusIcon,
    required this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final question = pollData['question']?.toString() ?? 'Poll';
    final allowMultiple = pollData['allow_multiple'] == true;
    final rawOptions = pollData['options'] is List ? pollData['options'] as List : [];

    // Calculate total votes
    int totalVotes = 0;
    final List<Map<String, dynamic>> options = [];
    for (final opt in rawOptions) {
      if (opt is Map) {
        final optMap = Map<String, dynamic>.from(opt);
        final voters = optMap['voter_ids'] is List ? List<String>.from(optMap['voter_ids'] as List) : <String>[];
        optMap['voters'] = voters;
        totalVotes += voters.length;
        options.add(optMap);
      }
    }

    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: isMe
            ? (isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.95)
                : const Color(0xFFE2E8F0).withValues(alpha: 0.95))
            : (isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.98)),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(isMe ? 20 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 20),
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Poll Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.poll_rounded,
                  size: 16,
                  color: Color(0xFF8B5CF6),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  allowMultiple ? 'Select one or more' : 'Select one',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Question Title
          Text(
            question,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),

          // Option Items
          ...List.generate(options.length, (idx) {
            final opt = options[idx];
            final text = opt['text']?.toString() ?? '';
            final voters = opt['voters'] as List<String>;
            final hasVoted = voters.contains(currentUserId);
            final voteCount = voters.length;
            final double percent = totalVotes > 0 ? (voteCount / totalVotes) : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onVote(idx);
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B).withValues(alpha: 0.5)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: hasVoted
                          ? const Color(0xFF8B5CF6)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06)),
                      width: hasVoted ? 1.5 : 1.0,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Stack(
                      children: [
                        // Progress Fill Bar
                        FractionallySizedBox(
                          widthFactor: percent.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: hasVoted
                                  ? const Color(0xFF8B5CF6).withValues(alpha: 0.22)
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.black.withValues(alpha: 0.06)),
                            ),
                          ),
                        ),

                        // Option Content
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              Icon(
                                allowMultiple
                                    ? (hasVoted
                                        ? Icons.check_box_rounded
                                        : Icons.check_box_outline_blank_rounded)
                                    : (hasVoted
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.radio_button_unchecked_rounded),
                                size: 20,
                                color: hasVoted
                                    ? const Color(0xFF8B5CF6)
                                    : (isDark ? Colors.white38 : Colors.black38),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  text,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: hasVoted
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (totalVotes > 0) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '${(percent * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: hasVoted
                                        ? const Color(0xFF8B5CF6)
                                        : (isDark ? Colors.white60 : Colors.black54),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),

          const SizedBox(height: 4),

          // Footer (Total votes, time & status)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                totalVotes == 1 ? '1 vote' : '$totalVotes votes',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeText,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                  if (isMe && statusIcon != null) ...[
                    const SizedBox(width: 4),
                    statusIcon!,
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
