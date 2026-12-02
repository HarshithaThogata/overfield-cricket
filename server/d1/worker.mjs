import { randomBytes, timingSafeEqual } from 'node:crypto';
import {
  accountDetails, cookieName, day, deriveKey, digest, normalizeContact,
  password, reject, RequestError, required, termsVersion,
} from '../account-auth.mjs';
import { cricketRoute, readCricket, writeCricket } from './cricket.mjs';
import { askCoach } from './coach.mjs';
import { changePassword, createRecoveryCode, recoverPassword } from './recovery.mjs';
import {
  moderateAccount, moderationAlerts, moderationQueue, reportListing, reviewReport, triageNextReport,
} from './moderation.mjs';

const guestAccount = { user: null, applications: [], tournaments: [], scoreboards: [] };
const authRoutes = new Set(['/api/register', '/api/login', '/api/logout', '/api/recover']);
const passwordRoutes = new Set(['/api/account/recovery-code', '/api/account/password']);
const adminContactRoute = /^\/api\/admin\/users\/(\d+)\/contact$/;
const adminStatusRoute = /^\/api\/admin\/users\/(\d+)\/status$/;
const reviewReportRoute = /^\/api\/moderation\/reports\/(\d+)$/;
const bodyLimit = 16_384;

function sessionCookie(token, maxAge, url) {
  const secure = url.protocol === 'https:' ? '; Secure' : '';
  return `${cookieName}=${token}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${maxAge}${secure}`;
}

function sessionToken(request) {
  return request.headers.get('Cookie')?.match(/(?:^|;\s*)overfield_session=([a-f0-9]{64})(?:;|$)/)?.[1];
}

async function readBody(request) {
  if (!/^application\/json(?:;|$)/i.test(request.headers.get('Content-Type') ?? '')) {
    reject(415, 'Send JSON.');
  }
  let size = 0;
  const chunks = [];
  if (request.body) {
    for await (const chunk of request.body) {
      size += chunk.byteLength;
      if (size > bodyLimit) reject(413, 'The request is too large.');
      chunks.push(chunk);
    }
  }
  let data;
  try {
    data = JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    reject(400, 'The request could not be read.');
  }
  if (!data || typeof data !== 'object' || Array.isArray(data)) reject(400, 'Send a JSON object.');
  return data;
}

function prepare(database, sql, ...values) {
  return database.prepare(sql).bind(...values);
}

async function currentUser(database, token) {
  if (!token) return null;
  return prepare(database, `
    SELECT u.id, u.username, u.name, u.contact, u.contact_type
    FROM users u JOIN sessions s ON s.user_id=u.id
    WHERE s.token_hash=? AND s.expires>? AND u.suspended_at IS NULL
  `, digest(token), Date.now()).first();
}

function moderator(user, env) {
  return Boolean(user && env.OVERFIELD_MODERATOR_USERNAME &&
    user.username === env.OVERFIELD_MODERATOR_USERNAME);
}

function requireModerator(user, env) {
  if (!user) reject(401, 'Sign in first.');
  if (!moderator(user, env)) reject(403, 'Moderator access required.');
}

async function rateLimit(limiter, key) {
  if (!(await limiter.limit({ key })).success) reject(429, 'Too many requests. Try again in a minute.');
}

async function startSession(database, user, url, existingHash = null) {
  const token = randomBytes(32).toString('hex');
  const now = Date.now();
  const [, session] = await database.batch([
    prepare(database, 'DELETE FROM sessions WHERE expires<=?', now),
    prepare(database, `
      INSERT INTO sessions(token_hash,user_id,expires)
      SELECT ?,id,? FROM users WHERE id=? AND suspended_at IS NULL
        AND (? IS NULL OR password_hash=?)
    `, digest(token), now + 7 * day, user.id, existingHash, existingHash),
  ]);
  if (!session.meta.changes) {
    if (existingHash) reject(401, 'Sign-in details are incorrect.');
    reject(403, 'This account is suspended.');
  }
  return respond({ user: accountDetails(user) }, 200, sessionCookie(token, 7 * day / 1000, url));
}

