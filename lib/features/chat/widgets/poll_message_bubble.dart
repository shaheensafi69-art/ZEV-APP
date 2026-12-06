import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Ultra-Premium Clearmorphic Interactive Poll Message Bubble for ZEV.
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

    // Calculate total votes and parse options
    int totalVotes = 0;
    final List<Map<String, dynamic>> options = [];
    for (final opt in rawOptions) {
      if (opt is Map) {
        final optMap = Map<String, dynamic>.from(opt);
        final voters = optMap['voter_ids'] is List
            ? List<String>.from(optMap['voter_ids'] as List)
            : <String>[];
        optMap['voters'] = voters;
        totalVotes += voters.length;
        options.add(optMap);
      }
    }

    final bubbleBorderRadius = BorderRadius.only(
      topLeft: const Radius.circular(22),
      topRight: const Radius.circular(22),
      bottomLeft: Radius.circular(isMe ? 22 : 6),
      bottomRight: Radius.circular(isMe ? 6 : 22),
    );

    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        borderRadius: bubbleBorderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
            spreadRadius: -2,
          ),
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.10 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: bubbleBorderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              gradient: isDark
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF1E293B).withValues(alpha: 0.75),
                        const Color(0xFF0F172A).withValues(alpha: 0.88),
                      ],
                    )
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isMe
                          ? [
                              Colors.white.withValues(alpha: 0.92),
                              const Color(0xFFEFF6FF).withValues(alpha: 0.82),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.90),
                              const Color(0xFFF8FAFC).withValues(alpha: 0.80),
                            ],
                    ),
              borderRadius: bubbleBorderRadius,
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.85),
                width: 1.2,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // --- Clearmorphic Header Pill ---
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF6366F1).withValues(alpha: isDark ? 0.25 : 0.15),
                            const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.20 : 0.10),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.35 : 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.poll_rounded,
                            size: 14,
                            color: Color(0xFF8B5CF6),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            allowMultiple ? 'Select one or more' : 'Select one',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED),
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // --- Question Title ---
                Text(
                  question,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    height: 1.35,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 14),

                // --- Clearmorphic Options List ---
                ...List.generate(options.length, (idx) {
                  final opt = options[idx];
                  final text = opt['text']?.toString() ?? '';
                  final voters = opt['voters'] as List<String>;
                  final hasVoted = voters.contains(currentUserId);
                  final voteCount = voters.length;
                  final double percent = totalVotes > 0 ? (voteCount / totalVotes) : 0.0;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onVote(idx);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                          height: 50,
                          decoration: BoxDecoration(
                            color: hasVoted
                                ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.16 : 0.10)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : Colors.white.withValues(alpha: 0.65)),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: hasVoted
                                  ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.75 : 0.85)
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.09)
                                      : Colors.black.withValues(alpha: 0.06)),
                              width: hasVoted ? 1.5 : 1.0,
                            ),
                            boxShadow: hasVoted
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.20 : 0.12),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Stack(
                              children: [
                                // Smooth Animated Progress Fill Bar
                                if (totalVotes > 0)
                                  FractionallySizedBox(
                                    widthFactor: percent.clamp(0.0, 1.0),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            const Color(0xFF6366F1).withValues(
                                                alpha: hasVoted ? 0.32 : (isDark ? 0.18 : 0.12)),
                                            const Color(0xFF8B5CF6).withValues(
                                                alpha: hasVoted ? 0.22 : (isDark ? 0.10 : 0.06)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                // Option Content
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  child: Row(
                                    children: [
                                      // Custom Styled Radio/Checkbox
                                      AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          shape: allowMultiple ? BoxShape.rectangle : BoxShape.circle,
                                          borderRadius: allowMultiple ? BorderRadius.circular(6) : null,
                                          gradient: hasVoted
                                              ? const LinearGradient(
                                                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                                                )
                                              : null,
                                          color: hasVoted
                                              ? null
                                              : (isDark
                                                  ? Colors.white.withValues(alpha: 0.08)
                                                  : Colors.black.withValues(alpha: 0.04)),
                                          border: Border.all(
                                            color: hasVoted
                                                ? Colors.transparent
                                                : (isDark ? Colors.white38 : Colors.black26),
                                            width: 1.6,
                                          ),
                                          boxShadow: hasVoted
                                              ? [
                                                  BoxShadow(
                                                    color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                                                    blurRadius: 6,
                                                    spreadRadius: 0.5,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: hasVoted
                                            ? Icon(
                                                allowMultiple ? Icons.check_rounded : Icons.check_rounded,
                                                size: 14,
                                                color: Colors.white,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 11),

                                      // Option Text
                                      Expanded(
                                        child: Text(
                                          text,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: hasVoted ? FontWeight.w700 : FontWeight.w500,
                                            color: isDark ? Colors.white : const Color(0xFF1E293B),
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),

                                      // Percentage Badge
                                      if (totalVotes > 0) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
                                          decoration: BoxDecoration(
                                            color: hasVoted
                                                ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.25 : 0.15)
                                                : (isDark
                                                    ? Colors.white.withValues(alpha: 0.06)
                                                    : Colors.black.withValues(alpha: 0.04)),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '${(percent * 100).round()}%',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: hasVoted
                                                  ? (isDark ? const Color(0xFFA78BFA) : const Color(0xFF6366F1))
                                                  : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                            ),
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
                    ),
                  );
                }),

                const SizedBox(height: 6),

                // --- Clearmorphic Footer (Total Votes, Time & Checkmark) ---
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.how_to_vote_rounded,
                            size: 13,
                            color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            totalVotes == 1 ? '1 vote' : '$totalVotes votes',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white60 : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timeText,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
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
          ),
        ),
      ),
    );
  }
}
