import 'package:cricrise/main.dart';
import 'package:cricrise/services/community_api.dart';
import 'package:cricrise/services/progress_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Appearance supports every theme and remembers a selection', (
    tester,
  ) async {
    final storage = _MemoryStorage();
    _size(tester, const Size(360, 740));
    await _open(tester, storage);

    ThemeMode? mode() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;
    Future<void> choose(String label) async {
      await tester.tap(find.byTooltip('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<ThemeMode>, label),
      );
      await tester.pumpAndSettle();
    }

    expect(mode(), ThemeMode.system);
    await choose('Dark');
    expect(mode(), ThemeMode.dark);
    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, storage);
    expect(mode(), ThemeMode.dark);
    await choose('Light');
    expect(mode(), ThemeMode.light);
    await choose('System default');
    expect(mode(), ThemeMode.system);
  });

  testWidgets(
    'Notifications show bookmarked match updates and mark them read',
    (tester) async {
      final storage = _MemoryStorage();
      await storage.write({'match:community:1'});
      _size(tester, const Size(360, 740));
      await _open(tester, storage);
      expect(find.text('City XI vs Park XI'), findsOneWidget);
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Bookmarked match is live'), findsOneWidget);
      await tester.tap(find.byTooltip('Mark as read'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mark as read'), findsNothing);
      expect(await storage.read(), contains('notification:match:1:live'));
    },
  );

  testWidgets('Practice Coach switches between batting and bowling drills', (
    tester,
  ) async {
    _size(tester, const Size(1200, 900));
    await _open(tester);
    final coach = find.widgetWithText(ListTile, 'Practice Coach');
    await tester.ensureVisible(coach);
    await tester.tap(coach);
    await tester.pumpAndSettle();
    expect(find.text('Batting drill'), findsOneWidget);
    expect(find.text('AI Coach'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bowling'));
    await tester.pumpAndSettle();
    expect(find.text('Bowling drill'), findsOneWidget);
  });

  testWidgets('Phone can ask the preview computer AI Coach while signed in', (
    tester,
  ) async {
    _size(tester, const Size(360, 740));
    await tester.pumpWidget(
      CricRiseApp(
        storage: _MemoryStorage(),
        communityApi: const _OnlineCoachApi(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Explore'));
    await tester.pumpAndSettle();
    final coach = find.widgetWithText(ListTile, 'Practice Coach');
    await tester.ensureVisible(coach);
    await tester.tap(coach);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('The preview computer answers your question.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'A footwork drill?');
    final ask = find.text('Ask AI Coach');
    await tester.ensureVisible(ask);
    await tester.tap(ask);
    await tester.pumpAndSettle();
    expect(find.text('Play six balanced shadow drives.'), findsOneWidget);
  });

  testWidgets('A player can report a public scoreboard', (tester) async {
    _size(tester, const Size(360, 740));
    await tester.pumpWidget(
      CricRiseApp(
        storage: _MemoryStorage(),
        communityApi: const _ReportingApi(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Matches'));
    await tester.pumpAndSettle();
    final report = find.text('Report listing');
    await tester.ensureVisible(report);
    await tester.tap(report);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Details (optional)'),
      'Incorrect venue',
    );
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(find.text('Report sent for review.'), findsOneWidget);
  });

  testWidgets(
    'Score editor keeps rejected entries and refreshes after a save',
    (tester) async {
      _size(tester, const Size(360, 740));
      final api = _ScorerUpdateApi();
      await tester.pumpWidget(
        CricRiseApp(storage: _MemoryStorage(), communityApi: api),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Matches'));
      await tester.pumpAndSettle();
      final update = find.widgetWithText(TextButton, 'Update scoreboard');
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pumpAndSettle();

      final score = find.widgetWithText(TextField, 'City XI score');
      await tester.enterText(score, '24-1');
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Enter a score such as 145/4.'), findsOneWidget);
      expect(tester.widget<TextField>(score).controller?.text, '24-1');

      await tester.enterText(score, '24/1 (3.0 ov)');
      final status = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(status);
      await tester.tap(status);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Live').last);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('24/1 (3.0 ov)'), findsOneWidget);
      expect(find.textContaining('LIVE • Posted by'), findsOneWidget);
    },
  );

  testWidgets('Only moderators see Manage users in Account', (tester) async {
    _size(tester, const Size(1200, 900));
    for (final (api, moderator) in [
      (const _ReportingApi(), false),
      (const _ModeratorDirectoryApi(), true),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        CricRiseApp(storage: _MemoryStorage(), communityApi: api),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      final manage = find.text('Manage users');
      expect(manage, moderator ? findsOneWidget : findsNothing);
      if (moderator) {
        await tester.tap(manage);
        await tester.pumpAndSettle();
        expect(find.text('Directory player'), findsOneWidget);
        expect(find.text('player@example.test'), findsNothing);
        await tester.tap(find.text('View contact'));
        await tester.pumpAndSettle();
        expect(find.textContaining('player@example.test'), findsOneWidget);
      }
    }
  });

  testWidgets('A moderator can open the report queue from an in-app alert', (
    tester,
  ) async {
    final storage = _MemoryStorage();
    _size(tester, const Size(360, 740));
    await tester.pumpWidget(
      CricRiseApp(
        storage: storage,
        communityApi: const _ModeratorDirectoryApi(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    final alert = find.text('Listing needs moderator review');
    expect(alert, findsOneWidget);
    await tester.tap(alert);
    await tester.pumpAndSettle();
    expect(find.text('Review reports'), findsOneWidget);
    expect(await storage.read(), contains('notification:moderation:1:3'));
  });

  testWidgets('Home footer opens real web app installation instructions', (
    tester,
  ) async {
    _size(tester, const Size(360, 740));
    await _open(tester);
    final install = find.text('Install the web app');
    await tester.ensureVisible(install);
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(find.text('Install Overfield Cricket'), findsOneWidget);
    expect(find.textContaining('Add to Home Screen'), findsOneWidget);
  });

  testWidgets('Phone shows a clean home and finds city scoreboards', (
    tester,
  ) async {
    _size(tester, const Size(360, 740));
    await _open(tester);

    expect(find.widgetWithText(AppBar, 'Overfield Cricket'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    final explore = find.widgetWithText(NavigationDestination, 'Explore');
    final profile = find.widgetWithText(NavigationDestination, 'Profile');
    expect(explore, findsOneWidget);
    expect(profile, findsOneWidget);
    await tester.tap(explore);
    await tester.pumpAndSettle();
    expect(find.text('Explore cricket'), findsOneWidget);
    for (final label in [
      'Score',
      'Profile',
      'Analyse',
      'Watch',
      'Recognize',
      'Organize',
    ]) {
      expect(find.widgetWithText(ListTile, label), findsOneWidget);
    }
    await tester.tap(profile);
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
    await tester.pumpAndSettle();

    expect(find.text('Find your next match'), findsOneWidget);
    expect(find.text('Demo data'), findsNothing);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Matches'));
    await tester.pumpAndSettle();
    expect(find.text('City scoreboards'), findsOneWidget);
    expect(find.textContaining('145/4'), findsOneWidget);

    final search = find.byType(TextField);
    await tester.enterText(search, 'Lucknow');
    await tester.pumpAndSettle();
    expect(find.text('No public matches found.'), findsOneWidget);
    await tester.enterText(search, 'pUne');
    await tester.pumpAndSettle();
    final bookmark = find.text('Bookmark match');
    await tester.ensureVisible(bookmark);
    await tester.tap(bookmark);
    await tester.pumpAndSettle();
    expect(find.text('Remove bookmark'), findsOneWidget);
    final savedFilter = find.widgetWithText(ChoiceChip, 'Saved');
    await tester.ensureVisible(savedFilter);
    await tester.tap(savedFilter);
    await tester.pumpAndSettle();
    expect(find.textContaining('145/4'), findsOneWidget);
  });

  testWidgets(
    'Wide layout offers public tournaments and local practice tools',
    (tester) async {
      _size(tester, const Size(1200, 900));
      await _open(tester);
      expect(find.byType(NavigationRail), findsOneWidget);
      await tester.tap(find.text('Find tournaments'));
      await tester.pumpAndSettle();
      expect(find.text('Community Cup'), findsOneWidget);
      expect(find.text('Apply with a team'), findsOneWidget);
      expect(find.text('Private tournament records'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ListTile, 'Scores'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Practice scorer'));
      await tester.pumpAndSettle();
      expect(find.text('Record a delivery'), findsOneWidget);
    },
  );

  testWidgets('Training progress still persists when the app is recreated', (
    tester,
  ) async {
    _size(tester, const Size(1200, 900));
    final storage = _MemoryStorage();
    await _open(tester, storage);
    await tester.ensureVisible(find.widgetWithText(ListTile, 'Training'));
    await tester.tap(find.widgetWithText(ListTile, 'Training'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Straight drives'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 drills completed'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, storage);
    await tester.ensureVisible(find.widgetWithText(ListTile, 'Training'));
    await tester.tap(find.widgetWithText(ListTile, 'Training'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 drills completed'), findsOneWidget);
    await tester.tap(find.text('Reset session'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 3 drills completed'), findsOneWidget);
  });
}

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _open(WidgetTester tester, [ProgressStorage? storage]) async {
  await tester.pumpWidget(
    CricRiseApp(
      storage: storage ?? _MemoryStorage(),
      communityApi: const _FakeApi(),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeApi extends CommunityApi {
  const _FakeApi();

  @override
  Future<CommunityRecord> get(String path) async => {
    'user': {'id': 2, 'name': 'Cricket tester'},
    'tournaments': [
      {
        'id': 2,
        'owner': 1,
        'name': 'Community Cup',
        'city': 'Pune',
        'venue': 'Park Oval',
        'date': '2027-03-11',
        'format': 'T20',
        'details': 'Bring your team list.',
        'source': '',
        'organizer': 'Test Organizer',
        'status': 'open',
        'application_status': null,
      },
    ],
    'matches': [
      {
        'id': 1,
        'owner': 1,
        'city': 'Pune',
        'venue': 'Park Oval',
        'date': '2027-03-11',
        'home': 'City XI',
        'away': 'Park XI',
        'home_score': '145/4',
        'away_score': '',
        'status': 'live',
        'note': '',
        'scorer': 'Test Scorer',
        'updated_at': '2027-03-11T10:00:00.000Z',
      },
    ],
  };
}

class _OnlineCoachApi extends _FakeApi {
  const _OnlineCoachApi();

  @override
  Future<CommunityRecord> get(String path) async {
    if (path == '/api/coach') {
      return {'available': true, 'signedIn': true, 'runsOnHost': true};
    }
    if (path == '/api/account') {
      return {
        'user': {'id': 2, 'name': 'Batting tester'},
      };
    }
    return super.get(path);
  }

  @override
  Future<CommunityRecord> postResult(
    String path,
    Map<String, Object?> data,
  ) async {
    expect(path, '/api/coach');
    expect(data, {'focus': 'batting', 'question': 'A footwork drill?'});
    return {'answer': 'Play six balanced shadow drives.'};
  }
}

class _ScorerUpdateApi extends _FakeApi {
  String _score = '';
  String _status = 'scheduled';

  @override
  Future<CommunityRecord> get(String path) async {
    final data = await super.get(path);
    final match = (data['matches'] as List<CommunityRecord>).single;
    return {
      ...data,
      'user': {'id': 1, 'name': 'Test scorer'},
      'matches': [
        {...match, 'home_score': _score, 'status': _status},
      ],
    };
  }

  @override
  Future<void> post(String path, [Map<String, Object?> data = const {}]) async {
    expect(path, '/api/matches/1/score');
    if (data['homeScore'] == '24-1') {
      throw StateError('Enter a score such as 145/4.');
    }
    _score = data['homeScore'] as String;
    _status = data['status'] as String;
  }
}

class _ReportingApi extends _FakeApi {
  const _ReportingApi();

  @override
  Future<CommunityRecord> get(String path) async => {
    ...await super.get(path),
    'user': {'id': 2, 'name': 'Report tester'},
  };

  @override
  Future<void> post(String path, [Map<String, Object?> data = const {}]) async {
    expect(path, '/api/reports');
    expect(data, {
      'kind': 'match',
      'targetId': 1,
      'reason': 'misleading',
      'detail': 'Incorrect venue',
    });
  }
}

class _ModeratorDirectoryApi extends _ReportingApi {
  const _ModeratorDirectoryApi();

  @override
  Future<CommunityRecord> get(String path) async {
    if (path == '/api/moderation/alerts') {
      return {
        'alerts': [
          {
            'id': 3,
            'title': 'City Cup',
            'created_at': '2027-03-11T10:00:00.000Z',
          },
        ],
      };
    }

    if (path.startsWith('/api/admin/users?')) {
      return {
        'users': [
          {'id': 2, 'name': 'Directory player', 'moderator': false},
        ],
        'next': null,
      };
    }
    if (path == '/api/admin/users/2/contact') {
      return {'contact': 'player@example.test', 'contactType': 'email'};
    }
    return {
      ...await super.get(path),
      'user': {'id': 1, 'name': 'Moderator', 'moderator': true},
    };
  }
}

class _MemoryStorage implements ProgressStorage {
  Set<String> _data = {};

  @override
  Future<Set<String>> read() async => {..._data};

  @override
  Future<void> write(Set<String> selections) async => _data = {...selections};
}
