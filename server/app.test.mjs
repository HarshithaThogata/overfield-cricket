import assert from 'node:assert/strict';
import { createHash, scryptSync } from 'node:crypto';
import { test } from 'node:test';
import { tmpdir } from 'node:os';
import { mkdtemp, rm } from 'node:fs/promises';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { createApp } from './app.mjs';
import { createCloudCoach, createCloudReportTriage } from './cloud-coach.mjs';

test('Hosted sign-in keeps separate limits for visitors behind a trusted proxy', async (t) => {
  const publicOrigin = 'https://overfield.example.test';
  async function open(trustedProxyIps) {
    const database = new DatabaseSync(':memory:');
    const server = createApp({ database, webRoot: tmpdir(), publicOrigin, trustedProxyIps });
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    t.after(async () => {
      await new Promise(resolve => server.close(resolve));
      database.close();
    });
    return async function post(route, forwarded, data, origin = publicOrigin) {
      const response = await fetch('http://127.0.0.1:' + server.address().port + route, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Origin: origin, 'X-Forwarded-For': forwarded },
        body: JSON.stringify(data),
      });
      return { status: response.status, cookie: response.headers.get('set-cookie'), json: await response.json() };
    };
  }

  const login = { identifier: 'nobody@example.test', password: 'short' };
  const proxy = await open(['127.0.0.1']);
  for (let i = 0; i < 12; i++) {
    const forwarded = i % 2 === 0 ? '192.0.2.12' : '::ffff:c000:20c';
    assert.equal((await proxy('/api/login', forwarded, login)).status, 400);
  }
  assert.equal((await proxy('/api/login', '192.0.2.12', login)).status, 429);
  assert.equal((await proxy('/api/login', '192.0.2.13', login)).status, 400);
  const registration = {
    contact: 'beta@example.test', name: 'Beta player',
    password: 'temporary-test-password', termsVersion: '2026-11-29',
  };
  assert.equal((await proxy('/api/register', '192.0.2.13', registration, 'https://wrong.example.test')).status, 403);
  const registered = await proxy('/api/register', '192.0.2.13', registration);
  assert.equal(registered.status, 200, JSON.stringify(registered.json));
  assert.match(registered.cookie, /; Secure(?:;|$)/);
  assert.match(registered.cookie, /; HttpOnly(?:;|$)/);

  for (let i = 0; i < 12; i++) {
    assert.equal((await proxy('/api/login', '192.0.2.13, 192.0.2.' + i, login)).status, 400);
  }
  assert.equal((await proxy('/api/login', '192.0.2.14, 192.0.2.15', login)).status, 429);

  const direct = await open(['192.0.2.1']);
  for (let i = 0; i < 12; i++) {
    assert.equal((await direct('/api/login', '192.0.2.' + i, login)).status, 400);
  }
  assert.equal((await direct('/api/login', '192.0.2.33', login)).status, 429);
});

