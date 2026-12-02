import 'package:material_ui/material_ui.dart';

import '../models/dashboard_data.dart';
import '../services/progress_storage.dart';
import '../widgets/save_progress.dart';

class MatchDetailsScreen extends StatelessWidget {
  const MatchDetailsScreen({
    super.key,
    required this.match,
    required this.progress,
  });

  final MatchScore match;
  final ProgressController progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    final key = 'match:${match.id}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Match details'),
        actions: [
          ListenableBuilder(
            listenable: progress,
            builder: (context, child) {
              final saved = progress.contains(key);
              return IconButton(
                tooltip: saved ? 'Remove saved scorecard' : 'Save scorecard',
                icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
                onPressed: progress.ready
                    ? () => saveProgress(context, () => progress.toggle(key))
                    : null,
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Demo data',
                    style: textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(match.competition, style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    '${match.first.team} vs ${match.second.team}',
                    style: textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(match.status),
                  const SizedBox(height: 24),
                  Text('Innings scores', style: textTheme.titleLarge),
                  const SizedBox(height: 8),
                  for (final team in [match.first, match.second])
                    Card(
                      color: Theme.of(context).colorScheme.surface,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(team.team, style: textTheme.titleMedium),
                            Text(
                              team.score,
                              style: textTheme.titleLarge?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            Text(team.overs),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
