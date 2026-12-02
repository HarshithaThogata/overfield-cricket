import { randomBytes, timingSafeEqual } from 'node:crypto';
import { deriveKey, digest, normalizeContact, password, reject, required } from '../account-auth.mjs';

const bind = (db, sql, ...values) => db.prepare(sql).bind(...values);
const liveSession = `EXISTS (
  SELECT 1 FROM sessions WHERE user_id=users.id AND token_hash=? AND expires>?
)`;

async function verifyPassword(db, userId, secret) {
  const user = await bind(db, 'SELECT salt,password_hash FROM users WHERE id=?', userId).first();
  if (!user) reject(401, 'Sign in again.');
  const actual = await deriveKey(secret, user.salt, 64);
  const stored = Buffer.from(user.password_hash, 'hex');
  if (actual.length !== stored.length || !timingSafeEqual(actual, stored)) {
    reject(401, 'Current password is incorrect.');
  }
  return user.password_hash;
}

async function newPassword(secret) {
  const salt = randomBytes(16).toString('hex');
  return { salt, hash: (await deriveKey(secret, salt, 64)).toString('hex') };
}

// Check the fresh, randomly salted hash so a failed conditional update cannot revoke any credentials.
async function replacePassword(db, id, salt, hash, update, keepTokenHash = '') {
  const applied = 'EXISTS (SELECT 1 FROM users WHERE id=? AND salt=? AND password_hash=?)';
  const [result] = await db.batch([
    update,
    bind(db, `DELETE FROM recovery_codes WHERE user_id=? AND ${applied}`, id, id, salt, hash),
    bind(db, `DELETE FROM sessions WHERE user_id=? AND token_hash<>? AND ${applied}`,
      id, keepTokenHash, id, salt, hash),
  ]);
  return result.meta.changes > 0;
}

export async function recoverPassword(db, data) {
  const identifier = required(data, 'identifier', 254);
  const contact = normalizeContact(identifier);
  const codeHash = digest(required(data, 'code', 80).toLowerCase());
  const identity = contact ? 'u.contact=?' : 'u.contact IS NULL AND u.username=?';
  const account = await bind(db, `
    SELECT u.id,u.password_hash FROM users u JOIN recovery_codes c ON c.user_id=u.id
    WHERE ${identity} AND c.code_hash=? AND u.suspended_at IS NULL
  `, contact?.value ?? identifier.toLowerCase(), codeHash).first();
  if (!account) reject(401, 'The sign-in details or recovery code are incorrect.');
  const { salt, hash } = await newPassword(password({ password: data.newPassword }));
  const updated = await replacePassword(db, account.id, salt, hash, bind(db, `
    UPDATE users SET salt=?,password_hash=?
    WHERE id=? AND password_hash=? AND suspended_at IS NULL
      AND EXISTS (SELECT 1 FROM recovery_codes WHERE user_id=users.id AND code_hash=?)
  `, salt, hash, account.id, account.password_hash, codeHash));
  if (!updated) reject(401, 'The sign-in details or recovery code are incorrect.');
}

export async function createRecoveryCode(db, userId, token, data) {
  const oldHash = await verifyPassword(db, userId, password({ password: data.currentPassword }));
  const code = randomBytes(24).toString('hex');
  const saved = await bind(db, `
    INSERT INTO recovery_codes(user_id,code_hash)
    SELECT id,? FROM users WHERE id=? AND password_hash=? AND suspended_at IS NULL AND ${liveSession}
    ON CONFLICT(user_id) DO UPDATE SET code_hash=excluded.code_hash
  `, digest(code), userId, oldHash, digest(token), Date.now()).run();
  if (!saved.meta.changes) reject(401, 'Sign in again.');
  return { code };
}

export async function changePassword(db, userId, token, data) {
  const current = password({ password: data.currentPassword });
  const next = password({ password: data.newPassword });
  if (current === next) reject(400, 'Choose a different password.');
  const oldHash = await verifyPassword(db, userId, current);
  const { salt, hash } = await newPassword(next);
  const tokenHash = digest(token);
  const updated = await replacePassword(db, userId, salt, hash, bind(db, `
    UPDATE users SET salt=?,password_hash=?
    WHERE id=? AND password_hash=? AND suspended_at IS NULL AND ${liveSession}
  `, salt, hash, userId, oldHash, tokenHash, Date.now()), tokenHash);
  if (!updated) reject(409, 'Password changed or your session ended. Sign in again.');
  return { ok: true };
}
