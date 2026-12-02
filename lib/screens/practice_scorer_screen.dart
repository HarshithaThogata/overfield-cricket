import 'package:material_ui/material_ui.dart';

import '../models/practice_innings.dart';
import '../services/progress_storage.dart';
import '../widgets/record_editor.dart';
import 'practice_history_screen.dart';

class PracticeScorerScreen extends StatefulWidget {
  const PracticeScorerScreen({super.key, required this.match, this.progress});

  final PracticeMatch match;
  final ProgressController? progress;

  @override
  State<PracticeScorerScreen> createState() => _PracticeScorerScreenState();
}

class _PracticeScorerScreenState extends State<PracticeScorerScreen> {
  late PracticeMatch _match = widget.match;
  bool _writing = false;

  Future<void> _write(
    PracticeMatch next, {
    Map<String, Object?> additional = const {},
  }) async {
    if (_writing) return;
    final progress = widget.progress;
    if (progress == null) {
      setState(() => _match = next);
      return;
    }
    setState(() => _writing = true);
    try {
      await progress.saveDocuments({
        practiceDraftKey: next.toJson(),
        ...additional,
      });
      if (mounted) setState(() => _match = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the score. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _change(void Function(PracticeMatch) action) {
    final next = PracticeMatch.fromJson(
      Map<String, dynamic>.from(_match.toJson()),
    );
    action(next);
    return _write(next);
  }

  Future<void> _editTeams() async {
    final names = await editFields(
      context,
      title: 'Name the teams',
      fields: const [
        (key: 'first', label: 'Batting first', number: false),
        (key: 'second', label: 'Chasing team', number: false),
      ],
      initial: {'first': _match.firstTeam, 'second': _match.secondTeam},
      validate: (entry) =>
          entry['first']!.toLowerCase() == entry['second']!.toLowerCase()
          ? 'Enter two different team names.'
          : null,
    );
    if (names == null || !mounted) return;
    await _change((match) {
      match.firstTeam = names['first']!;
      match.secondTeam = names['second']!;
    });
  }

  Future<void> _archive() async {
    final progress = widget.progress;
    if (progress == null || _match.result == null) return;
    final history = practiceHistory(progress);
    await _write(
      PracticeMatch(),
      additional: {
        practiceHistoryKey: [
          {
            'date': DateTime.now().toUtc().toIso8601String(),
            'match': _match.toJson(),
          },
          ...history,
        ],
      },
    );
    if (mounted && _match.result == null) {
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => PracticeHistoryScreen(progress: progress),
        ),
      );
    }
  }

  PracticeInnings get _innings => _match.innings;

  Future<void> _confirmReset() async {
    final resetLabel = _match.isChase ? 'Reset match' : 'Reset innings';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$resetLabel?'),
        content: Text(
          _match.isChase
              ? 'All deliveries in both innings will be cleared.'
              : 'All recorded deliveries in this innings will be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(resetLabel),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _change((match) => match.reset());
  }

  @override
  Widget build(BuildContext context) {
    final score = _innings.score;
    final completion = _innings.completion;
    final target = _match.target;
    final result = _match.result;
    final firstScore = _match.firstScore;
    final overs = '${score.balls ~/ 6}.${score.balls % 6}';
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Practice scorer')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_match.title, style: textTheme.headlineSmall),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _writing ? null : _editTeams,
                      child: const Text('Edit teams'),
                    ),
                  ),
                  Text('Over limit', style: textTheme.titleMedium),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final limit in [1, 2, 5, 10, 20])
                        ChoiceChip(
                          label: Text('$limit'),
                          selected: _innings.overLimit == limit,
                          onSelected:
                              _writing ||
                                  _match.isChase ||
                                  _innings.hasDeliveries
                              ? null
                              : (_) => _change(
                                  (match) => match.innings.setOverLimit(limit),
                                ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _match.isChase ? 'Second innings' : 'First innings',
                    style: textTheme.titleLarge,
                  ),
                  if (target != null)
                    Text(
                      'First innings: ${firstScore.runs}/${firstScore.wickets} · Target: $target',
                    ),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${score.runs}/${score.wickets}',
                              style: textTheme.displaySmall?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            Text('$overs of ${_innings.overLimit} overs'),
                            Text('Extras: ${score.extras}'),
                            if (target != null && completion == null)
                              Text(
                                'Need ${target - score.runs} from ${_innings.overLimit * 6 - score.balls} balls',
                              ),
                            if (result != null)
                              Text(result, style: textTheme.titleMedium),
                            if (completion != null && result == null)
                              Text(completion, style: textTheme.titleMedium),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (!_match.isChase && completion != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton(
                        onPressed: _writing
                            ? null
                            : () => _change((match) => match.startChase()),
                        child: const Text('Start chase'),
                      ),
                    ),
                  if (result != null && widget.progress != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton(
                        onPressed: _writing ? null : _archive,
                        child: const Text('Save to history'),
                      ),
                    ),
                  Text('Record a delivery', style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final delivery in Delivery.values)
                        OutlinedButton(
                          onPressed: !_writing && completion == null
                              ? () => _change(
                                  (match) => match.innings.record(delivery),
                                )
                              : null,
                          child: Text(delivery.label),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Wide and no-ball add one extra without using a ball. Bye and leg bye add one extra and use a ball.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    children: [
                      TextButton(
                        onPressed: !_writing && _innings.hasDeliveries
                            ? () => _change((match) => match.innings.undo())
                            : null,
                        child: const Text('Undo last delivery'),
                      ),
                      TextButton(
                        onPressed:
                            !_writing &&
                                (_match.isChase || _innings.hasDeliveries)
                            ? _confirmReset
                            : null,
                        child: Text(
                          _match.isChase ? 'Reset match' : 'Reset innings',
                        ),
                      ),
                      if (_match.isChase && !_innings.hasDeliveries)
                        TextButton(
                          onPressed: _writing
                              ? null
                              : () => _change(
                                  (match) => match.returnToFirstInnings(),
                                ),
                          child: const Text('Back to first innings'),
                        ),
                    ],
                  ),
                  if (_innings.hasDeliveries) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Recent deliveries (latest first)',
                      style: textTheme.titleMedium,
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final delivery in _innings.recentDeliveries)
                          Chip(label: Text(delivery.label)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
