import { randomBytes } from 'node:crypto';
import { choice } from '../cricket-rules.mjs';
import { optional, reject } from '../account-auth.mjs';
import { model, parseTriage, redactListing, triagePrompt } from '../cloud-coach.mjs';

const bind = (db, sql, ...values) => db.prepare(sql).bind(...values);
const kinds = ['tournament', 'match'];
const joinListings = `
  LEFT JOIN tournaments t ON r.kind='tournament' AND r.target_id=t.id
  LEFT JOIN matches m ON r.kind='match' AND r.target_id=m.id
`;
const publicListing = `(
  (r.kind='tournament' AND t.id IS NOT NULL AND t.hidden_at IS NULL)
  OR (r.kind='match' AND m.id IS NOT NULL AND m.deleted_at IS NULL AND m.hidden_at IS NULL)
)`;
const title = "CASE WHEN r.kind='tournament' THEN t.name ELSE m.home || ' vs ' || m.away END";
const dailyTriageLimit = 10;

export async function reportListing(db, userId, data) {
  const kind = choice(data.kind, kinds, 'listing type');
  const id = data.targetId;
  if (!Number.isSafeInteger(id) || id < 1) reject(400, 'Invalid listing.');
  const listing = kind === 'tournament'
    ? 'SELECT owner FROM tournaments WHERE id=? AND hidden_at IS NULL'
    : `SELECT m.owner FROM matches m LEFT JOIN tournaments t ON t.id=m.tournament_id
       WHERE m.id=? AND m.deleted_at IS NULL AND m.hidden_at IS NULL AND t.hidden_at IS NULL`;
  const reason = choice(data.reason, ['misleading', 'spam', 'abuse', 'other'], 'report reason');
  const detail = optional(data, 'detail', 240);
  const result = await bind(db, `
    INSERT INTO listing_reports(kind,target_id,reporter_id,reason,detail,created_at)
    SELECT ?,?,?,?,?,? FROM (${listing}) WHERE owner<>?
    ON CONFLICT DO NOTHING
  `, kind, id, userId, reason, detail, new Date().toISOString(), id, userId).run();
  if (result.meta.changes) return { ok: true };
  const target = await bind(db, listing, id).first();
  if (!target) reject(404, 'Listing not found.');
  if (target.owner === userId) reject(400, 'You can edit your own listing from your account.');
  reject(409, 'You already submitted a report for this listing.');
}

export async function moderationQueue(db) {
  const { results } = await db.prepare(`
    SELECT r.id,r.kind,r.target_id,r.reason,r.detail,r.status,r.created_at,r.reviewed_at,
           ${title} AS title, CASE WHEN r.kind='tournament' THEN t.city ELSE m.city END AS city,
           ai.state AS triage_state, ai.priority AS triage_priority, ai.summary AS triage_summary
    FROM listing_reports r ${joinListings}
    LEFT JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
    WHERE r.status IN ('pending','hidden')
    ORDER BY (r.status='pending') DESC, (ai.priority='high') DESC, r.id DESC LIMIT 200
  `).all();
  return { reports: results };
}

export async function moderationAlerts(db) {
  const { results } = await db.prepare(`
    SELECT min(r.id) AS id,r.kind,count(*) AS reports,max(r.created_at) AS created_at,${title} AS title
    FROM listing_reports r ${joinListings}
    LEFT JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
    WHERE r.status='pending' AND ${publicListing}
    GROUP BY r.kind,r.target_id
    HAVING ai.priority='high' OR sum(CASE WHEN r.reason IN ('spam','abuse') THEN 1 ELSE 0 END)>=2
    ORDER BY max(r.created_at) DESC LIMIT 50
  `).all();
  return { alerts: results };
}

export async function reviewReport(db, reportId, userId, data) {
  const action = choice(data.decision, ['dismiss', 'hide', 'restore'], 'review action');
  const report = await bind(db, 'SELECT kind,target_id FROM listing_reports WHERE id=?', reportId).first();
  if (!report) reject(404, 'Report not found.');
  const { kind, target_id: targetId } = report;
  const stamp = new Date().toISOString();
  const removeTriage = bind(db, `
    DELETE FROM listing_triage WHERE kind=? AND target_id=? AND NOT EXISTS (
      SELECT 1 FROM listing_reports WHERE kind=? AND target_id=? AND status='pending'
    )
  `, kind, targetId, kind, targetId);

  if (action === 'dismiss') {
    const [reviewed] = await db.batch([bind(db, `
      UPDATE listing_reports SET status='dismissed',reviewed_at=?,reviewed_by=? WHERE id=? AND status='pending'
    `, stamp, userId, reportId), removeTriage]);
    if (!reviewed.meta.changes) reject(409, 'This report has already been reviewed.');
    return { ok: true };
  }

  const restoring = action === 'restore';
  const before = restoring ? 'hidden' : 'pending';
  const after = restoring ? 'restored' : 'hidden';
  const targetTable = kind === 'match' ? 'matches' : 'tournaments';
  const liveTarget = kind === 'match' ? 'AND deleted_at IS NULL' : '';
  // Both writes check the source report so a concurrent review cannot change the same listing again.
  const [listing, reviewed] = await db.batch([
    bind(db, `
      UPDATE ${targetTable} SET hidden_at=? WHERE id=? ${liveTarget}
        AND EXISTS (SELECT 1 FROM listing_reports WHERE id=? AND status=?)
    `, restoring ? null : stamp, targetId, reportId, before),
    bind(db, `
      WITH reviewable AS MATERIALIZED (
        SELECT id FROM listing_reports WHERE kind=? AND target_id=? AND status=?
          AND EXISTS (SELECT 1 FROM listing_reports WHERE id=? AND status=?)
          AND EXISTS (SELECT 1 FROM ${targetTable} WHERE id=? ${liveTarget})
      )
      UPDATE listing_reports SET status=?,reviewed_at=?,reviewed_by=?
      WHERE id IN (SELECT id FROM reviewable)
    `, kind, targetId, before, reportId, before, targetId, after, stamp, userId),
    removeTriage,
  ]);
  if (!reviewed.meta.changes || !listing.meta.changes) {
    const target = await bind(db, `SELECT 1 FROM ${targetTable} WHERE id=? ${liveTarget}`, targetId).first();
    if (!target) reject(404, 'This listing is no longer available.');
    reject(409, 'This report is no longer in that state.');
  }
  return { ok: true };
}

