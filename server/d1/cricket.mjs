import { optional, reject, required } from '../account-auth.mjs';
import { applicationState, choice, matchDetails, score, teamResults, tournamentFields } from '../cricket-rules.mjs';

const tournamentRoute = /^\/api\/tournaments\/(\d+)\/(apply|withdraw|edit|status|matches|applications(?:\/\d+)?)$/;
const matchRoute = /^\/api\/matches\/(\d+)\/(history|scorecard|score|details|delete)$/;
const readPaths = new Set(['/api/community', '/api/watch', '/api/recognition']);
const writePaths = new Set(['/api/tournaments', '/api/matches']);
const readActions = new Set(['matches', 'applications', 'history', 'scorecard']);
const accepted = "(SELECT count(*) FROM applications WHERE tournament=t.id AND status='accepted')";
const matchSource = `
  FROM matches m JOIN users u ON u.id=m.owner
  LEFT JOIN tournaments t ON t.id=m.tournament_id
  WHERE m.deleted_at IS NULL AND m.hidden_at IS NULL AND t.hidden_at IS NULL
`;

const now = () => new Date().toISOString();
const statement = (db, sql, ...values) => db.prepare(sql).bind(...values);
const first = (db, sql, ...values) => statement(db, sql, ...values).first();
const rows = async (db, sql, ...values) => (await statement(db, sql, ...values).all()).results;
const changed = async (db, sql, ...values) => (await statement(db, sql, ...values).run()).meta.changes;

export function cricketRoute(path, method) {
  if (method !== 'GET' && method !== 'POST') return null;
  if ((method === 'GET' ? readPaths : writePaths).has(path)) return { path };
  const tournament = tournamentRoute.exec(path);
  const match = tournament ? null : matchRoute.exec(path);
  const route = tournament ?? match;
  if (!route || readActions.has(route[2]) !== (method === 'GET')) return null;
  const id = Number(route[1]);
  if (!Number.isSafeInteger(id) || id < 1) return null;
  return { kind: tournament ? 'tournament' : 'match', id, action: route[2] };
}

async function findTournament(db, id) {
  const tournament = await first(db, `SELECT t.*, ${accepted} AS accepted_count
    FROM tournaments t WHERE t.id=? AND t.hidden_at IS NULL`, id);
  if (!tournament) reject(404, 'Tournament not found.');
  return tournament;
}

function matchList(db, tournamentId = null, fixtures = false) {
  const order = fixtures
    ? "m.date ASC, m.start_time='' ASC, m.start_time ASC, m.id ASC"
    : "(m.status='live') DESC, m.updated_at DESC, m.id DESC";
  const scope = tournamentId === null ? '' : 'AND m.tournament_id=?';
  const schedule = !fixtures ? '' : tournamentId === null
    ? "AND m.status='scheduled' AND m.date>=date('now','-1 day')"
    : "AND m.status='scheduled'";
  return statement(db, `
    SELECT m.*, u.name AS scorer, t.name AS tournament_name
    ${matchSource} ${scope} ${schedule} ORDER BY ${order}
    ${tournamentId !== null && fixtures ? '' : 'LIMIT 200'}
  `, ...(tournamentId === null ? [] : [tournamentId]));
}

