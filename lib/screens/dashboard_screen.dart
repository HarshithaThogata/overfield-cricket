import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../models/practice_innings.dart';
import '../models/tournament_results.dart';
import '../services/community_api.dart';
import '../services/community_session.dart';
import '../services/progress_storage.dart';
import '../services/moderator_alerts.dart';
import '../widgets/community_panel.dart';
import '../widgets/demo_feature_panels.dart';
import '../widgets/feature_card.dart';
import '../widgets/home_footer.dart';
import '../widgets/performance_analysis.dart';
import '../widgets/live_match_preview.dart';
import '../widgets/player_development.dart';
import '../widgets/dashboard_hero.dart';
import '../widgets/save_progress.dart';
import '../widgets/local_records.dart';
import '../widgets/nearby_grounds.dart';
import '../widgets/personal_panels.dart';
import '../widgets/provider_scoreboard_stub.dart'
    if (dart.library.js_interop) '../widgets/provider_scoreboard_web.dart';
import 'backup_screen.dart';
import 'community_account_screen.dart';
import 'match_media_screen.dart';
import 'notifications_screen.dart';
import 'practice_history_screen.dart';
import 'practice_scorer_screen.dart';
import 'tournament_screen.dart';

enum _Destination {
  home('Home', Icons.home_outlined),
  scores('Scores', Icons.scoreboard_outlined),
  score('Score', Icons.sports_cricket),
  watch('Watch', Icons.play_circle_outline),
  recognize('Recognize', Icons.emoji_events_outlined),
  organize('Organize', Icons.calendar_month_outlined),
  explore('Explore', Icons.explore_outlined),
  stats('My stats', Icons.bar_chart),
  tournaments('Tournaments', Icons.emoji_events_outlined),
  grounds('Grounds', Icons.location_on_outlined),
  training('Training', Icons.fitness_center),
  coach('Practice Coach', Icons.psychology_outlined),
  achievements('Achievements', Icons.military_tech_outlined),
  profile('Player profile', Icons.person_outline);

  const _Destination(this.label, this.icon);

  final String label;
  final IconData icon;

  String? get toolDescription => switch (this) {
    scores => 'Follow city matches',
    score => 'Score a match or post a scoreboard',
    watch => 'Find live streams and replays',
    recognize => 'View match awards and player badges',
    organize => 'Manage tournaments and applications',
    stats => 'Review your match log',
    tournaments => 'Find events and enter a team',
    grounds => 'Find places to play',
    training => 'Work through cricket drills',
    coach => 'Plan your next practice',
    achievements => 'See earned player badges',
    profile => 'Edit your playing details',
    _ => null,
  };

  String get tabLabel => switch (this) {
    scores => 'Matches',
    stats => 'Stats',
    profile => 'Profile',
    _ => label,
  };
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.storage,
    this.communityApi = const CommunityApi(),
    required this.session,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final ProgressStorage storage;
  final CommunityApi communityApi;
  final CommunitySession session;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _tabs = [
    _Destination.home,
    _Destination.scores,
    _Destination.explore,
    _Destination.stats,
    _Destination.profile,
  ];
  _Destination _selected = _Destination.home;
  late final ProgressController _progress;
  late final CommunitySession _session;
  final _homeScroll = ScrollController();
  bool _loadFailed = false;
  late Future<CommunityRecord?> _communityPreview;
  Timer? _previewTimer;
  int? _moderatorId;
  List<CommunityRecord> _moderationAlerts = const [];

