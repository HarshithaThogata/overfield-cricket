import { createHash, scrypt } from 'node:crypto';
import { promisify } from 'node:util';

const deriveKey = promisify(scrypt);
const day = 86_400_000;
const cookieName = 'overfield_session';
const termsVersion = '2026-11-29';

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const reject = (status, message) => { throw new RequestError(status, message); };
const digest = (value) => createHash('sha256').update(value).digest('hex');
const required = (data, key, limit) => {
  const value = typeof data[key] === 'string' ? data[key].trim() : '';
  if (!value || value.length > limit) reject(400, `${key} must contain 1–${limit} characters.`);
  return value;
};

function optional(data, key, limit) {
  if (data[key] == null || data[key] === '') return '';
  return required(data, key, limit);
}

function normalizeContact(input) {
  const value = input.trim();
  if (/^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$/.test(value)) {
    return { value: value.toLowerCase(), type: 'email' };
  }
  if (/^\+[\d ().-]+$/.test(value)) {
    const phone = value.replace(/[ ().-]/g, '');
    if (/^\+[1-9]\d{7,14}$/.test(phone)) return { value: phone, type: 'phone' };
  }
  return null;
}

function accountDetails(user) {
  return {
    id: user.id, name: user.name,
    username: user.contact ? null : user.username,
    contact: user.contact ?? null,
    contactType: user.contact_type ?? null,
  };
}

function password(data) {
  const value = data.password;
  if (typeof value !== 'string' || value.length < 10 || value.length > 128) {
    reject(400, 'Use a password with 10–128 characters.');
  }
  return value;
}

export { deriveKey, day, cookieName, termsVersion, RequestError, reject, digest,
  required, optional, normalizeContact, accountDetails, password };
