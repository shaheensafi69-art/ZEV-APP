import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../profile/screens/zev_coins_screen.dart';
import '../models/game_model.dart';
import '../services/game_service.dart';
import '../widgets/game_card.dart';
import '../widgets/game_detail_sheet.dart';

/// The central gaming hub in ZEV, offering 1,226 HTML5 games,
/// with a primary emphasis on verified real multiplayer & friend private rooms,
/// styled per the Lobah Play luxury dark/light reference design.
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
    'Private Rooms',
    '2 Player',
    'Racing',
    'Chess & Board',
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
      onInvitePressed: () {
        // Invite action hint
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'To challenge friends to ${game.title}, open your chat with them and tap the Game 🎮 icon!',
            ),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'OK',
              onPressed: () {},
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F131D) : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: ValueListenableBuilder<bool>(
          valueListenable: GameService.instance.isLoadedNotifier,
          builder: (context, isLoaded, _) {
            if (!isLoaded) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF2563EB), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 32),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Loading ZEV Games...',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Ingesting 1,226 game records',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    const SizedBox(
                      width: 140,
                      child: LinearProgressIndicator(minHeight: 4),
                    ),
                  ],
                ),
              );
            }

            return CustomScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              slivers: [
                // 1. App Bar with Coins & Search
                SliverToBoxAdapter(
                  child: _buildHeader(context, isDark),
                ),

                // Search Bar (expandable)
                if (_isSearchOpen)
                  SliverToBoxAdapter(
                    child: _buildSearchBar(isDark),
                  ),

                // If user is searching, display search results directly
                if (_searchQuery.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text(
                        'Search Results for "$_searchQuery"',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  _buildSearchResultsGrid(isDark),
                ] else ...[
                  // 2. Active Friends Row (Lobah Play style)
                  SliverToBoxAdapter(
                    child: _buildFriendsActiveSection(context, isDark),
                  ),

                  // 3. Featured Games Hero Banner
                  SliverToBoxAdapter(
                    child: _buildFeaturedHeroBanner(context, isDark),
                  ),

                  // 4. Category Filter Chips
                  SliverToBoxAdapter(
                    child: _buildCategoryChips(isDark),
                  ),

                  // 5. Play with Friends (Private Rooms) Horizontal Section
                  if (_selectedCategory == 'All' || _selectedCategory == 'Multiplayer' || _selectedCategory == 'Private Rooms')
                    SliverToBoxAdapter(
                      child: _buildPlayWithFriendsSection(context, isDark),
                    ),

                  // 6. Two Player Local Duels
                  if (_selectedCategory == 'All' || _selectedCategory == '2 Player')
                    SliverToBoxAdapter(
                      child: _buildTwoPlayerSection(context, isDark),
                    ),

                  // 7. Recently Played
                  SliverToBoxAdapter(
                    child: _buildRecentlyPlayedSection(context, isDark),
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
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${GameService.instance.getGamesByCategory(_selectedCategory).length}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2563EB),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 9. Main Grid of Games
                  _buildCategoryGrid(isDark),
                ],

                const SliverToBoxAdapter(
                  child: SizedBox(height: 80),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          // ZEV Games Logo & Title
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.35),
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
                'ZEV GAMES',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              Text(
                'Play with Friends • 1,226 Games',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          const Spacer(),

          // ZevCoins Pill (Lobah Play style)
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ZevCoinsScreen()),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E2638) : const Color(0xFFEDF2F7),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                  width: 1,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🪙', style: TextStyle(fontSize: 14)),
                  SizedBox(width: 5),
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
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          hintText: 'Search games, genres, room codes...',
          hintStyle: TextStyle(color: isDark ? Colors.white38 : Colors.black38),
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF2563EB)),
          filled: true,
          fillColor: isDark ? const Color(0xFF1E2638) : const Color(0xFFEDF2F7),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (val) => setState(() => _searchQuery = val),
      ),
    );
  }

  Widget _buildFriendsActiveSection(BuildContext context, bool isDark) {
    // Curated active friends demonstration
    final friends = [
      {'name': 'Nora', 'game': 'Hatch or Steal', 'avatar': 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=150'},
      {'name': 'Mushary', 'game': 'Reversi 3D', 'avatar': 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150'},
      {'name': 'Rewan', 'game': 'Racing: Online', 'avatar': 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150'},
      {'name': 'Ahmed', 'game': 'Chess Online', 'avatar': 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=150'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Friends Online',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              Text(
                'View all >',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 96,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              // Find People button
              Column(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF1E2638) : const Color(0xFFEDF2F7),
                      border: Border.all(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(Icons.person_add_rounded, color: Color(0xFF2563EB), size: 24),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Find Friends',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),

              // Friend avatars with online indicators
              for (final f in friends) ...[
                Column(
                  children: [
                    Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [Color(0xFF10B981), Color(0xFF059669)],
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 27,
                            backgroundImage: CachedNetworkImageProvider(f['avatar']!),
                          ),
                        ),
                        // Online green dot
                        Positioned(
                          bottom: 2,
                          right: 2,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? const Color(0xFF0F131D) : Colors.white,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      f['name']!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFeaturedHeroBanner(BuildContext context, bool isDark) {
    final multiplayerCandidates = GameService.instance.getMultiplayerCandidates();
    final featuredGame = multiplayerCandidates.isNotEmpty
        ? multiplayerCandidates.first
        : GameService.instance.allGames.first;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B82F6), Color(0xFF8B5CF6), Color(0xFFEC4899)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Background game art
          Positioned(
            right: -20,
            top: -20,
            bottom: -20,
            width: 220,
            child: Opacity(
              opacity: 0.45,
              child: CachedNetworkImage(
                imageUrl: featuredGame.thumbUrl,
                fit: BoxFit.cover,
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, color: Color(0xFFFBBF24), size: 14),
                      SizedBox(width: 4),
                      Text(
                        'FEATURED MULTIPLAYER',
                        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    featuredGame.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Play, Compete & Earn with Friends in real-time rooms.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => _onGameTapped(featuredGame),
                      icon: const Icon(Icons.play_arrow_rounded, color: Color(0xFF1E2638)),
                      label: const Text(
                        'Play Now',
                        style: TextStyle(color: Color(0xFF1E2638), fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _onGameTapped(featuredGame),
                      icon: const Icon(Icons.group_add_rounded, color: Colors.white, size: 16),
                      label: const Text(
                        'Create Room',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white, width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips(bool isDark) {
    return SizedBox(
      height: 42,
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
            selectedColor: const Color(0xFF2563EB),
            backgroundColor: isDark ? const Color(0xFF1E2638) : const Color(0xFFEDF2F7),
            labelStyle: TextStyle(
              color: isSelected ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF334155)),
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              fontSize: 12,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: isSelected ? const Color(0xFF2563EB) : Colors.transparent,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlayWithFriendsSection(BuildContext context, bool isDark) {
    final friendsGames = GameService.instance.getMultiplayerCandidates();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.group_rounded, color: Color(0xFF8B5CF6), size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                'Play with Friends (Private Rooms)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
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
            itemCount: friendsGames.length,
            itemBuilder: (context, index) {
              final game = friendsGames[index];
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

  Widget _buildTwoPlayerSection(BuildContext context, bool isDark) {
    final twoPlayerGames = GameService.instance.getGamesByCategory('2 Player');
    if (twoPlayerGames.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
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
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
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

  Widget _buildRecentlyPlayedSection(BuildContext context, bool isDark) {
    return ValueListenableBuilder<List<GameModel>>(
      valueListenable: GameService.instance.recentlyPlayedNotifier,
      builder: (context, recents, _) {
        if (recents.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Row(
                children: [
                  const Icon(Icons.history_rounded, size: 18, color: Color(0xFF3B82F6)),
                  const SizedBox(width: 8),
                  Text(
                    'Recently Played',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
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

  Widget _buildSearchResultsGrid(bool isDark) {
    final results = GameService.instance.searchGames(_searchQuery);

    if (results.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Column(
              children: [
                const Icon(Icons.search_off_rounded, size: 48, color: Colors.grey),
                const SizedBox(height: 12),
                Text(
                  'No games found for "$_searchQuery"',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.82,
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

  Widget _buildCategoryGrid(bool isDark) {
    final games = GameService.instance.getGamesByCategory(_selectedCategory);

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.82,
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