test('New players can publish, apply, review, and read real city scoreboards', async (t) => {
  const directory = await mkdtemp(path.join(tmpdir(), 'overfield-test-'));
  const file = path.join(directory, 'test.sqlite');
  const database = new DatabaseSync(file);
  const server = createApp({ database, webRoot: directory });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => {
    await new Promise((resolve) => server.close(resolve));
    database.close();
    await rm(directory, { recursive: true, force: true });
  });
  const origin = `http://127.0.0.1:${server.address().port}`;

  async function request(route, { data, cookie, status = 200, requestOrigin = origin } = {}) {
    const response = await fetch(origin + route, {
      method: data === undefined ? 'GET' : 'POST',
      headers: {
        ...(data === undefined ? {} : { 'Content-Type': 'application/json', Origin: requestOrigin }),
        ...(cookie ? { Cookie: cookie } : {}),
      },
      body: data === undefined ? undefined : JSON.stringify(data),
    });
    const json = await response.json();
    assert.equal(response.status, status, JSON.stringify(json));
    return { json, cookie: response.headers.get('set-cookie')?.split(';')[0] };
  }
  const account = (contact, name = 'Player') => ({ contact, name, password: 'test-password-with-length', termsVersion: '2026-11-29' });
  for (const route of ['/api/community', '/api/watch', '/api/recognition',
    '/api/matches/1/scorecard', '/api/matches/1/history', '/api/tournaments/1/matches']) {
    await request(route, { status: 401 });
  }
  await request('/api/register', {
    data: { ...account('pending@example.test'), termsVersion: undefined },
    status: 400,
  });
  const organizerEmail = 'organizer@example.com';
  const captainPhone = '+14155552671';
  const organizer = (await request('/api/register', { data: account(' Organizer@Example.COM ', 'Ravi') })).cookie;
  assert.deepEqual((await request('/api/coach', { cookie: organizer })).json, { available: false, signedIn: true });
  await request('/api/coach', { data: { focus: 'batting' }, cookie: organizer, status: 503 });
  assert.equal(database.prepare('SELECT terms_version FROM users WHERE id=1').get().terms_version, '2026-11-29');
  assert.ok(database.prepare('SELECT terms_accepted_at FROM users WHERE id=1').get().terms_accepted_at);
  assert.deepEqual((await request('/api/community', { cookie: organizer })).json.matches, []);
  const captain = (await request('/api/register', { data: account('+1 (415) 555-2671', 'Sana') })).cookie;
  assert.ok(organizer && captain);
  await request('/api/register', {
    data: { name: 'Third Player', username: 'new_player', password: 'test-password-with-length' },
    status: 400,
  });
  await request('/api/register', { data: account('player@'), status: 400 });
  await request('/api/register', { data: account('415 555 2671'), status: 400 });
  await request('/api/register', { data: account('ORGANIZER@example.com'), status: 409 });
  await request('/api/register', { data: account(captainPhone), status: 409 });
  await request('/api/login', {
    data: { identifier: captainPhone, password: 'wrong-password' },
    status: 401,
  });
  const emailLogin = await request('/api/login', {
    data: { identifier: ' Organizer@Example.COM ', password: 'test-password-with-length' },
  });
  assert.ok(emailLogin.cookie);
  assert.equal((await request('/api/account', { cookie: emailLogin.cookie })).json.user.contact, organizerEmail);
  const phoneLogin = await request('/api/login', {
    data: { identifier: '+1 (415) 555-2671', password: 'test-password-with-length' },
  });
  assert.ok(phoneLogin.cookie);
  assert.equal((await request('/api/account', { cookie: phoneLogin.cookie })).json.user.contact, captainPhone);

  const fields = {
    name: 'City Tournament', city: 'Pune', venue: 'Central Ground',
    date: '2027-05-09', format: 'T20', details: 'Applications open.',
    source: 'https://example.com/registration', deadline: '2027-05-01', capacity: '1',
  };
  await request('/api/tournaments', { data: fields, status: 401 });
  await request('/api/tournaments', {
    data: fields, cookie: organizer, requestOrigin: 'https://example.invalid', status: 403,
  });
  await request('/api/tournaments', { data: {...fields, deadline: '2027-05-10'}, cookie: organizer, status: 400 });
  const tournament = (await request('/api/tournaments', { data: fields, cookie: organizer })).json.id;
  const event = `/api/tournaments/${tournament}`;
  await request(event + '/edit', { data: fields, cookie: captain, status: 403 });
  await request(event + '/edit', { data: { ...fields, details: 'Updated venue instructions.' }, cookie: organizer });
  const application = { team: 'City XI', contact: 'captain@example.com' };
  await request(event + '/apply', { data: application, cookie: captain });
  await request(event + '/apply', { data: application, cookie: captain, status: 409 });
  await request(event + '/applications', { cookie: captain, status: 403 });
  const captainView = (await request('/api/community', { cookie: captain })).json;
  assert.equal(captainView.tournaments[0].application_status, 'pending');
  assert.equal(captainView.tournaments[0].details, 'Updated venue instructions.');
  assert.equal(captainView.user.contact, undefined);
  assert.equal(captainView.user.contactType, undefined);
  const community = JSON.stringify((await request('/api/community', { cookie: captain })).json);
  assert.ok(!community.includes(application.contact));
  assert.ok(!community.includes(organizerEmail));
  assert.ok(!community.includes(captainPhone));
  const teamChoices = async (cookie) => (await request(event + '/matches', { cookie })).json.accepted_teams;
  assert.deepEqual(await teamChoices(organizer), []);
  const review = (await request(event + '/applications', { cookie: organizer })).json.applications[0];
  assert.equal(review.contact, application.contact);
  const decisionNote = 'Please arrive before the captains meeting.';
  await request(event + '/applications/' + review.id, {
    data: { status: 'accepted', note: decisionNote }, cookie: captain, status: 403,
  });
  await request(event + '/applications/' + review.id, {
    data: { status: 'accepted', note: decisionNote }, cookie: organizer,
  });
  assert.ok(!JSON.stringify((await request('/api/community', { cookie: captain })).json).includes(decisionNote));
  assert.equal((await request('/api/community', { cookie: captain })).json.tournaments[0].application_status, 'accepted');
  assert.equal((await request('/api/community', { cookie: captain })).json.tournaments[0].application_state, 'full');
  assert.equal((await request('/api/community', { cookie: captain })).json.tournaments[0].accepted_count, 1);
  assert.deepEqual(await teamChoices(organizer), [application.team]);
  assert.deepEqual(await teamChoices(captain), []);
  await request(event + '/matches', { status: 401 });
  assert.ok(!JSON.stringify((await request(event + '/matches', { cookie: organizer })).json).includes(application.contact));
  const captainAccount = (await request('/api/account', { cookie: captain })).json;
  assert.equal(captainAccount.user.username, null);
  assert.equal(captainAccount.user.contact, captainPhone);
  assert.equal(captainAccount.user.contactType, 'phone');
  assert.deepEqual(captainAccount.tournaments, []);
  assert.equal(captainAccount.applications.length, 1);
  assert.equal(captainAccount.applications[0].tournament_id, tournament);
  assert.equal(captainAccount.applications[0].name, fields.name);
  assert.equal(captainAccount.applications[0].status, 'accepted');
  assert.equal(captainAccount.applications[0].decision_note, decisionNote);
  assert.ok(Date.parse(captainAccount.applications[0].decided_at));
  assert.ok(!JSON.stringify(captainAccount).includes(application.contact));
  const organizerAccount = (await request('/api/account', { cookie: organizer })).json;
  assert.equal(organizerAccount.user.username, null);
  assert.equal(organizerAccount.user.contact, organizerEmail);
  assert.equal(organizerAccount.user.contactType, 'email');
  assert.deepEqual(organizerAccount.applications, []);
  assert.equal(organizerAccount.tournaments.length, 1);
  assert.equal(organizerAccount.tournaments[0].id, tournament);
  assert.deepEqual((await request('/api/account')).json, { user: null, applications: [], tournaments: [], scoreboards: [] });
  await request(event + '/apply', { data: application, cookie: organizer, status: 400 });
  await request(event + '/withdraw', { data: {}, cookie: captain });
  assert.deepEqual(await teamChoices(organizer), []);
  await request(event + '/edit', { data: {...fields, deadline: '2000-01-01'}, cookie: organizer });
  assert.equal((await request('/api/community', { cookie: captain })).json.tournaments[0].application_state, 'deadline');
  await request(event + '/apply', { data: application, cookie: captain, status: 409 });
  await request(event + '/status', { data: { status: 'closed' }, cookie: organizer });
  await request(event + '/apply', { data: application, cookie: captain, status: 409 });

  const fixture = {home:'Home XI',away:'Visitors',venue:'Central Ground',city:'Pune',date:'2027-05-09'};
  await request('/api/matches', { data: {...fixture, tournamentId:tournament}, cookie: captain, status:403 });
  await request('/api/matches', {
    data: { ...fixture, tournamentId: tournament, start_time: '24:00' }, cookie: organizer, status: 400,
  });
  await request('/api/matches', {
    data: { ...fixture, coordinates: '91, 73.8567' }, cookie: organizer, status: 400,
  });
  await request('/api/matches', {
    data: { ...fixture, stream_url:'http://example.test/video' }, cookie: organizer, status:400,
  });
  const stream = 'https://example.test/watch/cup';
  const match = (await request('/api/matches', {
    data: {...fixture, tournamentId:tournament, start_time:'09:30', coordinates:'18.5204, 73.8567', stream_url:stream}, cookie: organizer,
  })).json.id;
  assert.equal((await request('/api/watch', { cookie: captain })).json.matches[0].stream_url, stream);
  const linked = (await request('/api/tournaments/' + tournament + '/matches', { cookie: captain })).json.matches;
  assert.equal(linked[0].id, match);
  assert.equal(linked[0].tournament_name, fields.name);
  assert.equal(linked[0].coordinates, '18.5204, 73.8567');
  const timeUnknown = (await request('/api/matches', {
    data: { ...fixture, tournamentId:tournament }, cookie: organizer,
  })).json.id;
  const earlierDate = (await request('/api/matches', {
    data: { ...fixture, tournamentId:tournament, date:'2027-05-08', start_time:'17:00' }, cookie: organizer,
  })).json.id;
  const fixtures = async () => (await request(event + '/matches', { cookie: captain })).json.fixtures;
  assert.deepEqual((await fixtures()).map(item => [item.id, item.start_time]), [
    [earlierDate, '17:00'], [match, '09:30'], [timeUnknown, ''],
  ]);
  for (const id of [earlierDate, timeUnknown]) {
    await request(`/api/matches/${id}/delete`, { data: {}, cookie: organizer });
  }
  const scoreRoute = `/api/matches/${match}/score`;
  const innings = { status: 'live', homeScore: '145/4 (18.2 ov)', awayScore: '', note: 'First innings' };
  await request(scoreRoute, { data: innings, cookie: captain, status: 403 });
  await request(scoreRoute, { data: { ...innings, homeScore: '145/4 (18.6 ov)' }, cookie: organizer, status: 400 });
  await request(scoreRoute, { data: innings, cookie: organizer });
  const publicMatch = (await request('/api/community', { cookie: captain })).json.matches[0];
  assert.equal(publicMatch.home_score, innings.homeScore);
  assert.equal(publicMatch.status, 'live');
  const ownerAccount = (await request('/api/account', { cookie: organizer })).json;
  assert.equal(ownerAccount.scoreboards[0].id, match);
  assert.equal(ownerAccount.scoreboards[0].home_score, innings.homeScore);
  assert.equal(ownerAccount.scoreboards[0].start_time, '09:30');
  assert.deepEqual(await fixtures(), []);
  assert.deepEqual((await request('/api/account', { cookie: captain })).json.scoreboards, []);
  await request('/api/recover/send', { data: { identifier: captainPhone }, status: 401 });
  const reopened = new DatabaseSync(file);
  try {
    assert.equal(reopened.prepare('SELECT home_score FROM matches WHERE id=?').get(match).home_score, innings.homeScore);
  } finally {
    reopened.close();
  }
  const detailsRoute = '/api/matches/' + match + '/details';
  const corrected = {home:'Home XI',away:'Visitors',venue:'Second Ground',city:'Pune',date:'2027-05-10'};
  await request(detailsRoute, {data: corrected,cookie: captain,status:403});
  await request(detailsRoute, {data: corrected,cookie: organizer});
  const correctedMatch = (await request('/api/community', { cookie: captain })).json.matches[0];
  assert.equal(correctedMatch.venue, corrected.venue);
  assert.equal(correctedMatch.home_score, innings.homeScore);
  assert.equal(correctedMatch.start_time, '09:30');
  assert.equal(correctedMatch.coordinates, '18.5204, 73.8567');
  await request(detailsRoute, {data: {...corrected, start_time:'16:45'}, cookie: organizer});
  assert.equal((await request('/api/community', { cookie: captain })).json.matches[0].start_time, '16:45');
  await request(detailsRoute, {data: {...corrected, start_time:''}, cookie: organizer});
  assert.equal((await request('/api/community', { cookie: captain })).json.matches[0].start_time, '');
  const historyRoute = '/api/matches/' + match + '/history';
  await request(scoreRoute, { data: innings, cookie: organizer });
  assert.equal((await request(historyRoute, { cookie: captain })).json.updates.length, 1);
  await request(scoreRoute, { data: {...innings, note: 'Innings break'}, cookie: organizer });
  const history = (await request(historyRoute, { cookie: captain })).json.updates;
  assert.deepEqual(history.map(update => update.note), ['Innings break', innings.note]);
  assert.equal(history[0].home_score, innings.homeScore);
  const finalScore = { ...innings, status: 'final', outcome: 'away_win' };
  await request(scoreRoute, { data: { ...innings, playerOfMatch: 'A. Kumar' }, cookie: organizer, status: 400 });
  await request(scoreRoute, { data: { ...innings, outcome: 'tie' }, cookie: organizer, status: 400 });
  await request(scoreRoute, { data: { ...finalScore, outcome: 'invalid' }, cookie: organizer, status: 400 });
  await request(scoreRoute, { data: finalScore, cookie: captain, status: 403 });
  await request(scoreRoute, { data: { ...finalScore, playerOfMatch: 'A. Kumar' }, cookie: organizer });
  assert.equal((await request('/api/recognition', { cookie: captain })).json.matches[0].player_of_match, 'A. Kumar');
  assert.equal((await request('/api/watch', { cookie: captain })).json.matches[0].status, 'final');
  assert.equal((await request(historyRoute, { cookie: captain })).json.updates[0].player_of_match, 'A. Kumar');
  const finalWithoutOutcome = { ...innings, status: 'final' };
  await request(scoreRoute, { data: finalWithoutOutcome, cookie: organizer });
  assert.equal((await request(event + '/matches', { cookie: captain })).json.matches[0].outcome, 'away_win');
  assert.equal((await request('/api/account', { cookie: organizer })).json.scoreboards[0].outcome, 'away_win');
  await request(scoreRoute, { data: { ...finalScore, outcome: 'no_result' }, cookie: organizer });
  assert.deepEqual(
    (await request(historyRoute, { cookie: captain })).json.updates.slice(0, 2).map(update => update.outcome),
    ['no_result', 'away_win'],
  );
  await request(scoreRoute, { data: innings, cookie: organizer });
  assert.equal((await request(event + '/matches', { cookie: captain })).json.matches[0].outcome, null);
  assert.deepEqual((await request('/api/recognition', { cookie: captain })).json.matches, []);
  assert.deepEqual((await request(event + '/matches', { cookie: captain })).json.team_results, []);
  await request(scoreRoute, { data: { ...finalScore, outcome: 'tie' }, cookie: organizer });
  const rematch = (await request('/api/matches', {
    data: { ...fixture, home: 'Visitors', away: 'home xi', tournamentId: tournament }, cookie: organizer,
  })).json.id;
  const unrelated = (await request('/api/matches', {
    data: { ...fixture, away: 'Unlinked XI' }, cookie: organizer,
  })).json.id;
  for (const id of [rematch, unrelated]) {
    await request(`/api/matches/${id}/score`, { data: finalScore, cookie: organizer });
  }
  const results = async () => (await request(event + '/matches', { cookie: captain })).json.team_results;
  assert.deepEqual(await results(), [
    { team: 'Home XI', matches: 2, wins: 1, losses: 0, ties: 1, no_results: 0 },
    { team: 'Visitors', matches: 2, wins: 0, losses: 1, ties: 1, no_results: 0 },
  ]);
  await request(scoreRoute, { data: { ...finalScore, outcome: 'no_result' }, cookie: organizer });
  await request(`/api/matches/${rematch}/delete`, { data: {}, cookie: organizer });
  await request(`/api/matches/${unrelated}/delete`, { data: {}, cookie: organizer });
  assert.deepEqual(await results(), [
    { team: 'Home XI', matches: 1, wins: 0, losses: 0, ties: 0, no_results: 1 },
    { team: 'Visitors', matches: 1, wins: 0, losses: 0, ties: 0, no_results: 1 },
  ]);
  const removeRoute = `/api/matches/${match}/delete`;
  await request(removeRoute, { data: {}, cookie: captain, status: 403 });
  await request(removeRoute, { data: {}, cookie: organizer });
  assert.deepEqual((await request('/api/watch', { cookie: captain })).json.matches, []);
  assert.deepEqual(await results(), []);
  assert.deepEqual((await request('/api/community', { cookie: captain })).json.matches, []);
  assert.deepEqual((await request('/api/account', { cookie: organizer })).json.scoreboards, []);
  await request(scoreRoute, { data: innings, cookie: organizer, status: 404 });
  await request(historyRoute, { status: 404, cookie: captain });
  await request('/api/logout', { data: {}, cookie: captain });
  await request('/api/community', { cookie: captain, status: 401 });
});


