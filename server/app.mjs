import { createServer } from 'node:http';
import { createReadStream } from 'node:fs';
import { mkdir, readFile, realpath, stat } from 'node:fs/promises';
import { randomBytes, timingSafeEqual } from 'node:crypto';
import { BlockList, isIP, SocketAddress } from 'node:net';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { pathToFileURL } from 'node:url';
import { createCloudCoach, createCloudReportTriage, redactListing } from './cloud-coach.mjs';
import { deriveKey, day, cookieName, termsVersion, RequestError, reject, digest,
  required, optional, normalizeContact, accountDetails, password } from './account-auth.mjs';
import { choice, tournamentFields, matchDetails, score, applicationState, teamResults } from './cricket-rules.mjs';

async function body(request) {
  if (!/^application\/json(?:;|$)/i.test(request.headers['content-type'] ?? '')) {
    reject(415, 'Send JSON.');
  }
  let size = 0;
  const buffers = [];
  for await (const buffer of request) {
    size += buffer.length;
    if (size > 16_384) reject(413, 'The request is too large.');
    buffers.push(buffer);
  }
  let data;
  try { data = JSON.parse(Buffer.concat(buffers).toString('utf8')); }
  catch { reject(400, 'The request could not be read.'); }
  if (!data || typeof data !== 'object' || Array.isArray(data)) reject(400, 'Send a JSON object.');
  return data;
}

function initialize(database) {
  database.exec(`
    PRAGMA foreign_keys = ON;
    PRAGMA journal_mode = WAL;
    PRAGMA busy_timeout = 5000;
    CREATE TABLE IF NOT EXISTS users (
      id INTEGER PRIMARY KEY,
      username TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      salt TEXT NOT NULL,
      password_hash TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS recovery_codes (
      user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      code_hash TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS sessions (
      token_hash TEXT PRIMARY KEY,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      expires INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS tournaments (
      id INTEGER PRIMARY KEY,
      owner INTEGER NOT NULL REFERENCES users(id),
      name TEXT NOT NULL,
      city TEXT NOT NULL,
      venue TEXT NOT NULL,
      format TEXT NOT NULL,
      date TEXT NOT NULL,
      details TEXT NOT NULL,
      source TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open','closed')),
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS applications (
      id INTEGER PRIMARY KEY,
      tournament INTEGER NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
      user_id INTEGER NOT NULL REFERENCES users(id),
      team TEXT NOT NULL,
      contact TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','accepted','declined')),
      created_at TEXT NOT NULL,
      UNIQUE(tournament,user_id)
    );
    CREATE TABLE IF NOT EXISTS matches (
      id INTEGER PRIMARY KEY,
      owner INTEGER NOT NULL REFERENCES users(id),
      city TEXT NOT NULL,
      venue TEXT NOT NULL,
      home TEXT NOT NULL,
      away TEXT NOT NULL,
      date TEXT NOT NULL,
      home_score TEXT NOT NULL DEFAULT '',
      away_score TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'scheduled' CHECK(status IN ('scheduled','live','final')),
      note TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS scoreboard_history (
      id INTEGER PRIMARY KEY,
      match_id INTEGER NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
      home_score TEXT NOT NULL,
      away_score TEXT NOT NULL,
      status TEXT NOT NULL,
      note TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS scoreboard_history_match ON scoreboard_history(match_id, id);
    CREATE INDEX IF NOT EXISTS sessions_expires ON sessions(expires);
    CREATE INDEX IF NOT EXISTS tournaments_date ON tournaments(date);
    CREATE INDEX IF NOT EXISTS tournaments_owner_date ON tournaments(owner, date);
    CREATE INDEX IF NOT EXISTS applications_user_created ON applications(user_id, created_at);
    CREATE INDEX IF NOT EXISTS matches_updated ON matches(updated_at);
  `);
}

const media = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon', '.otf': 'font/otf', '.ttf': 'font/ttf',
};

async function serveStatic(request, response, pathname, root) {
  if (!['GET', 'HEAD'].includes(request.method)) reject(404, 'Page not found.');
  const decoded = decodeURIComponent(pathname);
  if (decoded.split('/').some((part) => part.startsWith('.')) || decoded.includes('\\')) {
    reject(404, 'Page not found.');
  }
  const candidate = path.resolve(root, '.' + (decoded === '/' ? '/index.html' : decoded));
  let file;
  let info;
  try {
    file = await realpath(candidate);
    if (!file.startsWith(root + path.sep)) reject(404, 'Page not found.');
    info = await stat(file);
  } catch (error) {
    if (error instanceof RequestError) throw error;
    reject(404, 'Page not found.');
  }
  if (!info.isFile()) reject(404, 'Page not found.');
  response.writeHead(200, {
    'Content-Type': media[path.extname(file)] ?? 'application/octet-stream',
    'Content-Length': info.size,
    'Cache-Control': 'no-cache',
  });
  if (request.method === 'HEAD') response.end();
  else createReadStream(file).on('error', () => response.destroy()).pipe(response);
}

