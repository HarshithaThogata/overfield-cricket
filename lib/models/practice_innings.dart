enum Delivery {
  dot('0', 0),
  single('1', 1),
  two('2', 2),
  three('3', 3),
  four('4', 4),
  five('5', 5),
  six('6', 6),
  bye('Bye', 1, extra: true),
  legBye('Leg bye', 1, extra: true),
  wide('Wide', 1, legal: false, extra: true),
  noBall('No-ball', 1, legal: false, extra: true),
  wicket('Wicket', 0);

  const Delivery(
    this.label,
    this.runs, {
    this.legal = true,
    this.extra = false,
  });

  final String label;
  final int runs;
  final bool legal;
  final bool extra;
}

typedef InningsScore = ({int runs, int wickets, int balls, int extras});

class PracticeInnings {
  PracticeInnings() : _overLimit = 5, target = null;

  PracticeInnings.chase(this._overLimit, this.target);

  List<String> get deliveryLog => [
    for (final delivery in _deliveries) delivery.name,
  ];

  final _deliveries = <Delivery>[];
  final int? target;
  int _overLimit;

  int get overLimit => _overLimit;
  bool get hasDeliveries => _deliveries.isNotEmpty;
  Iterable<Delivery> get recentDeliveries => _deliveries.reversed.take(12);

  InningsScore get score {
    var runs = 0;
    var wickets = 0;
    var balls = 0;
    var extras = 0;

    for (final delivery in _deliveries) {
      runs += delivery.runs;
      if (delivery == Delivery.wicket) wickets++;
      if (delivery.legal) balls++;
      if (delivery.extra) extras += delivery.runs;
    }

    return (runs: runs, wickets: wickets, balls: balls, extras: extras);
  }

  String? get completion {
    final current = score;
    final chaseTarget = target;
    if (chaseTarget != null && current.runs >= chaseTarget) {
      return 'Target reached';
    }
    if (current.wickets == 10) return 'All out';
    if (current.balls == overLimit * 6) return 'Over limit reached';
    return null;
  }

  void setOverLimit(int overs) {
    if (target == null && !hasDeliveries && overs > 0) _overLimit = overs;
  }

  void record(Delivery delivery) {
    if (completion == null) _deliveries.add(delivery);
  }

  void undo() {
    if (hasDeliveries) _deliveries.removeLast();
  }

  void reset() => _deliveries.clear();
}

class PracticeMatch {
  PracticeMatch();

  factory PracticeMatch.fromJson(Map<String, dynamic> json) {
    final match = PracticeMatch()
      ..firstTeam = json['firstTeam'] as String
      ..secondTeam = json['secondTeam'] as String;
    match._first.setOverLimit(json['overs'] as int);
    for (final name in json['first'] as List<dynamic>) {
      match._first.record(Delivery.values.byName(name as String));
    }
    final chase = json['second'] as List<dynamic>?;
    if (chase != null) {
      match.startChase();
      for (final name in chase) {
        match.innings.record(Delivery.values.byName(name as String));
      }
    }
    return match;
  }

  String firstTeam = 'Batting-first side';
  String secondTeam = 'Chasing side';

  Map<String, Object?> toJson() => {
    'firstTeam': firstTeam,
    'secondTeam': secondTeam,
    'overs': _first.overLimit,
    'first': _first.deliveryLog,
    'second': _second?.deliveryLog,
  };

  String get title => '$firstTeam vs $secondTeam';

  String get summary {
    final first = firstScore;
    final second = _second?.score;
    String line(String team, InningsScore score) =>
        '$team ${score.runs}/${score.wickets} (${score.balls ~/ 6}.${score.balls % 6} overs, ${score.extras} extras)';
    return [
      line(firstTeam, first),
      if (second != null) line(secondTeam, second),
      ?result,
    ].join('\n');
  }

  final _first = PracticeInnings();
  PracticeInnings? _second;

  PracticeInnings get innings => _second ?? _first;
  bool get isChase => _second != null;
  InningsScore get firstScore => _first.score;
  int? get target => _second?.target;

  void startChase() {
    if (isChase || _first.completion == null) return;
    _second = PracticeInnings.chase(_first.overLimit, firstScore.runs + 1);
  }

  void returnToFirstInnings() {
    if (isChase && !innings.hasDeliveries) _second = null;
  }

  String? get result {
    final second = _second;
    if (second == null || second.completion == null) return null;

    final chase = second.score;
    final difference = firstScore.runs - chase.runs;
    if (difference < 0) {
      final wickets = 10 - chase.wickets;
      return '$secondTeam won by $wickets ${wickets == 1 ? 'wicket' : 'wickets'}';
    }
    if (difference == 0) return 'Match tied';
    return '$firstTeam won by $difference ${difference == 1 ? 'run' : 'runs'}';
  }

  void reset() {
    _first.reset();
    _second = null;
  }
}
