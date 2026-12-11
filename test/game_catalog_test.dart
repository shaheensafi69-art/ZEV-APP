import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zev_app/core/config/app_config.dart';
import 'package:zev_app/features/games/models/game_model.dart';
import 'package:zev_app/features/games/services/game_service.dart';
import 'package:zev_app/features/games/widgets/game_picker_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Game catalog loads and parses all 1,226 games with CLID preservation', () async {
    final file = File('assets/playgama/games.json');
    expect(file.existsSync(), isTrue);

    final rawJson = await file.readAsString();
    final dynamic decoded = jsonDecode(rawJson);
    final hits = decoded['segments'][0]['hits'] as List;

    expect(hits.length, equals(1226));

    final games = hits.map((h) => GameModel.fromJson(Map<String, dynamic>.from(h))).toList();
    expect(games.length, equals(1226));

    // Verify CLID preservation across all games
    for (final g in games) {
      expect(g.gameUrl, contains('clid=p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8'));
      expect(g.title.isNotEmpty, isTrue);
      expect(g.thumbUrl.isNotEmpty, isTrue);
    }

    // Verify verified candidates
    final hatch = games.firstWhere((g) => g.id == '127103');
    expect(hatch.title, equals('Hatch or Steal: Online'));
    expect(hatch.multiplayerType, equals(GameMultiplayerType.verifiedPrivateRoom));
    expect(hatch.supportsPrivateRooms, isTrue);
    expect(hatch.isMultiplayerVerified, isTrue);

    final reversi = games.firstWhere((g) => g.id == '126144');
    expect(reversi.title, equals('Reversi Classic'));
    expect(reversi.supportsRoomCode, isTrue);
    expect(reversi.isMultiplayerVerified, isTrue);

    final racing = games.firstWhere((g) => g.id == '123228');
    expect(racing.title, equals('Racing: Online!'));
    expect(racing.multiplayerType, equals(GameMultiplayerType.verifiedFriendInvite));

    final zomboblox = games.firstWhere((g) => g.id == '141636');
    expect(zomboblox.title, equals('Zomboblox 2: Real Online'));
    expect(zomboblox.multiplayerType, equals(GameMultiplayerType.verifiedOnlineMultiplayer));

    final bombPong = games.firstWhere((g) => g.id == '124658');
    expect(bombPong.title, equals('BOMB PONG: ONLINE'));
    expect(bombPong.supportsPrivateRooms, isTrue);
  });

  test('GameService.instance.loadCatalog() loads catalog properly', () async {
    await GameService.instance.loadCatalog();
    expect(GameService.instance.isLoaded, isTrue);
    expect(GameService.instance.allGames.length, equals(1226));
    expect(GameService.instance.getMultiplayerGames().isNotEmpty, isTrue);
    expect(GameService.instance.getTwoPlayerGames().isNotEmpty, isTrue);
  });

  test('Partner CLID is loaded safely from AppConfig and env', () {
    expect(AppConfig.playgamaPartnerClid, equals('p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8'));
    expect(AppConfig.effectivePlaygamaClid, equals('p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8'));

    final fallback = GameModel.fallback(id: '999', title: 'Test Fallback Game');
    expect(fallback.gameUrl, contains('clid=p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8'));
    expect(fallback.launchUrl, contains('clid=p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8'));

    final invite = fallback.buildInviteUrl(roomCode: '77889');
    expect(invite, contains('clid=p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8'));
    expect(invite, contains('room=77889'));
  });

  testWidgets('GamePickerSheet renders loaded games and is not empty', (tester) async {
    await GameService.instance.loadCatalog();
    expect(GameService.instance.isLoaded, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GamePickerSheet(
            onGameSelected: (game, code) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify header and game cards exist
    expect(find.text('Invite Friend to Play'), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('No games found'), findsNothing);
  });
}
