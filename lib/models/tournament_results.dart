import 'dart:convert';

enum TournamentOutcome {
  firstWins('First team wins'),
  secondWins('Second team wins'),
  tie('Tie'),
  noResult('No result');

  const TournamentOutcome(this.label);

  final String label;
}

class TournamentResult {
  TournamentResult(this.first, this.second, this.outcome);

  final String first;
  final String second;
  final TournamentOutcome outcome;

  String get description => switch (outcome) {
    TournamentOutcome.firstWins => '$first won',
    TournamentOutcome.secondWins => '$second won',
    TournamentOutcome.tie => 'Tie',
    TournamentOutcome.noResult => 'No result',
  };

  Map<String, String> toJson() => {
    'first': first,
    'second': second,
    'outcome': outcome.name,
  };
}

List<String> tournamentTeams(String teams) => teams
    .split(',')
    .map((name) => name.trim())
    .where((name) => name.isNotEmpty)
    .toList();

List<TournamentResult> tournamentResults(String? encoded) {
  if (encoded == null) return [];
  final data = jsonDecode(encoded);
  if (data is! List) throw const FormatException('Invalid tournament results.');
  return [for (final entry in data) _resultFromJson(entry)];
}

TournamentResult _resultFromJson(Object? entry) {
  if (entry is! Map ||
      entry['first'] is! String ||
      entry['second'] is! String ||
      entry['outcome'] is! String) {
    throw const FormatException('Invalid tournament result.');
  }
  for (final outcome in TournamentOutcome.values) {
    if (outcome.name == entry['outcome']) {
      return TournamentResult(
        entry['first'] as String,
        entry['second'] as String,
        outcome,
      );
    }
  }
  throw const FormatException('Invalid tournament outcome.');
}

String encodeTournamentResults(List<TournamentResult> results) =>
    jsonEncode([for (final result in results) result.toJson()]);

class TeamStanding {
  TeamStanding(this.name);

  final String name;
  int won = 0;
  int lost = 0;
  int tied = 0;
  int noResult = 0;

  int get played => won + lost + tied + noResult;
  int get points => 2 * won + tied + noResult;
}

List<TeamStanding> tournamentStandings(
  List<String> teams,
  List<TournamentResult> results,
) {
  final standings = {
    for (final team in teams) team.toLowerCase(): TeamStanding(team),
  };
  for (final match in results) {
    final first = standings[match.first.toLowerCase()];
    final second = standings[match.second.toLowerCase()];
    if (first == null || second == null || first == second) continue;
    switch (match.outcome) {
      case TournamentOutcome.firstWins:
        first.won++;
        second.lost++;
      case TournamentOutcome.secondWins:
        second.won++;
        first.lost++;
      case TournamentOutcome.tie:
        first.tied++;
        second.tied++;
      case TournamentOutcome.noResult:
        first.noResult++;
        second.noResult++;
    }
  }
  return standings.values.toList()..sort((a, b) {
    final byPoints = b.points.compareTo(a.points);
    return byPoints == 0
        ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
        : byPoints;
  });
}

bool validTournamentResult(List<String> teams, TournamentResult result) {
  final names = teams.map((name) => name.toLowerCase()).toSet();
  final first = result.first.toLowerCase();
  final second = result.second.toLowerCase();
  return first != second && names.contains(first) && names.contains(second);
}
