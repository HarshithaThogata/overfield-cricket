import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/practice_innings.dart';
import '../services/progress_storage.dart';
import '../widgets/record_editor.dart';
import '../widgets/save_progress.dart';

const practiceDraftKey = 'practice-draft';
const practiceHistoryKey = 'practice-history';

List<Map<String, dynamic>> practiceHistory(ProgressController progress) => [
  for (final entry
      in progress.document(practiceHistoryKey) as List<dynamic>? ?? [])
    Map<String, dynamic>.from(entry as Map),
];

class PracticeHistoryScreen extends StatelessWidget {
  const PracticeHistoryScreen({super.key, required this.progress});

  final ProgressController progress;

  Future<void> _delete(BuildContext context, int index) async {
    if (!await confirmRemoval(context, 'saved match') || !context.mounted) {
      return;
    }
    final history = practiceHistory(progress)..removeAt(index);
    await saveProgress(
      context,
      () => progress.saveDocuments({practiceHistoryKey: history}),
    );
  }

  void _showResult(BuildContext context, PracticeMatch match) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(match.title),
        content: SelectableText(match.summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              try {
                await Clipboard.setData(
                  ClipboardData(text: '${match.title}\n${match.summary}'),
                );
                if (context.mounted) Navigator.pop(context);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not copy. You can select the scorecard text.',
                      ),
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copy scorecard'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Practice history')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: progress,
          builder: (context, child) {
            final history = practiceHistory(progress);
            if (history.isEmpty) {
              return const Center(
                child: Text('Completed matches you save appear here.'),
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final (index, entry) in history.indexed)
                      Builder(
                        builder: (context) {
                          final match = PracticeMatch.fromJson(
                            Map<String, dynamic>.from(entry['match'] as Map),
                          );
                          final date = DateTime.parse(entry['date'] as String)
                              .toLocal();
                          return Card(
                            child: ListTile(
                              title: Text(match.title),
                              subtitle: Text(
                                '${MaterialLocalizations.of(context).formatCompactDate(date)} · ${match.result}',
                              ),
                              onTap: () => _showResult(context, match),
                              trailing: IconButton(
                                tooltip: 'Delete saved match',
                                onPressed: progress.ready
                                    ? () => _delete(context, index)
                                    : null,
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ),
                          );
                        },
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