async function register(database, data, secret, url) {
  if (data.termsVersion !== termsVersion) {
    reject(400, 'Review and accept the current terms and conditions before registering.');
  }
  const name = required(data, 'name', 70);
  const contact = normalizeContact(required(data, 'contact', 254));
  if (!contact) reject(400, 'Enter a valid email or phone number with country code.');
  const salt = randomBytes(16).toString('hex');
  const hash = (await deriveKey(secret, salt, 64)).toString('hex');
  const now = new Date().toISOString();
  const record = await prepare(database, `
    INSERT INTO users(username,name,salt,password_hash,contact,contact_type,created_at,terms_version,terms_accepted_at)
    VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT DO NOTHING
    RETURNING id,username,name,contact,contact_type
  `, '~' + randomBytes(16).toString('hex'), name, salt, hash, contact.value, contact.type,
  now, termsVersion, now).first();
  if (!record) reject(409, 'That email or phone number is already registered.');
  return startSession(database, record, url);
}

async function login(database, data, secret, url) {
  const identifier = required({ identifier: data.identifier ?? data.username }, 'identifier', 254);
  const contact = normalizeContact(identifier);
  const record = await (contact
    ? prepare(database, 'SELECT * FROM users WHERE contact=?', contact.value)
    : prepare(database, 'SELECT * FROM users WHERE contact IS NULL AND username=?', identifier.toLowerCase())
  ).first();
  const hash = await deriveKey(secret, record?.salt ?? 'overfield-account-padding', 64);
  const stored = Buffer.from(record?.password_hash ?? '', 'hex');
  if (!record || stored.length !== hash.length || !timingSafeEqual(hash, stored)) {
    reject(401, 'Sign-in details are incorrect.');
  }
  if (record.suspended_at) reject(403, 'This account is suspended.');
  return startSession(database, record, url, record.password_hash);
}

async function getAccount(database, user, env) {
  if (!user) return guestAccount;
  const [applications, tournaments, scoreboards] = await database.batch([
    prepare(database, `
      SELECT a.id, t.id AS tournament_id, t.name, t.city, t.venue,
             t.date, a.team, a.status, a.decision_note, a.decided_at
      FROM applications a JOIN tournaments t ON t.id=a.tournament
      WHERE a.user_id=? ORDER BY a.created_at DESC, a.id DESC
    `, user.id),
    prepare(database, `
      SELECT id, name, city, date, status FROM tournaments
      WHERE owner=? ORDER BY date ASC, id DESC
    `, user.id),
    prepare(database, `
      SELECT id, city, venue, home, away, date, home_score, away_score, status, note, updated_at,
             outcome, start_time, coordinates, stream_url, player_of_match
      FROM matches WHERE owner=? AND deleted_at IS NULL ORDER BY updated_at DESC, id DESC
    `, user.id),
  ]);
  return {
    user: { ...accountDetails(user), ...(moderator(user, env) ? { moderator: true } : {}) },
    applications: applications.results,
    tournaments: tournaments.results,
    scoreboards: scoreboards.results,
  };
}

async function getUsers(database, searchParams, env) {
  const search = (searchParams.get('q') ?? '').trim();
  const after = Number(searchParams.get('after') ?? '0');
  if (search.length > 70 || !Number.isSafeInteger(after) || after < 0) reject(400, 'Invalid search.');
  const { results } = await prepare(database, `
    SELECT id,name,created_at,suspended_at,username
    FROM users
    WHERE id>? AND (?='' OR instr(lower(name),lower(?))>0 OR cast(id AS TEXT)=?)
    ORDER BY id LIMIT 51
  `, after, search, search, search).all();
  const users = results.slice(0, 50).map(({ username, ...account }) => ({
    ...account, moderator: moderator({ username }, env),
  }));
  return { users, next: results.length > 50 ? users.at(-1).id : null };
}

function respond(result, status = 200, cookie) {
  const headers = {
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'strict-origin-when-cross-origin',
    'X-Frame-Options': 'DENY',
  };
  if (cookie) headers['Set-Cookie'] = cookie;
  return Response.json(result, { status, headers });
}

