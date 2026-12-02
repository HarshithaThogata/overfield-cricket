import 'package:material_ui/material_ui.dart';

import '../models/dashboard_data.dart';

class PlayerPerformanceCard extends StatelessWidget {
  const PlayerPerformanceCard({super.key, required this.performance});

  final PlayerPerformance performance;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('vs ${performance.opponent}', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Batting · ${performance.runs} runs from '
              '${performance.ballsFaced} balls',
            ),
            Text(
              'Bowling · ${performance.wickets} wickets for '
              '${performance.runsConceded} runs',
            ),
          ],
        ),
      ),
    );
  }
}
