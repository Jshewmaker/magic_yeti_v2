import 'package:app_ui/app_ui.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_yeti/game/bloc/game_bloc.dart';
import 'package:magic_yeti/life_counter/widgets/widgets.dart';
import 'package:magic_yeti/match_log/match_log.dart';
import 'package:magic_yeti/timer/bloc/timer_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:player_repository/player_repository.dart';

import '../../helpers/pump_app.dart';

class _MockGameBloc extends MockBloc<GameEvent, GameState>
    implements GameBloc {}

class _MockTimerBloc extends MockBloc<TimerEvent, TimerState>
    implements TimerBloc {}

Player _player(String id, String name, {int color = 0xFF378ADD}) => Player(
  id: id,
  name: name,
  playerNumber: 0,
  lifePoints: 40,
  color: color,
  state: PlayerModelState.active,
  opponents: const [],
);

MatchLogEntry _entry(
  MatchLogEventType type, {
  String playerId = 'j',
  int amount = 0,
  int elapsedSeconds = 0,
  DamageType? damageType,
}) => MatchLogEntry(
  type: type,
  playerId: playerId,
  elapsedSeconds: elapsedSeconds,
  updatedAt: DateTime(2026, 10, 25),
  amount: amount,
  sourcePlayerId: damageType == null ? null : 'n',
  damageType: damageType,
);

/// The log sentences are rich text, so plain find.text misses them.
Finder _sentence(String text) => find.text(text, findRichText: true);

