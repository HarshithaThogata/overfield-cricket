import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../services/community_api.dart';
import '../services/locate_stub.dart'
    if (dart.library.js_interop) '../services/locate_web.dart';
import 'score_history_page.dart';

enum MatchMediaView { watch, recognition }

class MatchMediaScreen extends StatefulWidget {
  const MatchMediaScreen({
    super.key,
    required this.api,
    required this.view,
    this.personalBadges,
    this.onScores,
  });

  final CommunityApi api;
  final MatchMediaView view;
  final Widget? personalBadges;
  final VoidCallback? onScores;

  @override
  State<MatchMediaScreen> createState() => _MatchMediaScreenState();
}

class _MatchMediaScreenState extends State<MatchMediaScreen> {
  late Future<CommunityRecord> _records = _fetch();
  String _filter = 'All';

  bool get _watch => widget.view == MatchMediaView.watch;

  Future<CommunityRecord> _fetch() =>
      widget.api.get(_watch ? '/api/watch' : '/api/recognition');

  void _refresh() => setState(() => _records = _fetch());

  void _openScorecard(CommunityRecord match) => Navigator.of(context)
      .push<void>(
        MaterialPageRoute(
          builder: (_) => ScoreHistoryPage(api: widget.api, match: match),
        ),
      );

  Future<void> _openStream(Uri link) async {
    if (canOpenLocationLinks) {
      openLocationLink(link);
      return;
    }
    await Clipboard.setData(ClipboardData(text: link.toString()));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Stream link copied.')));
    }
  }

  Widget _card(CommunityRecord match) {
    final stream = parseBookingLink(match['stream_url'] as String? ?? '');
    final finalMatch = match['status'] == 'final';
    final label = switch (match['status']) {
      'live' => 'Live stream',
      'scheduled' => 'Scheduled stream',
      _ => 'Replay',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _watch
                  ? "${match['home']} vs ${match['away']}"
                  : match['player_of_match'] as String,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              [
                if (_watch) label else "${match['home']} vs ${match['away']}",
                match['city'],
                match['date'],
              ].join(' · '),
            ),
            if (match['tournament_name'] case final String tournament)
              Text(tournament),
            Wrap(
              spacing: 8,
              children: [
                if (_watch && stream != null)
                  FilledButton.tonalIcon(
                    onPressed: () => _openStream(stream),
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(
                      canOpenLocationLinks
                          ? (finalMatch ? 'Open replay' : 'Open stream')
                          : 'Copy video link',
                    ),
                  ),
                TextButton(
                  onPressed: () => _openScorecard(match),
                  child: const Text('View scorecard'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_watch ? 'Watch' : 'Recognize'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: FutureBuilder<CommunityRecord>(
            future: _records,
            builder: (context, snapshot) {
              final matches =
                  (snapshot.data?['matches'] as List<dynamic>? ?? const [])
                      .cast<CommunityRecord>()
                      .where(
                        (match) =>
                            _filter == 'All' || match['status'] == _filter,
                      )
                      .toList();
              final loading = snapshot.connectionState != ConnectionState.done;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    _watch ? 'Streams and replays' : 'Player of the match',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    _watch ? 'Watch matches when a scorer posts a video link.' : 'Awards posted by match scorers after the final result.',
                  ),
                  if (_watch) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (filter, label) in [
                          ('All', 'All'),
                          ('live', 'Live'),
                          ('scheduled', 'Upcoming'),
                          ('final', 'Replays'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() => _filter = filter),
                          ),
                      ],
                    ),
                  ],
                  if (loading)
                    const LinearProgressIndicator()
                  else if (snapshot.hasError)
                    TextButton(
                      onPressed: _refresh,
                      child: const Text('Could not load matches. Retry'),
                    )
                  else if (matches.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        _watch
                            ? 'No video links in this view yet.'
                            : 'No match awards have been posted yet.',
                      ),
                    )
                  else
                    for (final match in matches) _card(match),
                  if (widget.onScores case final onScores?)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton(
                        onPressed: onScores,
                        child: const Text('Browse match scores'),
                      ),
                    ),
                  if (widget.personalBadges case final badges?) ...[
                    const SizedBox(height: 20),
                    Text(
                      'Your badges',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    badges,
                  ],
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
