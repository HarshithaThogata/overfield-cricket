import 'dart:convert';

import '../models/practice_innings.dart';
import '../models/tournament_results.dart';

const _format = 'overfield-cricket';
const _limit = 2 * 1024 * 1024;

String encodeBackup(Set<String> selections) =>
    const JsonEncoder.withIndent('  ').convert({
      'format': _format,
      'version': 1,
      'records': selections.toList()..sort(),
    });

Set<String> decodeBackup(String text) {
  if (text.length > _limit) {
    throw const FormatException('This backup is larger than 2 MB.');
  }
  final data = jsonDecode(text);
  if (data is! Map ||
      data['format'] != _format ||
      data['version'] != 1 ||
      data['records'] is! List) {
    throw const FormatException(
      'Use an Overfield Cricket backup with version 1.',
    );
  }
  final entries = <String>{};
  final documents = <String>{};
  for (final entry in data['records'] as List) {
    if (entry is! String || !entries.add(entry)) _invalid();
    if (RegExp(
      r'^notification:(?:moderation:[0-9]+:[0-9]+|match:[0-9]+:(?:live|final)|application:[0-9]+:[0-9]+:[0-9]+:(?:accepted|declined))$',
    ).hasMatch(entry)) {
      continue;
    }
    if (entry.startsWith('match:') || entry.startsWith('drill:')) {
      if (entry.substring(entry.indexOf(':') + 1).trim().isEmpty) _invalid();
      continue;
    }
    final parts = RegExp(r'^document:([^:]+):([\s\S]+)$').firstMatch(entry);
    if (parts == null || !documents.add(parts[1]!)) _invalid();
    _validateDocument(parts[1]!, jsonDecode(parts[2]!));
  }
  return entries;
}

Never _invalid() => throw const FormatException(
  'The backup contains invalid or unsupported records.',
);

void _validateDocument(String name, Object? value) {
  switch (name) {
    case 'appearance':
      if (!const ['system', 'light', 'dark'].contains(value)) _invalid();
    case 'profilePhoto':
      if (value is! String ||
          value.length > 400000 ||
          !value.startsWith('iVBORw0KGgo')) {
        _invalid();
      }
      base64Decode(value);
    case 'profile':
      _record(value, ['name', 'role', 'team', 'batting', 'bowling']);
    case 'grounds':
      for (final item in _list(value)) {
        final ground = _record(item, ['name', 'area', 'pitch', 'facilities']);
        if (ground.containsKey('coordinates') &&
            ground['coordinates'] is! String) {
          _invalid();
        }
      }
    case 'tournaments':
      for (final item in _list(value)) {
        final tournament = _record(item, [
          'name',
          'format',
          'teams',
          'schedule',
        ]);
        final teams = tournamentTeams(tournament['teams'] as String);
        final results = tournamentResults(tournament['results'] as String?);
        if (results.any((result) => !validTournamentResult(teams, result))) {
          _invalid();
        }
      }
    case 'performances':
      for (final item in _list(value)) {
        final performance = _record(item, [
          'opponent',
          'runs',
          'balls',
          'wickets',
          'conceded',
        ]);
        for (final field in ['runs', 'balls', 'wickets', 'conceded']) {
          final number = int.tryParse(performance[field] as String);
          if (number == null ||
              number < 0 ||
              number > (field == 'wickets' ? 10 : 9999)) {
            _invalid();
          }
        }
      }
    case 'practice-draft':
      _match(value);
    case 'practice-history':
      for (final item in _list(value)) {
        final entry = _record(item, ['date'], stringsOnly: false);
        if (DateTime.tryParse(entry['date'] as String) == null ||
            _match(entry['match']).result == null) {
          _invalid();
        }
      }
    default:
      _invalid();
  }
}

List<dynamic> _list(Object? value) {
  if (value is! List) _invalid();
  return value;
}

Map _record(Object? value, List<String> fields, {bool stringsOnly = true}) {
  if (value is! Map ||
      fields.any(
        (key) => value[key] is! String || (value[key] as String).trim().isEmpty,
      )) {
    _invalid();
  }
  if (stringsOnly && value.values.any((entry) => entry is! String)) _invalid();
  return value;
}

PracticeMatch _match(Object? value) {
  final data = _record(value, ['firstTeam', 'secondTeam'], stringsOnly: false);
  if (data['overs'] is! int ||
      !const [1, 2, 5, 10, 20].contains(data['overs'])) {
    _invalid();
  }
  final first = _list(data['first']);
  final second = data['second'] == null ? null : _list(data['second']);
  final names = Delivery.values.map((delivery) => delivery.name).toSet();
  for (final delivery in [...first, ...?second]) {
    if (!names.contains(delivery)) _invalid();
  }
  final match = PracticeMatch.fromJson(Map<String, dynamic>.from(data));
  if (match.isChase != (second != null) ||
      match.innings.deliveryLog.length != (second ?? first).length ||
      (match.toJson()['first'] as List).length != first.length) {
    _invalid();
  }
  return match;
}