  @override
  void initState() {
    super.initState();
    _progress = ProgressController(widget.storage)
      ..addListener(_refreshProgress);
    _loadProgress();
    _session = widget.session;
    _session.addListener(_moderatorSessionChanged);
    _moderatorId = _session.user?['moderator'] == true
        ? _session.user!['id'] as int
        : null;
    _refreshModeratorAlerts();
    _communityPreview = _loadPreview();
    if (kIsWeb) {
      _previewTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!_session.loading) _session.refresh();
        _refreshModeratorAlerts();
        if (_selected == _Destination.home) {
          setState(() => _communityPreview = _loadPreview());
        }
      });
    }
  }

  void _moderatorSessionChanged() {
    final account = _session.user;
    final next = account?['moderator'] == true ? account!['id'] as int : null;
    if (next == _moderatorId) return;
    setState(() {
      _moderatorId = next;
      _moderationAlerts = const [];
    });
    _refreshModeratorAlerts();
  }

  Future<void> _refreshModeratorAlerts() async {
    final id = _moderatorId;
    if (id == null) return;
    final alerts = await loadModeratorAlerts(_session.api);
    if (mounted && id == _moderatorId) {
      setState(() => _moderationAlerts = alerts);
    }
  }

  Future<CommunityRecord?> _loadPreview() async {
    try {
      return await widget.communityApi.get('/api/community');
    } catch (_) {
      return null;
    }
  }

  void _refreshProgress() {
    if (_progress.loaded) {
      final mode = switch (_progress.document('appearance')) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      widget.onThemeModeChanged(mode);
    }
    setState(() {});
  }

  Future<void> _loadProgress() async {
    try {
      await _progress.load();
      if (mounted && _loadFailed) setState(() => _loadFailed = false);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _homeScroll.dispose();
    _progress.dispose();
    _session.removeListener(_moderatorSessionChanged);
    super.dispose();
  }

  void _select(_Destination destination) => setState(() {
    if (destination == _Destination.home && _selected != destination) {
      _communityPreview = _loadPreview();
    }
    _selected = destination;
  });

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _openAccount() {
    _open(
      CommunityAccountScreen(
        session: _session,
        onBrowse: () {
          Navigator.of(context).pop();
          _openFeature(_Destination.tournaments);
        },
      ),
    );
  }

  void _openScorer() {
    final stored = _progress.document(practiceDraftKey) as Map?;
    _open(
      PracticeScorerScreen(
        match: stored == null
            ? PracticeMatch()
            : PracticeMatch.fromJson(Map<String, dynamic>.from(stored)),
        progress: _progress,
      ),
    );
  }

  void _openFeature(_Destination destination) {
    if (_tabs.contains(destination)) {
      _select(destination);
      return;
    }
    if (destination == _Destination.watch ||
        destination == _Destination.recognize) {
      final watch = destination == _Destination.watch;
      _open(
        MatchMediaScreen(
          api: _session.api,
          view: watch ? MatchMediaView.watch : MatchMediaView.recognition,
          personalBadges: watch
              ? null
              : PlayerAchievements(stats: PlayerSnapshot(_progress)),
          onScores: watch
              ? () {
                  Navigator.of(context).pop();
                  _select(_Destination.scores);
                }
              : null,
        ),
      );
      return;
    }
    _open(
      Scaffold(
        appBar: AppBar(title: Text(destination.label)),
        body: _PageContent(
          children: switch (destination) {
            _Destination.score => [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: _progress.ready ? _openScorer : null,
                  icon: const Icon(Icons.sports_cricket),
                  label: const Text('Open ball-by-ball practice scorer'),
                ),
              ),
              CommunityPanel(
                view: CommunityView.scores,
                session: _session,
                progress: _progress,
              ),
            ],
            _Destination.organize => [
              CommunityPanel(
                view: CommunityView.tournaments,
                session: _session,
                progress: _progress,
                ownOnly: true,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  onPressed: () => _openFeature(_Destination.grounds),
                  icon: const Icon(Icons.location_on_outlined),
                  label: const Text('Manage saved grounds'),
                ),
              ),
            ],
            _Destination.tournaments => [
              CommunityPanel(
                view: CommunityView.tournaments,
                session: _session,
                progress: _progress,
              ),
              const _SectionTitle('Private tournament records'),
              LocalRecords(
                progress: _progress,
                document: 'tournaments',
                recordName: 'tournament',
                fields: tournamentFields,
                validate: (record) {
                  final teams = tournamentTeams(record['teams']!);
                  final unique = teams
                      .map((name) => name.toLowerCase())
                      .toSet();
                  if (unique.length < 2 || unique.length != teams.length) {
                    return 'Enter at least two different team names, separated by commas.';
                  }
                  final results = tournamentResults(record['results']);
                  if (results.any(
                    (result) => !validTournamentResult(teams, result),
                  )) {
                    return 'Keep teams with recorded results or delete those results first.';
                  }
                  return null;
                },
                onOpen: (index) =>
                    _open(TournamentScreen(progress: _progress, index: index)),
              ),
            ],
            _Destination.grounds => [
              const _SectionTitle('My grounds'),
              NearbyGrounds(progress: _progress),
              LocalRecords(
                progress: _progress,
                document: 'grounds',
                recordName: 'ground',
                fields: groundFields,
                optional: const {'coordinates', 'booking_url'},
                validate: (entry) {
                  final coords = entry['coordinates']!;
                  if (coords.isNotEmpty && parseCoordinates(coords) == null) {
                    return 'Enter latitude and longitude separated by a comma.';
                  }
                  final booking = entry['booking_url']!;
                  return booking.isEmpty || parseBookingLink(booking) != null
                      ? null
                      : 'Enter an HTTPS venue booking link.';
                },
              ),
            ],
            _Destination.training => [
              if (_loadFailed)
                const Text('Saved progress is unavailable. Retry from Home.'),
              TrainingPanel(progress: _progress),
            ],
            _Destination.coach => [
              PracticeCoach(
                stats: PlayerSnapshot(_progress),
                session: _session,
                onTraining: () => _openFeature(_Destination.training),
              ),
            ],
            _Destination.achievements => [
              PlayerAchievements(stats: PlayerSnapshot(_progress)),
            ],
            _ => const [],
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        final moderatorId = _moderatorId;
        final unreadModeration = moderatorId == null
            ? 0
            : _moderationAlerts
                  .where(
                    (alert) => !_progress.contains(
                      moderatorAlertKey(moderatorId, alert),
                    ),
                  )
                  .length;
        final body = _PageContent(
          key: ValueKey(_selected),
          controller: _selected == _Destination.home ? _homeScroll : null,
          children: switch (_selected) {
            _Destination.home => [
              DashboardHero(
                scroll: _homeScroll,
                onTournaments: () => _openFeature(_Destination.tournaments),
                onScores: () => _select(_Destination.scores),
              ),
              if (_loadFailed)
                TextButton(
                  onPressed: _loadProgress,
                  child: const Text('Retry loading saved progress'),
                ),
              if (wide && _progress.loaded)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final score = LiveMatchPreview(
                      data: _communityPreview,
                      onScores: () => _select(_Destination.scores),
                    );
                    final stats = PerformanceOverview(
                      stats: PlayerSnapshot(_progress),
                      onOpen: () => _select(_Destination.stats),
                    );
                    if (constraints.maxWidth < 770) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [score, const SizedBox(height: 12), stats],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: score),
                        const SizedBox(width: 14),
                        Expanded(flex: 4, child: stats),
                      ],
                    );
                  },
                )
              else
                LiveMatchPreview(
                  data: _communityPreview,
                  onScores: () => _select(_Destination.scores),
                ),
              const _SectionTitle('Cricket tools'),
              _FeatureGrid(onSelect: _openFeature),
              if (!wide && _progress.loaded)
                PerformanceOverview(
                  stats: PlayerSnapshot(_progress),
                  onOpen: () => _select(_Destination.stats),
                ),
              HomeFooter(
                onExplore: () => _select(_Destination.explore),
                onMatches: () => _select(_Destination.scores),
                onGrounds: () => _openFeature(_Destination.grounds),
              ),
            ],
            _Destination.scores => [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.sports_cricket),
                    label: const Text('Practice scorer'),
                    onPressed: _progress.ready ? _openScorer : null,
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.public),
                    label: const Text('International scores'),
                    onPressed: () => _open(
                      Scaffold(
                        appBar: AppBar(
                          title: const Text('International scores'),
                        ),
                        body: const _PageContent(
                          children: [
                            Text(
                              'Fixtures, scores and results provided by IPL.com.',
                            ),
                            ProviderScoreboard(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.history),
                    label: const Text('Practice history'),
                    onPressed: _progress.loaded
                        ? () =>
                              _open(PracticeHistoryScreen(progress: _progress))
                        : null,
                  ),
                ],
              ),
              CommunityPanel(
                view: CommunityView.scores,
                session: _session,
                progress: _progress,
              ),
            ],
            _Destination.explore => [
              const _SectionTitle('Explore cricket'),
              _FeatureGrid(
                onSelect: _openFeature,
                features: const [
                  _Destination.score,
                  _Destination.profile,
                  _Destination.stats,
                  _Destination.watch,
                  _Destination.recognize,
                  _Destination.organize,
                ],
                titles: const {
                  _Destination.profile: 'Profile',
                  _Destination.stats: 'Analyse',
                },
              ),
              const _SectionTitle('Training and grounds'),
              _FeatureGrid(
                onSelect: _openFeature,
                features: const [
                  _Destination.grounds,
                  _Destination.training,
                  _Destination.coach,
                ],
              ),
            ],
            _Destination.profile => [
              const _SectionTitle('Player profile'),
              LocalProfile(progress: _progress),
              const Text(
                'Your photo and playing details are saved on this device.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: () => _select(_Destination.stats),
                    child: const Text('View recent performances'),
                  ),
                  OutlinedButton(
                    onPressed: () => _openFeature(_Destination.achievements),
                    child: const Text('View badges'),
                  ),
                ],
              ),
            ],
            _Destination.stats => [
              PerformanceAnalysis(progress: _progress),
              const _SectionTitle('My performance log'),
              PersonalStats(progress: _progress),
            ],
            _ => const [],
          },
        );
        return Scaffold(
          appBar: AppBar(
            leading: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(7, 10, 0, 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF5E7),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Image.asset(
                    'assets/overfield-mark.png',
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
            leadingWidth: wide ? 56 : 40,
            titleSpacing: wide ? 16 : 4,
            title: const Text(
              'Overfield Cricket',
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              ListenableBuilder(
                listenable: _session,
                builder: (context, child) => TextButton(
                  onPressed: _session.loading ? null : _openAccount,
                  child: const Text('Account'),
                ),
              ),
              IconButton(
                tooltip: 'Notifications',
                icon: Badge(
                  isLabelVisible: unreadModeration > 0,
                  label: Text('$unreadModeration'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                onPressed: () => _open(
                  NotificationsScreen(
                    api: widget.communityApi,
                    progress: _progress,
                  ),
                ),
              ),
              PopupMenuButton<ThemeMode>(
                tooltip: 'Appearance',
                icon: const Icon(Icons.contrast),
                enabled: _progress.ready,
                initialValue: widget.themeMode,
                onSelected: (mode) => saveProgress(
                  context,
                  () => _progress.saveDocuments({'appearance': mode.name}),
                ),
                itemBuilder: (_) => [
                  for (final (mode, label) in [
                    (ThemeMode.system, 'System default'),
                    (ThemeMode.light, 'Light'),
                    (ThemeMode.dark, 'Dark'),
                  ])
                    CheckedPopupMenuItem(
                      value: mode,
                      checked: widget.themeMode == mode,
                      child: Text(label),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Backup and restore',
                icon: const Icon(Icons.save_outlined),
                onPressed: _progress.loaded
                    ? () => _open(BackupScreen(progress: _progress))
                    : null,
              ),
            ],
          ),
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    NavigationRail(
                      labelType: NavigationRailLabelType.all,
                      selectedIndex: _tabs.indexOf(_selected),
                      onDestinationSelected: (index) => _select(_tabs[index]),
                      destinations: [
                        for (final tab in _tabs)
                          NavigationRailDestination(
                            icon: Icon(tab.icon),
                            label: Text(tab.tabLabel),
                          ),
                      ],
                    ),
                    Expanded(child: body),
                  ],
                )
              : body,
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _tabs.indexOf(_selected),
                  onDestinationSelected: (index) => _select(_tabs[index]),
                  destinations: [
                    for (final tab in _tabs)
                      NavigationDestination(
                        icon: Icon(tab.icon),
                        label: tab.tabLabel,
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _PageContent extends StatelessWidget {
  const _PageContent({super.key, this.controller, required this.children});

  final ScrollController? controller;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in children) ...[
                child,
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Text(title, style: Theme.of(context).textTheme.titleLarge);
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({
    required this.onSelect,
    this.titles = const {},
    this.features = const [
      _Destination.scores,
      _Destination.stats,
      _Destination.tournaments,
      _Destination.grounds,
      _Destination.training,
      _Destination.coach,
      _Destination.achievements,
      _Destination.profile,
    ],
  });

  final ValueChanged<_Destination> onSelect;
  final List<_Destination> features;
  final Map<_Destination, String> titles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = constraints.maxWidth;
        final columns = width >= 940
            ? 4
            : (width >= 720 ? 3 : (width >= 310 ? 2 : 1));
        final cardWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final feature in features)
              SizedBox(
                width: cardWidth,
                child: FeatureCard(
                  title: titles[feature] ?? feature.label,
                  description: feature.toolDescription,
                  icon: feature.icon,
                  compact: columns == 4 || (columns != 1 && width < 500),
                  onTap: () => onSelect(feature),
                ),
              ),
          ],
        );
      },
    );
  }
}
