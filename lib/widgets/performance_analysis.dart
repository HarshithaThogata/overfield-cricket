import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/progress_storage.dart';

class PerformanceAnalysis extends StatelessWidget {
  const PerformanceAnalysis({super.key, required this.progress});

  final ProgressController progress;

  @override
  Widget build(BuildContext context) {
    final raw = (progress.document('performances') as List? ?? const [])
        .whereType<Map>();
    final entries = [
      for (final record in raw)
        (
          opponent: record['opponent']?.toString() ?? 'Match',
          runs: _number(record['runs']),
          balls: _number(record['balls']),
          wickets: _number(record['wickets']),
          conceded: _number(record['conceded']),
        ),
    ];
    final theme = Theme.of(context);
    if (entries.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.insights_outlined),
          title: Text('Analyse your game'),
          subtitle: Text(
            'Log a performance below to see batting and bowling trends.',
          ),
        ),
      );
    }
    final runs = entries.fold(0, (total, item) => total + item.runs);
    final balls = entries.fold(0, (total, item) => total + item.balls);
    final wickets = entries.fold(0, (total, item) => total + item.wickets);
    final conceded = entries.fold(0, (total, item) => total + item.conceded);
    final recent = entries.take(5).toList();
    final maxRuns = recent.fold(
      1,
      (highest, item) => math.max(highest, item.runs),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Analyse your game', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 22,
              runSpacing: 10,
              children: [
                for (final (label, metric) in [
                  (
                    'Strike rate',
                    balls == 0 ? '—' : (runs * 100 / balls).toStringAsFixed(1),
                  ),
                  (
                    'Highest runs',
                    '${entries.fold(0, (highest, entry) => math.max(highest, entry.runs))}',
                  ),
                  ('Wickets', '$wickets'),
                  (
                    'Runs per wicket',
                    wickets == 0
                        ? '—'
                        : (conceded / wickets).toStringAsFixed(1),
                  ),
                ])
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(metric, style: theme.textTheme.titleLarge),
                      Text(label),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Recent performances', style: theme.textTheme.titleMedium),
            for (final entry in recent)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${entry.opponent} · ${entry.runs} runs · ${entry.wickets} wickets',
                    ),
                    LinearProgressIndicator(
                      value: entry.runs / maxRuns,
                      semanticsLabel:
                          '${entry.opponent} runs compared with other recent matches',
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static int _number(Object? value) => math.max(0, int.tryParse('$value') ?? 0);
}