test('Online coaching requires a session and enforces daily limits on the free backend', async (t) => {
  const directory = await mkdtemp(path.join(tmpdir(), 'overfield-coach-test-'));
  const database = new DatabaseSync(':memory:');
  let cloudCalls = 0;
  const cloudCoach = createCloudCoach({
    accountId: '0123456789abcdef0123456789abcdef',
    token: 'test-token',
    fetcher: async (url, options) => {
      cloudCalls++;
      assert.equal(new URL(url).hostname, 'api.cloudflare.com');
      assert.match(url, /\/ai\/run\/@cf\/meta\/llama-3.2-3b-instruct$/);
      assert.equal(options.headers.Authorization, 'Bearer test-token');
      const input = JSON.parse(options.body);
      assert.equal(input.max_tokens, 180);
      assert.equal(input.messages[1].content, 'Practice focus: batting. Question: A footwork drill?');
      return Response.json({ success: true, result: { response: 'Play six balanced shadow drives.' } });
    },
  });
  const server = createApp({ database, webRoot: directory, cloudCoach });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => {
    await new Promise((resolve) => server.close(resolve));
    database.close();
    await rm(directory, { recursive: true, force: true });
  });
  const origin = `http://127.0.0.1:${server.address().port}`;
  const coachPath = '/api/coach';
  async function post(route, data, cookie, requestOrigin = origin) {
    return fetch(origin + route, {
      method: 'POST',
      headers: { Origin: requestOrigin, 'Content-Type': 'application/json', ...(cookie && { Cookie: cookie }) },
      body: JSON.stringify(data),
    });
  }
  async function register(contact) {
    const response = await post('/api/register', { contact, name: 'Coaching Tester', password: 'test-password-with-length', termsVersion: '2026-11-29' });
    assert.equal(response.status, 200);
    return response.headers.get('set-cookie').split(';')[0];
  }
  assert.deepEqual(await (await fetch(origin + coachPath)).json(), { available: true, signedIn: false });
  const question = { focus: 'batting', question: 'A footwork drill?' };
  assert.equal((await post(coachPath, question)).status, 401);
  const cookie = await register('coach@example.test');
  assert.deepEqual(await (await fetch(origin + coachPath, { headers: { Cookie: cookie } })).json(),
    { available: true, signedIn: true });
  assert.equal((await post(coachPath, question, cookie, 'https://other.example')).status, 403);
  assert.equal((await post(coachPath, {...question, question: 'a'.repeat(401)}, cookie)).status, 400);
  const replies = await Promise.all(Array.from({ length: 13 }, () => post(coachPath, question, cookie)));
  assert.equal(replies.filter(reply => reply.status === 429).length, 1);
  assert.equal(cloudCalls, 12);
  assert.deepEqual(await replies.find(reply => reply.ok).json(), { answer: 'Play six balanced shadow drives.' });
  const nextCookie = await register('second-coach@example.test');
  const firstUser = database.prepare('SELECT id FROM users WHERE contact=?').get('coach@example.test');
  database.prepare('UPDATE coach_requests SET requests=500 WHERE user_id=?').run(firstUser.id);
  assert.equal((await post(coachPath, question, nextCookie)).status, 429);
  assert.equal(cloudCalls, 12);
});

