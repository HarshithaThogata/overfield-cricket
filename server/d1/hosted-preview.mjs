import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import worker from './worker.mjs';

const unlockPath = '/_preview/unlock';
const cookieName = '__Host-overfield_preview';
const cookieAge = 43_200;
const digest = value => createHash('sha256').update(value).digest();
const signed = (password, host, expiry) => createHmac('sha256', password)
  .update(`overfield-preview:${host}:${expiry}`).digest('hex');

function unlocked(request, host, password) {
  const match = request.headers.get('Cookie')?.match(/(?:^|;\s*)__Host-overfield_preview=(\d{1,12})\.([a-f0-9]{64})(?:;|$)/);
  return Boolean(match && Number(match[1]) > Date.now() / 1000 &&
    timingSafeEqual(Buffer.from(match[2], 'hex'), Buffer.from(signed(password, host, match[1]), 'hex')));
}

const headers = {
  'Cache-Control': 'no-store',
  'Referrer-Policy': 'same-origin',
  'X-Content-Type-Options': 'nosniff',
  'X-Robots-Tag': 'noindex, nofollow',
};

function passwordPage(message = '', status = 200) {
  return new Response(`<!doctype html>
<html lang="en">
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Overfield Cricket private preview</title>
<style>
  body{margin:0;padding:24px;min-height:100svh;box-sizing:border-box;display:grid;place-items:center;background:#102a22;color:#142a22;font:16px system-ui,sans-serif}
  main{box-sizing:border-box;width:min(100%,420px);padding:30px;background:#f5f8f2;border-radius:18px}
  h1{margin:0;font-size:29px} p{line-height:1.5} label{display:block;font-weight:600;margin-bottom:6px}
  input,button{box-sizing:border-box;width:100%;padding:12px;border-radius:8px;font:inherit}
  input{border:1px solid #63766c} button{margin-top:14px;border:0;background:#20624e;color:white;font-weight:600}
  [role=alert]{color:#a1241a}
</style>
<main>
  <h1>Overfield Cricket</h1>
  <p>Enter the private preview password. You can sign in to your test account on the next screen.</p>
  ${message ? `<p role="alert">${message}</p>` : ''}
  <form action="${unlockPath}" method="post">
    <label for="preview">Preview password</label>
    <input id="preview" name="password" type="password" required maxlength="128" autocomplete="off">
    <button type="submit">Open preview</button>
  </form>
</main>
</html>`, {
    status,
    headers: {
      ...headers,
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
    },
  });
}

async function unlock(request, env, url) {
  if (request.headers.get('Origin') !== url.origin || request.headers.get('Sec-Fetch-Site') === 'cross-site') {
    return passwordPage('Open the preview link before entering the password.', 403);
  }
  const key = request.headers.get('CF-Connecting-IP') ?? 'unknown';
  if (!(await env.PREVIEW_LIMITER.limit({ key })).success) {
    return passwordPage('Too many attempts. Try again in a minute.', 429);
  }
  if (!/^application\/x-www-form-urlencoded(?:;|$)/i.test(request.headers.get('Content-Type') ?? '')) {
    return new Response(null, { status: 415, headers });
  }
  const chunks = [];
  let size = 0;
  if (request.body) {
    for await (const chunk of request.body) {
      size += chunk.byteLength;
      if (size > 1024) return new Response(null, { status: 413, headers });
      chunks.push(chunk);
    }
  }
  const value = new URLSearchParams(Buffer.concat(chunks).toString('utf8')).get('password') ?? '';
  if (!timingSafeEqual(digest(value), digest(env.OVERFIELD_PREVIEW_PASSWORD))) {
    return passwordPage('That preview password is incorrect.', 403);
  }
  const expiry = String(Math.floor(Date.now() / 1000) + cookieAge);
  const cookie = `${cookieName}=${expiry}.${signed(env.OVERFIELD_PREVIEW_PASSWORD, url.host, expiry)}; Path=/; Max-Age=${cookieAge}; Secure; HttpOnly; SameSite=Lax`;
  return new Response(null, {
    status: 303,
    headers: { ...headers, Location: '/', 'Set-Cookie': cookie },
  });
}

export default {
  async fetch(request, env, context) {
    const password = env.OVERFIELD_PREVIEW_PASSWORD;
    if (typeof password !== 'string' || password.length < 20) {
      return new Response('The preview is unavailable.', { status: 503, headers });
    }
    const url = new URL(request.url);
    const api = /^\/api(?:\/|$)/.test(url.pathname);
    if (request.method === 'POST' && url.pathname === unlockPath) {
      return unlock(request, env, url);
    }
    if (!unlocked(request, url.host, password)) {
      if (request.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
        return passwordPage();
      }
      return Response.json({ error: 'Open the preview link and enter the preview password.' }, { status: 401, headers });
    }
    if (api) return worker.fetch(request, env, context);
    if (!['GET', 'HEAD'].includes(request.method)) {
      return new Response(null, { status: 405, headers });
    }
    const asset = await env.ASSETS.fetch(request);
    const response = new Response(asset.body, asset);
    response.headers.set('Cache-Control', 'private, no-store');
    response.headers.set('X-Robots-Tag', 'noindex, nofollow');
    return response;
  },
  scheduled(event, env, context) {
    if (env.OVERFIELD_PREVIEW_PASSWORD?.length >= 20) return worker.scheduled(event, env, context);
  },
};
