import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/responsive_layout_helper.dart';
import '../../profile/screens/zev_coins_screen.dart';
import '../models/game_model.dart';
import '../services/game_service.dart';
import '../widgets/game_card.dart';
import '../widgets/game_detail_sheet.dart';

/// The central gaming hub in ZEV, offering 1,226 HTML5 games,
/// with a primary emphasis on verified real multiplayer & friend private rooms,
/// styled per the Lobah Play luxury dark reference design (Image 1 reference).
class GameCenterScreen extends StatefulWidget {
  const GameCenterScreen({super.key});

  @override
  State<GameCenterScreen> createState() => _GameCenterScreenState();
}

class _GameCenterScreenState extends State<GameCenterScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String _selectedCategory = 'All';
  String _searchQuery = '';
  bool _isSearchOpen = false;

  final List<String> _categories = [
    'All',
    'Multiplayer',
    'Featured',
    '2 Player',
    'Chess & Board',
    'Racing',
    'Sports',
    'Action',
    'Adventure',
    'Puzzle',
    'Popular',
  ];

  @override
  void initState() {
    super.initState();
    // Load catalog if not already loaded
    GameService.instance.loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onGameTapped(GameModel game) {
    GameDetailSheet.show(
      context,
      game: game,
    );
  }



  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC);
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Container(
          color: bgColor,
          child: ValueListenableBuilder<bool>(
            valueListenable: GameService.instance.isLoadedNotifier,
            builder: (context, isLoaded, _) {
              if (!isLoaded) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF00D4FF), Color(0xFF536DFE)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF00D4FF).withValues(alpha: 0.4),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 36),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Loading ZEV Play...',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Preparing 1,226 instant games',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : const Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: 140,
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF00D4FF)),
                          backgroundColor: isDark ? Colors.white12 : Colors.black12,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return CustomScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                slivers: [
                  // 1. Lobah Play Style Header (Logo + Coins + Search)
                  SliverToBoxAdapter(
                    child: _buildLobahHeader(context),
                  ),

                  // Search Bar (Expandable)
                  if (_isSearchOpen)
                    SliverToBoxAdapter(
                      child: _buildSearchBar(),
                    ),

                  // If Searching: Show Results Grid directly
                  if (_searchQuery.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Text(
                          'Search Results for "$_searchQuery"',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                      ),
                    ),
                    _buildSearchResultsGrid(),
                  ] else ...[
                    // Games Section (Lobah Play 3-Cards Row: Jackaroo, Keel W Kaal, Samlah + "+5 More Games")
                    SliverToBoxAdapter(
                      child: _buildGamesShowcaseSection(context),
                    ),

                    // 4. Featured Games Carousel (Room Creators, Ludo Rivals, Racing)
                    SliverToBoxAdapter(
                      child: _buildFeaturedGamesCarousel(context),
                    ),

                    // 5. Category Filter Chips
                    SliverToBoxAdapter(
                      child: _buildCategoryChips(),
                    ),

                    // 6. Two Player Local Duels
                    if (_selectedCategory == 'All' || _selectedCategory == '2 Player')
                      SliverToBoxAdapter(
                        child: _buildTwoPlayerSection(context),
                      ),

                    // 7. Recently Played
                    SliverToBoxAdapter(
                      child: _buildRecentlyPlayedSection(context),
                    ),

                    // 8. Main Catalog Section Header
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                        child: Row(
                          children: [
                            Text(
                              _selectedCategory == 'All' ? 'All Games' : _selectedCategory,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${GameService.instance.getGamesByCategory(_selectedCategory).length}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 9. Main Grid of 1,226 Games
                    _buildCategoryGrid(),
                  ],

                  const SliverToBoxAdapter(
                    child: SizedBox(height: 80),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Lobah Play Header: Controller Icon + Brand + Coins Pill + Search
  Widget _buildLobahHeader(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final subtitleColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          // Logo & Title
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00D4FF), Color(0xFF536DFE)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ZEV PLAY',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: textColor,
                ),
              ),
              Text(
                'Social Games • 1,226 Games',
                style: TextStyle(
                  fontSize: 11,
                  color: subtitleColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),

          const Spacer(),

          // Coins Balance Pill
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ZevCoinsScreen()),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.5),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.15 : 0.12),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🪙', style: TextStyle(fontSize: 13)),
                  SizedBox(width: 4),
                  Text(
                    '250',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(Icons.add_circle_rounded, size: 14, color: Color(0xFFF59E0B)),
                ],
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Search Button
          IconButton(
            onPressed: () {
              setState(() {
                _isSearchOpen = !_isSearchOpen;
                if (!_isSearchOpen) {
                  _searchQuery = '';
                  _searchController.clear();
                }
              });
            },
            icon: Icon(
              _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
              color: textColor,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final subtitleColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        style: TextStyle(color: textColor),
        decoration: InputDecoration(
          hintText: 'Search games, genres, room codes...',
          hintStyle: TextStyle(color: subtitleColor),
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF00D4FF)),
          filled: true,
          fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: borderColor, width: 1),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: borderColor, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF00D4FF), width: 1.5),
          ),
        ),
        onChanged: (val) => setState(() => _searchQuery = val),
      ),
    );
  }

  /// Lobah Play Games Section: 3 Colorful Cards (Jackaroo, Keel W Kaal, Samlah) + "+5 More Games" Pill
  Widget _buildGamesShowcaseSection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final linkColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final cardBg = isDark ? const Color(0xFF131927) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0);
    final multiplayerCandidates = GameService.instance.getMultiplayerCandidates();

    // Pick top showcase games or fallback
    final game1 = multiplayerCandidates.isNotEmpty ? multiplayerCandidates[0] : GameService.instance.allGames[0];
    final game2 = multiplayerCandidates.length > 1 ? multiplayerCandidates[1] : game1;
    final game3 = multiplayerCandidates.length > 2 ? multiplayerCandidates[2] : game2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Games',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() => _selectedCategory = 'Multiplayer');
                },
                child: Row(
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 13,
                        color: linkColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 16, color: linkColor),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 3 Playful Cards Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              // Card 1: Green Card
              Expanded(
                child: _buildPlayfulGameCard(
                  game: game1,
                  gradientColors: const [Color(0xFF22C55E), Color(0xFF15803D)],
                  badgeEmoji: '🃏',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),

              // Card 2: Pink/Magenta Card
              Expanded(
                child: _buildPlayfulGameCard(
                  game: game2,
                  gradientColors: const [Color(0xFFEC4899), Color(0xFF9333EA)],
                  badgeEmoji: '🎲',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),

              // Card 3: Amber/Gold Card
              Expanded(
                child: _buildPlayfulGameCard(
                  game: game3,
                  gradientColors: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                  badgeEmoji: '👑',
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // "+5 More Games" Claymorphic Capsule Pill
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GestureDetector(
            onTap: () {
              setState(() => _selectedCategory = 'Multiplayer');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: borderColor,
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.25)
                        : const Color(0xFF64748B).withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Text(
                    '+5 More Games',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  // Mini thumbnails row
                  Row(
                    children: multiplayerCandidates.take(3).map((g) {
                      return Container(
                        margin: const EdgeInsets.only(left: 4),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: isDark ? Colors.white30 : Colors.black12, width: 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: CachedNetworkImage(
                          imageUrl: g.thumbUrl,
                          fit: BoxFit.cover,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right_rounded, color: isDark ? Colors.white70 : const Color(0xFF64748B), size: 18),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayfulGameCard({
    required GameModel game,
    required List<Color> gradientColors,
    required String badgeEmoji,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: () => _onGameTapped(game),
      child: Container(
        height: 110,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.45),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: gradientColors[0].withValues(alpha: isDark ? 0.45 : 0.3),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: isDark ? 0.05 : 0.4),
              blurRadius: 3,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Thumbnail in corner with subtle opacity
            Positioned(
              right: -10,
              bottom: -10,
              width: 68,
              height: 68,
              child: Opacity(
                opacity: 0.35,
                child: CachedNetworkImage(
                  imageUrl: game.thumbUrl,
                  fit: BoxFit.cover,
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(badgeEmoji, style: const TextStyle(fontSize: 14)),
                  ),
                  Text(
                    game.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  /// Lobah Play Featured Games Carousel: Room Creators, Ludo Rivals, Racing
  Widget _buildFeaturedGamesCarousel(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final linkColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final multiplayerCandidates = GameService.instance.getMultiplayerCandidates();
    final featuredGames = multiplayerCandidates.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Featured Games Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Featured Games',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() => _selectedCategory = 'Featured');
                },
                child: Row(
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 13,
                        color: linkColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 16, color: linkColor),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Carousel of Claymorphic Large Banners
        SizedBox(
          height: 148,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: featuredGames.isNotEmpty ? featuredGames.length : 1,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              if (featuredGames.isEmpty) return const SizedBox.shrink();
              final game = featuredGames[index];
              final bannerGradient = index % 2 == 0
                  ? [const Color(0xFF2563EB), const Color(0xFF7C3AED)]
                  : [const Color(0xFF7C3AED), const Color(0xFFDB2777)];

              return GestureDetector(
                onTap: () => _onGameTapped(game),
                child: Container(
                  width: 260,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: bannerGradient,
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.45),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: bannerGradient[0].withValues(alpha: isDark ? 0.45 : 0.3),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                      BoxShadow(
                        color: Colors.white.withValues(alpha: isDark ? 0.05 : 0.4),
                        blurRadius: 4,
                        offset: const Offset(0, -1),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      // Background thumbnail
                      Positioned(
                        right: -15,
                        top: -15,
                        bottom: -15,
                        width: 140,
                        child: Opacity(
                          opacity: 0.40,
                          child: CachedNetworkImage(
                            imageUrl: game.thumbUrl,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.bolt_rounded, color: Color(0xFFFBBF24), size: 12),
                                  SizedBox(width: 3),
                                  Text(
                                    'ROOM CREATOR',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  game.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'Play, Compete & Earn Coins',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Text(
                                'Play Now',
                                style: TextStyle(
                                  color: Color(0xFF1E1035),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryChips() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF131927) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0);
    final subtitleColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      margin: const EdgeInsets.only(top: 14),
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = _selectedCategory == cat;

          return ChoiceChip(
            label: Text(cat),
            selected: isSelected,
            onSelected: (val) {
              if (val) setState(() => _selectedCategory = cat);
            },
            selectedColor: const Color(0xFF00D4FF),
            backgroundColor: cardBg,
            labelStyle: TextStyle(
              color: isSelected ? const Color(0xFF080D1A) : subtitleColor,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 12,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isSelected ? const Color(0xFF00D4FF) : borderColor,
                width: 1.2,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTwoPlayerSection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final twoPlayerGames = GameService.instance.getGamesByCategory('2 Player');
    if (twoPlayerGames.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.phone_android_rounded, color: Color(0xFFF59E0B), size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                'Two Player Duels (1 Device)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 190,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: twoPlayerGames.length,
            itemBuilder: (context, index) {
              final game = twoPlayerGames[index];
              return GameCard(
                game: game,
                compact: true,
                onTap: () => _onGameTapped(game),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentlyPlayedSection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final iconColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    return ValueListenableBuilder<List<GameModel>>(
      valueListenable: GameService.instance.recentlyPlayedNotifier,
      builder: (context, recents, _) {
        if (recents.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, size: 18, color: iconColor),
                  const SizedBox(width: 8),
                  Text(
                    'Recently Played',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 190,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: recents.length,
                itemBuilder: (context, index) {
                  final game = recents[index];
                  return GameCard(
                    game: game,
                    compact: true,
                    onTap: () => _onGameTapped(game),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSearchResultsGrid() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF080D1A);
    final subtitleColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final results = GameService.instance.searchGames(_searchQuery);

    if (results.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.search_off_rounded, size: 48, color: subtitleColor),
                const SizedBox(height: 12),
                Text(
                  'No games found for "$_searchQuery"',
                  style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    return SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: ZevResponsive.horizontalPadding(context, compact: 12, regular: 16, large: 20),
      ),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: ZevResponsive.gameGridColumns(screenWidth),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: ZevResponsive.gameCardAspectRatio(screenWidth),
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final game = results[index];
            return GameCard(game: game, onTap: () => _onGameTapped(game));
          },
          childCount: results.length,
        ),
      ),
    );
  }

  Widget _buildCategoryGrid() {
    final games = GameService.instance.getGamesByCategory(_selectedCategory);
    final screenWidth = MediaQuery.sizeOf(context).width;

    return SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: ZevResponsive.horizontalPadding(context, compact: 12, regular: 16, large: 20),
      ),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: ZevResponsive.gameGridColumns(screenWidth),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: ZevResponsive.gameCardAspectRatio(screenWidth),
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final game = games[index];
            return GameCard(game: game, onTap: () => _onGameTapped(game));
          },
          childCount: games.length,
        ),
      ),
    );
  }
}