test('Listing reports require sign-in and moderators can hide and restore public listings', async (t) => {
  const directory = await mkdtemp(path.join(tmpdir(), 'overfield-reports-test-'));
  const database = new DatabaseSync(':memory:');
  const server = createApp({ database, webRoot: directory, moderatorIds: [1] });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => {
    await new Promise(resolve => server.close(resolve));
    database.close();
    await rm(directory, { recursive: true, force: true });
  });
  const origin = `http://127.0.0.1:${server.address().port}`;
  async function request(route, { data, cookie, status = 200 } = {}) {
    const response = await fetch(origin + route, {
      method: data === undefined ? 'GET' : 'POST',
      headers: {
        ...(data === undefined ? {} : { 'Content-Type': 'application/json', Origin: origin }),
        ...(cookie ? { Cookie: cookie } : {}),
      },
      body: data === undefined ? undefined : JSON.stringify(data),
    });
    const result = await response.json();
    assert.equal(response.status, status, JSON.stringify(result));
    return { result, cookie: response.headers.get('set-cookie')?.split(';')[0] };
  }
  async function register(contact, name) {
    return (await request('/api/register', {
      data: { contact, name, termsVersion: '2026-11-29', password: 'test-password-with-length' },
    })).cookie;
  }
  const moderator = await register('moderator@example.test', 'Moderator');
  const organizer = await register('organizer@example.test', 'Organizer');
  const reporter = await register('reporter@example.test', 'Reporter');
  assert.equal((await request('/api/account', { cookie: moderator })).result.user.moderator, true);
  assert.equal((await request('/api/account', { cookie: organizer })).result.user.moderator, undefined);
  const event = (await request('/api/tournaments', {
    data: { name:'City Cup', city:'Pune', venue:'Park', date:'2090-01-01', format:'T20', details:'Open for entries.' },
    cookie: organizer,
  })).result.id;
  const match = (await request('/api/matches', {
    data: { home:'City XI', away:'Park XI', city:'Pune', venue:'Park', date:'2090-01-01', tournamentId:event },
    cookie: organizer,
  })).result.id;
  const scorecard = `/api/matches/${match}/scorecard`;
  assert.equal((await request(scorecard, { cookie: reporter })).result.match.home, 'City XI');
  assert.equal((await request('/api/community', { cookie: reporter })).result.fixtures[0].id, match);
  const listingReport = { kind:'tournament', targetId:event, reason:'misleading', detail:'Dates conflict.' };
  await request('/api/reports', { data:listingReport, status:401 });
  await request('/api/reports', { data:listingReport, cookie:organizer, status:400 });
  await request('/api/reports', { data:listingReport, cookie:reporter });
  await request('/api/reports', { data:listingReport, cookie:reporter, status:409 });
  await request('/api/moderation', { status:401 });
  await request('/api/moderation', { cookie:reporter, status:403 });
  const report = (await request('/api/moderation', { cookie:moderator })).result.reports[0];
  assert.equal(report.detail, 'Dates conflict.');
  assert.equal(report.reporter_id, undefined);
  const review = `/api/moderation/reports/${report.id}`;
  await request(review, { data:{ decision:'hide' }, cookie:reporter, status:403 });
  await request(review, { data:{ decision:'hide' }, cookie:moderator });
  assert.deepEqual((await request('/api/community', { cookie: reporter })).result.matches, []);
  assert.deepEqual((await request('/api/community', { cookie: reporter })).result.tournaments, []);
  await request(scorecard, { status:404, cookie: reporter });
  await request(`/api/tournaments/${event}/matches`, { status:404, cookie: reporter });
  await request(review, { data:{ decision:'restore' }, cookie:moderator });
  assert.equal((await request(scorecard, { cookie: reporter })).result.match.id, match);
  await request('/api/reports', {
    data:{ ...listingReport, kind:'match', targetId:match }, cookie:reporter,
  });
  const matchReport = (await request('/api/moderation', { cookie:moderator })).result.reports[0];
  const matchReview = `/api/moderation/reports/${matchReport.id}`;
  await request(matchReview, { data:{ decision:'dismiss' }, cookie:moderator });
  assert.deepEqual((await request('/api/moderation', { cookie:moderator })).result.reports, []);
  assert.equal((await request(scorecard, { cookie: reporter })).result.match.id, match);

  const usersPath = '/api/admin/users';
  await request(usersPath, { status:401 });
  await request(usersPath, { cookie:reporter, status:403 });
  await request(usersPath + '/2/contact', { cookie:reporter, status:403 });
  const directoryResponse = (await request(usersPath + '?q=Organizer', { cookie:moderator })).result;
  assert.equal(directoryResponse.users.length, 1);
  const [listed] = directoryResponse.users;
  assert.equal(listed.id, 2);
  assert.ok(listed.created_at);
  assert.equal(listed.contact, undefined);
  assert.equal(listed.password_hash, undefined);
  assert.deepEqual((await request(usersPath + '/2/contact', { cookie:moderator })).result,
    { contact:'organizer@example.test', contactType:'email' });
  await request(usersPath + '/1/status', { data:{ action:'suspend' }, cookie:moderator, status:403 });
  await request(usersPath + '/2/status', { data:{ action:'suspend' }, cookie:reporter, status:403 });
  await request(usersPath + '/2/status', { data:{ action:'suspend' }, cookie:moderator });
  assert.equal((await request('/api/account', { cookie:organizer })).result.user, null);
  assert.equal(database.prepare('SELECT count(*) AS n FROM sessions WHERE user_id=2').get().n, 0);
  const credentials = { identifier:'organizer@example.test', password:'test-password-with-length' };
  await request('/api/login', { data:credentials, status:403 });
  assert.equal((await request(scorecard, { cookie: reporter })).result.match.id, match);
  await request(usersPath + '/2/status', { data:{ action:'restore' }, cookie:moderator });
  assert.ok((await request('/api/login', { data:credentials })).cookie);
  assert.deepEqual(database.prepare('SELECT action FROM account_moderation ORDER BY id').all().map(row => row.action),
    ['suspend', 'restore']);
});