export function createApp({
  database, webRoot, publicOrigin, cloudCoach = null, cloudTriage = null,
  moderatorIds = [], trustedProxyIps = [], coachRunsOnHost = false,
}) {
  const trustedProxies = new BlockList();
  for (const address of trustedProxyIps) {
    const version = isIP(address);
    if (!version) throw new Error('OVERFIELD_TRUSTED_PROXY_IPS requires exact IPv4 or IPv6 addresses.');
    trustedProxies.addAddress(address, version === 6 ? 'ipv6' : 'ipv4');
  }
  initialize(database);
  database.exec(`
    CREATE TABLE IF NOT EXISTS coach_requests (
      request_day TEXT NOT NULL,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      requests INTEGER NOT NULL,
      PRIMARY KEY (request_day, user_id)
    )
  `);
  const moderators = new Set(moderatorIds);
  const isModerator = user => moderators.has(user?.id);
  database.exec(`
    CREATE TABLE IF NOT EXISTS listing_reports (
      id INTEGER PRIMARY KEY,
      kind TEXT NOT NULL CHECK(kind IN ('tournament','match')),
      target_id INTEGER NOT NULL,
      reporter_id INTEGER NOT NULL REFERENCES users(id),
      reason TEXT NOT NULL,
      detail TEXT NOT NULL,
      created_at TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending'
        CHECK(status IN ('pending','dismissed','hidden','restored')),
      reviewed_at TEXT,
      reviewed_by INTEGER REFERENCES users(id)
    );
    CREATE UNIQUE INDEX IF NOT EXISTS listing_reports_pending
      ON listing_reports(kind, target_id, reporter_id) WHERE status='pending';
    CREATE TABLE IF NOT EXISTS listing_triage (
      kind TEXT NOT NULL,
      target_id INTEGER NOT NULL,
      claim TEXT NOT NULL,
      state TEXT NOT NULL CHECK(state IN ('working','ready','unavailable')),
      priority TEXT CHECK(priority IN ('normal','high')),
      summary TEXT,
      PRIMARY KEY(kind,target_id)
    );
    CREATE TABLE IF NOT EXISTS listing_triage_usage (
      day TEXT PRIMARY KEY,
      requests INTEGER NOT NULL
    );
  `);
  for (const table of ['tournaments', 'matches']) {
    if (!database.prepare(`PRAGMA table_info(${table})`).all().some(column => column.name === 'hidden_at')) {
      database.exec(`ALTER TABLE ${table} ADD COLUMN hidden_at TEXT`);
    }
  }
  const applicationColumns = new Set(database.prepare('PRAGMA table_info(applications)').all().map(column => column.name));
  if (!applicationColumns.has('decision_note')) database.exec("ALTER TABLE applications ADD COLUMN decision_note TEXT NOT NULL DEFAULT ''");
  if (!applicationColumns.has('decided_at')) database.exec('ALTER TABLE applications ADD COLUMN decided_at TEXT');
  const tournamentColumns = new Set(database.prepare('PRAGMA table_info(tournaments)').all().map(column => column.name));
  if (!tournamentColumns.has('deadline')) database.exec('ALTER TABLE tournaments ADD COLUMN deadline TEXT');
  if (!tournamentColumns.has('capacity')) database.exec('ALTER TABLE tournaments ADD COLUMN capacity INTEGER');
  if (!database.prepare('PRAGMA table_info(matches)').all().some(column => column.name === 'deleted_at')) {
    database.exec('ALTER TABLE matches ADD COLUMN deleted_at TEXT');
  }
  if (!database.prepare('PRAGMA table_info(matches)').all().some(column => column.name === 'tournament_id')) {
    database.exec('ALTER TABLE matches ADD COLUMN tournament_id INTEGER REFERENCES tournaments(id)');
  }
  if (!database.prepare('PRAGMA table_info(matches)').all().some(column => column.name === 'start_time')) {
    database.exec("ALTER TABLE matches ADD COLUMN start_time TEXT NOT NULL DEFAULT ''");
  }
  if (!database.prepare('PRAGMA table_info(matches)').all().some(column => column.name === 'coordinates')) {
    database.exec("ALTER TABLE matches ADD COLUMN coordinates TEXT NOT NULL DEFAULT ''");
  }
  if (!database.prepare('PRAGMA table_info(matches)').all().some(column => column.name === 'stream_url')) {
    database.exec("ALTER TABLE matches ADD COLUMN stream_url TEXT NOT NULL DEFAULT ''");
  }
  database.exec('BEGIN');
  try {
    for (const table of ['matches', 'scoreboard_history']) {
      if (!database.prepare(`PRAGMA table_info(${table})`).all().some(column => column.name === 'player_of_match')) {
        database.exec(`ALTER TABLE ${table} ADD COLUMN player_of_match TEXT NOT NULL DEFAULT ''`);
      }
      if (!database.prepare(`PRAGMA table_info(${table})`).all().some(column => column.name === 'outcome')) {
        database.exec(`
          ALTER TABLE ${table} ADD COLUMN outcome TEXT
            CHECK(outcome IN ('home_win','away_win','tie','no_result'))
        `);
      }
    }
    database.exec(`
      DROP TRIGGER IF EXISTS record_scoreboard_update;
      CREATE TRIGGER record_scoreboard_update
      AFTER UPDATE OF home_score, away_score, status, note, outcome, player_of_match ON matches
      WHEN OLD.home_score <> NEW.home_score OR OLD.away_score <> NEW.away_score
           OR OLD.status <> NEW.status OR OLD.note <> NEW.note OR OLD.outcome IS NOT NEW.outcome
           OR OLD.player_of_match <> NEW.player_of_match
      BEGIN
        INSERT INTO scoreboard_history(match_id,home_score,away_score,status,note,updated_at,outcome,player_of_match)
        VALUES(NEW.id,NEW.home_score,NEW.away_score,NEW.status,NEW.note,NEW.updated_at,NEW.outcome,NEW.player_of_match);
      END;
      COMMIT;
    `);
  } catch (error) {
    database.exec('ROLLBACK');
    throw error;
  }
  database.exec('CREATE INDEX IF NOT EXISTS matches_tournament ON matches(tournament_id)');
  const columns = new Set(database.prepare('PRAGMA table_info(users)').all().map((column) => column.name));
  if (!columns.has('contact')) database.exec('ALTER TABLE users ADD COLUMN contact TEXT');
  if (!columns.has('contact_type')) database.exec('ALTER TABLE users ADD COLUMN contact_type TEXT');
  if (!columns.has('created_at')) database.exec('ALTER TABLE users ADD COLUMN created_at TEXT');
  if (!columns.has('suspended_at')) database.exec('ALTER TABLE users ADD COLUMN suspended_at TEXT');
  if (!columns.has('terms_version')) database.exec('ALTER TABLE users ADD COLUMN terms_version TEXT');
  if (!columns.has('terms_accepted_at')) database.exec('ALTER TABLE users ADD COLUMN terms_accepted_at TEXT');
  database.exec(`
    CREATE TABLE IF NOT EXISTS account_moderation (
      id INTEGER PRIMARY KEY,
      account_id INTEGER NOT NULL REFERENCES users(id),
      moderator_id INTEGER NOT NULL REFERENCES users(id),
      action TEXT NOT NULL CHECK(action IN ('suspend','restore')),
      occurred_at TEXT NOT NULL
    )
  `);
  database.exec('CREATE UNIQUE INDEX IF NOT EXISTS users_contact ON users(contact) WHERE contact IS NOT NULL');
  const attempts = new Map();
  const limit = (request, bucket, max) => {
    const now = Date.now();
    // Bound memory and allow fresh attempts once an old window expires.
    if (attempts.size > 2_000) {
      for (const [key, entry] of attempts) {
        if (entry.reset <= now) attempts.delete(key);
      }
    }
    if (attempts.size > 10_000) reject(429, 'Try again later.');
    const peer = request.socket.remoteAddress;
    const forwarded = request.headers['x-forwarded-for'];
    const forwardedVersion = typeof forwarded === 'string' ? isIP(forwarded.trim()) : 0;
    let ip = peer;
    if (trustedProxyIps.length && forwardedVersion &&
        trustedProxies.check(peer, isIP(peer) === 6 ? 'ipv6' : 'ipv4')) {
      ip = new SocketAddress({
        address: forwarded.trim(),
        family: forwardedVersion === 6 ? 'ipv6' : 'ipv4',
      }).address;
      // Keep IPv4 and its IPv4-mapped IPv6 form in the same rate-limit bucket.
      if (ip.startsWith('::ffff:') && isIP(ip.slice(7)) === 4) ip = ip.slice(7);
    }
    const key = `${bucket}:${ip}`;
    let entry = attempts.get(key);
    if (!entry || entry.reset <= now) {
      entry = { count: 0, reset: now + 60_000 };
      attempts.set(key, entry);
    }
    if (++entry.count > max) reject(429, 'Too many requests. Try again in a minute.');
  };
  const get = (sql, ...values) => database.prepare(sql).get(...values);
  const all = (sql, ...values) => database.prepare(sql).all(...values);
  const run = (sql, ...values) => database.prepare(sql).run(...values);
  const now = () => new Date().toISOString();
  const secure = publicOrigin?.startsWith('https://') ?? false;
  const cookie = (value, age) =>
    `${cookieName}=${value}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${age}${secure ? '; Secure' : ''}`;
  const tokenFrom = (request) =>
    request.headers.cookie?.match(/(?:^|;\s*)overfield_session=([a-f0-9]{64})(?:;|$)/)?.[1];
  const sessionUser = (request) => {
    const token = tokenFrom(request);
    return token ? get(`
      SELECT users.id, users.username, users.name, users.contact, users.contact_type FROM sessions
      JOIN users ON users.id = sessions.user_id
      WHERE sessions.token_hash = ? AND sessions.expires > ? AND users.suspended_at IS NULL
    `, digest(token), Date.now()) : null;
  };
  function startSession(response, user) {
    const token = randomBytes(32).toString('hex');
    run('DELETE FROM sessions WHERE expires <= ?', Date.now());
    const session = run(`
      INSERT INTO sessions(token_hash,user_id,expires)
      SELECT ?, id, ? FROM users WHERE id=? AND suspended_at IS NULL
    `, digest(token), Date.now() + 7 * day, user.id);
    if (!session.changes) reject(403, 'This account is suspended.');
    response.setHeader('Set-Cookie', cookie(token, 7 * day / 1000));
    return accountDetails(user);
  }
  const accepted = "(SELECT count(*) FROM applications WHERE tournament=t.id AND status='accepted')";
  function findTournament(id) {
    const value = get(`SELECT t.*, ${accepted} AS accepted_count FROM tournaments t WHERE id=? AND hidden_at IS NULL`, id);
    if (!value) reject(404, 'Tournament not found.');
    return value;
  }

  const publicMatchFrom = `
    FROM matches m JOIN users u ON u.id=m.owner
    LEFT JOIN tournaments t ON t.id=m.tournament_id
    WHERE m.deleted_at IS NULL AND m.hidden_at IS NULL AND t.hidden_at IS NULL
  `;

  function findPublicMatch(id) {
    const match = get(`
      SELECT m.*, u.name AS scorer, t.name AS tournament_name
      ${publicMatchFrom} AND m.id=?
    `, id);
    if (!match) reject(404, 'Match not found.');
    return match;
  }

  function communityMatches(tournamentId = null, fixturesOnly = false) {
    const order = fixturesOnly
      ? "m.date ASC, m.start_time='' ASC, m.start_time ASC, m.id ASC"
      : "(m.status='live') DESC, m.updated_at DESC, m.id DESC";
    const limit = tournamentId !== null && fixturesOnly ? '' : 'LIMIT 200';
    return all(`
      SELECT m.*, u.name AS scorer, t.name AS tournament_name
      ${publicMatchFrom} AND (? IS NULL OR m.tournament_id=?)
        AND (? = 0 OR (m.status='scheduled' AND (? IS NOT NULL OR m.date>=date('now','-1 day'))))
      ORDER BY ${order} ${limit}
    `, tournamentId, tournamentId, fixturesOnly ? 1 : 0, tournamentId);
  }

  function tournamentResults(tournamentId) {
    const matches = all(`
      SELECT home, away, outcome FROM matches
      WHERE tournament_id=? AND deleted_at IS NULL AND hidden_at IS NULL AND status='final' AND outcome IS NOT NULL
      ORDER BY id
    `, tournamentId);
    return teamResults(matches);
  }

  function reserveCoachingRequest(userId) {
    const today = now().slice(0, 10);
    database.exec('BEGIN IMMEDIATE');
    try {
      run('DELETE FROM coach_requests WHERE request_day < ?', today);
      const personal = get('SELECT requests FROM coach_requests WHERE request_day=? AND user_id=?', today, userId);
      if (personal?.requests >= 12) reject(429, 'You’ve reached today’s AI Coach limit. Try a suggested drill or come back tomorrow.');
      const total = get('SELECT coalesce(sum(requests),0) AS count FROM coach_requests WHERE request_day=?', today);
      if (total.count >= 500) reject(429, 'AI Coach has reached the daily beta limit. Try a suggested drill or come back tomorrow.');
      run(`
        INSERT INTO coach_requests(request_day,user_id,requests) VALUES(?,?,1)
        ON CONFLICT(request_day,user_id) DO UPDATE SET requests=requests+1
      `, today, userId);
      database.exec('COMMIT');
    } catch (error) {
      database.exec('ROLLBACK');
      throw error;
    }
  }

  function claimReportTriage() {
    const started = now();
    const today = started.slice(0, 10);
    const stale = new Date(Date.now() - 60000).toISOString();
    database.exec('BEGIN IMMEDIATE');
    try {
      run('DELETE FROM listing_triage_usage WHERE day<?', today);
      const budget = get('SELECT requests FROM listing_triage_usage WHERE day=?', today);
      const listing = budget?.requests >= 20 ? null : get(`
        SELECT r.kind,r.target_id,
               CASE WHEN r.kind='tournament' THEN t.name || ' ' || t.details
                    ELSE m.home || ' vs ' || m.away || ' ' || m.note END AS excerpt
        FROM listing_reports r
        LEFT JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
        LEFT JOIN tournaments t ON r.kind='tournament' AND r.target_id=t.id
        LEFT JOIN matches m ON r.kind='match' AND r.target_id=m.id
        WHERE r.status='pending' AND (ai.state IS NULL OR (ai.state='working' AND ai.claim<?))
          AND ((r.kind='tournament' AND t.id IS NOT NULL AND t.hidden_at IS NULL)
            OR (r.kind='match' AND m.id IS NOT NULL AND m.deleted_at IS NULL AND m.hidden_at IS NULL))
        ORDER BY r.id LIMIT 1
      `, stale);
      if (!listing) {
        database.exec('COMMIT');
        return null;
      }
      const reasons = all(`
        SELECT reason,count(*) AS count FROM listing_reports
        WHERE kind=? AND target_id=? AND status='pending' GROUP BY reason ORDER BY reason
      `, listing.kind, listing.target_id);
      run(`
        INSERT INTO listing_triage(kind,target_id,claim,state) VALUES(?,?,?,'working')
        ON CONFLICT(kind,target_id) DO UPDATE SET claim=excluded.claim,state='working',priority=NULL,summary=NULL
      `, listing.kind, listing.target_id, started);
      run(`
        INSERT INTO listing_triage_usage(day,requests) VALUES(?,1)
        ON CONFLICT(day) DO UPDATE SET requests=requests+1
      `, today);
      database.exec('COMMIT');
      const excerpt = redactListing(listing.excerpt).slice(0, 480);
      return { ...listing, excerpt, reasons, claim: started };
    } catch (error) {
      database.exec('ROLLBACK');
      throw error;
    }
  }

  let triageBusy = false;
  async function runReportTriage() {
    if (!cloudTriage || triageBusy) return;
    triageBusy = true;
    try {
      const listing = claimReportTriage();
      if (!listing) return;
      let result;
      try {
        result = await cloudTriage({ kind: listing.kind, excerpt: listing.excerpt, reasons: listing.reasons });
      } catch {
        result = null;
      }
      run(`
        UPDATE listing_triage SET state=?,priority=?,summary=?
        WHERE kind=? AND target_id=? AND claim=?
      `, result ? 'ready' : 'unavailable', result?.priority ?? null, result?.summary ?? null,
      listing.kind, listing.target_id, listing.claim);
    } catch {
      console.error('Could not update the listing triage queue.');
    } finally {
      triageBusy = false;
    }
  }

  function reviewReport(reportId, decision, moderatorId) {
    database.exec('BEGIN IMMEDIATE');
    try {
      const report = get('SELECT * FROM listing_reports WHERE id=?', reportId);
      if (!report) reject(404, 'Report not found.');
      const reviewTime = now();
      if (decision === 'dismiss') {
        const change = run(`
          UPDATE listing_reports SET status='dismissed', reviewed_at=?, reviewed_by=?
          WHERE id=? AND status='pending'
        `, reviewTime, moderatorId, reportId);
        if (!change.changes) reject(409, 'This report has already been reviewed.');
      } else {
        const restoring = decision === 'restore';
        if (report.status !== (restoring ? 'hidden' : 'pending')) {
          reject(409, 'This report is no longer in that state.');
        }
        const table = report.kind === 'match' ? 'matches' : 'tournaments';
        const stillExists = table === 'matches' ? 'AND deleted_at IS NULL' : '';
        const change = run(`UPDATE ${table} SET hidden_at=? WHERE id=? ${stillExists}`,
          restoring ? null : reviewTime, report.target_id);
        if (!change.changes) reject(404, 'This listing is no longer available.');
        run(`
          UPDATE listing_reports SET status=?, reviewed_at=?, reviewed_by=?
          WHERE kind=? AND target_id=? AND status=?
        `, restoring ? 'restored' : 'hidden', reviewTime, moderatorId,
        report.kind, report.target_id, restoring ? 'hidden' : 'pending');
      }
      if (!get("SELECT 1 FROM listing_reports WHERE kind=? AND target_id=? AND status='pending'",
        report.kind, report.target_id)) {
        run('DELETE FROM listing_triage WHERE kind=? AND target_id=?', report.kind, report.target_id);
      }
      database.exec('COMMIT');
    } catch (error) {
      database.exec('ROLLBACK');
      throw error;
    }
  }

  function requireModerator(user) {
    if (!user) reject(401, 'Sign in first.');
    if (!isModerator(user)) reject(403, 'Moderator access required.');
  }

  function setAccountStatus(accountId, action, moderatorId) {
    if (moderators.has(accountId)) reject(403, 'Moderator accounts cannot be suspended.');
    const stamp = now();
    database.exec('BEGIN IMMEDIATE');
    try {
      const account = get('SELECT suspended_at FROM users WHERE id=?', accountId);
      if (!account) reject(404, 'Account not found.');
      const suspending = action === 'suspend';
      const changed = Boolean(account.suspended_at) !== suspending;
      if (changed) {
        run('UPDATE users SET suspended_at=? WHERE id=?', suspending ? stamp : null, accountId);
        if (suspending) run('DELETE FROM sessions WHERE user_id=?', accountId);
        run('INSERT INTO account_moderation(account_id,moderator_id,action,occurred_at) VALUES(?,?,?,?)',
          accountId, moderatorId, action, stamp);
      }
      database.exec('COMMIT');
    } catch (error) {
      database.exec('ROLLBACK');
      throw error;
    }
  }

  async function api(request, response, { pathname, searchParams }) {
    const method = request.method;
    if (method === 'GET' && pathname === '/api/health') return { ok: true };
    let user = sessionUser(request);
    if (method === 'GET' && pathname !== '/api/account' && pathname !== '/api/coach' && !user) {
      reject(401, 'Sign in first.');
    }
    const scorecardRoute = /^\/api\/matches\/(\d+)\/(history|scorecard)$/.exec(pathname);
    if (method === 'GET' && scorecardRoute) {
      const id = Number(scorecardRoute[1]);
      const match = findPublicMatch(id);
      const updates = all(`
        SELECT home_score, away_score, status, note, updated_at, outcome, player_of_match
        FROM scoreboard_history WHERE match_id=? ORDER BY id DESC LIMIT 100
      `, id);
      return scorecardRoute[2] === 'history' ? { updates } : { match, updates };
    }
    if (method === 'GET' && pathname === '/api/watch') {
      return { matches: all(`
        SELECT m.id,m.home,m.away,m.city,m.venue,m.date,m.status,m.stream_url,t.name AS tournament_name
        ${publicMatchFrom} AND m.stream_url<>''
        ORDER BY (m.status='live') DESC, (m.status='scheduled') DESC,
                 CASE WHEN m.status='scheduled' THEN m.date END,
                 m.updated_at DESC, m.id DESC LIMIT 50
      `) };
    }
    if (method === 'GET' && pathname === '/api/recognition') {
      return { matches: all(`
        SELECT m.id,m.home,m.away,m.city,m.date,m.player_of_match,t.name AS tournament_name
        ${publicMatchFrom} AND m.status='final' AND m.player_of_match<>''
        ORDER BY m.date DESC,m.id DESC LIMIT 50
      `) };
    }
    if (method === 'GET' && pathname === '/api/admin/users') {
      requireModerator(user);
      const search = (searchParams.get('q') ?? '').trim();
      const after = Number(searchParams.get('after') ?? '0');
      if (search.length > 70 || !Number.isSafeInteger(after) || after < 0) reject(400, 'Invalid search.');
      const accounts = all(`
        SELECT id,name,created_at,suspended_at
        FROM users
        WHERE id>? AND (?='' OR instr(lower(name),lower(?))>0 OR cast(id AS TEXT)=?)
        ORDER BY id LIMIT 51
      `, after, search, search, search);
      const users = accounts.slice(0, 50).map(account => ({
        ...account, moderator: moderators.has(account.id),
      }));
      return { users, next: accounts.length > 50 ? users.at(-1).id : null };
    }
    const adminContact = /^\/api\/admin\/users\/(\d+)\/contact$/.exec(pathname);
    if (method === 'GET' && adminContact) {
      requireModerator(user);
      const account = get('SELECT contact, contact_type FROM users WHERE id=?', Number(adminContact[1]));
      if (!account) reject(404, 'Account not found.');
      return { contact: account.contact, contactType: account.contact_type };
    }
    if (method === 'GET' && pathname === '/api/moderation/alerts') {
      requireModerator(user);
      return { alerts: all(`
        SELECT min(r.id) AS id, r.kind, count(*) AS reports, max(r.created_at) AS created_at,
               CASE WHEN r.kind='tournament' THEN t.name ELSE m.home || ' vs ' || m.away END AS title
        FROM listing_reports r
        LEFT JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
        LEFT JOIN tournaments t ON r.kind='tournament' AND r.target_id=t.id
        LEFT JOIN matches m ON r.kind='match' AND r.target_id=m.id
        WHERE r.status='pending'
          AND ((r.kind='tournament' AND t.id IS NOT NULL AND t.hidden_at IS NULL)
            OR (r.kind='match' AND m.id IS NOT NULL AND m.deleted_at IS NULL AND m.hidden_at IS NULL))
        GROUP BY r.kind,r.target_id
        HAVING ai.priority='high' OR sum(CASE WHEN r.reason IN ('spam','abuse') THEN 1 ELSE 0 END)>=2
        ORDER BY max(r.created_at) DESC LIMIT 50
      `) };
    }
    if (method === 'GET' && pathname === '/api/moderation') {
      if (!user) reject(401, 'Sign in first.');
      if (!isModerator(user)) reject(403, 'Moderator access required.');
      return { reports: all(`
        SELECT r.id, r.kind, r.target_id, r.reason, r.detail, r.status, r.created_at, r.reviewed_at,
               CASE WHEN r.kind='tournament' THEN t.name ELSE m.home || ' vs ' || m.away END AS title,
               CASE WHEN r.kind='tournament' THEN t.city ELSE m.city END AS city,
               ai.state AS triage_state, ai.priority AS triage_priority, ai.summary AS triage_summary
        FROM listing_reports r
        LEFT JOIN tournaments t ON r.kind='tournament' AND r.target_id=t.id
        LEFT JOIN matches m ON r.kind='match' AND r.target_id=m.id
        LEFT JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
        WHERE r.status IN ('pending','hidden')
        ORDER BY (r.status='pending') DESC, (ai.priority='high') DESC, r.id DESC LIMIT 200
      `) };
    }
    if (method === 'GET' && pathname === '/api/coach') {
      return {
        available: cloudCoach !== null,
        signedIn: user !== null,
        ...(cloudCoach && coachRunsOnHost ? { runsOnHost: true } : {}),
      };
    }
    const tournamentMatches = /^\/api\/tournaments\/(\d+)\/matches$/.exec(pathname);
    if (method === 'GET' && tournamentMatches) {
      const id = Number(tournamentMatches[1]);
      const tournament = findTournament(id);
      return {
        user: user ? { id: user.id, name: user.name } : null,
        matches: communityMatches(id),
        fixtures: communityMatches(id, true),
        accepted_teams: tournament.owner === user?.id
          ? all(`
              SELECT team FROM applications
              WHERE tournament=? AND status='accepted' ORDER BY team COLLATE NOCASE, id
            `, id).map(({ team }) => team)
          : [],
        team_results: tournamentResults(id),
      };
    }
    if (method === 'GET' && pathname === '/api/account') {
      if (!user) return { user: null, applications: [], tournaments: [], scoreboards: [] };
      return {
        user: { ...accountDetails(user), ...(isModerator(user) ? { moderator: true } : {}) },
        applications: all(`
          SELECT a.id, t.id AS tournament_id, t.name, t.city, t.venue,
                 t.date, a.team, a.status, a.decision_note, a.decided_at
          FROM applications a JOIN tournaments t ON t.id = a.tournament
          WHERE a.user_id = ? ORDER BY a.created_at DESC, a.id DESC
        `, user.id),
        tournaments: all(`
          SELECT id, name, city, date, status FROM tournaments
          WHERE owner = ? ORDER BY date ASC, id DESC
        `, user.id),
        scoreboards: all(`
          SELECT id, city, venue, home, away, date, home_score, away_score, status, note, updated_at, outcome, start_time, coordinates, stream_url, player_of_match
          FROM matches WHERE owner = ? AND deleted_at IS NULL ORDER BY updated_at DESC, id DESC
        `, user.id),
      };
    }
    if (method === 'GET' && pathname === '/api/community') {
      return {
        user: user ? { id: user.id, name: user.name, username: user.contact ? null : user.username } : null,
        tournaments: all(`
          SELECT t.*, u.name AS organizer, a.status AS application_status, ${accepted} AS accepted_count
          FROM tournaments t JOIN users u ON u.id=t.owner
          LEFT JOIN applications a ON a.tournament=t.id AND a.user_id=?
          WHERE t.hidden_at IS NULL
          ORDER BY (t.status='open') DESC, t.date ASC, t.id DESC LIMIT 200
        `, user?.id ?? 0).map(event => ({ ...event, application_state: applicationState(event) })),
        matches: communityMatches(),
        fixtures: communityMatches(null, true),
      };
    }

    if (method === 'GET' && /^\/api\/tournaments\/\d+\/applications$/.test(pathname)) {
      if (!user) reject(401, 'Sign in first.');
      const tournament = findTournament(Number(pathname.split('/')[3]));
      if (tournament.owner !== user.id) reject(403, 'Only the organizer can view applications.');
      return { applications: all(`
        SELECT a.id, a.team, a.contact, a.status, a.created_at, a.decision_note, a.decided_at, u.name AS applicant
        FROM applications a JOIN users u ON u.id=a.user_id
        WHERE a.tournament=? ORDER BY a.created_at DESC
      `, tournament.id) };
    }

    if (method !== 'POST') reject(404, 'Page not found.');
    const expectedOrigin = publicOrigin ?? `http://${request.headers.host}`;
    if (request.headers.origin !== expectedOrigin ||
        request.headers['sec-fetch-site'] === 'cross-site') {
      reject(403, 'Open the app on its own address before submitting.');
    }
    limit(request, 'writes', 120);
    const data = await body(request);
    user = sessionUser(request);

    if (pathname === '/api/register' || pathname === '/api/login') {
      limit(request, 'auth', 12);
      const secret = password(data);
      if (pathname.endsWith('/register')) {
        if (data.termsVersion !== termsVersion) {
          reject(400, 'Review and accept the current terms and conditions before registering.');
        }
        const name = required(data, 'name', 70);
        const contact = normalizeContact(required(data, 'contact', 254));
        if (!contact) reject(400, 'Enter a valid email or phone number with country code.');
        const salt = randomBytes(16).toString('hex');
        const hash = (await deriveKey(secret, salt, 64)).toString('hex');
        const record = get(`
          INSERT INTO users(username,name,salt,password_hash,contact,contact_type,created_at,terms_version,terms_accepted_at)
          VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT DO NOTHING
          RETURNING id,username,name,contact,contact_type
        `, '~' + randomBytes(16).toString('hex'), name, salt, hash, contact.value, contact.type, now(), termsVersion, now());
        if (!record) reject(409, 'That email or phone number is already registered.');
        return { user: startSession(response, record) };
      }
      const identifier = required({ identifier: data.identifier ?? data.username }, 'identifier', 254);
      const contact = normalizeContact(identifier);
      const account = contact
        ? get('SELECT * FROM users WHERE contact=?', contact.value)
        : get('SELECT * FROM users WHERE contact IS NULL AND username=?', identifier.toLowerCase());
      const hash = await deriveKey(secret, account?.salt ?? 'overfield-account-padding', 64);
      if (!account || !timingSafeEqual(hash, Buffer.from(account.password_hash, 'hex')) ||
          get('SELECT password_hash FROM users WHERE id=?', account.id)?.password_hash !== account.password_hash) {
        reject(401, 'Sign-in details are incorrect.');
      }
      return { user: startSession(response, account) };
    }
    if (pathname === '/api/recover') {
      limit(request, 'auth', 12);
      const identifier = required(data, 'identifier', 254);
      const contact = normalizeContact(identifier);
      const account = contact
        ? get('SELECT id,password_hash FROM users WHERE contact=?', contact.value)
        : get('SELECT id,password_hash FROM users WHERE contact IS NULL AND username=?', identifier.toLowerCase());
      const code = required(data, 'code', 80).toLowerCase();
      const codeHash = digest(code);
      const fail = () => reject(401, 'The sign-in details or recovery code are incorrect.');
      if (!account || !get('SELECT 1 FROM recovery_codes WHERE user_id=? AND code_hash=?', account.id, codeHash)) fail();
      const secret = password({ password: data.newPassword });
      const salt = randomBytes(16).toString('hex');
      const hash = (await deriveKey(secret, salt, 64)).toString('hex');
      database.exec('BEGIN IMMEDIATE');
      try {
        if (!run('DELETE FROM recovery_codes WHERE user_id=? AND code_hash=?', account.id, codeHash).changes) fail();
        if (!run('UPDATE users SET salt=?,password_hash=? WHERE id=? AND password_hash=?',
          salt, hash, account.id, account.password_hash).changes) fail();
        run('DELETE FROM sessions WHERE user_id=?', account.id);
        database.exec('COMMIT');
      } catch (error) {
        database.exec('ROLLBACK');
        throw error;
      }
      response.setHeader('Set-Cookie', cookie('', 0));
      return { ok: true };
    }

    if (pathname === '/api/logout') {
      const token = tokenFrom(request);
      if (token) run('DELETE FROM sessions WHERE token_hash=?', digest(token));
      response.setHeader('Set-Cookie', cookie('', 0));
      return { ok: true };
    }
    if (!user) reject(401, 'Sign in first.');

    const accountStatus = /^\/api\/admin\/users\/(\d+)\/status$/.exec(pathname);
    if (accountStatus) {
      requireModerator(user);
      const action = choice(data.action, ['suspend','restore'], 'account action');
      setAccountStatus(Number(accountStatus[1]), action, user.id);
      return { ok: true };
    }

    if (pathname === '/api/reports') {
      limit(request, 'reports', 8);
      const kind = choice(data.kind, ['tournament','match'], 'listing type');
      const targetId = data.targetId;
      if (!Number.isSafeInteger(targetId) || targetId < 1) reject(400, 'Invalid listing.');
      const target = kind === 'match' ? findPublicMatch(targetId) : findTournament(targetId);
      if (target.owner === user.id) reject(400, 'You can edit your own listing from your account.');
      const reason = choice(data.reason, ['misleading','spam','abuse','other'], 'report reason');
      const detail = optional(data, 'detail', 240);
      const report = run(`
        INSERT INTO listing_reports(kind,target_id,reporter_id,reason,detail,created_at)
        VALUES(?,?,?,?,?,?) ON CONFLICT DO NOTHING
      `, kind, targetId, user.id, reason, detail, now());
      if (!report.changes) reject(409, 'You already submitted a report for this listing.');
      void runReportTriage();
      return { ok: true };
    }

    const reviewRoute = /^\/api\/moderation\/reports\/(\d+)$/.exec(pathname);
    if (reviewRoute) {
      if (!isModerator(user)) reject(403, 'Moderator access required.');
      const decision = choice(data.decision, ['dismiss','hide','restore'], 'review action');
      reviewReport(Number(reviewRoute[1]), decision, user.id);
      return { ok: true };
    }

    if (pathname === '/api/coach') {
      if (!cloudCoach) reject(503, 'Online AI Coach is unavailable. Try a suggested drill.');
      const focus = choice(data.focus, ['batting', 'bowling'], 'practice focus');
      const question = optional(data, 'question', 400);
      reserveCoachingRequest(user.id);
      let result;
      try {
        result = await cloudCoach({ focus, question });
      } catch {
        reject(503, 'Online AI Coach could not reply. Try again or use a suggested drill.');
      }
      if (result.limited) reject(429, 'Online AI Coach is at capacity. Try again later or use a suggested drill.');
      return { answer: result.answer };
    }

    if (pathname === '/api/account/recovery-code') {
      limit(request, 'auth', 12);
      const secret = password({ password: data.currentPassword });
      const account = get('SELECT salt,password_hash FROM users WHERE id=?', user.id);
      const hash = await deriveKey(secret, account.salt, 64);
      if (!timingSafeEqual(hash, Buffer.from(account.password_hash, 'hex'))) reject(401, 'Current password is incorrect.');
      if (!sessionUser(request) || get('SELECT password_hash FROM users WHERE id=?', user.id)?.password_hash !== account.password_hash) {
        reject(401, 'Sign in again.');
      }
      const code = randomBytes(24).toString('hex');
      run(`INSERT INTO recovery_codes(user_id,code_hash) VALUES(?,?)
          ON CONFLICT(user_id) DO UPDATE SET code_hash=excluded.code_hash`, user.id, digest(code));
      return { code };
    }

    if (pathname === '/api/account/password') {
      limit(request, 'auth', 12);
      const current = password({ password: data.currentPassword });
      const next = password({ password: data.newPassword });
      if (current === next) reject(400, 'Choose a different password.');
      const account = get('SELECT salt,password_hash FROM users WHERE id=?', user.id);
      const currentHash = await deriveKey(current, account.salt, 64);
      if (!timingSafeEqual(currentHash, Buffer.from(account.password_hash, 'hex'))) {
        reject(401, 'Current password is incorrect.');
      }
      const salt = randomBytes(16).toString('hex');
      const hash = (await deriveKey(next, salt, 64)).toString('hex');
      database.exec('BEGIN IMMEDIATE');
      try {
        if (!sessionUser(request)) reject(401, 'Sign in first.');
        const update = run('UPDATE users SET salt=?,password_hash=? WHERE id=? AND password_hash=?',
          salt, hash, user.id, account.password_hash);
        if (!update.changes) reject(409, 'Password changed in another session. Sign in again.');
        run('DELETE FROM recovery_codes WHERE user_id=?', user.id);
        run('DELETE FROM sessions WHERE user_id=? AND token_hash<>?', user.id, digest(tokenFrom(request)));
        database.exec('COMMIT');
      } catch (error) {
        database.exec('ROLLBACK');
        throw error;
      }
      return { ok: true };
    }

    if (pathname === '/api/tournaments') {
      const id = run(`
        INSERT INTO tournaments(owner,name,city,venue,format,date,details,source,deadline,capacity,created_at)
        VALUES(?,?,?,?,?,?,?,?,?,?,?)
      `, user.id, ...tournamentFields(data), now()).lastInsertRowid;
      return { id };
    }

    const tournamentAction = /^\/api\/tournaments\/(\d+)\/(apply|withdraw|edit|status|applications\/\d+)$/.exec(pathname);
    if (tournamentAction) {
      const tournament = findTournament(Number(tournamentAction[1]));
      const action = tournamentAction[2];
      if (action === 'apply') {
        if (tournament.owner === user.id) reject(400, 'Organizers cannot apply to their own tournament.');
        if (applicationState(tournament) !== 'open') reject(409, 'Applications are closed or the tournament is full.');
        const result = run(`
          INSERT INTO applications(tournament,user_id,team,contact,created_at)
          VALUES(?,?,?,?,?) ON CONFLICT(tournament,user_id) DO NOTHING
        `, tournament.id, user.id, required(data, 'team', 90), required(data, 'contact', 160), now());
        if (!result.changes) reject(409, 'You already applied to this tournament.');
        return { ok: true };
      }
      if (action === 'withdraw') {
        const result = run('DELETE FROM applications WHERE tournament=? AND user_id=?', tournament.id, user.id);
        if (!result.changes) reject(404, 'Application not found.');
        return { ok: true };
      }
      if (tournament.owner !== user.id) reject(403, 'Only the organizer can make this change.');
      if (action === 'edit') {
        const fields = tournamentFields(data);
        const capacity = fields.at(-1);
        if (capacity !== null && capacity < tournament.accepted_count) reject(409, 'The limit is below the number of accepted teams.');
        run(`
          UPDATE tournaments SET name=?,city=?,venue=?,format=?,date=?,details=?,source=?,deadline=?,capacity=? WHERE id=?
        `, ...fields, tournament.id);
        return { ok: true };
      }
      if (action === 'status') {
        run('UPDATE tournaments SET status=? WHERE id=?',
          choice(data.status, ['open','closed'], 'registration status'), tournament.id);
      } else {
        const status = choice(data.status, ['pending','accepted','declined'], 'application status');
        const id = Number(action.split('/')[1]);
        const application = get('SELECT status FROM applications WHERE id=? AND tournament=?', id, tournament.id);
        if (!application) reject(404, 'Application not found.');
        if (status === 'accepted' && application.status !== 'accepted' && tournament.capacity !== null &&
            tournament.accepted_count >= tournament.capacity) reject(409, 'The tournament has reached its team limit.');
        const note = optional(data, 'note', 240);
        const result = run('UPDATE applications SET status=?, decision_note=?, decided_at=? WHERE id=? AND tournament=?',
          status, note, now(), id, tournament.id);
        if (!result.changes) reject(404, 'Application not found.');
      }
      return { ok: true };
    }

    if (pathname === '/api/matches') {
      const tournamentId = data.tournamentId ?? null;
      if (tournamentId !== null) {
        if (!Number.isSafeInteger(tournamentId) || tournamentId < 1) reject(400, 'Invalid tournament.');
        if (findTournament(tournamentId).owner !== user.id) {
          reject(403, 'Only the organizer can add scoreboards to this tournament.');
        }
      }
      const id = run(`
        INSERT INTO matches(owner,city,venue,home,away,date,start_time,coordinates,stream_url,updated_at,tournament_id)
        VALUES(?,?,?,?,?,?,?,?,?,?,?)
      `, user.id, ...matchDetails(data), now(), tournamentId).lastInsertRowid;
      return { id };
    }
    const matchAction = /^\/api\/matches\/(\d+)\/(score|details|delete)$/.exec(pathname);
    if (matchAction) {
      const match = get('SELECT owner, outcome, player_of_match FROM matches WHERE id=? AND deleted_at IS NULL', Number(matchAction[1]));
      if (!match) reject(404, 'Match not found.');
      if (match.owner !== user.id) reject(403, 'Only the match scorer can change this scoreboard.');
      if (matchAction[2] === 'details') {
        const [city, venue, home, away, matchDate, startTime, coordinates, stream] = matchDetails(data);
        run(`
          UPDATE matches SET city=?, venue=?, home=?, away=?, date=?,
            start_time=coalesce(?,start_time), coordinates=coalesce(?,coordinates), stream_url=coalesce(?,stream_url), updated_at=? WHERE id=?
        `, city, venue, home, away, matchDate, data.start_time === undefined ? null : startTime,
        data.coordinates === undefined ? null : coordinates, data.stream_url === undefined ? null : stream,
        now(), Number(matchAction[1]));
        return { ok: true };
      }
      if (matchAction[2] === 'delete') {
        run('UPDATE matches SET deleted_at=? WHERE id=?', now(), Number(matchAction[1]));
        return { ok: true };
      }
      const status = choice(data.status,['scheduled','live','final'],'match status');
      const outcome = data.outcome === undefined
        ? (status === 'final' ? match.outcome : null)
        : data.outcome === '' || data.outcome === null
          ? null
          : choice(data.outcome,['home_win','away_win','tie','no_result'],'match result');
      if (outcome !== null && status !== 'final') reject(400, 'Set the match to Final to record a result.');
      const award = data.playerOfMatch === undefined
        ? (status === 'final' ? match.player_of_match : '')
        : optional(data, 'playerOfMatch', 80);
      if (award && status !== 'final') reject(400, 'Set the match to Final to name a player of the match.');
      run('UPDATE matches SET home_score=?, away_score=?, status=?, note=?, updated_at=?, outcome=?, player_of_match=? WHERE id=?',
        score(data,'homeScore'), score(data,'awayScore'), status,
        optional(data,'note',240), now(), outcome, award, Number(matchAction[1]));
      return { ok: true };
    }
    reject(404, 'Page not found.');
  }

  const server = createServer(async (request, response) => {
    response.setHeader('X-Content-Type-Options', 'nosniff');
    response.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
    response.setHeader('X-Frame-Options', 'DENY');
    try {
      const url = new URL(request.url, 'http://localhost');
      const pathname = url.pathname;
      if (pathname.startsWith('/api/')) {
        response.setHeader('Cache-Control', 'no-store');
        response.setHeader('Content-Type', 'application/json; charset=utf-8');
        const result = await api(request, response, url);
        response.end(JSON.stringify(result));
      } else {
        await serveStatic(request, response, pathname, webRoot);
      }
    } catch (error) {
      if (response.headersSent) return response.destroy();
      const status = error instanceof RequestError ? error.status : 500;
      if (status === 500) console.error(error.message);
      response.writeHead(status, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
      });
      response.end(JSON.stringify({ error: status === 500 ? 'Request failed. Try again.' : error.message }));
    }
  });
  if (cloudTriage) {
    server.once('listening', () => {
      const timer = setInterval(() => void runReportTriage(), 30000);
      timer.unref();
      server.once('close', () => clearInterval(timer));
    });
  }
  return server;
}