export async function readCricket(db, route, user) {
  const { path, kind, id, action } = route;
  if (path === '/api/community') {
    const [tournaments, matches, fixtures] = await db.batch([
      statement(db, `
        SELECT t.*, u.name AS organizer, a.status AS application_status, ${accepted} AS accepted_count
        FROM tournaments t JOIN users u ON u.id=t.owner
        LEFT JOIN applications a ON a.tournament=t.id AND a.user_id=?
        WHERE t.hidden_at IS NULL ORDER BY (t.status='open') DESC, t.date ASC, t.id DESC LIMIT 200
      `, user.id), matchList(db), matchList(db, null, true),
    ]);
    return {
      user: { id: user.id, name: user.name, username: user.contact ? null : user.username },
      tournaments: tournaments.results.map(event => ({ ...event, application_state: applicationState(event) })),
      matches: matches.results,
      fixtures: fixtures.results,
    };
  }
  if (path === '/api/watch') {
    return { matches: await rows(db, `
      SELECT m.id,m.home,m.away,m.city,m.venue,m.date,m.status,m.stream_url,t.name AS tournament_name
      ${matchSource} AND m.stream_url<>''
      ORDER BY (m.status='live') DESC, (m.status='scheduled') DESC,
        CASE WHEN m.status='scheduled' THEN m.date END, m.updated_at DESC, m.id DESC LIMIT 50
    `) };
  }
  if (path === '/api/recognition') {
    return { matches: await rows(db, `
      SELECT m.id,m.home,m.away,m.city,m.date,m.player_of_match,t.name AS tournament_name
      ${matchSource} AND m.status='final' AND m.player_of_match<>''
      ORDER BY m.date DESC,m.id DESC LIMIT 50
    `) };
  }
  if (kind === 'match') {
    const [matches, history] = await db.batch([
      statement(db, `
        SELECT m.*, u.name AS scorer, t.name AS tournament_name ${matchSource} AND m.id=?
      `, id),
      statement(db, `
        SELECT home_score, away_score, status, note, updated_at, outcome, player_of_match
        FROM scoreboard_history WHERE match_id=? ORDER BY id DESC LIMIT 100
      `, id),
    ]);
    const [match] = matches.results;
    if (!match) reject(404, 'Match not found.');
    return action === 'history' ? { updates: history.results } : { match, updates: history.results };
  }
  const tournament = await findTournament(db, id);
  if (action === 'applications') {
    if (tournament.owner !== user.id) reject(403, 'Only the organizer can view applications.');
    return { applications: await rows(db, `
      SELECT a.id,a.team,a.contact,a.status,a.created_at,a.decision_note,a.decided_at,u.name AS applicant
      FROM applications a JOIN users u ON u.id=a.user_id
      WHERE a.tournament=? ORDER BY a.created_at DESC
    `, id) };
  }
  const queries = [
    matchList(db, id), matchList(db, id, true),
    statement(db, `
      SELECT home,away,outcome FROM matches
      WHERE tournament_id=? AND deleted_at IS NULL AND hidden_at IS NULL AND status='final' AND outcome IS NOT NULL
      ORDER BY id
    `, id),
  ];
  if (tournament.owner === user.id) queries.push(statement(db, `
    SELECT team FROM applications WHERE tournament=? AND status='accepted' ORDER BY team COLLATE NOCASE,id
  `, id));
  const [matches, fixtures, results, teams] = await db.batch(queries);
  return {
    user: { id: user.id, name: user.name },
    matches: matches.results,
    fixtures: fixtures.results,
    accepted_teams: teams?.results.map(({ team }) => team) ?? [],
    team_results: teamResults(results.results),
  };
}

async function updateTournament(db, id, action, userId, data) {
  const tournament = await findTournament(db, id);
  if (action === 'apply') {
    if (tournament.owner === userId) reject(400, 'Organizers cannot apply to their own tournament.');
    const timestamp = now();
    if (applicationState(tournament, timestamp.slice(0, 10)) !== 'open') {
      reject(409, 'Applications are closed or the tournament is full.');
    }
    // Repeat the admission checks inside the write for concurrent organizer decisions.
    const result = await changed(db, `
      INSERT INTO applications(tournament,user_id,team,contact,created_at)
      SELECT t.id,?,?,?,? FROM tournaments t
      WHERE t.id=? AND t.hidden_at IS NULL AND t.status='open'
        AND (t.deadline IS NULL OR t.deadline>=?) AND (t.capacity IS NULL OR ${accepted}<t.capacity)
      ON CONFLICT(tournament,user_id) DO NOTHING
    `, userId, required(data, 'team', 90), required(data, 'contact', 160), timestamp, id, timestamp.slice(0, 10));
    if (!result) {
      if (await first(db, 'SELECT 1 FROM applications WHERE tournament=? AND user_id=?', id, userId)) {
        reject(409, 'You already applied to this tournament.');
      }
      reject(409, 'Applications are closed or the tournament is full.');
    }
    return;
  }
  if (action === 'withdraw') {
    if (!await changed(db, 'DELETE FROM applications WHERE tournament=? AND user_id=?', id, userId)) {
      reject(404, 'Application not found.');
    }
    return;
  }
  if (tournament.owner !== userId) reject(403, 'Only the organizer can make this change.');
  if (action === 'status') {
    if (!await changed(db, 'UPDATE tournaments SET status=? WHERE id=? AND hidden_at IS NULL',
      choice(data.status, ['open','closed'], 'registration status'), id)) reject(404, 'Tournament not found.');
    return;
  }
  if (action === 'edit') {
    const fields = tournamentFields(data);
    const capacity = fields.at(-1);
    const result = await changed(db, `
      UPDATE tournaments AS t SET name=?,city=?,venue=?,format=?,date=?,details=?,source=?,deadline=?,capacity=?
      WHERE id=? AND hidden_at IS NULL AND (? IS NULL OR ${accepted}<=?)
    `, ...fields, id, capacity, capacity);
    if (!result) reject(409, 'The tournament is unavailable or the limit is below the number of accepted teams.');
    return;
  }
  const applicationId = Number(action.split('/')[1]);
  if (!Number.isSafeInteger(applicationId)) reject(404, 'Application not found.');
  const status = choice(data.status, ['pending','accepted','declined'], 'application status');
  const result = await changed(db, `
    UPDATE applications SET status=?,decision_note=?,decided_at=?
    WHERE id=? AND tournament=? AND EXISTS (
      SELECT 1 FROM tournaments t WHERE t.id=? AND t.hidden_at IS NULL
        AND (?<>'accepted' OR applications.status='accepted' OR t.capacity IS NULL OR ${accepted}<t.capacity)
    )
  `, status, optional(data, 'note', 240), now(), applicationId, id, id, status);
  if (!result) {
    if (!await first(db, 'SELECT 1 FROM applications WHERE id=? AND tournament=?', applicationId, id)) {
      reject(404, 'Application not found.');
    }
    reject(409, 'The tournament is unavailable or has reached its team limit.');
  }
}

