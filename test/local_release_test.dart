import 'signed_in_api.dart';

import 'package:cricrise/main.dart';
import 'package:cricrise/models/coordinates.dart';
import 'package:cricrise/services/progress_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Ground coordinates reject invalid values and yield distance in km', () {
    expect(parseCoordinates('91,0'), isNull);
    expect(parseCoordinates('NaN,2'), isNull);
    expect(parseCoordinates('0,181'), isNull);
    final first = parseCoordinates('0, 0')!;
    final second = parseCoordinates('0, 1')!;
    expect(distanceKm(first, first), 0);
    expect(distanceKm(first, second), closeTo(111.2, 0.1));
  });

  testWidgets('A scorer draft survives reopening and can be archived', (
    tester,
  ) async {
    _wide(tester);
    final storage = _MemoryStorage();
    await _open(tester, storage);

    await _tap(tester, find.widgetWithText(ListTile, 'Scores'));
    await _tap(tester, find.text('Practice scorer'));
    await _tap(tester, find.widgetWithText(ChoiceChip, '1'));
    await _tap(tester, find.widgetWithText(OutlinedButton, 'Wide'));
    expect(find.text('1/0'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, storage);
    await _tap(tester, find.widgetWithText(ListTile, 'Scores'));
    await _tap(tester, find.text('Practice scorer'));
    expect(find.text('1/0'), findsOneWidget);
    expect(find.text('Extras: 1'), findsOneWidget);
    for (var ball = 0; ball < 6; ball++) {
      await _tap(tester, find.widgetWithText(OutlinedButton, '0'));
    }
    await _tap(tester, find.text('Start chase'));
    await _tap(tester, find.widgetWithText(OutlinedButton, '2'));
    await _tap(tester, find.text('Save to history'));
    expect(find.text('Practice history'), findsOneWidget);
    await _tap(tester, find.text('Batting-first side vs Chasing side'));
    expect(find.textContaining('Chasing side 2/0'), findsOneWidget);
    await _tap(tester, find.text('Close'));

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, storage);
    await _tap(tester, find.widgetWithText(ListTile, 'Scores'));
    await _tap(tester, find.text('Practice history'));
    expect(find.text('Batting-first side vs Chasing side'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Practice scorer'));
    expect(find.text('0/0'), findsOneWidget);
  });

  testWidgets('Personal records can be saved, restored, edited, and deleted', (
    tester,
  ) async {
    _wide(tester);
    final storage = _MemoryStorage();
    await _open(tester, storage);
    await _tap(tester, find.widgetWithText(ListTile, 'Player profile'));
    await _tap(tester, find.text('Edit profile'));
    for (final profile in {
      'Name': 'Jamie Shah',
      'Role': 'Batter',
      'Team': 'City XI',
      'Batting style': 'Right-hand bat',
      'Bowling style': 'Right-arm spin',
      'City (optional)': 'Pune',
      'Short bio (optional)': 'Weekend club cricket',
    }.entries) {
      await tester.enterText(
        find.widgetWithText(TextField, profile.key),
        profile.value,
      );
    }
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Jamie Shah'), findsOneWidget);
    expect(find.text('Weekend club cricket'), findsOneWidget);

    await _tap(tester, find.text('View recent performances'));
    await _tap(tester, find.text('Add performance'));
    for (final entry in {
      'Opponent': 'City XI',
      'Runs scored': '24',
      'Balls faced': '20',
      'Wickets': '1',
      'Runs conceded': '16',
    }.entries) {
      await tester.enterText(
        find.widgetWithText(TextField, entry.key),
        entry.value,
      );
    }
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      find.text('1 match · 24 runs · 1 wicket · Strike rate 120.0'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, storage);
    await _tap(tester, find.widgetWithText(ListTile, 'Player profile'));
    expect(find.text('Jamie Shah'), findsOneWidget);
    expect(find.text('Weekend club cricket'), findsOneWidget);
    await _tap(tester, find.text('View recent performances'));
    expect(find.text('City XI'), findsOneWidget);

    await _tap(tester, find.byType(PopupMenuButton<bool>));
    await _tap(tester, find.text('Edit'));
    await tester.enterText(find.widgetWithText(TextField, 'Runs scored'), '30');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      find.text('1 match · 30 runs · 1 wicket · Strike rate 150.0'),
      findsOneWidget,
    );
    await _tap(tester, find.byType(PopupMenuButton<bool>));
    await _tap(tester, find.text('Delete'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('City XI'), findsNothing);
  });

  testWidgets('Tournament and ground forms save local entries', (tester) async {
    _wide(tester);
    final storage = _MemoryStorage();
    await _open(tester, storage);
    await _tap(tester, find.widgetWithText(ListTile, 'Tournaments'));
    await _tap(tester, find.text('Add tournament'));
    for (final entry in {
      'Tournament name': 'Community Cup',
      'Format': 'T10',
      'Teams': 'City XI, Riverside',
      'Schedule or venue': 'Sunday at Park Oval',
    }.entries) {
      await tester.enterText(
        find.widgetWithText(TextField, entry.key),
        entry.value,
      );
    }
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Community Cup'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _tap(tester, find.widgetWithText(ListTile, 'Grounds'));
    await _tap(tester, find.text('Add ground'));
    for (final entry in {
      'Ground name': 'Park Oval',
      'Address or area': 'City park',
      'Pitch type': 'Turf',
      'Facilities': 'Nets',
    }.entries) {
      await tester.enterText(
        find.widgetWithText(TextField, entry.key),
        entry.value,
      );
    }
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Park Oval'), findsOneWidget);
  });
}

void _wide(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _open(WidgetTester tester, ProgressStorage storage) async {
  await tester.pumpWidget(
    CricRiseApp(storage: storage, communityApi: const SignedInTestApi()),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _MemoryStorage implements ProgressStorage {
  Set<String> _data = {};

  @override
  Future<Set<String>> read() async => {..._data};

  @override
  Future<void> write(Set<String> selections) async => _data = {...selections};
}
