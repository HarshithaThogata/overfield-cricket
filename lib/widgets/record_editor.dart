import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef EditorField = ({String key, String label, bool number});

Future<Map<String, String>?> editFields(
  BuildContext context, {
  required String title,
  required List<EditorField> fields,
  Map<String, String> initial = const {},
  Set<String> optional = const {},
  Map<String, List<String>> suggestions = const {},
  String? Function(Map<String, String>)? validate,
}) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (context) => _Editor(
      title: title,
      fields: fields,
      initial: initial,
      optional: optional,
      suggestions: suggestions,
      validate: validate,
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.title,
    required this.fields,
    required this.initial,
    required this.optional,
    required this.suggestions,
    required this.validate,
  });

  final String title;
  final List<EditorField> fields;
  final Map<String, String> initial;
  final Set<String> optional;
  final Map<String, List<String>> suggestions;
  final String? Function(Map<String, String>)? validate;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final _form = GlobalKey<FormState>();
  String? _error;

  late final _suggestedInputs = {
    for (final entry in widget.suggestions.entries)
      if (entry.value.isNotEmpty)
        entry.key: TextEditingController(text: widget.initial[entry.key]),
  };

  @override
  void dispose() {
    for (final controller in _suggestedInputs.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget? _suggestionsMenu(String key) {
    final controller = _suggestedInputs[key];
    if (controller == null) return null;
    return PopupMenuButton<String>(
      tooltip: 'Choose an accepted team',
      icon: const Icon(Icons.arrow_drop_down),
      onSelected: (team) => controller.text = team,
      itemBuilder: (_) => [
        for (final team in widget.suggestions[key]!)
          PopupMenuItem(value: team, child: Text(team)),
      ],
    );
  }

  void _save() {
    final form = _form.currentState!;
    if (!form.validate()) return;
    form.save();
    final error = widget.validate?.call(_values);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_values);
  }

  final _values = <String, String>{};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    controller: _suggestedInputs[field.key],
                    initialValue: _suggestedInputs.containsKey(field.key)
                        ? null
                        : widget.initial[field.key],
                    decoration: InputDecoration(
                      labelText: field.label,
                      suffixIcon: _suggestionsMenu(field.key),
                    ),
                    maxLength: field.number ? 4 : 120,
                    keyboardType: field.number
                        ? TextInputType.number
                        : TextInputType.text,
                    inputFormatters: [
                      if (field.number) FilteringTextInputFormatter.digitsOnly,
                    ],
                    validator: (value) =>
                        !widget.optional.contains(field.key) &&
                            (value == null || value.trim().isEmpty)
                        ? 'Required'
                        : null,
                    onSaved: (value) => _values[field.key] = value!.trim(),
                  ),
                ),
              if (_error case final message?)
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

Future<bool> confirmRemoval(BuildContext context, String title) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete $title?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
}