test('AI groups matching reports into a private moderator alert without hiding a listing', async (t) => {
  const directory = await mkdtemp(path.join(tmpdir(), 'overfield-ai-reports-'));
  const database = new DatabaseSync(':memory:');
  let sent;
  let calls = 0;
  const cloudTriage = createCloudReportTriage({
    accountId: '0123456789abcdef0123456789abcdef',
    token: 'test-token',
    fetcher: async (_url, options) => {
      calls++;
      sent = JSON.parse(JSON.parse(options.body).messages[1].content);
      return Response.json({
        success: true,
        result: { response: { priority: 'high', summary: 'Review this listing for possible spam.' } },
      });
    },
  });
  const server = createApp({ database, webRoot: directory, moderatorIds: [1], cloudTriage });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => {
    await new Promise(resolve => server.close(resolve));
    database.close();
    await rm(directory, { recursive: true, force: true });
  });
  const origin = `http://127.0.0.1:${server.address().port}`;
  async function request(route, { data, cookie, status = 200 } = {}) {
    const response = await fetch(origin + route, {
      method: data === undefined ? 'GET' : 'POST',
      headers: {
        ...(data === undefined ? {} : { Origin: origin, 'Content-Type':'application/json' }),
        ...(cookie ? { Cookie: cookie } : {}),
      },
      body: data === undefined ? undefined : JSON.stringify(data),
    });
    const result = await response.json();
    assert.equal(response.status, status, JSON.stringify(result));
    return { result, cookie: response.headers.get('set-cookie')?.split(';')[0] };
  }
  async function register(name) {
    return (await request('/api/register', {
      data: { name, contact: name + '@example.test', termsVersion: '2026-11-29', password:'test-password-with-length' },
    })).cookie;
  }
  const moderator = await register('Moderator');
  const organizer = await register('Organizer');
  const player = await register('Player');
  const listing = (await request('/api/tournaments', { cookie: organizer, data: {
    name:'City Cup', city:'Pune', venue:'Park', date:'2090-01-01', format:'T20',
    details:'Promotional details. Email organizer@example.test or visit https://example.test.',
  } })).result.id;
  const report = { kind:'tournament', targetId:listing, reason:'spam', detail:'Private note from a reporter' };
  await request('/api/reports', { cookie:player, data:report });
  const secondPlayer = await register('Second');
  await request('/api/reports', { cookie:secondPlayer, data:report });
  const alertsPath = '/api/moderation/alerts';
  await request(alertsPath, { status:401 });
  await request(alertsPath, { cookie:player, status:403 });
  const { alerts } = (await request(alertsPath, { cookie:moderator })).result;
  assert.equal(alerts.length, 1);
  assert.equal(alerts[0].reports, 2);
  assert.equal(calls, 1);
  assert.equal(sent.kind, 'tournament');
  assert.ok(!JSON.stringify(sent).includes('example.test'));
  assert.ok(!JSON.stringify(sent).includes('Private note'));
  assert.equal((await request('/api/moderation', { cookie:moderator })).result.reports[0].triage_priority, 'high');
  assert.equal((await request('/api/community', { cookie: player })).result.tournaments[0].name, 'City Cup');
  await request('/api/moderation/reports/' + alerts[0].id, { cookie:moderator, data:{decision:'hide'} });
  assert.deepEqual((await request(alertsPath, { cookie:moderator })).result.alerts, []);
});

