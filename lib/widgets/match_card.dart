import 'package:material_ui/material_ui.dart';

import '../models/dashboard_data.dart';

class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.match, required this.onOpen});

  final MatchScore match;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              match.competition,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _TeamScoreView(score: match.first)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('vs'),
                ),
                Expanded(child: _TeamScoreView(score: match.second)),
              ],
            ),
            const SizedBox(height: 16),
            Text(match.status),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: onOpen,
                child: const Text('View scorecard'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamScoreView extends StatelessWidget {
  const _TeamScoreView({required this.score});

  final TeamScore score;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(score.team),
        Text(
          score.score,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(score.overs),
      ],
    );
  }
}
