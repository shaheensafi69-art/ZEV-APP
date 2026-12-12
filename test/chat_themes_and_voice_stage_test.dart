import 'package:flutter_test/flutter_test.dart';
import 'package:zev_app/features/chat/models/chat_theme_model.dart';
import 'package:zev_app/features/chat/services/chat_theme_service.dart';
import 'package:zev_app/features/games/models/game_model.dart';
import 'package:zev_app/features/live/models/voice_stage_model.dart';

void main() {
  group('Chat Themes System (21 Custom Themes)', () {
    test('All 21 handcrafted custom chat themes are registered with unique IDs', () {
      expect(ChatThemeModel.allThemes.length, equals(21));

      final ids = ChatThemeModel.allThemes.map((t) => t.id).toSet();
      expect(ids.length, equals(21));

      for (var i = 1; i <= 21; i++) {
        final expectedId = 'theme_$i';
        expect(ids.contains(expectedId), isTrue, reason: 'Missing $expectedId');

        final theme = ChatThemeModel.getById(expectedId);
        expect(theme.id, equals(expectedId));
        expect(theme.wallpaperPath, equals('assets/wallpepar/wallpaper_$i.jpg'));
        expect(theme.name.isNotEmpty, isTrue);
        expect(theme.nameFa.isNotEmpty, isTrue);
      }
    });

    test('Fallback to default theme when unknown ID is requested', () {
      final fallback = ChatThemeModel.getById('non_existent_id');
      expect(fallback.id, equals(ChatThemeModel.defaultTheme.id));
    });
  });

  group('Live Voice Stage Models (Clubhouse)', () {
    test('VoiceStageParticipant serialization and state mutation', () {
      final participant = VoiceStageParticipant(
        userId: 'user_123',
        displayName: 'Test Host',
        username: 'testhost',
        role: VoiceStageRole.host,
        agoraUid: 12345678,
        isMuted: false,
      );

      expect(participant.isHost, isTrue);
      expect(participant.isSpeaker, isFalse);
      expect(participant.isListener, isFalse);
      expect(participant.hasHandRaised, isFalse);

      final json = participant.toJson();
      expect(json['user_id'], equals('user_123'));
      expect(json['role'], equals('host'));

      final fromJson = VoiceStageParticipant.fromJson(json);
      expect(fromJson.userId, equals(participant.userId));
      expect(fromJson.role, equals(VoiceStageRole.host));

      // Test hand raising mutation
      final now = DateTime.now();
      final withHand = participant.copyWith(handRaisedAt: now);
      expect(withHand.hasHandRaised, isTrue);

      final clearedHand = withHand.copyWith(clearHandRaised: true);
      expect(clearedHand.hasHandRaised, isFalse);
    });

    test('VoiceStageRoom serialization and getters', () {
      final room = VoiceStageRoom(
        id: 'room_abc',
        title: 'Weekly Tech Lounge',
        topic: 'Flutter & Antigravity AI',
        hostId: 'host_999',
        hostName: 'Safi',
        channelName: 'voice_room_abc',
        status: 'live',
        startedAt: DateTime.now(),
        totalParticipants: 42,
      );

      expect(room.isLive, isTrue);
      expect(room.totalParticipants, equals(42));

      final json = room.toJson();
      expect(json['id'], equals('room_abc'));
      expect(json['title'], equals('Weekly Tech Lounge'));

      final fromJson = VoiceStageRoom.fromJson(json);
      expect(fromJson.id, equals('room_abc'));
      expect(fromJson.isLive, isTrue);
      expect(fromJson.totalParticipants, equals(42));
    });
  });

  group('Per-Chat Theme Resolution & Peer Fallback', () {
    test('ChatThemeService resolves by conversationId, direct_peerId, and peerId', () {
      final service = ChatThemeService.instance;
      service.themesNotifier.value = {
        'conv_101': 'theme_3',
        'direct_user_202': 'theme_7',
        'user_303': 'theme_12',
      };

      // Direct conversation match
      expect(service.getTheme('conv_101').id, equals('theme_3'));

      // Empty conversation match with direct_peerId fallback
      expect(service.getTheme('', peerId: 'user_202').id, equals('theme_7'));

      // Unknown conversation match with direct_peerId fallback
      expect(service.getTheme('non_existent', peerId: 'user_202').id, equals('theme_7'));

      // peerId fallback
      expect(service.getTheme('', peerId: 'user_303').id, equals('theme_12'));

      // Unknown fallback to default theme
      expect(service.getTheme('unknown_999', peerId: 'unknown_peer').id, equals(ChatThemeModel.defaultTheme.id));
    });
  });

  group('Game 1v1 URL Room Parameters', () {
    test('buildInviteUrl appends roomCode query params and hash fragment', () {
      final game = GameModel.fallback(
        id: 'chess-123',
        title: 'Chess Online',
        description: 'Multiplayer chess',
        thumbUrl: 'https://example.com/chess.png',
        gameUrl: 'https://games.playgama.com/chess-online',
      );

      final inviteUrl = game.buildInviteUrl(roomCode: 'MATCH77');
      expect(inviteUrl, contains('multiplayer_room=MATCH77'));
      expect(inviteUrl, contains('payload=MATCH77'));
      expect(inviteUrl, contains('room=MATCH77'));
      expect(inviteUrl, contains('roomCode=MATCH77'));
      expect(inviteUrl, contains('code=MATCH77'));
      expect(inviteUrl, contains('lobby=MATCH77'));
      expect(inviteUrl, contains('#room=MATCH77'));
    });
  });
}
