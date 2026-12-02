import 'package:material_ui/material_ui.dart';

Future<void> saveProgress(
  BuildContext context,
  Future<void> Function() save,
) async {
  try {
    await save();
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not save your changes. Try again.')),
    );
  }
}
