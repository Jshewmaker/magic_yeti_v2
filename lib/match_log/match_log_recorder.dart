import 'package:magic_yeti/match_log/models/match_log_entry.dart';
import 'package:player_repository/player_repository.dart';

/// {@template match_log_recorder}
/// Builds the event log for the match in progress.
///
/// [record] compares each player update with the last one it saw, and logs
/// what changed. Changes to the same counter that come within
/// [mergeWindow] of each other merge into one entry, so ten quick taps on
/// "+" read as "gained 10 life". A change that cancels out removes the
/// entry.
///
/// The log lives in memory only. It is never saved or sent to a server.
/// {@endtemplate}
class MatchLogRecorder {
  /// {@macro match_log_recorder}
  MatchLogRecorder({this.mergeWindow = const Duration(seconds: 3)});

  final Duration mergeWindow;

  final Map<String, _PlayerSnapshot> _snapshots = {};
  List<MatchLogEntry> _entries = const [];

  /// The log, oldest event first.
  List<MatchLogEntry> get entries => _entries;

  /// Clears the log and takes [players] as the start of a new match.
  void start(List<Player> players) {
    _entries = const [];
    sync(players);
  }

  /// Takes [players] as the new starting point, and keeps the log.
  ///
  /// Call it when the app changes the players itself, for example on an
  /// undo, so that the change is not logged as play.
  void sync(List<Player> players) {
    _snapshots
      ..clear()
      ..addAll({for (final p in players) p.id: _PlayerSnapshot.of(p)});
  }

  /// Logs what changed in [players] since the last update, and returns the
  /// log.
  List<MatchLogEntry> record(
    List<Player> players, {
    required int elapsedSeconds,
    required DateTime now,
  }) {
    final entries = [..._entries];

    for (final player in players) {
      final previous = _snapshots[player.id];
      final current = _PlayerSnapshot.of(player);
      _snapshots[player.id] = current;
      if (previous == null) continue;

      MatchLogEntry entry(
        MatchLogEventType type, {
        int amount = 0,
        String? sourcePlayerId,
        DamageType? damageType,
      }) => MatchLogEntry(
        type: type,
        playerId: player.id,
        elapsedSeconds: elapsedSeconds,
        updatedAt: now,
        amount: amount,
        sourcePlayerId: sourcePlayerId,
        damageType: damageType,
      );

      final lifeChange = current.lifePoints - previous.lifePoints;
      if (lifeChange != 0) {
        _mergeCount(
          entries,
          entry(MatchLogEventType.lifeChanged, amount: lifeChange),
          now,
        );
      }

      for (final MapEntry(key: source, value: damage)
          in current.commanderDamage.entries) {
        final change = damage - (previous.commanderDamage[source] ?? 0);
        if (change == 0) continue;
        _mergeCount(
          entries,
          entry(
            MatchLogEventType.commanderDamage,
            amount: change,
            sourcePlayerId: source.playerId,
            damageType: source.damageType,
          ),
          now,
        );
      }

      // The last player standing is marked eliminated in first place when
      // the game ends. That is a win, not an elimination.
      if (previous.isActive && player.isEliminated && player.placement != 1) {
        _toggleStatus(entries, entry(MatchLogEventType.eliminated), now);
      } else if (!previous.isActive && player.isActive) {
        _toggleStatus(entries, entry(MatchLogEventType.returned), now);
      }
    }

    return _entries = List.unmodifiable(entries);
  }

  bool _isRecent(MatchLogEntry entry, DateTime now) =>
      now.difference(entry.updatedAt) <= mergeWindow;

  void _mergeCount(
    List<MatchLogEntry> entries,
    MatchLogEntry entry,
    DateTime now,
  ) {
    final index = entries.lastIndexWhere((e) => e.countsSameAs(entry));
    if (index == -1 || !_isRecent(entries[index], now)) {
      entries.add(entry);
      return;
    }
    final amount = entries[index].amount + entry.amount;
    if (amount == 0) {
      entries.removeAt(index);
    } else {
      entries[index] = entries[index].copyWith(amount: amount, updatedAt: now);
    }
  }

  /// Adds an elimination or a return. When it undoes the player's last
  /// status change a moment ago (a misclick at 1 life), it removes that
  /// change instead.
  void _toggleStatus(
    List<MatchLogEntry> entries,
    MatchLogEntry entry,
    DateTime now,
  ) {
    final index = entries.lastIndexWhere(
      (e) =>
          e.playerId == entry.playerId &&
          (e.type == MatchLogEventType.eliminated ||
              e.type == MatchLogEventType.returned),
    );
    if (index != -1 &&
        entries[index].type != entry.type &&
        _isRecent(entries[index], now)) {
      entries.removeAt(index);
    } else {
      entries.add(entry);
    }
  }
}

/// The counters of one player at one moment. Copies the values, because the
/// repository changes commander damage in place.
class _PlayerSnapshot {
  _PlayerSnapshot.of(Player player)
    : lifePoints = player.lifePoints,
      isActive = player.isActive,
      commanderDamage = {
        for (final opponent in player.opponents ?? const <Opponent>[])
          for (final damage in opponent.damages)
            (playerId: opponent.playerId, damageType: damage.damageType):
                damage.amount,
      };

  final int lifePoints;
  final bool isActive;
  final Map<({String playerId, DamageType damageType}), int> commanderDamage;
}
