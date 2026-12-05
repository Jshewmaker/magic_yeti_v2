import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:magic_yeti/game/bloc/game_bloc.dart';
import 'package:magic_yeti/l10n/arb/app_localizations.dart';
import 'package:magic_yeti/l10n/l10n.dart';
import 'package:magic_yeti/match_log/models/match_log_entry.dart';
import 'package:player_repository/player_repository.dart';

/// Shows the [MatchLogOverlay] over the game. Only the close button
/// dismisses it.
///
/// The barrier does not dismiss: the log covers almost the whole screen, and
/// on the iPad simulator a stray touch at the top-left corner arrives just
/// after the log opens and closed it at once.
Future<void> showMatchLog(BuildContext context) {
  final gameBloc = context.read<GameBloc>();
  return showGeneralDialog<void>(
    context: context,
    barrierColor: Colors.black.withAlpha(225),
    pageBuilder: (_, _, _) => BlocProvider.value(
      value: gameBloc,
      child: const MatchLogOverlay(),
    ),
  );
}

/// {@template match_log_overlay}
/// Lists the events of the match in progress, oldest first, and opens
/// scrolled to the newest. Updates while it is open.
/// {@endtemplate}
class MatchLogOverlay extends StatelessWidget {
  /// {@macro match_log_overlay}
  const MatchLogOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final state = context.watch<GameBloc>().state;
    final entries = state.matchLog;
    final players = {for (final p in state.playerList) p.id: p};

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          // A see-through canvas, not MaterialType.transparency: a canvas
          // takes the taps on its empty space, so they stay in the log.
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.matchLogTitle,
                          style: textTheme.headlineLarge?.copyWith(
                            color: AppColors.white,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('match_log_close_button'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close,
                          size: 36,
                          color: AppColors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        l10n.matchLogEmpty,
                        textAlign: TextAlign.center,
                        style: textTheme.titleLarge?.copyWith(
                          color: AppColors.neutral60,
                        ),
                      ),
                    )
                  else
                    // Reversed, so the list opens at the newest event.
                    // Shrink-wrapped at the top, so a short list does not
                    // sit at the bottom of the screen.
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ListView.separated(
                          reverse: true,
                          shrinkWrap: true,
                          itemCount: entries.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            color: AppColors.neutral60,
                          ),
                          itemBuilder: (context, index) => _MatchLogRow(
                            entry: entries[entries.length - 1 - index],
                            players: players,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchLogRow extends StatelessWidget {
  const _MatchLogRow({required this.entry, required this.players});

  final MatchLogEntry entry;

  /// Players by id. Read at build time, so a rename during the match
  /// shows on every entry.
  final Map<String, Player> players;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall?.copyWith(
      color: AppColors.white,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: _describe(context.l10n)),
              style: style,
            ),
          ),
          const SizedBox(width: 16),
          Text(
            _formatElapsed(entry.elapsedSeconds),
            textAlign: TextAlign.right,
            style: style?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the localized sentence, with each player name bold in that
  /// player's background color, and the amount bold in green or red.
  ///
  /// The placeholders get marked keys instead of values, so the sentence
  /// can be split at them whatever the language and whatever the names.
  List<InlineSpan> _describe(AppLocalizations l10n) {
    final player = players[entry.playerId];
    final source = players[entry.sourcePlayerId];
    final spans = <String, InlineSpan>{
      'player': _nameSpan(player),
      'source': _nameSpan(source),
      'amount': TextSpan(
        text: '${entry.amount.abs()}',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: _isGoodForPlayer ? AppColors.green : AppColors.red,
        ),
      ),
    };
    final name = _mark('player');
    final amount = _mark('amount');
    final from = entry.damageType == DamageType.partner
        ? l10n.matchLogPartnerSource(_mark('source'))
        : _mark('source');

    final sentence = switch (entry.type) {
      MatchLogEventType.lifeChanged =>
        entry.amount > 0
            ? l10n.matchLogLifeGained(name, amount)
            : l10n.matchLogLifeLost(name, amount),
      MatchLogEventType.commanderDamage =>
        entry.amount > 0
            ? l10n.matchLogCommanderDamageTaken(name, amount, from)
            : l10n.matchLogCommanderDamageRemoved(name, amount, from),
      MatchLogEventType.eliminated => l10n.matchLogEliminated(name),
      MatchLogEventType.returned => l10n.matchLogReturned(name),
    };

    // Split at the marks: even parts are plain text, odd parts are keys.
    final parts = sentence.split(_marker);
    return [
      for (var i = 0; i < parts.length; i++)
        if (i.isOdd) spans[parts[i]]! else TextSpan(text: parts[i]),
    ];
  }

  /// Whether the change helps the player: a life gain, or commander damage
  /// taken off. The amount is green when it helps and red when it hurts.
  bool get _isGoodForPlayer => entry.type == MatchLogEventType.commanderDamage
      ? entry.amount < 0
      : entry.amount > 0;

  static TextSpan _nameSpan(Player? player) => TextSpan(
    text: player?.name ?? '',
    style: TextStyle(
      fontWeight: FontWeight.bold,
      color: player == null ? null : Color(player.color),
    ),
  );
}

/// A character from the Unicode private use area, which no name or
/// translation uses.
const _marker = '\u{E000}';

String _mark(String key) => '$_marker$key$_marker';

/// Formats seconds the same way as the game timer, for example `33:40`.
String _formatElapsed(int seconds) {
  final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}