test('A legacy account and session survive migration and logout only ends the current session', async (t) => {
  const directory = await mkdtemp(path.join(tmpdir(), 'overfield-auth-test-'));
  const file = path.join(directory, 'test.sqlite');
  let database;
  let server;
  let origin;

  async function start() {
    database = new DatabaseSync(file);
    server = createApp({ database, webRoot: directory });
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    origin = `http://127.0.0.1:${server.address().port}`;
  }

  async function stop() {
    if (server) {
      await new Promise((resolve) => server.close(resolve));
      server = undefined;
    }
    database?.close();
    database = undefined;
  }

  t.after(async () => {
    await stop();
    await rm(directory, { recursive: true, force: true });
  });

  async function request(route, { data, cookie, status = 200 } = {}) {
    const response = await fetch(origin + route, {
      method: data === undefined ? 'GET' : 'POST',
      headers: {
        ...(data === undefined ? {} : { 'Content-Type': 'application/json', Origin: origin }),
        ...(cookie ? { Cookie: cookie } : {}),
      },
      body: data === undefined ? undefined : JSON.stringify(data),
    });
    const json = await response.json();
    assert.equal(response.status, status, JSON.stringify(json));
    const setCookie = response.headers.get('set-cookie');
    return { json, cookie: setCookie?.split(';')[0], setCookie };
  }

  const credentials = { username: 'returning_player', password: 'test-password-with-length' };
  const oldDatabase = new DatabaseSync(file);
  const activeToken = 'a'.repeat(64);
  const oldCookie = `overfield_session=${activeToken}`;
  try {
    oldDatabase.exec(`
      CREATE TABLE users (
        id INTEGER PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        salt TEXT NOT NULL,
        password_hash TEXT NOT NULL
      );
      CREATE TABLE sessions (
        token_hash TEXT PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        expires INTEGER NOT NULL
      );
    `);
    const salt = 'b'.repeat(32);
    const hash = scryptSync(credentials.password, salt, 64).toString('hex');
    oldDatabase.prepare('INSERT INTO users VALUES(?,?,?,?,?)')
      .run(7, credentials.username, 'Returning Player', salt, hash);
    oldDatabase.prepare('INSERT INTO sessions VALUES(?,?,?)')
      .run(createHash('sha256').update(activeToken).digest('hex'), 7, Date.now() + 60_000);
  } finally {
    oldDatabase.close();
  }

  await start();
  const { user } = (await request('/api/account', { cookie: oldCookie })).json;
  assert.equal(user.id, 7);
  assert.equal(user.name, 'Returning Player');
  assert.equal(user.username, credentials.username);
  assert.equal(user.contact, null);
  assert.equal(user.contactType, null);
  const compatibilityLogin = await request('/api/login', { data: credentials });
  assert.ok(compatibilityLogin.cookie);
  assert.match(compatibilityLogin.setCookie, /; HttpOnly(?:;|$)/);

  await stop();
  await start();
  assert.deepEqual((await request('/api/account', { cookie: oldCookie })).json.user, user);
  assert.equal((await request('/api/account')).json.user, null);

  const login = await request('/api/login', {
    data: { identifier: credentials.username, password: credentials.password },
  });
  assert.ok(login.cookie);
  assert.notEqual(login.cookie, oldCookie);
  assert.deepEqual((await request('/api/account', { cookie: login.cookie })).json.user, user);

  const logout = await request('/api/logout', { data: {}, cookie: login.cookie });
  assert.match(logout.setCookie, /; Max-Age=0(?:;|$)/);
  assert.equal((await request('/api/account', { cookie: login.cookie })).json.user, null);
  assert.deepEqual((await request('/api/account', { cookie: oldCookie })).json.user, user);
  const other = await request('/api/login', { data: credentials });
  const replacement = 'new-password-with-length';
  await request('/api/account/password', {
    cookie: oldCookie,
    data: { currentPassword: credentials.password, newPassword: replacement },
  });
  assert.deepEqual((await request('/api/account', { cookie: oldCookie })).json.user, user);
  assert.equal((await request('/api/account', { cookie: other.cookie })).json.user, null);
  const changed = await request('/api/login', { data: { ...credentials, password: replacement } });
  assert.ok(changed.cookie);
  const generated = await request('/api/account/recovery-code', {
    cookie: changed.cookie, data: { currentPassword: replacement },
  });
  assert.match(generated.json.code, /^[a-f0-9]{48}$/);
  const recovery = { identifier: credentials.username, code: generated.json.code, newPassword: 'recovered-password' };
  await request('/api/recover', { data: recovery });
  await request('/api/recover', { data: recovery, status: 401 });
  assert.equal((await request('/api/account', { cookie: changed.cookie })).json.user, null);
  const restored = await request('/api/login', { data: { ...credentials, password: recovery.newPassword } });
  assert.ok(restored.cookie);
});
