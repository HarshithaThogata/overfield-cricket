import 'package:material_ui/material_ui.dart';

import '../services/demo_dashboard_data.dart';
import '../services/progress_storage.dart';
import 'save_progress.dart';

class TournamentPanel extends StatelessWidget {
  const TournamentPanel({super.key, required this.onOpenResult});

  final VoidCallback onOpenResult;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Weekend Cup', style: Theme.of(context).textTheme.headlineSmall),
        const Text('Four teams · T20 format'),
        Card(
          child: ExpansionTile(
            title: const Text('Participating teams'),
            children: [
              for (final team in demoTournamentTeams)
                ListTile(title: Text(team)),
            ],
          ),
        ),
        Card(
          child: ListTile(
            title: const Text('Falcons CC vs Royals CC'),
            subtitle: Text(demoWeekendCupMatch.status),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpenResult,
          ),
        ),
      ],
    );
  }
}

class GroundsPanel extends StatelessWidget {
  const GroundsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final ground in demoGrounds)
          Card(
            child: ExpansionTile(
              title: Text(ground.name),
              subtitle: Text(ground.area),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedAlignment: AlignmentDirectional.centerStart,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ground.pitch),
                const SizedBox(height: 4),
                Text(ground.facilities),
              ],
            ),
          ),
      ],
    );
  }
}

class TrainingPanel extends StatelessWidget {
  const TrainingPanel({super.key, required this.progress});

  final ProgressController progress;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (context, child) {
        final entries =
            progress.document('performances') as List<dynamic>? ?? [];
        final latest = entries.isEmpty ? null : entries.first as Map;
        final suggestion = latest == null
            ? 'Log a performance in My stats to get a drill suggestion.'
            : int.parse(latest['wickets'] as String) == 0
            ? 'Suggested drill: Line and length. Aim at a good-length marker.'
            : int.parse(latest['runs'] as String) <
                  int.parse(latest['balls'] as String)
            ? 'Suggested drill: Straight drives. Focus on clean contact.'
            : 'Suggested drill: Ground fielding. Practise clean pickups and returns.';
        final completed = demoDrills
            .where((drill) => progress.contains('drill:${drill.id}'))
            .length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '25-minute all-round session',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text(suggestion),
            const SizedBox(height: 12),
            Text('$completed of ${demoDrills.length} drills completed'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: completed / demoDrills.length),
            const SizedBox(height: 12),
            for (final drill in demoDrills)
              Card(
                child: CheckboxListTile(
                  title: Text(drill.title),
                  subtitle: Text('${drill.duration} · ${drill.instruction}'),
                  value: progress.contains('drill:${drill.id}'),
                  onChanged: progress.ready
                      ? (_) => saveProgress(
                          context,
                          () => progress.toggle('drill:${drill.id}'),
                        )
                      : null,
                ),
              ),
            if (completed > 0)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: progress.ready
                      ? () => saveProgress(context, progress.resetDrills)
                      : null,
                  child: const Text('Reset session'),
                ),
              ),
          ],
        );
      },
    );
  }
}
