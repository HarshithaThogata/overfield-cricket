import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../screens/score_history_page.dart';
import '../services/community_api.dart';
import '../services/locate_stub.dart'
    if (dart.library.js_interop) '../services/locate_web.dart';
import '../services/community_session.dart';
import '../services/progress_storage.dart';
import 'save_progress.dart';
import 'device_location_button.dart';
import 'listing_report.dart';
import 'community_account.dart';
import 'record_editor.dart';
import 'scoreboard_editor.dart';
import 'tournament_results.dart';

enum CommunityView { tournaments, scores }

class CommunityPanel extends StatefulWidget {
  const CommunityPanel({
    super.key,
    required this.view,
    required this.session,
    required this.progress,
    this.tournament,
    this.ownOnly = false,
  });

  final CommunityView view;
  final CommunitySession session;
  final ProgressController progress;
  final CommunityRecord? tournament;
  final bool ownOnly;

  @override
  State<CommunityPanel> createState() => _CommunityPanelState();
}

class _CommunityPanelState extends State<CommunityPanel> {
  final _search = TextEditingController();
  CommunityRecord? _data;
  String? _error;
  bool _busy = false;
  int _request = 0;
  Timer? _poll;
  String _filter = 'All';
  Coordinates? _nearbyPosition;
  bool get _isScores => widget.view == CommunityView.scores;
  bool get _showFixtures => _isScores && _filter == 'Upcoming';
  bool get _canPublish =>
      widget.tournament == null || widget.tournament!['owner'] == _user?['id'];
  Object? _viewerId;
  CommunityRecord? get _user => widget.session.user;
  CommunityApi get _api => widget.session.api;

  void _sessionChanged() {
    final id = _user?['id'];
    if (_viewerId == id) return;
    _viewerId = id;
    setState(() {});
    _refresh();
  }

