import 'package:material_ui/material_ui.dart';

import '../services/progress_storage.dart';
import 'record_editor.dart';
import 'save_progress.dart';

class LocalRecords extends StatelessWidget {
  const LocalRecords({
    super.key,
    required this.progress,
    required this.document,
    required this.recordName,
    required this.fields,
    this.validate,
    this.optional = const {},
    this.summary,
    this.onOpen,
  });

  final ProgressController progress;
  final String document;
  final String recordName;
  final List<EditorField> fields;
  final Set<String> optional;
  final String? Function(Map<String, String>)? validate;
  final Widget Function(List<Map<String, String>>)? summary;
  final ValueChanged<int>? onOpen;

  List<Map<String, String>> _read() => [
    for (final record in progress.document(document) as List<dynamic>? ?? [])
      Map<String, String>.from(record as Map),
  ];

  Future<void> _edit(BuildContext context, [int? index]) async {
    final existing = index == null ? const <String, String>{} : _read()[index];
    final record = await editFields(
      context,
      title: index == null ? 'Add $recordName' : 'Edit $recordName',
      fields: fields,
      initial: existing,
      optional: optional,
      validate: (entry) => validate?.call({...existing, ...entry}),
    );
    if (record == null || !context.mounted) return;
    final updated = _read();
    if (index == null) {
      updated.insert(0, record);
    } else {
      updated[index] = {...existing, ...record};
    }
    await saveProgress(
      context,
      () => progress.saveDocuments({document: updated}),
    );
  }

  Future<void> _delete(BuildContext context, int index) async {
    if (!await confirmRemoval(context, recordName) || !context.mounted) return;
    final updated = _read()..removeAt(index);
    await saveProgress(
      context,
      () => progress.saveDocuments({document: updated}),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (context, child) {
        final records = _read();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summary case final buildSummary?) buildSummary(records),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: progress.ready ? () => _edit(context) : null,
                icon: const Icon(Icons.add),
                label: Text('Add $recordName'),
              ),
            ),
            if (records.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No personal $recordName entries yet.'),
              ),
            for (final (index, record) in records.indexed)
              Card(
                child: ListTile(
                  title: Text(record[fields.first.key]!),
                  onTap: onOpen == null ? null : () => onOpen!(index),
                  subtitle: Text(
                    fields
                        .skip(1)
                        .where((field) => (record[field.key] ?? '').isNotEmpty)
                        .map((field) => '${field.label} · ${record[field.key]}')
                        .join('\n'),
                  ),
                  trailing: PopupMenuButton<bool>(
                    enabled: progress.ready,
                    onSelected: (edit) =>
                        edit ? _edit(context, index) : _delete(context, index),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: true, child: Text('Edit')),
                      PopupMenuItem(value: false, child: Text('Delete')),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
