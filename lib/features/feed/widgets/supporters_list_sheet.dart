import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/theme_service.dart';
import '../../../core/theme/zev_theme.dart';

/// Professional Supporters / Tippers List (Similar to Comments sheet)
/// Displays everyone who sent tips/coins to this specific Post or Reel
class SupportersListSheet extends StatefulWidget {
  final String? postId;
  final String? reelId;
  final String contentAuthorUsername;

  const SupportersListSheet({
    super.key,
    this.postId,
    this.reelId,
    required this.contentAuthorUsername,
  });

  static Future<void> open(
    BuildContext context, {
    String? postId,
    String? reelId,
    required String contentAuthorUsername,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SupportersListSheet(
        postId: postId,
        reelId: reelId,
        contentAuthorUsername: contentAuthorUsername,
      ),
    );
  }

  @override
  State<SupportersListSheet> createState() => _SupportersListSheetState();
}

class _SupportersListSheetState extends State<SupportersListSheet> {
  final SupabaseClient _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Map<String, dynamic>> _supporters = [];
  int _totalTipsCount = 0;
  int _totalCoins = 0;

  @override
  void initState() {
    super.initState();
    _loadSupporters();
  }

  Future<void> _loadSupporters() async {
    try {
      var query = _supabase
          .from('content_tips')
          .select('*, sender:profiles!sender_id(id, username, first_name, last_name, avatar_url, is_verified)');

      if (widget.reelId != null) {
        query = query.eq('reel_id', widget.reelId!);
      } else if (widget.postId != null) {
        query = query.eq('post_id', widget.postId!);
      }

      final res = await query.order('created_at', ascending: false).limit(100);
      final rawList = List<Map<String, dynamic>>.from(res);

      // Aggregate by sender to show Total Coins Contributed per Supporter
      final Map<String, Map<String, dynamic>> grouped = {};
      int grandCoins = 0;

      for (final tip in rawList) {
        final sender = tip['sender'] as Map<String, dynamic>?;
        final senderId = sender?['id']?.toString() ?? tip['sender_id']?.toString() ?? '';
        final coins = (tip['coins'] as num?)?.toInt() ?? 0;
        grandCoins += coins;

        if (senderId.isEmpty) continue;

        if (!grouped.containsKey(senderId)) {
          grouped[senderId] = {
            'user_id': senderId,
            'username': sender?['username'] ?? 'User',
            'full_name': '${sender?['first_name'] ?? ''} ${sender?['last_name'] ?? ''}'.trim(),
            'avatar_url': sender?['avatar_url'],
            'is_verified': sender?['is_verified'] == true,
            'total_coins': coins,
            'tips_count': 1,
            'last_tipped_at': tip['created_at'],
          };
        } else {
          grouped[senderId]!['total_coins'] = (grouped[senderId]!['total_coins'] as int) + coins;
          grouped[senderId]!['tips_count'] = (grouped[senderId]!['tips_count'] as int) + 1;
        }
      }

      // Sort by highest coins tipped
      final sortedSupporters = grouped.values.toList()
        ..sort((a, b) => (b['total_coins'] as int).compareTo(a['total_coins'] as int));

      if (mounted) {
        setState(() {
          _supporters = sortedSupporters;
          _totalTipsCount = rawList.length;
          _totalCoins = grandCoins;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[SupportersList error] $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatTimeAgo(String? iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode || Theme.of(context).brightness == Brightness.dark;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.72,
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF131927).withValues(alpha: 0.96)
              : Colors.white.withValues(alpha: 0.94),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: isDark
                ? const Color(0xFF1E293B)
                : Colors.white.withValues(alpha: 0.9),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
              blurRadius: 30,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          children: [
            // Handle bar
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 4.5,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(10),
              ),
            ),

            // Header Banner
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFD700), Color(0xFFFFA000)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.stars_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Content Supporters",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          "Total $_totalCoins Coins from $_totalTipsCount tip(s)",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      setState(() => _isLoading = true);
                      _loadSupporters();
                    },
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            Divider(
              height: 1,
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            ),

            // Body
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF0284C7)),
                    )
                  : _supporters.isEmpty
                      ? _buildEmptyState(isDark)
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                          physics: const BouncingScrollPhysics(),
                          itemCount: _supporters.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = _supporters[index];
                            final rank = index + 1;
                            final coins = item['total_coins'] as int? ?? 0;
                            final tipsCount = item['tips_count'] as int? ?? 1;
                            final username = item['username']?.toString() ?? 'User';
                            final fullName = item['full_name']?.toString() ?? '';
                            final avatar = item['avatar_url']?.toString();
                            final timeAgo = _formatTimeAgo(item['last_tipped_at']?.toString());

                            return _buildSupporterCard(
                              isDark: isDark,
                              rank: rank,
                              username: username,
                              fullName: fullName,
                              avatarUrl: avatar,
                              coins: coins,
                              tipsCount: tipsCount,
                              timeAgo: timeAgo,
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2E2412) : const Color(0xFFFEF3C7),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? const Color(0xFF78350F) : const Color(0xFFFDE68A),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.stars_rounded,
                size: 44,
                color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              "No Supporters Yet",
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Be the first to send Coins and support @${widget.contentAuthorUsername}!",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSupporterCard({
    required bool isDark,
    required int rank,
    required String username,
    required String fullName,
    required String? avatarUrl,
    required int coins,
    required int tipsCount,
    required String timeAgo,
  }) {
    Color? rankBg;
    Widget? rankBadge;

    if (rank == 1) {
      rankBg = isDark ? const Color(0xFF2E2412) : const Color(0xFFFEF3C7);
      rankBadge = const Text("🥇", style: TextStyle(fontSize: 18));
    } else if (rank == 2) {
      rankBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      rankBadge = const Text("🥈", style: TextStyle(fontSize: 18));
    } else if (rank == 3) {
      rankBg = isDark ? const Color(0xFF261D0F) : const Color(0xFFFFFBEB);
      rankBadge = const Text("🥉", style: TextStyle(fontSize: 18));
    } else {
      rankBadge = Text(
        "#$rank",
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: rankBg ?? (isDark ? const Color(0xFF1A2234) : Colors.white),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: rank == 1
              ? (isDark ? const Color(0xFFD97706) : const Color(0xFFFFD700).withValues(alpha: 0.5))
              : (isDark ? const Color(0xFF1E293B) : Colors.black.withValues(alpha: 0.06)),
          width: rank == 1 ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Rank Badge
          SizedBox(
            width: 30,
            child: Center(child: rankBadge),
          ),

          const SizedBox(width: 8),

          // Avatar
          CircleAvatar(
            radius: 20,
            backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            backgroundImage: (avatarUrl != null && avatarUrl.isNotEmpty)
                ? CachedNetworkImageProvider(avatarUrl)
                : null,
            child: (avatarUrl == null || avatarUrl.isEmpty)
                ? Icon(Icons.person, size: 20, color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
                : null,
          ),

          const SizedBox(width: 12),

          // User info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName.isNotEmpty ? fullName : '@$username',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  "@$username • $timeAgo",
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),

          // Coins Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF1E293B), const Color(0xFF0369A1)]
                    : [const Color(0xFF0F172A), const Color(0xFF0284C7)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.4 : 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("🪙", style: TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                Text(
                  "$coins",
                  style: const TextStyle(
                    color: Color(0xFFFFD700),
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
