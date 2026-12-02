import 'package:material_ui/material_ui.dart';

import '../models/tournament_results.dart';
import '../services/progress_storage.dart';
import '../widgets/record_editor.dart';
import '../widgets/save_progress.dart';

class TournamentScreen extends StatelessWidget {
  const TournamentScreen({
    super.key,
    required this.progress,
    required this.index,
  });

  final ProgressController progress;
  final int index;

  List<Map<String, String>> _tournaments() => [
    for (final record
        in progress.document('tournaments') as List<dynamic>? ?? [])
      Map<String, String>.from(record as Map),
  ];

  Future<void> _save(BuildContext context, List<TournamentResult> results) {
    final records = _tournaments();
    records[index]['results'] = encodeTournamentResults(results);
    return saveProgress(
      context,
      () => progress.saveDocuments({'tournaments': records}),
    );
  }

  Future<void> _edit(BuildContext context, [int? resultIndex]) async {
    final tournament = _tournaments()[index];
    final teams = tournamentTeams(tournament['teams']!).toSet().toList();
    final results = tournamentResults(tournament['results']);
    final result = await showDialog<TournamentResult>(
      context: context,
      builder: (_) => _ResultEditor(
        teams: teams,
        existing: resultIndex == null ? null : results[resultIndex],
      ),
    );
    if (result == null || !context.mounted) return;
    if (resultIndex == null) {
      results.insert(0, result);
    } else {
      results[resultIndex] = result;
    }
    await _save(context, results);
  }

  Future<void> _delete(BuildContext context, int resultIndex) async {
    if (!await confirmRemoval(context, 'match result') || !context.mounted) {
      return;
    }
    final results = tournamentResults(_tournaments()[index]['results'])
      ..removeAt(resultIndex);
    await _save(context, results);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (context, child) {
        final tournament = _tournaments()[index];
        final teams = tournamentTeams(tournament['teams']!);
        final results = tournamentResults(tournament['results']);
        final standings = tournamentStandings(teams, results);
        final theme = Theme.of(context).textTheme;
        return Scaffold(
          appBar: AppBar(title: Text(tournament['name']!)),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('${tournament['format']} · ${tournament['schedule']}'),
                    const SizedBox(height: 16),
                    Text('Standings', style: theme.titleLarge),
                    const Text('Win: 2 points. Tie or no result: 1 point.'),
                    const SizedBox(height: 8),
                    for (final team in standings)
                      Card(
                        child: ListTile(
                          title: Text(team.name),
                          subtitle: Text(
                            '${team.played} played · ${team.won} won · ${team.lost} lost · ${team.tied} tied · ${team.noResult} no result',
                          ),
                          trailing: Text(
                            '${team.points} pts',
                            style: theme.titleMedium,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text('Match results', style: theme.titleLarge),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.tonalIcon(
                        onPressed:
                            progress.ready &&
                                teams
                                        .map((team) => team.toLowerCase())
                                        .toSet()
                                        .length >=
                                    2
                            ? () => _edit(context)
                            : null,
                        icon: const Icon(Icons.add),
                        label: const Text('Record result'),
                      ),
                    ),
                    if (results.isEmpty) const Text('No results recorded.'),
                    for (final (resultIndex, result) in results.indexed)
                      Card(
                        child: ListTile(
                          title: Text('${result.first} vs ${result.second}'),
                          subtitle: Text(result.description),
                          trailing: PopupMenuButton<bool>(
                            enabled: progress.ready,
                            onSelected: (edit) => edit
                                ? _edit(context, resultIndex)
                                : _delete(context, resultIndex),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: true,
                                child: Text('Edit result'),
                              ),
                              PopupMenuItem(
                                value: false,
                                child: Text('Delete result'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ResultEditor extends StatefulWidget {
  const _ResultEditor({required this.teams, required this.existing});

  final List<String> teams;
  final TournamentResult? existing;

  @override
  State<_ResultEditor> createState() => _ResultEditorState();
}

class _ResultEditorState extends State<_ResultEditor> {
  late String? _first = _currentName(widget.existing?.first);
  late String? _second = _currentName(widget.existing?.second);
  late TournamentOutcome _outcome =
      widget.existing?.outcome ?? TournamentOutcome.firstWins;

  String? _currentName(String? value) {
    for (final team in widget.teams) {
      if (team.toLowerCase() == value?.toLowerCase()) return team;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final first = _first;
    final second = _second;
    return AlertDialog(
      title: Text(widget.existing == null ? 'Record result' : 'Edit result'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: first,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'First team'),
              items: [
                for (final team in widget.teams)
                  DropdownMenuItem(
                    value: team,
                    child: Text(team, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _first = value),
            ),
            DropdownButtonFormField<String>(
              initialValue: second,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Second team'),
              items: [
                for (final team in widget.teams)
                  DropdownMenuItem(
                    value: team,
                    child: Text(team, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _second = value),
            ),
            DropdownButtonFormField<TournamentOutcome>(
              initialValue: _outcome,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Outcome'),
              items: [
                for (final outcome in TournamentOutcome.values)
                  DropdownMenuItem(value: outcome, child: Text(outcome.label)),
              ],
              onChanged: (value) => setState(() => _outcome = value!),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              first != null &&
                  second != null &&
                  first.toLowerCase() != second.toLowerCase()
              ? () => Navigator.pop(
                  context,
                  TournamentResult(first, second, _outcome),
                )
              : null,
          child: const Text('Save result'),
        ),
      ],
    );
  }
}
