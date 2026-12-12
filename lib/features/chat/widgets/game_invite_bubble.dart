import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../games/models/game_model.dart';
import '../../games/screens/game_launcher_screen.dart';
import '../../games/services/game_service.dart';
import '../models/direct_message_model.dart';

/// Interactive chat bubble for ZEV Games invitations.
/// Renders game thumbnail, title, multiplayer badges, room code with copy action,
/// and a prominent "Join Game / ورود به بازی" launcher button.
class GameInviteBubble extends StatelessWidget {
  final DirectMessageModel message;
  final bool isMine;
  final String? peerName;
  final Function(String roomUrl)? onShareRoomUrl;

  const GameInviteBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.peerName,
    this.onShareRoomUrl,
  });

  Map<String, dynamic> _parseMetadata() {
    try {
      if ((message.attachmentUrl ?? '').isNotEmpty) {
        return jsonDecode(message.attachmentUrl!) as Map<String, dynamic>;
      }
    } catch (_) {}
    return {};
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final meta = _parseMetadata();

    final gameId = meta['game_id']?.toString() ?? '';
    final gameTitle = meta['game_title']?.toString() ?? 'ZEV Game';
    final gameCover = meta['game_cover']?.toString() ?? '';
    final roomCode = meta['room_code']?.toString();
    final externalRoomUrl = meta['external_room_url']?.toString();
    final multiTypeStr = meta['multiplayer_type']?.toString();

    // Look up game in catalog service
    final cachedGame = GameService.instance.getGameById(gameId);
    final orientation = cachedGame?.orientation ?? GameOrientation.any;

    return Container(
      width: 280,
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.black.withValues(alpha: 0.25)
            : (isDark ? const Color(0xFF1E293B) : Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isMine
              ? Colors.white.withValues(alpha: 0.25)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.2 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Cover Image & Badges
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: gameCover.isNotEmpty
                      ? gameCover
                      : (cachedGame?.thumbUrl ?? ''),
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
                    child: const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  errorWidget: (_, _, _) => Container(
                    color: const Color(0xFF1E1B4B),
                    child: const Icon(
                      Icons.sports_esports_rounded,
                      size: 40,
                      color: Color(0xFF818CF8),
                    ),
                  ),
                ),
              ),

              // Gradient Overlay
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.75),
                      ],
                    ),
                  ),
                ),
              ),

              // Top invitation pill
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isMine
                          ? [const Color(0xFF10B981), const Color(0xFF059669)]
                          : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isMine ? Icons.shield_rounded : Icons.sports_esports_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isMine ? '1v1 Match (Host)' : '1v1 Challenge',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Game Title bottom overlay
              Positioned(
                bottom: 8,
                left: 10,
                right: 10,
                child: Text(
                  gameTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    shadows: [
                      Shadow(
                        color: Colors.black87,
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // 2. Info & Room Code Section
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Multiplayer Type / Badge
                Row(
                  children: [
                    Icon(
                      Icons.groups_rounded,
                      size: 14,
                      color: isMine ? Colors.white70 : const Color(0xFF6366F1),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        multiTypeStr ?? cachedGame?.multiplayerType.badgeLabel ?? 'Multiplayer Ready',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isMine
                              ? Colors.white.withValues(alpha: 0.9)
                              : (isDark ? Colors.white70 : const Color(0xFF475569)),
                        ),
                      ),
                    ),
                  ],
                ),

                // Room Code Capsule
                if (roomCode != null && roomCode.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.key_rounded,
                              size: 14,
                              color: Color(0xFF8B5CF6),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Room Code:',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              roomCode,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Clipboard.setData(ClipboardData(text: roomCode));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Room code $roomCode copied! Paste it in the game\'s Private Room menu.'),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.copy_rounded,
                              size: 14,
                              color: Color(0xFF8B5CF6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isMine
                        ? '👑 Host: Select "Private Room" in game & use this code.'
                        : '🎯 Guest: Select "Join Room" in game & paste this code.',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: isMine
                          ? Colors.white.withValues(alpha: 0.8)
                          : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // 3. Launch Button
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      if (roomCode != null && roomCode.isNotEmpty) {
                        Clipboard.setData(ClipboardData(text: roomCode));
                      }
                      _launchGame(
                        context,
                        gameId: gameId,
                        gameTitle: gameTitle,
                        gameCover: gameCover,
                        roomCode: roomCode,
                        externalRoomUrl: externalRoomUrl,
                        orientation: orientation,
                        cachedGame: cachedGame,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: Ink(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isMine
                              ? [const Color(0xFF059669), const Color(0xFF10B981)]
                              : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Container(
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.play_arrow_rounded, size: 20),
                            const SizedBox(width: 6),
                            Text(
                              isMine ? 'Host & Play 1v1' : 'Join 1v1 Match',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _launchGame(
    BuildContext context, {
    required String gameId,
    required String gameTitle,
    required String gameCover,
    required String? roomCode,
    required String? externalRoomUrl,
    required GameOrientation orientation,
    required GameModel? cachedGame,
  }) {
    // If cached game is available, use it directly
    if (cachedGame != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GameLauncherScreen(
            game: cachedGame,
            roomCode: roomCode,
            externalRoomUrl: externalRoomUrl,
            peerName: peerName,
            isHost: isMine,
          ),
        ),
      );
      return;
    }

    // Fallback: construct lightweight GameModel if not in memory
    final fallbackGame = GameModel.fallback(
      id: gameId,
      title: gameTitle,
      description: 'Invited from ZEV Messenger',
      thumbUrl: gameCover,
      orientation: orientation,
      multiplayerType: GameMultiplayerType.verifiedPrivateRoom,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameLauncherScreen(
          game: fallbackGame,
          roomCode: roomCode,
          externalRoomUrl: externalRoomUrl,
          peerName: peerName,
          isHost: isMine,
        ),
      ),
    );
  }
}