  @override
  void initState() {
    super.initState();
    _viewerId = _user?['id'];
    widget.session.addListener(_sessionChanged);
    _refresh();
    if (kIsWeb) {
      _poll = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!_busy) _refresh();
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    widget.session.removeListener(_sessionChanged);
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final request = ++_request;
    try {
      final tournament = widget.tournament;
      final data = await _api.get(
        tournament == null
            ? '/api/community'
            : '/api/tournaments/${tournament['id']}/matches',
      );
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _error = null;
      });
      widget.session.reconcileViewer(data['user'] as CommunityRecord?);
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(
        () =>
            _error = 'Could not refresh. The community service may be offline.',
      );
    }
  }

  Future<bool> _signIn() => signInToCommunity(context, widget.session);

  Future<bool> _requireAccount() async => _user != null || await _signIn();

  Future<void> _write(
    String path, [
    Map<String, Object?> fields = const {},
  ]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (path == '/api/logout') {
        await widget.session.signOut();
      } else {
        await _api.post(path, fields);
        if (path == '/api/reports' && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Report sent for review.')),
          );
        }
      }
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is StateError
                ? error.message
                : 'Could not submit. Try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report(String kind, CommunityRecord listing) async {
    if (!await _requireAccount() || !mounted) return;
    final fields = await askListingReport(context);
    if (fields == null || !mounted) return;
    await _write('/api/reports', {
      ...fields,
      'kind': kind,
      'targetId': listing['id'],
    });
  }

  Future<void> _publish() async {
    if (!await _requireAccount() || !mounted) return;
    final tournament = widget.tournament;
    final acceptedTeams = _canPublish
        ? (_data?['accepted_teams'] as List<dynamic>? ?? const [])
              .cast<String>()
              .toSet()
              .toList()
        : const <String>[];
    final fields = await editFields(
      context,
      title: tournament != null
          ? 'Create tournament scoreboard'
          : (_isScores ? 'Create a city scoreboard' : 'Publish a tournament'),
      fields: _isScores ? matchFields : _tournamentFields,
      initial: {
        if (tournament != null)
          for (final key in ['city', 'venue', 'date'])
            key: tournament[key] as String,
      },
      optional: const {
        'source',
        'deadline',
        'capacity',
        'start_time',
        'coordinates',
        'stream_url',
      },
      suggestions: {'home': acceptedTeams, 'away': acceptedTeams},
      validate: _isScores ? validateMatchDetails : null,
    );
    if (fields == null || !mounted) return;
    await _write(_isScores ? '/api/matches' : '/api/tournaments', {
      ...fields,
      if (tournament != null) 'tournamentId': tournament['id'],
    });
  }

  Future<void> _editTournament(CommunityRecord event) async {
    final fields = await editFields(
      context,
      title: 'Update tournament',
      fields: _tournamentFields,
      initial: {
        for (final field in _tournamentFields)
          field.key: event[field.key]?.toString() ?? '',
      },
      optional: const {'source', 'deadline', 'capacity'},
    );
    if (fields == null || !mounted) return;
    await _write('/api/tournaments/${event['id']}/edit', fields);
  }

  Future<void> _withdraw(CommunityRecord event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw application?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _write('/api/tournaments/${event['id']}/withdraw');
    }
  }

  Future<void> _apply(CommunityRecord event) async {
    if (!await _requireAccount() || !mounted) return;
    final fields = await editFields(
      context,
      title: 'Apply for ${event['name']}',
      fields: const [
        (key: 'team', label: 'Team name', number: false),
        (
          key: 'contact',
          label: 'Contact email or phone (organizer only)',
          number: false,
        ),
      ],
    );
    if (fields == null || !mounted) return;
    await _write('/api/tournaments/${event['id']}/apply', fields);
  }

  Future<void> _editMatch(
    CommunityRecord match, {
    required bool details,
  }) async {
    if (!details) {
      final saved = await editScoreboard(
        context,
        match,
        onSave: (fields) =>
            _api.post('/api/matches/${match['id']}/score', fields),
      );
      if (saved == true && mounted) await _refresh();
      return;
    }
    final fields = await editMatchDetails(context, match);
    if (fields == null || !mounted) return;
    await _write('/api/matches/${match['id']}/details', fields);
  }

  Future<void> _applications(CommunityRecord event) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _ApplicationsScreen(event: event, api: _api),
      ),
    );
    if (mounted) await _refresh();
  }

  double? _distance(CommunityRecord match) {
    final position = _nearbyPosition;
    final venue = parseCoordinates(match['coordinates'] as String? ?? '');
    return position == null || venue == null
        ? null
        : distanceKm(position, venue);
  }

  bool _visible(CommunityRecord entry) {
    if (widget.ownOnly && (_user == null || entry['owner'] != _user?['id'])) {
      return false;
    }
    if (_filter == 'Saved') {
      if (!widget.progress.contains('match:community:${entry['id']}')) {
        return false;
      }
    } else if (_filter == 'Upcoming') {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final date = DateTime.tryParse(entry['date'] as String? ?? '');
      if (date == null || date.isBefore(startOfDay)) return false;
    } else if (!_isScores && _filter != 'All') {
      final open = (entry['application_state'] ?? entry['status']) == 'open';
      if (open != (_filter == 'Open')) return false;
    } else if (_filter != 'All' && entry['status'] != _filter.toLowerCase()) {
      return false;
    }
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    return [
      'city',
      'venue',
      'name',
      'home',
      'away',
      'format',
    ].any((key) => (entry[key] as String? ?? '').toLowerCase().contains(query));
  }

  String _updatedAt(BuildContext context, String input) {
    final local = DateTime.parse(input).toLocal();
    final labels = MaterialLocalizations.of(context);
    return '${labels.formatShortDate(local)} • ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  void _openTournamentMatches(CommunityRecord event) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(event['name'] as String)),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: CommunityPanel(
                    view: CommunityView.scores,
                    session: widget.session,
                    progress: widget.progress,
                    tournament: event,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tournament(CommunityRecord event) {
    final owner = _user?['id'] == event['owner'];
    final open = event['status'] == 'open';
    final state = event['application_state'] ?? event['status'];
    final applicationLabel = switch (state) {
      'open' => 'Applications open',
      'full' => 'Team limit reached',
      'deadline' => 'Application deadline passed',
      _ => 'Applications closed',
    };
    final matchesViewer =
        _user != null &&
        (_data?['user'] as CommunityRecord?)?['id'] == _user?['id'];
    final application = matchesViewer
        ? event['application_status'] as String?
        : null;
    final source = event['source'] as String;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              event['name'] as String,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${event['city']} • ${event['venue']} • ${event['date']} • ${event['format']}',
            ),
            const SizedBox(height: 6),
            Text(event['details'] as String),
            const SizedBox(height: 6),
            Text('Posted by ${event['organizer']} • $applicationLabel'),
            if (event['deadline'] case final String deadline)
              Text('Apply by $deadline (UTC)'),
            if (event['capacity'] case final int capacity)
              Text(
                '${event['accepted_count']} of $capacity team places filled',
              ),
            if (application != null) Text('Your application: $application'),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _openTournamentMatches(event),
                  child: const Text('Tournament scoreboards'),
                ),
                if (!owner)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _report('tournament', event),
                    child: const Text('Report listing'),
                  ),
                if (source.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: source));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Source link copied.')),
                        );
                      }
                    },
                    child: const Text('Copy source link'),
                  ),
                if (application != null)
                  TextButton(
                    onPressed: _busy ? null : () => _withdraw(event),
                    child: const Text('Withdraw application'),
                  ),
                if (owner) ...[
                  TextButton(
                    onPressed: _busy ? null : () => _editTournament(event),
                    child: const Text('Update listing'),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy ? null : () => _applications(event),
                    child: const Text('Manage applications'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _write(
                            '/api/tournaments/${event['id']}/status',
                            {'status': open ? 'closed' : 'open'},
                          ),
                    child: Text(
                      open ? 'Close applications' : 'Reopen applications',
                    ),
                  ),
                ] else if (state == 'open' && application == null)
                  FilledButton.tonal(
                    onPressed: _busy ? null : () => _apply(event),
                    child: const Text('Apply with a team'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _match(CommunityRecord match) {
    String line(String team, String score) {
      final value = match[score] as String;
      return '${match[team]}  ${value.isEmpty ? '—' : value}';
    }

    final key = 'match:community:${match['id']}';
    final saved = widget.progress.contains(key);
    final status = match['status'] as String;
    final note = match['note'] as String;
    final outcome = scoreboardOutcomeLabel(match['outcome'], match);
    final startTime = matchStartTimeLabel(context, match);
    final distance = _distance(match);
    final venuePin = isAppleMobileBrowser
        ? parseCoordinates(match['coordinates'] as String? ?? '')
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (match['tournament_name'] case final String tournamentName
                when widget.tournament == null)
              Text(tournamentName),
            Text(
              [
                match['city'],
                match['venue'],
                if (!_showFixtures) match['date'],
                ?startTime,
                if (distance != null) '${distance.toStringAsFixed(1)} km away',
                if (_showFixtures && startTime == null) 'Time to be announced',
              ].join(' • '),
            ),
            const SizedBox(height: 8),
            Text(
              line('home', 'home_score'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              line('away', 'away_score'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text('${status.toUpperCase()} • Posted by ${match['scorer']}'),
            if (venuePin != null)
              TextButton.icon(
                onPressed: () => openLocationLink(
                  appleMapsLink(
                    "${match['venue']} ${match['city']}",
                    pin: venuePin,
                  ),
                ),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Venue in Apple Maps'),
              ),
            if (match['player_of_match'] case final String player
                when player.isNotEmpty)
              Text('Player of the match: $player'),
            if (outcome != null)
              Text(outcome, style: Theme.of(context).textTheme.titleMedium),
            if (note.isNotEmpty) Text(note),
            Text(
              'Updated ${_updatedAt(context, match['updated_at'] as String)}',
            ),
            TextButton.icon(
              onPressed: widget.progress.ready
                  ? () =>
                        saveProgress(context, () => widget.progress.toggle(key))
                  : null,
              icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
              label: Text(saved ? 'Remove bookmark' : 'Bookmark match'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ScoreHistoryPage(api: _api, match: match),
                ),
              ),
              child: const Text('View scorecard'),
            ),
            if (_user?['id'] != match['owner'])
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _busy ? null : () => _report('match', match),
                  child: const Text('Report listing'),
                ),
              ),
            if (_user?['id'] == match['owner'])
              Wrap(
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _editMatch(match, details: false),
                    child: const Text('Update scoreboard'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _editMatch(match, details: true),
                    child: const Text('Edit match details'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final entryKey = _showFixtures
        ? 'fixtures'
        : (_isScores ? 'matches' : 'tournaments');
    final entries = (data?[entryKey] as List<dynamic>? ?? [])
        .cast<CommunityRecord>()
        .where(_visible)
        .toList();
    if (_nearbyPosition != null) {
      entries.removeWhere((entry) => _distance(entry) == null);
      entries.sort((a, b) {
        if (_showFixtures) {
          final byDate = (a['date'] as String).compareTo(b['date'] as String);
          if (byDate != 0) return byDate;
        }
        final byDistance = _distance(a)!.compareTo(_distance(b)!);
        if (byDistance != 0) return byDistance;
        return (a['id'] as int).compareTo(b['id'] as int);
      });
    }
    final filters = _isScores
        ? ['All', 'Upcoming', 'Live', 'Scheduled', 'Final', 'Saved']
        : ['All', 'Upcoming', 'Open', 'Closed'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.tournament != null
              ? 'Tournament scoreboards'
              : widget.ownOnly
              ? 'My tournaments'
              : (_isScores ? 'City scoreboards' : 'Find a tournament'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(
          widget.ownOnly
              ? 'Publish a tournament, review applications, and manage its fixtures.'
              : _isScores
              ? 'Scores come from the people running each match.'
              : 'Discover tournaments posted by organizers and apply with your team.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_user case final user?) Text('Signed in as ${user['name']}'),
            OutlinedButton(
              onPressed: _busy || data == null
                  ? null
                  : (_user == null ? _signIn : () => _write('/api/logout')),
              child: Text(_user == null ? 'Sign in / Register' : 'Sign out'),
            ),
            if (_canPublish)
              FilledButton.icon(
                onPressed: _busy || data == null ? null : _publish,
                icon: const Icon(Icons.add),
                label: Text(
                  _isScores ? 'Create scoreboard' : 'Publish tournament',
                ),
              ),
            IconButton(
              tooltip: 'Refresh community data',
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (data == null && _error == null) const LinearProgressIndicator(),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (data != null) ...[
          if (widget.tournament != null)
            TournamentResults(
              teams: (data['team_results'] as List<dynamic>? ?? const [])
                  .cast<CommunityRecord>(),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: _isScores
                  ? 'Search city or team'
                  : 'Search city or tournament',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
            ),
          ),
          if (_isScores)
            Wrap(
              spacing: 8,
              children: [
                DeviceLocationButton(
                  label: 'Find nearby matches',
                  fallbackHint: 'Use the city or team search above.',
                  onLocation: (position) =>
                      setState(() => _nearbyPosition = position),
                ),
                if (_nearbyPosition != null)
                  TextButton(
                    onPressed: () => setState(() => _nearbyPosition = null),
                    child: const Text('Clear location sorting'),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final filter in filters)
                ChoiceChip(
                  label: Text(filter),
                  selected: _filter == filter,
                  onSelected: (_) => setState(() => _filter = filter),
                ),
            ],
          ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _nearbyPosition != null
                    ? 'No matching scoreboards have venue coordinates yet.'
                    : _showFixtures
                    ? 'No upcoming fixtures found.'
                    : (_isScores
                          ? 'No public matches found.'
                          : widget.ownOnly
                          ? (_user == null
                                ? 'Sign in to manage your tournaments.'
                                : 'No matching tournaments of your own.')
                          : 'No public tournaments found.'),
              ),
            ),
          for (var index = 0; index < entries.length; index++) ...[
            if (_showFixtures &&
                (index == 0 ||
                    entries[index - 1]['date'] != entries[index]['date']))
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                child: Text(
                  MaterialLocalizations.of(context).formatFullDate(
                    DateTime.parse(entries[index]['date'] as String),
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            _isScores ? _match(entries[index]) : _tournament(entries[index]),
          ],
        ],
      ],
    );
  }
}

const _tournamentFields = [
  (key: 'name', label: 'Tournament name', number: false),
  (key: 'city', label: 'City', number: false),
  (key: 'venue', label: 'Venue', number: false),
  (key: 'format', label: 'Format', number: false),
  (key: 'date', label: 'Date (YYYY-MM-DD)', number: false),
  (key: 'details', label: 'Entry details and requirements', number: false),
  (key: 'source', label: 'Official source URL (optional)', number: false),
  (
    key: 'deadline',
    label: 'Application deadline (YYYY-MM-DD, UTC, optional)',
    number: false,
  ),
  (key: 'capacity', label: 'Maximum teams (optional)', number: true),
];

class _ApplicationsScreen extends StatefulWidget {
  const _ApplicationsScreen({required this.event, required this.api});

  final CommunityRecord event;
  final CommunityApi api;

  @override
  State<_ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends State<_ApplicationsScreen> {
  late Future<CommunityRecord> _applications = widget.api.get(_path);
  bool _busy = false;
  String _statusFilter = 'All';
  String get _path => '/api/tournaments/${widget.event['id']}/applications';

  Future<void> _review(CommunityRecord item, String status) async {
    if (_busy) return;
    final title = switch (status) {
      'accepted' => 'Accept application',
      'declined' => 'Decline application',
      _ => 'Mark application pending',
    };
    final fields = await editFields(
      context,
      title: title,
      fields: const [
        (key: 'note', label: 'Message for the team (optional)', number: false),
      ],
      optional: const {'note'},
      initial: {'note': item['decision_note'] as String? ?? ''},
    );
    if (!mounted || fields == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.post('$_path/${item['id']}', {
        'status': status,
        ...fields,
      });
      if (mounted) setState(() => _applications = widget.api.get(_path));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError ? error.message : 'Could not save.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.event['name']} applications')),
      body: SafeArea(
        child: FutureBuilder<CommunityRecord>(
          future: _applications,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () =>
                      setState(() => _applications = widget.api.get(_path)),
                  child: const Text('Could not load applications. Retry'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final applications =
                (snapshot.data!['applications'] as List<dynamic>)
                    .cast<CommunityRecord>();
            if (applications.isEmpty) {
              return const Center(child: Text('No applications yet.'));
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final status in [
                      'All',
                      'Pending',
                      'Accepted',
                      'Declined',
                    ])
                      ChoiceChip(
                        label: Text(status),
                        selected: _statusFilter == status,
                        onSelected: (_) =>
                            setState(() => _statusFilter = status),
                      ),
                  ],
                ),
                if (_statusFilter != 'All' &&
                    !applications.any(
                      (item) => item['status'] == _statusFilter.toLowerCase(),
                    ))
                  const Text('No applications with this status.'),
                for (final item in applications.where(
                  (item) =>
                      _statusFilter == 'All' ||
                      item['status'] == _statusFilter.toLowerCase(),
                ))
                  Card(
                    child: ListTile(
                      title: Text(item['team'] as String),
                      subtitle: Text(
                        '${item['applicant']} • ${item['contact']}\n${item['status']}'
                        '${(item['decision_note'] as String? ?? '').isEmpty ? '' : '\n${item['decision_note']}'}',
                      ),
                      trailing: PopupMenuButton<String>(
                        enabled: !_busy,
                        tooltip: 'Review application',
                        onSelected: (status) => _review(item, status),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'accepted',
                            child: Text('Accept'),
                          ),
                          PopupMenuItem(
                            value: 'declined',
                            child: Text('Decline'),
                          ),
                          PopupMenuItem(
                            value: 'pending',
                            child: Text('Mark pending'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
