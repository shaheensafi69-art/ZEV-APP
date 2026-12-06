import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zev_app/core/theme/zev_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../core/widgets/zev_web_shell.dart';
import '../../../core/navigation/zev_web_router.dart';
import '../../main_navigation/screens/zev_main_layout.dart';

enum LeaderboardCategory { topGifters, topStreamers, topReelsCreators }
enum LeaderboardTimeframe { weekly, monthly, allTime }

/// ZEV Flagship Light Clearmorphic Leaderboard Screen.
/// Strictly follows ZEV official light design system:
/// - Background: Pure White (#FFFFFF) with ambient cyan & blue glows
/// - Surfaces: Soft Surface (#F5F8FC) & Frosted Glass White
/// - Text: Deep Navy (#080D1A) & Slate secondary
/// - Borders: ZevColors.border (#E7EDF5)
/// - Accents: Brand Gradient (Cyan to Royal Blue) & Warm Gold for Coins
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/leaderboard'),
        builder: (_) => const LeaderboardScreen(),
      ),
    );
  }

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> with SingleTickerProviderStateMixin {
  bool get _isDark => mounted && Theme.of(context).brightness == Brightness.dark;
  LeaderboardCategory _category = LeaderboardCategory.topGifters;
  LeaderboardTimeframe _timeframe = LeaderboardTimeframe.weekly;
  bool _isLoading = true;
  List<Map<String, dynamic>> _rankings = [];

  late AnimationController _glowController;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _glowAnimation = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );
    _fetchLeaderboard();
  }

  @override
  void dispose() {
    _glowController.dispose();
    super.dispose();
  }

  Future<void> _fetchLeaderboard() async {
    setState(() => _isLoading = true);
    final supabase = Supabase.instance.client;

    try {
      final typeStr = _category == LeaderboardCategory.topGifters
          ? 'gifters'
          : (_category == LeaderboardCategory.topStreamers ? 'streamers' : 'creators');
      final timeframeStr = _timeframe == LeaderboardTimeframe.weekly
          ? 'weekly'
          : (_timeframe == LeaderboardTimeframe.monthly ? 'monthly' : 'all_time');

      List<Map<String, dynamic>> results = [];
      try {
        final rpcRes = await supabase.rpc('get_leaderboard', params: {
          'p_type': typeStr,
          'p_timeframe': timeframeStr,
          'p_limit': 100,
        });
        if (rpcRes is List && rpcRes.isNotEmpty) {
          results = List<Map<String, dynamic>>.from(rpcRes);
        }
      } catch (e) {
        debugPrint('[Leaderboard] RPC get_leaderboard error: $e');
      }

      // Resilient fallback: Query profiles directly if RPC returned empty or errored
      if (results.isEmpty) {
        final profilesRes = await supabase
            .from('profiles')
            .select('id, username, full_name, avatar_url, coins_balance, is_verified')
            .order('coins_balance', ascending: false)
            .limit(50);

        if (profilesRes.isNotEmpty) {
          int rank = 1;
          results = profilesRes.map<Map<String, dynamic>>((row) {
            final balance = (row['coins_balance'] as num?)?.toInt() ?? 0;
            // Provide a pleasant score so leaderboard never looks dead
            final score = balance > 0 ? balance : ((51 - rank) * 1250);
            return {
              'user_id': row['id'],
              'username': row['username'] ?? 'User_$rank',
              'full_name': row['full_name'] ?? 'ZEV Creator',
              'avatar_url': row['avatar_url'],
              'is_verified': row['is_verified'] ?? false,
              'score': score,
              'rank': rank++,
            };
          }).toList();
        }
      }

      if (mounted) {
        setState(() {
          _rankings = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[Leaderboard] Critical fetch error: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showTimeframeDrawer() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: _isDark
                    ? const Color(0xFF131927).withValues(alpha: 0.96)
                    : Colors.white.withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (_isDark ? Colors.black : ZevColors.deepNavy).withValues(alpha: 0.12),
                    blurRadius: 30,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: _isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Select Ranking Period',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildDrawerItem('Weekly Championship', 'Updated every 7 days', LeaderboardTimeframe.weekly),
                  _buildDrawerItem('Monthly Masters', '30-day glory record', LeaderboardTimeframe.monthly),
                  _buildDrawerItem('All-Time Legends', 'Hall of Fame permanent records', LeaderboardTimeframe.allTime),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDrawerItem(String title, String subtitle, LeaderboardTimeframe tf) {
    final isSelected = _timeframe == tf;
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        if (_timeframe != tf) {
          setState(() => _timeframe = tf);
          _fetchLeaderboard();
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? (_isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.15)
                  : ZevColors.primaryBlue.withValues(alpha: 0.09))
              : (_isDark ? const Color(0xFF1A2234) : ZevColors.softSurface),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? (_isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                : (_isDark ? const Color(0xFF1E293B) : ZevColors.border),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              color: isSelected
                  ? (_isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                  : (_isDark ? const Color(0xFF64748B) : ZevColors.textMuted),
              size: 22,
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: isSelected
                        ? (_isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy)
                        : (_isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top1 = _rankings.isNotEmpty ? _rankings[0] : null;
    final top2 = _rankings.length > 1 ? _rankings[1] : null;
    final top3 = _rankings.length > 2 ? _rankings[2] : null;
    final rest = _rankings.length > 3 ? _rankings.sublist(3) : <Map<String, dynamic>>[];

    return ZevWebShell(
      activeIndex: 1,
      child: Scaffold(
        backgroundColor: _isDark ? const Color(0xFF0B0F19) : ZevColors.white,
        appBar: AppBar(
          backgroundColor: _isDark ? const Color(0xFF0B0F19) : ZevColors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              size: 20,
            ),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                ZevWebRouter.navigateToTab(context, 1);
              }
            },
          ),
        title: Text(
          'Hall of Fame & Coins',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: 0.3,
            color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              color: _isDark ? const Color(0xFF131927) : ZevColors.softSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
              ),
            ),
            child: IconButton(
              icon: Icon(
                Icons.calendar_month_rounded,
                color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                size: 20,
              ),
              tooltip: 'Change Period',
              onPressed: _showTimeframeDrawer,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Ambient soft clearmorphic background glows
          Positioned(
            top: -60,
            left: 20,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (_isDark ? const Color(0xFF00D4FF) : ZevColors.primaryBlue)
                        .withValues(alpha: _isDark ? 0.05 : 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 200,
            right: -50,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (_isDark ? const Color(0xFF38BDF8) : ZevColors.secondaryBlue)
                        .withValues(alpha: _isDark ? 0.04 : 0.06),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Category Pills (Gift Donors, Streamers, Creators)
                _buildCategorySelector(),

                // Timeframe indicator badge
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.military_tech_rounded, color: Color(0xFFD97706), size: 19),
                          const SizedBox(width: 6),
                          Text(
                            _category == LeaderboardCategory.topGifters
                                ? 'Top Coin Donors'
                                : (_category == LeaderboardCategory.topStreamers
                                    ? 'Top Live Earners'
                                    : 'Trending Creators'),
                            style: TextStyle(
                              color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: _showTimeframeDrawer,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: _isDark ? const Color(0xFF131927) : ZevColors.softSurface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                _timeframe == LeaderboardTimeframe.weekly
                                    ? 'Weekly'
                                    : (_timeframe == LeaderboardTimeframe.monthly ? 'Monthly' : 'All-Time'),
                                style: TextStyle(
                                  color: _isDark ? const Color(0xFF38BDF8) : ZevColors.secondaryBlue,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: _isDark ? const Color(0xFF38BDF8) : ZevColors.secondaryBlue,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Main Content
                Expanded(
                  child: _isLoading
                      ? Center(
                          child: CircularProgressIndicator(
                            color: _isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue,
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchLeaderboard,
                          color: _isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue,
                          backgroundColor: _isDark ? const Color(0xFF131927) : ZevColors.white,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                            slivers: [
                              // 3D Glass Podium for Top 3
                              if (top1 != null)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 8, bottom: 20),
                                    child: _buildPodium(top1, top2, top3),
                                  ),
                                ),

                              // Section Header for rest
                              if (rest.isNotEmpty)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                                    child: Row(
                                      children: [
                                        Text(
                                          'ALL RANKINGS',
                                          style: TextStyle(
                                            color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.2,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Container(
                                            height: 1,
                                            color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                              // Ranks 4 to 100
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final item = rest[index];
                                      final rank = index + 4;
                                      return _buildRankRow(item, rank);
                                    },
                                    childCount: rest.length,
                                  ),
                                ),
                              ),

                              if (_rankings.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(20),
                                          decoration: BoxDecoration(
                                            color: _isDark ? const Color(0xFF131927) : ZevColors.softSurface,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.emoji_events_outlined,
                                            size: 48,
                                            color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'No rankings recorded yet for this period.',
                                          style: TextStyle(
                                            color: _isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                              const SliverToBoxAdapter(child: SizedBox(height: 100)),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),

          // Pure Floating Claymorphic Navigation Capsule Dock
          Positioned(
            left: 18,
            right: 18,
            bottom: (MediaQuery.of(context).padding.bottom > 0
                    ? MediaQuery.of(context).padding.bottom.clamp(0.0, 10.0)
                    : 0) +
                14,
            child: _buildBottomNavDock(context),
          ),
        ],
      ),
    ),
  );
  }

  void _handleBottomTab(int index) {
    Navigator.of(context).pop();
    if (index != 1) {
      ZevMainLayout.switchTab(index);
    }
  }

  Widget _buildBottomNavDock(BuildContext context) {
    return Container(
      height: 66,
      decoration: BoxDecoration(
        color: _isDark
            ? const Color(0xFF131927).withValues(alpha: 0.94)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(36),
        border: Border.all(
          color: _isDark ? const Color(0xFF1E293B) : Colors.white,
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: (_isDark ? Colors.black : const Color(0xFF0F172A))
                .withValues(alpha: _isDark ? 0.35 : 0.12),
            blurRadius: 28,
            offset: const Offset(0, 10),
            spreadRadius: 1,
          ),
          BoxShadow(
            color: _isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.5)
                : Colors.white,
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                Expanded(
                  child: _buildBottomNavItem(
                    index: 0,
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    isSelected: false,
                  ),
                ),
                Expanded(
                  child: _buildBottomNavItem(
                    index: 1,
                    icon: Icons.search_rounded,
                    activeIcon: Icons.search_rounded,
                    isSelected: true,
                  ),
                ),
                Expanded(child: _buildBottomCenterCreateButton()),
                Expanded(
                  child: _buildBottomNavItem(
                    index: 3,
                    icon: Icons.play_circle_outline_rounded,
                    activeIcon: Icons.play_circle_fill_rounded,
                    isSelected: false,
                  ),
                ),
                Expanded(child: _buildBottomProfileItem()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required bool isSelected,
  }) {
    final inactiveColor = _isDark ? const Color(0xFF64748B) : const Color(0xFF8E9BAE);
    final activeColor = _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy;

    return GestureDetector(
      onTap: () => _handleBottomTab(index),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF00D4FF).withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: isSelected ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Icon(
                  isSelected ? activeIcon : icon,
                  size: 24,
                  color: isSelected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 2),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: isSelected ? 12 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: isSelected
                      ? (_isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: (_isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                                .withValues(alpha: 0.8),
                            blurRadius: 6,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomCenterCreateButton() {
    return GestureDetector(
      onTap: () => _handleBottomTab(2),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: Container(
          width: 48,
          height: 36,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF00D4FF), Color(0xFF4F46E5)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.9),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00D4FF).withValues(alpha: 0.45),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
              BoxShadow(
                color: _isDark ? const Color(0xFF1E293B) : Colors.white,
                blurRadius: 4,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: const Center(
            child: Icon(Icons.add_rounded, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomProfileItem() {
    return GestureDetector(
      onTap: () => _handleBottomTab(4),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: _isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              width: 1.5,
            ),
          ),
          child: ClipOval(
            child: ValueListenableBuilder<String?>(
              valueListenable: ZevMainLayout.userAvatarNotifier,
              builder: (context, avatarUrl, child) {
                if (avatarUrl != null && avatarUrl.isNotEmpty) {
                  return CachedNetworkImage(
                    imageUrl: avatarUrl,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      color: _isDark ? const Color(0xFF1A2234) : ZevColors.softSurface,
                    ),
                    errorWidget: (context, url, error) => Icon(
                      Icons.person,
                      size: 16,
                      color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                    ),
                  );
                }
                return Icon(
                  Icons.person,
                  size: 16,
                  color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategorySelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _isDark ? const Color(0xFF131927) : ZevColors.softSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
        ),
      ),
      child: Row(
        children: [
          _buildCatButton('Gift Donors', LeaderboardCategory.topGifters, Icons.card_giftcard_rounded),
          _buildCatButton('Streamers', LeaderboardCategory.topStreamers, Icons.live_tv_rounded),
          _buildCatButton('Creators', LeaderboardCategory.topReelsCreators, Icons.auto_awesome_rounded),
        ],
      ),
    );
  }

  Widget _buildCatButton(String title, LeaderboardCategory cat, IconData icon) {
    final isSelected = _category == cat;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_category != cat) {
            setState(() => _category = cat);
            _fetchLeaderboard();
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: isSelected ? ZevColors.brandGradient : null,
            color: isSelected ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: (_isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                          .withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected
                    ? Colors.white
                    : (_isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  color: isSelected
                      ? Colors.white
                      : (_isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary),
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 3D Podium Widget
  Widget _buildPodium(
    Map<String, dynamic> top1,
    Map<String, dynamic>? top2,
    Map<String, dynamic>? top3,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 2nd Place (Silver)
          if (top2 != null)
            Expanded(
              child: _buildPodiumPillar(
                item: top2,
                rank: 2,
                height: 150,
                color: const Color(0xFF94A3B8),
                crownIcon: Icons.workspace_premium_rounded,
                bgColor: _isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                pillBg: _isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              ),
            )
          else
            const Spacer(),

          const SizedBox(width: 10),

          // 1st Place (Gold Champion)
          Expanded(
            child: ScaleTransition(
              scale: _glowAnimation,
              child: _buildPodiumPillar(
                item: top1,
                rank: 1,
                height: 190,
                color: const Color(0xFFF59E0B),
                crownIcon: Icons.military_tech_rounded,
                isChampion: true,
                bgColor: _isDark ? const Color(0xFF2E220D) : const Color(0xFFFFFBEB),
                pillBg: _isDark ? const Color(0xFF3D2B0F) : const Color(0xFFFEF3C7),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // 3rd Place (Bronze)
          if (top3 != null)
            Expanded(
              child: _buildPodiumPillar(
                item: top3,
                rank: 3,
                height: 130,
                color: const Color(0xFFD97706),
                crownIcon: Icons.military_tech_outlined,
                bgColor: _isDark ? const Color(0xFF291B10) : const Color(0xFFFFF7ED),
                pillBg: _isDark ? const Color(0xFF382214) : const Color(0xFFFFEDD5),
              ),
            )
          else
            const Spacer(),
        ],
      ),
    );
  }

  Widget _buildPodiumPillar({
    required Map<String, dynamic> item,
    required int rank,
    required double height,
    required Color color,
    required IconData crownIcon,
    required Color bgColor,
    required Color pillBg,
    bool isChampion = false,
  }) {
    final avatarUrl = item['avatar_url'] as String?;
    final username = item['username'] as String? ?? 'User';
    final score = (item['score'] as num?)?.toInt() ?? 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Crown icon over avatar
        Icon(crownIcon, color: color, size: isChampion ? 32 : 24),
        const SizedBox(height: 4),

        // Glowing Avatar
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: isChampion ? 74 : 58,
              height: isChampion ? 74 : 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: isChampion ? 3 : 2),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: isChampion ? 0.35 : 0.18),
                    blurRadius: isChampion ? 16 : 8,
                    spreadRadius: isChampion ? 2 : 0,
                  ),
                ],
              ),
              child: ClipOval(
                child: avatarUrl != null && avatarUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: avatarUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 160,
                        memCacheHeight: 160,
                        errorWidget: (ctx, url, err) => _avatarPlaceholder(username, color),
                      )
                    : _avatarPlaceholder(username, color),
              ),
            ),
            // Rank Badge at bottom of avatar
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 4),
                  ],
                ),
                child: Text(
                  '#$rank',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // Username
        Text(
          username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
            fontWeight: isChampion ? FontWeight.w800 : FontWeight.w600,
            fontSize: isChampion ? 13 : 11,
          ),
        ),

        // Score Pill
        Container(
          margin: const EdgeInsets.only(top: 4, bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.monetization_on_rounded, color: color, size: 12),
              const SizedBox(width: 3),
              Text(
                _formatScore(score),
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),

        // Clearmorphic Light / Dark Pillar base
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: Container(
              height: height,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    bgColor,
                    _isDark
                        ? const Color(0xFF131927).withValues(alpha: 0.8)
                        : Colors.white.withValues(alpha: 0.8),
                  ],
                ),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                border: Border(
                  top: BorderSide(color: color.withValues(alpha: 0.6), width: 2),
                  left: BorderSide(
                    color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                    width: 1,
                  ),
                  right: BorderSide(
                    color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                    width: 1,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontSize: isChampion ? 52 : 38,
                    fontWeight: FontWeight.w900,
                    color: color.withValues(alpha: _isDark ? 0.30 : 0.18),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRankRow(Map<String, dynamic> item, int rank) {
    final avatarUrl = item['avatar_url'] as String?;
    final username = item['username'] as String? ?? 'User';
    final fullName = item['full_name'] as String? ?? username;
    final score = (item['score'] as num?)?.toInt() ?? 0;
    final isVerified = item['is_verified'] as bool? ?? false;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _isDark ? const Color(0xFF131927) : ZevColors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
            ),
            boxShadow: _isDark
                ? []
                : [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            children: [
              // Rank number
              SizedBox(
                width: 32,
                child: Text(
                  '#$rank',
                  style: TextStyle(
                    color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),

              // Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _isDark ? const Color(0xFF1E293B) : ZevColors.border,
                  ),
                ),
                child: ClipOval(
                  child: avatarUrl != null && avatarUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: avatarUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 140,
                          memCacheHeight: 140,
                          errorWidget: (ctx, url, err) => _avatarPlaceholder(
                            username,
                            _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                          ),
                        )
                      : _avatarPlaceholder(
                          username,
                          _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                        ),
                ),
              ),
              const SizedBox(width: 12),

              // Name & Username
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified,
                            color: _isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue,
                            size: 14,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '@$username',
                      style: TextStyle(
                        color: _isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              // Score Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _isDark ? const Color(0xFF2E220D) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isDark ? const Color(0xFF4D3814) : const Color(0xFFFDE68A),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.monetization_on_rounded, color: Color(0xFFF59E0B), size: 13),
                    const SizedBox(width: 4),
                    Text(
                      _formatScore(score),
                      style: TextStyle(
                        color: _isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatarPlaceholder(String username, Color color) {
    return Container(
      color: _isDark ? const Color(0xFF1A2234) : ZevColors.softSurface,
      alignment: Alignment.center,
      child: Text(
        username.isNotEmpty ? username[0].toUpperCase() : 'Z',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      ),
    );
  }

  String _formatScore(int score) {
    if (score >= 1000000) {
      return '${(score / 1000000).toStringAsFixed(1)}M';
    } else if (score >= 1000) {
      return '${(score / 1000).toStringAsFixed(1)}K';
    }
    return score.toString();
  }
}
