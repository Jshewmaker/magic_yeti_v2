import 'package:equatable/equatable.dart';
import 'package:player_repository/player_repository.dart';

/// What happened in a [MatchLogEntry].
enum MatchLogEventType {
  /// The player's life total went up or down by [MatchLogEntry.amount].
  lifeChanged,

  /// The player's commander damage from [MatchLogEntry.sourcePlayerId] went
  /// up or down by [MatchLogEntry.amount].
  commanderDamage,

  /// The player was eliminated from the match.
  eliminated,

  /// An eliminated player came back into the match.
  returned,
}

/// {@template match_log_entry}
/// One event in the match log.
///
/// The log lives in memory for one match only. It is never saved or sent
/// to a server.
/// {@endtemplate}
class MatchLogEntry extends Equatable {
  /// {@macro match_log_entry}
  const MatchLogEntry({
    required this.type,
    required this.playerId,
    required this.elapsedSeconds,
    required this.updatedAt,
    this.amount = 0,
    this.sourcePlayerId,
    this.damageType,
  });

  final MatchLogEventType type;

  /// The player that the event happened to.
  final String playerId;

  /// The game timer, in seconds, when the event started.
  final int elapsedSeconds;

  /// When the event last changed. Quick taps on the same counter merge into
  /// one entry while they stay close together.
  final DateTime updatedAt;

  /// The net change. Positive is a gain, negative is a loss. Zero for
  /// eliminations and returns.
  final int amount;

  /// The opponent whose commander dealt the damage.
  final String? sourcePlayerId;

  /// Which of the opponent's commanders dealt the damage.
  final DamageType? damageType;

  /// Whether [other] counts the same thing, so the two can merge.
  bool countsSameAs(MatchLogEntry other) =>
      type == other.type &&
      playerId == other.playerId &&
      sourcePlayerId == other.sourcePlayerId &&
      damageType == other.damageType;

  MatchLogEntry copyWith({int? amount, DateTime? updatedAt}) {
    return MatchLogEntry(
      type: type,
      playerId: playerId,
      elapsedSeconds: elapsedSeconds,
      updatedAt: updatedAt ?? this.updatedAt,
      amount: amount ?? this.amount,
      sourcePlayerId: sourcePlayerId,
      damageType: damageType,
    );
  }

  @override
  List<Object?> get props => [
    type,
    playerId,
    elapsedSeconds,
    updatedAt,
    amount,
    sourcePlayerId,
    damageType,
  ];
}