export async function moderateAccount(db, targetId, moderatorId, protectedUsername, data) {
  const action = choice(data.action, ['suspend', 'restore'], 'account action');
  const target = await bind(db, 'SELECT username FROM users WHERE id=?', targetId).first();
  if (!target) reject(404, 'Account not found.');
  if (target.username === protectedUsername) reject(403, 'Moderator accounts cannot be suspended.');
  const suspend = action === 'suspend';
  const conditions = `id=? AND username<>? AND suspended_at IS ${suspend ? '' : 'NOT '}NULL`;
  const stamp = new Date().toISOString();
  const changes = [
    bind(db, `INSERT INTO account_moderation(account_id,moderator_id,action,occurred_at)
              SELECT id,?,?,? FROM users WHERE ${conditions}`, moderatorId, action, stamp, targetId, protectedUsername),
    bind(db, `UPDATE users SET suspended_at=? WHERE ${conditions}`, suspend ? stamp : null, targetId, protectedUsername),
  ];
  if (suspend) changes.push(bind(db, `
    DELETE FROM sessions WHERE user_id=? AND EXISTS (
      SELECT 1 FROM users WHERE id=? AND username<>? AND suspended_at IS NOT NULL
    )
  `, targetId, targetId, protectedUsername));
  await db.batch(changes);
  return { ok: true };
}

export async function triageNextReport(db, ai) {
  if (!ai) return;
  const stamp = new Date();
  const started = stamp.toISOString();
  const day = started.slice(0, 10);
  const stale = new Date(stamp.getTime() - 60_000).toISOString();
  const claim = started + ':' + randomBytes(12).toString('hex');
  try {
    const [, , , listing, reasons] = await db.batch([
      bind(db, 'DELETE FROM listing_triage_usage WHERE day<?', day),
      bind(db, `
        INSERT INTO listing_triage(kind,target_id,claim,state)
        SELECT r.kind,r.target_id,?,'working'
        FROM listing_reports r ${joinListings}
        LEFT JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
        WHERE r.status='pending' AND ${publicListing}
          AND (ai.state IS NULL OR (ai.state='working' AND ai.claim<?))
          AND coalesce((SELECT requests FROM listing_triage_usage WHERE day=?),0) < ?
        ORDER BY r.id LIMIT 1
        ON CONFLICT(kind,target_id) DO UPDATE SET claim=excluded.claim,state='working',priority=NULL,summary=NULL
      `, claim, stale, day, dailyTriageLimit),
      bind(db, `
        INSERT INTO listing_triage_usage(day,requests)
        SELECT ?,1 WHERE EXISTS (SELECT 1 FROM listing_triage WHERE claim=?)
        ON CONFLICT(day) DO UPDATE SET requests=requests+1
      `, day, claim),
      bind(db, `
        SELECT r.kind,r.target_id,
               CASE WHEN r.kind='tournament' THEN t.name || ' ' || t.details
                    ELSE m.home || ' vs ' || m.away || ' ' || m.note END AS excerpt
        FROM listing_reports r ${joinListings}
        JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
        WHERE ai.claim=? AND r.status='pending' LIMIT 1
      `, claim),
      bind(db, `
        SELECT r.reason,count(*) AS count FROM listing_reports r
        JOIN listing_triage ai ON ai.kind=r.kind AND ai.target_id=r.target_id
        WHERE ai.claim=? AND r.status='pending' GROUP BY r.reason ORDER BY r.reason
      `, claim),
    ]);
    const target = listing.results[0];
    if (!target) return;
    let result;
    try {
      const input = { kind: target.kind, excerpt: redactListing(target.excerpt).slice(0, 480), reasons: reasons.results };
      const response = await ai.run(model, triagePrompt(input));
      result = parseTriage(response?.response);
    } catch {
      result = null;
    }
    await bind(db, `
      UPDATE listing_triage SET state=?,priority=?,summary=? WHERE kind=? AND target_id=? AND claim=?
    `, result ? 'ready' : 'unavailable', result?.priority ?? null, result?.summary ?? null,
    target.kind, target.target_id, claim).run();
  } catch {
    console.error('Could not update the listing triage queue.');
  }
}