async function updateMatch(db, id, action, userId, data) {
  const match = await first(db, 'SELECT owner FROM matches WHERE id=? AND deleted_at IS NULL', id);
  if (!match) reject(404, 'Match not found.');
  if (match.owner !== userId) reject(403, 'Only the match scorer can change this scoreboard.');
  let result;
  if (action === 'details') {
    const [city, venue, home, away, date, startTime, coordinates, stream] = matchDetails(data);
    result = await changed(db, `
      UPDATE matches SET city=?,venue=?,home=?,away=?,date=?,
        start_time=coalesce(?,start_time),coordinates=coalesce(?,coordinates),stream_url=coalesce(?,stream_url),updated_at=?
      WHERE id=? AND deleted_at IS NULL
    `, city, venue, home, away, date, data.start_time === undefined ? null : startTime,
    data.coordinates === undefined ? null : coordinates, data.stream_url === undefined ? null : stream, now(), id);
  } else if (action === 'delete') {
    result = await changed(db, 'UPDATE matches SET deleted_at=? WHERE id=? AND deleted_at IS NULL', now(), id);
  } else {
    const status = choice(data.status, ['scheduled','live','final'], 'match status');
    const outcome = data.outcome == null || data.outcome === '' ? null
      : choice(data.outcome, ['home_win','away_win','tie','no_result'], 'match result');
    const award = optional(data, 'playerOfMatch', 80);
    if (outcome && status !== 'final') reject(400, 'Set the match to Final to record a result.');
    if (award && status !== 'final') reject(400, 'Set the match to Final to name a player of the match.');
    result = await changed(db, `
      UPDATE matches SET home_score=?,away_score=?,status=?,note=?,updated_at=?,
        outcome=CASE WHEN ? THEN outcome ELSE ? END,
        player_of_match=CASE WHEN ? THEN player_of_match ELSE ? END
      WHERE id=? AND deleted_at IS NULL
    `, score(data, 'homeScore'), score(data, 'awayScore'), status, optional(data, 'note', 240), now(),
    Number(status === 'final' && data.outcome === undefined), outcome,
    Number(status === 'final' && data.playerOfMatch === undefined), award, id);
  }
  if (!result) reject(404, 'Match not found.');
}

export async function writeCricket(db, route, user, data) {
  const { path, kind, id, action } = route;
  if (path === '/api/tournaments') {
    return first(db, `
      INSERT INTO tournaments(owner,name,city,venue,format,date,details,source,deadline,capacity,created_at)
      VALUES(?,?,?,?,?,?,?,?,?,?,?) RETURNING id
    `, user.id, ...tournamentFields(data), now());
  }
  if (path === '/api/matches') {
    const tournamentId = data.tournamentId ?? null;
    if (tournamentId !== null) {
      if (!Number.isSafeInteger(tournamentId) || tournamentId < 1) reject(400, 'Invalid tournament.');
      if ((await findTournament(db, tournamentId)).owner !== user.id) {
        reject(403, 'Only the organizer can add scoreboards to this tournament.');
      }
    }
    const match = await first(db, `
      INSERT INTO matches(owner,city,venue,home,away,date,start_time,coordinates,stream_url,updated_at,tournament_id)
      SELECT ?,?,?,?,?,?,?,?,?,?,?
      WHERE ? IS NULL OR EXISTS(SELECT 1 FROM tournaments WHERE id=? AND owner=? AND hidden_at IS NULL)
      RETURNING id
    `, user.id, ...matchDetails(data), now(), tournamentId, tournamentId, tournamentId, user.id);
    if (!match) reject(404, 'Tournament not found.');
    return match;
  }
  if (kind === 'tournament') await updateTournament(db, id, action, user.id, data);
  else await updateMatch(db, id, action, user.id, data);
  return { ok: true };
}