if (process.argv[1] && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url) {
  const origin = process.env.OVERFIELD_PUBLIC_ORIGIN?.replace(/\/$/, '');
  const host = process.env.OVERFIELD_HOST ?? (origin ? '0.0.0.0' : '127.0.0.1');
  if (origin && new URL(origin).origin !== origin) throw new Error('Use a public origin without a path.');
  if (!['127.0.0.1','localhost','::1'].includes(host) && !origin?.startsWith('https://')) {
    throw new Error('Public binding requires OVERFIELD_PUBLIC_ORIGIN with https.');
  }
  process.umask(0o077);
  const data = path.resolve(process.env.OVERFIELD_DATA_DIR ?? 'server/data');
  await mkdir(data, { recursive: true, mode: 0o700 });
  const dataRoot = await realpath(data);
  const webRoot = await realpath(path.resolve(process.env.OVERFIELD_WEB_ROOT ?? 'build/web'));
  if (dataRoot === webRoot || dataRoot.startsWith(webRoot + path.sep)) {
    throw new Error('Choose a data directory outside the web root.');
  }
  const database = new DatabaseSync(path.join(dataRoot, 'overfield.sqlite'));
  const port = Number(process.env.PORT ?? 8090);
  const cloudOptions = {
    accountId: process.env.CLOUDFLARE_ACCOUNT_ID,
    token: process.env.CLOUDFLARE_API_TOKEN,
  };
  const cloudCoach = createCloudCoach(cloudOptions);
  const cloudTriage = createCloudReportTriage(cloudOptions);
  const moderatorSetting = process.env.OVERFIELD_MODERATOR_IDS ??
    await readFile(path.join(dataRoot, 'moderator-ids.txt'), 'utf8').catch(error => {
      if (error.code === 'ENOENT') return '';
      throw error;
    });
  const moderatorIds = moderatorSetting.split(',')
    .map(value => Number(value.trim())).filter(id => Number.isSafeInteger(id) && id > 0);
  const trustedProxyIps = (process.env.OVERFIELD_TRUSTED_PROXY_IPS ?? '')
    .split(',').map(value => value.trim()).filter(Boolean);
  createApp({ database, webRoot, publicOrigin: origin, cloudCoach, cloudTriage, moderatorIds, trustedProxyIps }).listen(port, host, () => {
    console.log(`Overfield Cricket listening on ${origin ?? `http://${host}:${port}`}`);
  });
}
