import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/progress_storage.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, required this.progress});

  final ProgressController progress;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _input = TextEditingController();
  String? _status;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final backup = widget.progress.exportBackup();
    try {
      await Clipboard.setData(ClipboardData(text: backup));
      if (mounted) setState(() => _status = 'Backup copied.');
    } catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Select and copy your backup'),
          scrollable: true,
          content: SelectableText(backup),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _restore() async {
    final backup = _input.text.trim();
    try {
      widget.progress.validateBackup(backup);
    } on FormatException {
      setState(
        () => _status = 'That backup could not be read. Paste a complete Overfield Cricket backup.',
      );
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace saved data?'),
        content: const Text(
          'This replaces the saved data on this device with the backup you pasted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace data'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await widget.progress.restoreBackup(backup);
      if (!mounted) return;
      _input.clear();
      setState(() => _status = 'Backup restored.');
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'Could not save the backup. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: progress,
          builder: (context, child) => SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Copy your saved data and keep it somewhere private. Paste it here to move it to another device or browser.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: progress.ready ? _copy : null,
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy backup'),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _input,
                      minLines: 4,
                      maxLines: 9,
                      decoration: const InputDecoration(
                        labelText: 'Paste backup',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: progress.ready ? _restore : null,
                      child: const Text('Restore backup'),
                    ),
                    if (_status case final status?) ...[
                      const SizedBox(height: 12),
                      Semantics(liveRegion: true, child: Text(status)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
