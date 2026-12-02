class TeamScore {
  const TeamScore(this.team, this.score, this.overs);

  final String team;
  final String score;
  final String overs;
}

enum MatchPhase { inProgress, completed }

class MatchScore {
  const MatchScore(
    this.competition,
    this.first,
    this.second,
    this.status, {
    required this.phase,
    required this.id,
  });

  final String competition;
  final TeamScore first;
  final TeamScore second;
  final String status;
  final MatchPhase phase;
  final String id;
}

class PlayerStat {
  const PlayerStat(this.label, this.value);

  final String label;
  final String value;
}

class PlayerPerformance {
  const PlayerPerformance({
    required this.opponent,
    required this.runs,
    required this.ballsFaced,
    required this.wickets,
    required this.runsConceded,
  });

  final String opponent;
  final int runs;
  final int ballsFaced;
  final int wickets;
  final int runsConceded;
}