void main() {
  late _MockGameBloc gameBloc;
  late _MockTimerBloc timerBloc;

  setUp(() {
    gameBloc = _MockGameBloc();
    timerBloc = _MockTimerBloc();
    when(
      () => timerBloc.state,
    ).thenReturn(const TimerState(status: TimerStatus.running));
  });

  void stubLog(List<MatchLogEntry> log) {
    when(() => gameBloc.state).thenReturn(
      GameState(
        status: GameStatus.running,
        playerList: [
          _player('j', 'Joshua', color: 0xFF34495E),
          _player('n', 'Nick'),
        ],
        matchLog: log,
      ),
    );
  }

  Future<void> pumpColumn(WidgetTester tester) {
    return tester.pumpApp(
      MultiBlocProvider(
        providers: [
          BlocProvider<GameBloc>.value(value: gameBloc),
          BlocProvider<TimerBloc>.value(value: timerBloc),
        ],
        child: const Scaffold(
          body: CenterControlColumn(onPressed: null),
        ),
      ),
    );
  }

  testWidgets('the match log button opens the log, and close dismisses '
      'it', (tester) async {
    stubLog([
      _entry(MatchLogEventType.lifeChanged, amount: 10, elapsedSeconds: 2020),
      _entry(
        MatchLogEventType.lifeChanged,
        playerId: 'n',
        amount: -3,
        elapsedSeconds: 2312,
      ),
    ]);
    await pumpColumn(tester);

    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    expect(find.byType(MatchLogOverlay), findsOneWidget);
    expect(_sentence('Joshua gained 10 life'), findsOneWidget);
    expect(find.text('33:40'), findsOneWidget);
    expect(_sentence('Nick lost 3 life'), findsOneWidget);
    expect(find.text('38:32'), findsOneWidget);

    await tester.tap(find.byKey(const Key('match_log_close_button')));
    await tester.pumpAndSettle();

    expect(find.byType(MatchLogOverlay), findsNothing);
  });

  testWidgets('puts the event on the left and the time on the right', (
    tester,
  ) async {
    stubLog([
      _entry(MatchLogEventType.lifeChanged, amount: 10, elapsedSeconds: 2020),
    ]);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    final event = tester.getRect(_sentence('Joshua gained 10 life'));
    final time = tester.getRect(find.text('33:40'));

    expect(event.right, lessThan(time.left));
  });

  testWidgets('describes commander damage, eliminations, and returns', (
    tester,
  ) async {
    stubLog([
      _entry(
        MatchLogEventType.commanderDamage,
        amount: 7,
        damageType: DamageType.commander,
      ),
      _entry(
        MatchLogEventType.commanderDamage,
        amount: 2,
        damageType: DamageType.partner,
      ),
      _entry(
        MatchLogEventType.commanderDamage,
        amount: -1,
        damageType: DamageType.commander,
      ),
      _entry(MatchLogEventType.eliminated),
      _entry(MatchLogEventType.returned),
    ]);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    expect(_sentence('Joshua took 7 commander damage from Nick'), findsOne);
    expect(
      find.text("Joshua took 2 commander damage from Nick's partner"),
      findsOne,
    );
    expect(
      _sentence('Joshua had 1 commander damage from Nick removed'),
      findsOne,
    );
    expect(_sentence('Joshua was eliminated'), findsOne);
    expect(_sentence('Joshua is back in the game'), findsOne);
  });

  testWidgets('a tap inside the log does not close it', (tester) async {
    stubLog([_entry(MatchLogEventType.lifeChanged, amount: 10)]);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    // Empty space between the sentence and the time, and below the list.
    final row = tester.getRect(_sentence('Joshua gained 10 life'));
    await tester.tapAt(row.centerRight + const Offset(40, 0));
    await tester.pumpAndSettle();
    await tester.tapAt(row.bottomLeft + const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(find.byType(MatchLogOverlay), findsOneWidget);
  });

  testWidgets('a tap outside the log does not close it', (tester) async {
    stubLog([_entry(MatchLogEventType.lifeChanged, amount: 10)]);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    // The iPad simulator sends a stray touch here just after the log opens.
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    expect(find.byType(MatchLogOverlay), findsOneWidget);
  });

  testWidgets('shows a message when nothing has happened yet', (
    tester,
  ) async {
    stubLog(const []);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    expect(find.text('No events yet'), findsOneWidget);
  });

  /// The text spans of the log sentence that reads [sentence].
  List<TextSpan> spansOf(WidgetTester tester, String sentence) {
    final text = tester.widget<RichText>(_sentence(sentence));
    final spans = <TextSpan>[];
    text.text.visitChildren((span) {
      if (span is TextSpan && span.text != null) spans.add(span);
      return true;
    });
    return spans;
  }

  TextStyle? styleOf(List<TextSpan> spans, String text) =>
      spans.firstWhere((s) => s.text == text).style;

  testWidgets('shows the player name bold in the player color, and the '
      'amount bold', (tester) async {
    stubLog([_entry(MatchLogEventType.lifeChanged, amount: 10)]);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    final spans = spansOf(tester, 'Joshua gained 10 life');

    expect(styleOf(spans, 'Joshua')?.fontWeight, FontWeight.bold);
    // The exact background color, even a dark one.
    expect(styleOf(spans, 'Joshua')?.color, const Color(0xFF34495E));
    expect(styleOf(spans, '10')?.fontWeight, FontWeight.bold);
    expect(styleOf(spans, ' gained '), isNull);
  });

  testWidgets('shows the amount green when it helps the player and red '
      'when it hurts', (tester) async {
    stubLog([
      _entry(MatchLogEventType.lifeChanged, amount: 4),
      _entry(MatchLogEventType.lifeChanged, amount: -5),
      _entry(
        MatchLogEventType.commanderDamage,
        amount: 6,
        damageType: DamageType.commander,
      ),
      _entry(
        MatchLogEventType.commanderDamage,
        amount: -7,
        damageType: DamageType.commander,
      ),
    ]);
    await pumpColumn(tester);
    await tester.tap(find.byKey(const Key('match_log_button')));
    await tester.pumpAndSettle();

    Color? amountColor(String sentence, String amount) =>
        styleOf(spansOf(tester, sentence), amount)?.color;

    expect(amountColor('Joshua gained 4 life', '4'), AppColors.green);
    expect(amountColor('Joshua lost 5 life', '5'), AppColors.red);
    expect(
      amountColor('Joshua took 6 commander damage from Nick', '6'),
      AppColors.red,
    );
    expect(
      amountColor('Joshua had 7 commander damage from Nick removed', '7'),
      AppColors.green,
    );
  });
}
