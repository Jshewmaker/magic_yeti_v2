import 'package:flutter_test/flutter_test.dart';
import 'package:magic_yeti/match_log/match_log.dart';
import 'package:player_repository/player_repository.dart';

Player _player(
  String id, {
  int life = 40,
  int commanderDamageFromB = 0,
  int partnerDamageFromB = 0,
  PlayerModelState state = PlayerModelState.active,
  int? placement,
}) => Player(
  id: id,
  name: 'Player $id',
  playerNumber: 0,
  lifePoints: life,
  color: 0xFF378ADD,
  state: state,
  placement: placement,
  timeOfDeath: placement == null ? null : 0,
  opponents: [
    Opponent(
      playerId: 'b',
      damages: [
        CommanderDamage(
          damageType: DamageType.commander,
          amount: commanderDamageFromB,
        ),
        CommanderDamage(
          damageType: DamageType.partner,
          amount: partnerDamageFromB,
        ),
      ],
    ),
  ],
);

void main() {
  group('MatchLogRecorder', () {
    late MatchLogRecorder recorder;
    final start = DateTime(2026, 10, 25, 20);

    setUp(() {
      recorder = MatchLogRecorder()..start([_player('a'), _player('b')]);
    });

    List<MatchLogEntry> record(
      List<Player> players, {
      int elapsedSeconds = 0,
      Duration after = Duration.zero,
    }) => recorder.record(
      players,
      elapsedSeconds: elapsedSeconds,
      now: start.add(after),
    );

    test('logs nothing when nothing changed', () {
      expect(record([_player('a'), _player('b')]), isEmpty);
    });

    test('logs a life gain and a life loss with the game time', () {
      final entries = record([
        _player('a', life: 50),
        _player('b', life: 37),
      ], elapsedSeconds: 2020);

      expect(entries, hasLength(2));
      expect(entries[0].type, MatchLogEventType.lifeChanged);
      expect(entries[0].playerId, 'a');
      expect(entries[0].amount, 10);
      expect(entries[0].elapsedSeconds, 2020);
      expect(entries[1].playerId, 'b');
      expect(entries[1].amount, -3);
    });

    test('merges quick taps on the same counter and keeps the first '
        'time', () {
      record([_player('a', life: 41), _player('b')], elapsedSeconds: 10);
      record(
        [_player('a', life: 42), _player('b')],
        elapsedSeconds: 12,
        after: const Duration(seconds: 2),
      );
      final entries = record(
        [_player('a', life: 43), _player('b')],
        elapsedSeconds: 14,
        after: const Duration(seconds: 4),
      );

      expect(entries, hasLength(1));
      expect(entries.single.amount, 3);
      expect(entries.single.elapsedSeconds, 10);
    });

    test('starts a new entry after the merge window', () {
      record([_player('a', life: 41), _player('b')]);
      final entries = record(
        [_player('a', life: 42), _player('b')],
        after: const Duration(seconds: 4),
      );

      expect(entries.map((e) => e.amount), [1, 1]);
    });

    test('merges each player on their own, so players can tap at the '
        'same time', () {
      record([_player('a', life: 39), _player('b')]);
      record(
        [_player('a', life: 39), _player('b', life: 39)],
        after: const Duration(seconds: 1),
      );
      final entries = record(
        [_player('a', life: 38), _player('b', life: 38)],
        after: const Duration(seconds: 2),
      );

      expect(entries.map((e) => (e.playerId, e.amount)), [
        ('a', -2),
        ('b', -2),
      ]);
    });

    test('removes an entry that cancels out', () {
      record([_player('a', life: 41), _player('b')]);
      final entries = record(
        [_player('a'), _player('b')],
        after: const Duration(seconds: 1),
      );

      expect(entries, isEmpty);
    });

    test('logs commander and partner damage with the source', () {
      final entries = record([
        _player('a', commanderDamageFromB: 5, partnerDamageFromB: 2),
        _player('b'),
      ]);

      expect(
        entries.map((e) => (e.type, e.sourcePlayerId, e.damageType, e.amount)),
        [
          (MatchLogEventType.commanderDamage, 'b', DamageType.commander, 5),
          (MatchLogEventType.commanderDamage, 'b', DamageType.partner, 2),
        ],
      );
    });

    test('logs an elimination', () {
      final entries = record([
        _player(
          'a',
          life: 0,
          state: PlayerModelState.eliminated,
          placement: 2,
        ),
        _player('b'),
      ]);

      expect(entries.map((e) => e.type), [
        MatchLogEventType.lifeChanged,
        MatchLogEventType.eliminated,
      ]);
    });

    test('does not log the winner as eliminated', () {
      final entries = record([
        _player('a'),
        _player('b', state: PlayerModelState.eliminated, placement: 1),
      ]);

      expect(entries, isEmpty);
    });

    test('a quick return removes the elimination', () {
      final eliminated = _player(
        'a',
        life: 0,
        state: PlayerModelState.eliminated,
        placement: 2,
      );
      record([_player('a', life: 1), _player('b')]);
      record([eliminated, _player('b')], after: const Duration(seconds: 5));
      final entries = record(
        [_player('a', life: 1), _player('b')],
        after: const Duration(seconds: 6),
      );

      expect(entries.map((e) => (e.type, e.amount)), [
        (MatchLogEventType.lifeChanged, -39),
      ]);
    });

    test('logs a return after the merge window', () {
      record([
        _player('a', life: 0, state: PlayerModelState.eliminated, placement: 2),
        _player('b'),
      ]);
      final entries = record(
        [_player('a', life: 2), _player('b')],
        after: const Duration(seconds: 10),
      );

      expect(entries.last.type, MatchLogEventType.returned);
    });

    test('sync keeps the log and does not log the change', () {
      record([_player('a', life: 30), _player('b')]);
      recorder.sync([_player('a', life: 12), _player('b')]);
      final entries = record([_player('a', life: 12), _player('b')]);

      expect(entries.single.amount, -10);
    });

    test('start clears the log', () {
      record([_player('a', life: 30), _player('b')]);
      recorder.start([_player('a'), _player('b')]);

      expect(recorder.entries, isEmpty);
    });

    test('takes a player it has not seen as a starting point', () {
      final entries = record([_player('a'), _player('b'), _player('c')]);

      expect(entries, isEmpty);
      expect(
        record([_player('a'), _player('b'), _player('c', life: 39)]),
        hasLength(1),
      );
    });
  });
}
