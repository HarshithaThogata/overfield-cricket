import 'package:cricrise/models/practice_innings.dart';
import 'package:cricrise/screens/practice_scorer_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Extras do not use legal balls and undo reopens an innings', () {
    final innings = PracticeInnings()..setOverLimit(1);
    innings.record(Delivery.wide);
    innings.record(Delivery.noBall);
    innings.record(Delivery.four);
    for (var ball = 0; ball < 5; ball++) {
      innings.record(Delivery.dot);
    }

    expect(innings.score, (runs: 6, wickets: 0, balls: 6, extras: 2));
    expect(innings.completion, 'Over limit reached');
    innings.record(Delivery.six);
    expect(innings.score.runs, 6);
    innings.undo();
    expect(innings.score.balls, 5);
    expect(innings.completion, isNull);
  });

  test('Ten wickets close the innings and reset keeps the over limit', () {
    final innings = PracticeInnings();
    for (var wicket = 0; wicket < 10; wicket++) {
      innings.record(Delivery.wicket);
    }

    expect(innings.score, (runs: 0, wickets: 10, balls: 10, extras: 0));
    expect(innings.completion, 'All out');
    innings.setOverLimit(20);
    innings.reset();
    expect(innings.overLimit, 5);
    expect(innings.hasDeliveries, isFalse);
    expect(innings.completion, isNull);
  });

  test('Byes use balls and every chase outcome is calculated', () {
    for (final (runs, expected) in [
      (Delivery.three, 'Chasing side won by 10 wickets'),
      (Delivery.two, 'Match tied'),
      (Delivery.single, 'Batting-first side won by 1 run'),
    ]) {
      final match = PracticeMatch();
      match.innings.setOverLimit(1);
      match.innings.record(Delivery.bye);
      match.innings.record(Delivery.legBye);
      for (var ball = 0; ball < 4; ball++) {
        match.innings.record(Delivery.dot);
      }

      expect(match.firstScore, (runs: 2, wickets: 0, balls: 6, extras: 2));
      match.startChase();
      expect(match.target, 3);
      expect(match.innings.overLimit, 1);
      match.innings.record(runs);
      for (var ball = 0; ball < 5; ball++) {
        match.innings.record(Delivery.dot);
      }
      expect(match.result, expected);
      if (runs == Delivery.three) expect(match.innings.score.balls, 1);
      match.innings.undo();
      expect(match.result, isNull);
    }
  });

  testWidgets('Start the chase and show the target and result', (tester) async {
    final match = PracticeMatch();
    match.innings.setOverLimit(1);
    for (var ball = 0; ball < 6; ball++) {
      match.innings.record(Delivery.dot);
    }

    await tester.pumpWidget(
      MaterialApp(home: PracticeScorerScreen(match: match)),
    );
    await tester.tap(find.text('Start chase'));
    await tester.pumpAndSettle();
    expect(find.text('First innings: 0/0 · Target: 1'), findsOneWidget);
    expect(find.text('Need 1 from 6 balls'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Bye'));
    await tester.pumpAndSettle();
    expect(find.text('Chasing side won by 10 wickets'), findsOneWidget);
    expect(find.text('Extras: 1'), findsOneWidget);
    await tester.ensureVisible(find.text('Undo last delivery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo last delivery'));
    await tester.pumpAndSettle();
    expect(find.text('Need 1 from 6 balls'), findsOneWidget);

    await tester.ensureVisible(find.text('Back to first innings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to first innings'));
    await tester.pumpAndSettle();
    expect(find.text('Start chase'), findsOneWidget);
  });

  testWidgets('Record deliveries, undo, and confirm reset', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PracticeScorerScreen(match: PracticeMatch())),
    );

    await tester.tap(find.widgetWithText(OutlinedButton, 'Wide'));
    await tester.pumpAndSettle();
    expect(find.text('1/0'), findsOneWidget);
    expect(find.text('0.0 of 5 overs'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Wicket'));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('0.1 of 5 overs'), findsOneWidget);

    await tester.ensureVisible(find.text('Undo last delivery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo last delivery'));
    await tester.pumpAndSettle();
    expect(find.text('1/0'), findsOneWidget);

    await tester.ensureVisible(
      find.widgetWithText(TextButton, 'Reset innings'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Reset innings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('1/0'), findsOneWidget);

    await tester.ensureVisible(
      find.widgetWithText(TextButton, 'Reset innings'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Reset innings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset innings'));
    await tester.pumpAndSettle();
    expect(find.text('0/0'), findsOneWidget);
  });
}