export default {
  async scheduled(_event, env, context) {
    context.waitUntil(triageNextReport(env.DB, env.AI));
  },
  async fetch(request, env, context) {
    try {
      const url = new URL(request.url);
      const { pathname, searchParams } = url;
      const database = env.DB;
      const cricket = cricketRoute(pathname, request.method);
      const token = sessionToken(request);
      if (request.method === 'GET' && pathname === '/api/health') return respond({ ok: true });
      if (request.method === 'GET' && pathname === '/api/account') {
        return respond(await getAccount(database, await currentUser(database, token), env));
      }
      if (request.method === 'GET' && pathname === '/api/coach') {
        const user = await currentUser(database, token);
        return respond({
          available: Boolean(env.AI),
          signedIn: Boolean(user),
          ...(env.AI && env.OVERFIELD_COACH_RUNS_ON_HOST === '1' ? { runsOnHost: true } : {}),
        });
      }
      const contactRoute = adminContactRoute.exec(pathname);
      if (request.method === 'GET' && (pathname === '/api/admin/users' || contactRoute)) {
        requireModerator(await currentUser(database, token), env);
        if (!contactRoute) return respond(await getUsers(database, searchParams, env));
        const account = await prepare(database,
          'SELECT contact, contact_type FROM users WHERE id=?', Number(contactRoute[1])).first();
        if (!account) reject(404, 'Account not found.');
        return respond({ contact: account.contact, contactType: account.contact_type });
      }
      if (request.method === 'GET' && (pathname === '/api/moderation' || pathname === '/api/moderation/alerts')) {
        requireModerator(await currentUser(database, token), env);
        return respond(pathname === '/api/moderation' ? await moderationQueue(database) : await moderationAlerts(database));
      }
      if (cricket && request.method === 'GET') {
        const user = await currentUser(database, token);
        if (!user) reject(401, 'Sign in first.');
        return respond(await readCricket(database, cricket, user));
      }
      const coach = pathname === '/api/coach';
      const passwordChange = passwordRoutes.has(pathname);
      const report = pathname === '/api/reports';
      const review = reviewReportRoute.exec(pathname);
      const statusChange = adminStatusRoute.exec(pathname);
      const signedInAction = cricket || coach || passwordChange || report || review || statusChange;
      if (request.method !== 'POST' || (!signedInAction && !authRoutes.has(pathname))) reject(404, 'Page not found.');
      if (request.headers.get('Origin') !== url.origin || request.headers.get('Sec-Fetch-Site') === 'cross-site') {
        reject(403, 'Open the app on its own address before submitting.');
      }
      if (signedInAction) {
        const user = await currentUser(database, token);
        if (!user) reject(401, 'Sign in first.');
        if (review || statusChange) requireModerator(user, env);
        const key = String(user.id);
        await rateLimit(env.WRITE_LIMITER, key);
        if (report) await rateLimit(env.REPORT_LIMITER, key);
        if (passwordChange) await rateLimit(env.AUTH_LIMITER, request.headers.get('CF-Connecting-IP') ?? 'unknown');
        const data = await readBody(request);
        if (coach) return respond(await askCoach(database, env.AI, user.id, data));
        if (passwordChange) {
          return respond(pathname.endsWith('/recovery-code')
            ? await createRecoveryCode(database, user.id, token, data)
            : await changePassword(database, user.id, token, data));
        }
        if (report) {
          const result = await reportListing(database, user.id, data);
          if (env.AI) context.waitUntil(triageNextReport(database, env.AI));
          return respond(result);
        }
        if (review || statusChange) {
          const id = Number((review ?? statusChange)[1]);
          if (!Number.isSafeInteger(id) || id < 1) reject(404, 'Page not found.');
          return respond(review ? await reviewReport(database, id, user.id, data)
            : await moderateAccount(database, id, user.id, env.OVERFIELD_MODERATOR_USERNAME, data));
        }
        return respond(await writeCricket(database, cricket, user, data));
      }
      if (pathname === '/api/logout') {
        if (token) await prepare(database, 'DELETE FROM sessions WHERE token_hash=?', digest(token)).run();
        return respond({ ok: true }, 200, sessionCookie('', 0, url));
      }
      const key = request.headers.get('CF-Connecting-IP') ?? 'unknown';
      await rateLimit(env.AUTH_LIMITER, key);
      const data = await readBody(request);
      if (pathname === '/api/recover') {
        await recoverPassword(database, data);
        return respond({ ok: true }, 200, sessionCookie('', 0, url));
      }
      const secret = password(data);
      return pathname === '/api/register'
        ? await register(database, data, secret, url)
        : await login(database, data, secret, url);
    } catch (error) {
      if (error instanceof RequestError) return respond({ error: error.message }, error.status);
      console.error('Overfield Worker request failed', error.name);
      return respond({ error: 'Request failed. Try again.' }, 500);
    }
  },
};
