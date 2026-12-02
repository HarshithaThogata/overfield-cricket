import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../services/community_api.dart';
import 'record_editor.dart';

const matchFields = [
  (key: 'city', label: 'City', number: false),
  (key: 'venue', label: 'Venue', number: false),
  (key: 'home', label: 'First team', number: false),
  (key: 'away', label: 'Second team', number: false),
  (key: 'date', label: 'Date (YYYY-MM-DD)', number: false),
  (
    key: 'stream_url',
    label: 'Stream or replay link (HTTPS, optional)',
    number: false,
  ),
  (
    key: 'coordinates',
    label: 'Venue latitude, longitude (optional)',
    number: false,
  ),
  (
    key: 'start_time',
    label: 'Venue-local start time (HH:MM, optional)',
    number: false,
  ),
];

String? validateMatchDetails(Map<String, String> fields) {
  final coords = fields['coordinates'] ?? '';
  if (coords.isNotEmpty && parseCoordinates(coords) == null) {
    return 'Enter venue latitude and longitude separated by a comma.';
  }
  final stream = fields['stream_url'] ?? '';
  if (stream.isNotEmpty && parseBookingLink(stream) == null) {
    return 'Enter a valid HTTPS stream or replay link.';
  }
  final time = fields['start_time'] ?? '';
  return time.isEmpty ||
          RegExp(r'^(?:[01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(time)
      ? null
      : 'Enter a start time in 24-hour format, such as 16:30.';
}

String? matchStartTimeLabel(BuildContext context, CommunityRecord match) {
  final time = match['start_time'] as String? ?? '';
  if (time.isEmpty) return null;
  final parts = time.split(':');
  final localTime = TimeOfDay(
    hour: int.parse(parts.first),
    minute: int.parse(parts.last),
  );
  return '${localTime.format(context)} venue time';
}

String? scoreboardOutcomeLabel(Object? outcome, CommunityRecord match) =>
    switch (outcome) {
      'home_win' => "${match['home']} won",
      'away_win' => "${match['away']} won",
      'tie' => 'Match tied',
      'no_result' => 'No result',
      _ => null,
    };

Future<bool?> editScoreboard(
  BuildContext context,
  CommunityRecord match, {
  required Future<void> Function(Map<String, String>) onSave,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ScoreboardEditor(match: match, onSave: onSave),
);

class _ScoreboardEditor extends StatefulWidget {
  const _ScoreboardEditor({required this.match, required this.onSave});

  final CommunityRecord match;
  final Future<void> Function(Map<String, String>) onSave;

  @override
  State<_ScoreboardEditor> createState() => _ScoreboardEditorState();
}

class _ScoreboardEditorState extends State<_ScoreboardEditor> {
  static const _statuses = {
    'scheduled': 'Scheduled',
    'live': 'Live',
    'final': 'Final',
  };

  late final _homeScore = TextEditingController(
    text: widget.match['home_score'] as String,
  );
  late final _awayScore = TextEditingController(
    text: widget.match['away_score'] as String,
  );
  late final _note = TextEditingController(
    text: widget.match['note'] as String,
  );
  late final _playerOfMatch = TextEditingController(
    text: widget.match['player_of_match'] as String?,
  );
  late String _status = widget.match['status'] as String;
  late String _outcome = widget.match['outcome'] as String? ?? '';
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final fields = {
      'homeScore': _homeScore.text.trim(),
      'awayScore': _awayScore.text.trim(),
      'status': _status,
      'outcome': _status == 'final' ? _outcome : '',
      'note': _note.text.trim(),
      'playerOfMatch': _status == 'final' ? _playerOfMatch.text.trim() : '',
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(fields);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is StateError
            ? error.message
            : 'Could not save the score. Try again.';
      });
    }
  }

  @override
  void dispose() {
    _homeScore.dispose();
    _awayScore.dispose();
    _note.dispose();
    _playerOfMatch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: const Text('Update scoreboard'),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _homeScore,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: "${widget.match['home']} score",
                  hintText: '145/4 (18.2 ov)',
                  helperText: 'Use runs/wickets, for example 24/1.',
                ),
              ),
              TextField(
                controller: _awayScore,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: "${widget.match['away']} score",
                  hintText: '146/3',
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: _status,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Match status'),
                items: [
                  for (final entry in _statuses.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _status = value!),
              ),
              if (_status == 'final')
                DropdownButtonFormField<String>(
                  initialValue: _outcome,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Official result',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Result pending'),
                    ),
                    for (final outcome in [
                      'home_win',
                      'away_win',
                      'tie',
                      'no_result',
                    ])
                      DropdownMenuItem(
                        value: outcome,
                        child: Text(
                          scoreboardOutcomeLabel(outcome, widget.match)!,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving ? null : (value) => _outcome = value!,
                ),
              if (_status == 'final')
                TextField(
                  controller: _playerOfMatch,
                  enabled: !_saving,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Player of the match (optional)',
                  ),
                ),
              TextField(
                controller: _note,
                enabled: !_saving,
                maxLength: 240,
                decoration: const InputDecoration(
                  labelText: 'Match note (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}

Future<Map<String, String>?> editMatchDetails(
  BuildContext context,
  CommunityRecord match,
) => editFields(
  context,
  title: 'Edit match details',
  fields: matchFields,
  initial: {
    for (final field in matchFields)
      field.key: match[field.key] as String? ?? '',
  },
  optional: const {'start_time', 'coordinates', 'stream_url'},
  validate: validateMatchDetails,
);
