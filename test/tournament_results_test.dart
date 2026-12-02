import 'signed_in_api.dart';

import 'dart:convert';

import 'package:cricrise/main.dart';
import 'package:cricrise/models/tournament_results.dart';
import 'package:cricrise/services/backup_codec.dart';
import 'package:cricrise/services/progress_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Standings order and points reflect wins, ties, and no results', () {
    final standings = tournamentStandings(
      ['City XI', 'Riverside', 'Falcons'],
      [
        TournamentResult('City XI', 'Riverside', TournamentOutcome.firstWins),
        TournamentResult('Falcons', 'Riverside', TournamentOutcome.tie),
        TournamentResult('City XI', 'Falcons', TournamentOutcome.noResult),
      ],
    );
    expect(standings.map((team) => team.name), [
      'City XI',
      'Falcons',
      'Riverside',
    ]);
    expect(standings.map((team) => team.points), [3, 2, 1]);
    expect(standings.map((team) => team.played), [2, 2, 2]);
  });

  testWidgets(
    'Record a tournament result and preserve it across app restarts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final storage = _Storage();

      Future<void> openTournament() async {
        await tester.pumpWidget(
          CricRiseApp(storage: storage, communityApi: const SignedInTestApi()),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Tournaments'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Community Cup'));
        await tester.pumpAndSettle();
      }

      await openTournament();
      expect(find.text('Standings'), findsOneWidget);
      await tester.tap(find.text('Record result'));
      await tester.pumpAndSettle();
      final teams = find.byType(DropdownButtonFormField<String>);
      await tester.tap(teams.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('City XI').hitTestable().last);
      await tester.pumpAndSettle();
      await tester.tap(teams.last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riverside').hitTestable().last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save result'));
      await tester.pumpAndSettle();
      expect(find.text('City XI won'), findsOneWidget);
      expect(find.text('2 pts'), findsOneWidget);

      expect(decodeBackup(encodeBackup(storage.data)), storage.data);
      await tester.pumpWidget(const SizedBox.shrink());
      await openTournament();
      expect(find.text('City XI won'), findsOneWidget);
      expect(find.text('2 pts'), findsOneWidget);
    },
  );
}

class _Storage implements ProgressStorage {
  Set<String> data = {
    'document:tournaments:${jsonEncode([
      {'name': 'Community Cup', 'format': 'T10', 'teams': 'City XI, Riverside', 'schedule': 'Sunday'},
    ])}',
  };

  @override
  Future<Set<String>> read() async => {...data};

  @override
  Future<void> write(Set<String> selections) async => data = {...selections};
}
