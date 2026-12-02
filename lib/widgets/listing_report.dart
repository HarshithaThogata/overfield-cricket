import 'package:material_ui/material_ui.dart';

const listingReportReasons = {
  'misleading': 'Misleading information',
  'spam': 'Spam or duplicate listing',
  'abuse': 'Abusive content',
  'other': 'Other',
};

Future<Map<String, Object?>?> askListingReport(BuildContext context) {
  var reason = 'misleading';
  var detail = '';
  return showDialog<Map<String, Object?>>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Report listing'),
      scrollable: true,
      content: SizedBox(
        width: 415,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'A moderator will review your report. Please leave out personal contact details.',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: reason,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: [
                for (final entry in listingReportReasons.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => reason = value ?? reason,
            ),
            const SizedBox(height: 12),
            TextField(
              maxLength: 240,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Details (optional)',
              ),
              onChanged: (value) => detail = value.trim(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(dialog).pop({'reason': reason, 'detail': detail}),
          child: const Text('Send report'),
        ),
      ],
    ),
  );
}
