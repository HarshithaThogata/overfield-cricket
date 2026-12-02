import '../models/dashboard_data.dart';

const demoMatches = [
  MatchScore(
    'Local league',
    TeamScore('Titans XI', '142/4', '16.2 overs'),
    TeamScore('Warriors XI', '168/7', '20 overs'),
    'Titans XI need 27 runs from 22 balls.',
    phase: MatchPhase.inProgress,
    id: 'local-league-titans-warriors',
  ),
  demoWeekendCupMatch,
];

const demoStats = [
  PlayerStat('Matches', '12'),
  PlayerStat('Runs', '384'),
  PlayerStat('Wickets', '14'),
  PlayerStat('Strike rate', '132.4'),
];

const demoRecentPerformances = [
  PlayerPerformance(
    opponent: 'Royals CC',
    runs: 48,
    ballsFaced: 34,
    wickets: 2,
    runsConceded: 24,
  ),
  PlayerPerformance(
    opponent: 'Warriors XI',
    runs: 31,
    ballsFaced: 25,
    wickets: 1,
    runsConceded: 19,
  ),
  PlayerPerformance(
    opponent: 'Falcons CC',
    runs: 62,
    ballsFaced: 43,
    wickets: 0,
    runsConceded: 27,
  ),
];

const demoWeekendCupMatch = MatchScore(
  'Weekend cup',
  TeamScore('Falcons CC', '156/6', '20 overs'),
  TeamScore('Royals CC', '151/8', '20 overs'),
  'Falcons CC won by 5 runs.',
  phase: MatchPhase.completed,
  id: 'weekend-cup-falcons-royals',
);

const demoTournamentTeams = [
  'Falcons CC',
  'Royals CC',
  'Titans XI',
  'Warriors XI',
];

const demoGrounds = [
  (
    name: 'Riverside Cricket Ground',
    area: 'Riverside district',
    pitch: 'Outdoor turf pitch',
    facilities: 'Practice nets, changing rooms and spectator seating',
  ),
  (
    name: 'Hillview Oval',
    area: 'Hillview district',
    pitch: 'Outdoor synthetic pitch',
    facilities: 'Floodlights and practice nets',
  ),
];

const demoDrills = [
  (
    id: 'straight-drives',
    title: 'Straight drives',
    duration: '10 min',
    instruction: 'Use underarm feeds and aim between two cones.',
  ),
  (
    id: 'line-length',
    title: 'Line and length',
    duration: '10 min',
    instruction: 'Bowl six-ball sets at a marker on a good length.',
  ),
  (
    id: 'ground-fielding',
    title: 'Ground fielding',
    duration: '5 min',
    instruction: 'Practise clean pickups and underarm returns with a partner.',
  ),
];
