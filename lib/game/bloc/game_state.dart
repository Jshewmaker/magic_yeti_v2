part of 'game_bloc.dart';

enum GameStatus { initial, loading, running, finished, paused, error, reset }

class GameState extends Equatable {
  const GameState({
    this.status = GameStatus.initial,
    this.playerList = const [],
    this.winner,
    this.elapsedSeconds = 0,
    this.startTime,
    this.firstPlayerId,
    this.gameModel,
    this.error,
    this.matchLog = const [],
  });

  final GameStatus status;
  final GameModel? gameModel;
  final List<Player> playerList;
  final Player? winner;
  final int elapsedSeconds;
  final DateTime? startTime;
  final String? firstPlayerId;
  final String? error;

  /// The events of the match in progress, oldest first. Lives in memory
  /// only; it is not part of [gameModel].
  final List<MatchLogEntry> matchLog;

  /// Whether this is a Commander game. Two-player games are for 1v1 formats
  /// (Standard, Modern, and so on), which have no commander damage.
  bool get isCommanderGame => playerList.length > 2;

  GameState copyWith({
    GameStatus? status,
    int? gameId,
    List<Player>? playerList,
    Player? winner,
    String? error,
    int? elapsedSeconds,
    DateTime? startTime,
    String? hostId,
    String? firstPlayerId,
    GameModel? gameModel,
    List<MatchLogEntry>? matchLog,
  }) {
    return GameState(
      status: status ?? this.status,
      playerList: playerList ?? this.playerList,
      winner: winner ?? this.winner,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      startTime: startTime ?? this.startTime,
      error: error ?? this.error,
      firstPlayerId: firstPlayerId ?? this.firstPlayerId,
      gameModel: gameModel ?? this.gameModel,
      matchLog: matchLog ?? this.matchLog,
    );
  }

  @override
  List<Object?> get props => [
    status,
    playerList,
    winner,
    elapsedSeconds,
    startTime,
    firstPlayerId,
    error,
    gameModel,
    matchLog,
  ];
}
