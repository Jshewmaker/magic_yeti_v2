import 'package:firebase_database_repository/firebase_database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_yeti/game/bloc/game_bloc.dart';
import 'package:magic_yeti/match_log/match_log.dart';
import 'package:mocktail/mocktail.dart';
import 'package:player_repository/player_repository.dart';

class _MockFirebaseDatabaseRepository extends Mock
    implements FirebaseDatabaseRepository {}

void main() {
  group('GameBloc', () {
    late PlayerRepository playerRepository;
    late GameBloc bloc;
    var gameSeconds = 0;
    var now = DateTime(2026, 10, 25, 20);

    setUp(() {
      gameSeconds = 0;
      now = DateTime(2026, 10, 25, 20);
      playerRepository = PlayerRepository();
      final database = _MockFirebaseDatabaseRepository();
      when(
        () => database.checkIfGameIdExists(any()),
      ).thenAnswer((_) async => false);
      bloc = GameBloc(
        playerRepository: playerRepository,
        database: database,
        gameClock: () => gameSeconds,
        now: () => now,
      );
    });

    tearDown(() => bloc.close());

    Future<void> createGame(int players, int life) async {
      bloc.add(
        CreateGameEvent(numberOfPlayers: players, startingLifePoints: life),
      );
      await bloc.stream.firstWhere((s) => s.status == GameStatus.running);
    }

    test('a two-player game is not a Commander game', () async {
      await createGame(2, 20);

      expect(bloc.state.playerList, hasLength(2));
      expect(bloc.state.isCommanderGame, isFalse);
    });

    test('a four-player game is a Commander game', () async {
      await createGame(4, 40);

      expect(bloc.state.isCommanderGame, isTrue);
    });

    test('reset emits the reset status, then restores 20 life in a '
        'two-player game', () async {
      await createGame(2, 20);
      final player = playerRepository.getPlayers().first;
      playerRepository.updatePlayer(player.copyWith(lifePoints: 7));

      final reset = bloc.stream.firstWhere(
        (s) => s.status == GameStatus.reset,
      );
      bloc.add(const GameResetEvent());
      await expectLater(reset, completes);
      await bloc.stream.firstWhere((s) => s.status == GameStatus.running);

      expect(
        playerRepository.getPlayers().map((p) => p.lifePoints),
        everyElement(20),
      );
    });

    group('match log', () {
      Future<List<MatchLogEntry>> changeLife(Player player, int life) {
        final logged = bloc.stream
            .map((s) => s.matchLog)
            .firstWhere((log) => log.isNotEmpty);
        playerRepository.updatePlayer(player.copyWith(lifePoints: life));
        return logged;
      }

      test('logs a life change with the game time', () async {
        await createGame(4, 40);
        gameSeconds = 2020;
        final player = playerRepository.getPlayers().first;

        final log = await changeLife(player, 30);

        expect(log.single.playerId, player.id);
        expect(log.single.amount, -10);
        expect(log.single.elapsedSeconds, 2020);
      });

      test('a new game starts with an empty log', () async {
        await createGame(4, 40);
        await changeLife(playerRepository.getPlayers().first, 30);

        await createGame(4, 40);
        // Let the repository updates from the new game arrive.
        await Future<void>.delayed(Duration.zero);

        expect(bloc.state.matchLog, isEmpty);
      });

      test('a reset clears the log and does not log the reset', () async {
        await createGame(2, 20);
        await changeLife(playerRepository.getPlayers().first, 7);
        // Past the merge window, so the reset cannot cancel the loss.
        now = now.add(const Duration(minutes: 1));

        bloc.add(const GameResetEvent());
        await bloc.stream.firstWhere((s) => s.status == GameStatus.running);
        await Future<void>.delayed(Duration.zero);

        expect(bloc.state.matchLog, isEmpty);
      });

      test('undoing the game over keeps the log and does not log the '
          'undo', () async {
        // init() takes the snapshot that the undo restores.
        playerRepository.init();
        await createGame(2, 20);
        final loser = playerRepository.getPlayers().first;
        await changeLife(loser, 5);
        now = now.add(const Duration(minutes: 1));

        playerRepository.updatePlayer(
          playerRepository.getPlayerById(loser.id).copyWith(lifePoints: 0),
        );
        await bloc.stream.firstWhere((s) => s.status == GameStatus.finished);
        final logAtGameOver = bloc.state.matchLog;
        now = now.add(const Duration(minutes: 1));

        bloc.add(const GameRestoreRequested());
        await bloc.stream.firstWhere((s) => s.status == GameStatus.running);
        await Future<void>.delayed(Duration.zero);

        expect(
          logAtGameOver.map((e) => e.type),
          [
            MatchLogEventType.lifeChanged,
            MatchLogEventType.lifeChanged,
            MatchLogEventType.eliminated,
          ],
        );
        expect(bloc.state.matchLog, logAtGameOver);
      });
    });
  });
}
