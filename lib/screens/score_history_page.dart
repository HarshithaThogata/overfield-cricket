import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../services/community_api.dart';
import '../services/locate_stub.dart'
    if (dart.library.js_interop) '../services/locate_web.dart';
import '../widgets/scoreboard_editor.dart';

class ScoreHistoryPage extends StatefulWidget {
  const ScoreHistoryPage({super.key, required this.api, required this.match});

  final CommunityApi api;
  final CommunityRecord match;

  @override
  State<ScoreHistoryPage> createState() => _ScoreHistoryPageState();
}

class _ScoreHistoryPageState extends State<ScoreHistoryPage> {
  late Future<CommunityRecord> _updates = _load();
  Timer? _poll;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _poll = Timer.periodic(const Duration(seconds: 20), (_) {
        if (ModalRoute.of(context)?.isCurrent ?? false) _refresh();
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<CommunityRecord> _load() async {
    _loading = true;
    try {
      return await widget.api.get(
        '/api/matches/${widget.match['id']}/scorecard',
      );
    } finally {
      _loading = false;
    }
  }

  void _refresh() {
    if (!_loading) setState(() => _updates = _load());
  }

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Match scorecard'),
        actions: [
          IconButton(
            tooltip: 'Refresh scorecard',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<CommunityRecord>(
          future: _updates,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: _refresh,
                  child: const Text('Could not load scorecard. Retry'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final match = snapshot.data!['match'] as CommunityRecord;
            final outcome = scoreboardOutcomeLabel(match['outcome'], match);
            final startTime = matchStartTimeLabel(context, match);
            final stream = parseBookingLink(
              match['stream_url'] as String? ?? '',
            );
            final entries = (snapshot.data!['updates'] as List<dynamic>)
                .cast<CommunityRecord>();
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      '${match['home']} vs ${match['away']}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [
                        "${match['city']} · ${match['venue']} · ${match['date']}",
                        ?startTime,
                      ].join(' · '),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text((match['status'] as String).toUpperCase()),
                            const SizedBox(height: 8),
                            for (final (team, score) in [
                              ('home', 'home_score'),
                              ('away', 'away_score'),
                            ])
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  "${match[team]}  ${match[score] == '' ? '—' : match[score]}",
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                            if (outcome != null) Text(outcome),
                            if (match['player_of_match']
                                case final String player when player.isNotEmpty)
                              Text('Player of the match: $player'),
                            if (stream != null && canOpenLocationLinks)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: OutlinedButton.icon(
                                  onPressed: () => openLocationLink(stream),
                                  icon: const Icon(Icons.play_circle_outline),
                                  label: Text(
                                    match['status'] == 'final'
                                        ? 'Open replay'
                                        : 'Open stream',
                                  ),
                                ),
                              ),
                            if (match['note'] case final String note
                                when note.isNotEmpty)
                              Text(note),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Score history',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      entries.isEmpty
                          ? 'No score updates recorded yet.'
                          : 'Latest updates first',
                    ),
                    for (final entry in entries)
                      Card(
                        child: ListTile(
                          title: Text(
                            '${entry['home_score'] == '' ? '—' : entry['home_score']} vs '
                            '${entry['away_score'] == '' ? '—' : entry['away_score']}',
                          ),
                          subtitle: Text(
                            [
                              entry['status'] as String,
                              if (scoreboardOutcomeLabel(
                                    entry['outcome'],
                                    match,
                                  )
                                  case final String result)
                                result,
                              if ((entry['note'] as String).isNotEmpty)
                                entry['note'] as String,
                              labels.formatShortDate(
                                DateTime.parse(entry['updated_at'] as String)
                                    .toLocal(),
                              ),
                              labels.formatTimeOfDay(
                                TimeOfDay.fromDateTime(
                                  DateTime.parse(entry['updated_at'] as String)
                                      .toLocal(),
                                ),
                              ),
                            ].join(' • '),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
