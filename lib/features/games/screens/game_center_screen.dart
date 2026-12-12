import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../chat/screens/chat_conversation_screen.dart';
import '../../chat/widgets/new_chat_sheet.dart';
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

  void _showChallengeFriendSheet(Map<String, dynamic> friend) {
    final multiplayerGames = GameService.instance.getMultiplayerCandidates();
    final topMultiplayer = multiplayerGames.take(8).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1035),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundImage: CachedNetworkImageProvider(
                        friend['avatar'] as String,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Play with ${friend['name']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'Choose a game to challenge them in 1v1 match',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  'Select Game:',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 140,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: topMultiplayer.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final game = topMultiplayer[index];
                      return GestureDetector(
                        onTap: () {
                          Navigator.pop(ctx);
                          _challengeFriendToGame(friend, game);
                        },
                        child: SizedBox(
                          width: 100,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: CachedNetworkImage(
                                  imageUrl: game.thumbUrl,
                                  width: 80,
                                  height: 80,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) => Container(
                                    color: Colors.white10,
                                    child: const Center(
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                                  errorWidget: (_, _, _) => Container(
                                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
                                    child: const Icon(Icons.sports_esports, color: Colors.white),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                game.title,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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
            ),
          ),
        );
      },
    );
  }

  void _openFindPeople(BuildContext context) {
    NewChatSheet.show(
      context,
      onSelectUser: (userId, username, avatarUrl, fullName, isVerified) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatConversationScreen(
              peerId: userId,
              peerUsername: username,
              peerFullName: fullName,
              peerAvatar: avatarUrl,
              isPeerVerified: isVerified,
            ),
          ),
        );
      },
    );
  }

  void _challengeFriendToGame(Map<String, dynamic> friend, GameModel game) {
    HapticFeedback.mediumImpact();
    // Launch chat conversation with friend to share invite & play
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          peerId: friend['id'] as String? ?? '',
          peerUsername: friend['name'] as String? ?? 'Friend',
          peerFullName: friend['name'] as String? ?? 'Friend',
          peerAvatar: friend['avatar'] as String? ?? '',
          isPeerVerified: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Pure luxury dark violet gaming theme matching Lobah Play reference
    const darkVioletBg = Color(0xFF140C24);

    return Scaffold(
      backgroundColor: darkVioletBg,
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF1F1138),
                Color(0xFF140C24),
                Color(0xFF0D0618),
              ],
            ),
          ),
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
                            colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF8B5CF6).withValues(alpha: 0.5),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 36),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Loading ZEV Play...',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Preparing 1,226 instant games',
                        style: TextStyle(fontSize: 12, color: Colors.white60),
                      ),
                      const SizedBox(height: 16),
                      const SizedBox(
                        width: 140,
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          valueColor: AlwaysStoppedAnimation(Color(0xFF8B5CF6)),
                          backgroundColor: Colors.white12,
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
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    _buildSearchResultsGrid(),
                  ] else ...[
                    // 2. Friends Section (Lobah Play Row: Find People + Friend Avatars + Coins)
                    SliverToBoxAdapter(
                      child: _buildFriendsSection(context),
                    ),

                    // 3. Games Section (Lobah Play 3-Cards Row: Jackaroo, Keel W Kaal, Samlah + "+5 More Games")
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
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${GameService.instance.getGamesByCategory(_selectedCategory).length}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFA78BFA),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          // Logo & Title
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF5E3A), Color(0xFFFF2A68)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF5E3A).withValues(alpha: 0.4),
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
            children: const [
              Text(
                'ZEV PLAY',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: Colors.white,
                ),
              ),
              Text(
                'Social Games • 1,226 Games',
                style: TextStyle(
                  fontSize: 11,
                  color: Color(0xFFA78BFA),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          const Spacer(),

          // Coins Balance Pill (Golden Lobah pill)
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
                color: const Color(0xFF281744),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.5),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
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
              color: Colors.white,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'Search games, genres, room codes...',
          hintStyle: const TextStyle(color: Colors.white38),
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFFA78BFA)),
          filled: true,
          fillColor: const Color(0xFF23143D),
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

  /// Lobah Play Friends Section: "Find People" + Friend Avatars with Online dots & coins
  Widget _buildFriendsSection(BuildContext context) {
    final friends = [
      {
        'id': 'friend_nora',
        'name': 'Nora',
        'avatar': 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=150',
        'coins': 250,
      },
      {
        'id': 'friend_mushary',
        'name': 'Mushary',
        'avatar': 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150',
        'coins': 240,
      },
      {
        'id': 'friend_rewan',
        'name': 'Rewan',
        'avatar': 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150',
        'coins': 280,
      },
      {
        'id': 'friend_ahmed',
        'name': 'Ahmed',
        'avatar': 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=150',
        'coins': 310,
      },
      {
        'id': 'friend_shirin',
        'name': 'Shirin Gol',
        'avatar': 'https://images.unsplash.com/photo-1544005313-94ddf0286df2?w=150',
        'coins': 240,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Friends Section Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Friends',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              GestureDetector(
                onTap: () => _openFindPeople(context),
                child: const Row(
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFA78BFA),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFFA78BFA)),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Horizontal Friends List (Find People + Friends)
        SizedBox(
          height: 105,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: friends.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              if (index == 0) {
                // "Find People" button (Item 0)
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _openFindPeople(context);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF281744),
                          border: Border.all(
                            color: const Color(0xFFA78BFA).withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.person_add_rounded,
                          color: Color(0xFFA78BFA),
                          size: 24,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Find People',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              }

              final friend = friends[index - 1];
              return GestureDetector(
                onTap: () => _showChallengeFriendSheet(friend),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: CachedNetworkImage(
                              imageUrl: friend['avatar'] as String,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        // Online indicator dot
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFF140C24), width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      friend['name'] as String,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('🪙', style: TextStyle(fontSize: 9)),
                        const SizedBox(width: 2),
                        Text(
                          '${friend['coins']}',
                          style: const TextStyle(
                            color: Color(0xFFF59E0B),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Lobah Play Games Section: 3 Colorful Cards (Jackaroo, Keel W Kaal, Samlah) + "+5 More Games" Pill
  Widget _buildGamesShowcaseSection(BuildContext context) {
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
              const Text(
                'Games',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() => _selectedCategory = 'Multiplayer');
                },
                child: const Row(
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFA78BFA),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFFA78BFA)),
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
              // Card 1: Green Card (Jackaroo Strike / Game 1)
              Expanded(
                child: _buildPlayfulGameCard(
                  game: game1,
                  gradientColors: const [Color(0xFF22C55E), Color(0xFF15803D)],
                  badgeEmoji: '🃏',
                ),
              ),
              const SizedBox(width: 10),

              // Card 2: Pink/Magenta Card (Keel W Kaal / Game 2)
              Expanded(
                child: _buildPlayfulGameCard(
                  game: game2,
                  gradientColors: const [Color(0xFFEC4899), Color(0xFF9333EA)],
                  badgeEmoji: '🎲',
                ),
              ),
              const SizedBox(width: 10),

              // Card 3: Amber/Gold Card (Samlah / Game 3)
              Expanded(
                child: _buildPlayfulGameCard(
                  game: game3,
                  gradientColors: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                  badgeEmoji: '👑',
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // "+5 More Games" Capsule Pill (From Lobah Play reference)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GestureDetector(
            onTap: () {
              setState(() => _selectedCategory = 'Multiplayer');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF23143D),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  const Text(
                    '+5 More Games',
                    style: TextStyle(
                      color: Colors.white,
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
                          border: Border.all(color: Colors.white30, width: 1),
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
                  const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 18),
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
  }) {
    return GestureDetector(
      onTap: () => _onGameTapped(game),
      child: Container(
        height: 110,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          boxShadow: [
            BoxShadow(
              color: gradientColors[0].withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 4),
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
              const Text(
                'Featured Games',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() => _selectedCategory = 'Featured');
                },
                child: const Row(
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFA78BFA),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFFA78BFA)),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Carousel of Large Banners
        SizedBox(
          height: 145,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: featuredGames.isNotEmpty ? featuredGames.length : 1,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              if (featuredGames.isEmpty) return const SizedBox.shrink();
              final game = featuredGames[index];

              return GestureDetector(
                onTap: () => _onGameTapped(game),
                child: Container(
                  width: 260,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: index % 2 == 0
                          ? [const Color(0xFF2563EB), const Color(0xFF7C3AED)]
                          : [const Color(0xFF7C3AED), const Color(0xFFDB2777)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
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
            selectedColor: const Color(0xFF8B5CF6),
            backgroundColor: const Color(0xFF23143D),
            labelStyle: TextStyle(
              color: isSelected ? Colors.white : Colors.white70,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              fontSize: 12,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: isSelected ? const Color(0xFF8B5CF6) : Colors.transparent,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTwoPlayerSection(BuildContext context) {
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
              const Text(
                'Two Player Duels (1 Device)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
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
    return ValueListenableBuilder<List<GameModel>>(
      valueListenable: GameService.instance.recentlyPlayedNotifier,
      builder: (context, recents, _) {
        if (recents.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, size: 18, color: Color(0xFFA78BFA)),
                  SizedBox(width: 8),
                  Text(
                    'Recently Played',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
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
    final results = GameService.instance.searchGames(_searchQuery);

    if (results.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Column(
              children: [
                const Icon(Icons.search_off_rounded, size: 48, color: Colors.white38),
                const SizedBox(height: 12),
                Text(
                  'No games found for "$_searchQuery"',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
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

  Widget _buildCategoryGrid() {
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
