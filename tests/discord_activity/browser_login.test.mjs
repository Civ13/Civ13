// Signing in to the Discord Activity's page from a normal browser, against a pretend world and
// pretend Discord OAuth endpoints. No BYOND, no real Discord, no byond-devtools.
import assert from 'node:assert/strict';
import { createHash, generateKeyPairSync, sign } from 'node:crypto';
import { mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { after, before, beforeEach, test } from 'node:test';
import { checkConfig, createApp, DiscordOAuth, signedUser } from '../../tools/discord_activity/server.mjs';

const APP = '1111111111111111111', SERVER = '3333333333333333333', ADA = '2222222222222222222', TOM = '2222222222222222223';
const keys = generateKeyPairSync('ed25519');
const PUBLIC = keys.publicKey.export({ format: 'der', type: 'spki' }).subarray(-32).toString('hex');
const SESSION = 'civ13_session';
let root, game, asked, scene;

before(async () => {
  root = await mkdtemp(path.join(os.tmpdir(), 'civ13-browser-'));
  await mkdir(path.join(root, 'devtools', 'src'), { recursive: true });
  await writeFile(path.join(root, 'devtools', 'package.json'), '{"type":"module"}');
  await writeFile(path.join(root, 'devtools', 'src', 'ingame-render.js'), 'export {};');
  await writeFile(path.join(root, 'devtools', 'src', 'dmi.js'), 'export const decodeDmi = () => null;');
  scene = { region: [1, 1, 1, 1], center: [1, 1], cells: [[1, 1, 1, null, []]], name: 'Ada', reset: 1, icons: [], appearances: [] };
});
beforeEach(() => {
  asked = [];
  game = {
    lands: async () => [{ id: 'gaia', port: 1 }],
    rate: () => undefined,
    async frame(port, args) { asked.push(args); return { watch: 7, frame: scene }; },
    async play(port, args) { asked.push(args); return { done: 1 }; },
  };
});
after(async () => { await rm(root, { recursive: true, force: true }); });

const cookiesOf = response => response.headers.getSetCookie();
const cookieValue = (cookies, name) => cookies.map(c => c.split(';')[0]).find(c => c.startsWith(name + '=')) ?? null;
const authHeaders = change => {
  const now = Math.floor(Date.now() / 1000), who = { application_id: APP, user_id: ADA, guild_id: SERVER, created_at: now, expires_at: now + 3600, ...change };
  const bytes = Buffer.from(JSON.stringify(who));
  return { 'X-Signature-Ed25519': sign(null, bytes, keys.privateKey).toString('base64'), 'X-Signature-Timestamp': String(who.created_at), 'X-Discord-Proxy-Payload': bytes.toString('base64') };
};

function pretendDiscord({ code = 'good', token = 'access-token', user = ADA, guilds = [SERVER] } = {}) {
  const calls = [];
  return {
    calls,
    authorizeUrl({ redirectUri, state, challenge, guilds: withGuilds }) {
      calls.push({ op: 'authorize', redirectUri, state, challenge, guilds: withGuilds });
      const query = new URLSearchParams({ response_type: 'code', client_id: APP, scope: withGuilds ? 'identify guilds' : 'identify', redirect_uri: redirectUri, state, code_challenge: challenge, code_challenge_method: 'S256' });
      return `https://discord.test/oauth2/authorize?${query}`;
    },
    async exchange(params) { calls.push({ op: 'exchange', ...params }); return params.code === code ? token : null; },
    async user(access) { calls.push({ op: 'user', access }); return access === token ? user : null; },
    async guilds(access) { calls.push({ op: 'guilds', access }); return access === token ? guilds : null; },
  };
}

async function makeApp(overrides = {}, discord = pretendDiscord()) {
  const { server } = await createApp({ port: 0, application_id: APP, public_key: PUBLIC, group_root: root, devtools: path.join(root, 'devtools'), ...overrides },
    { game, profileOrigin: 'http://127.0.0.1:1', discord });
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  return { server, base: `http://127.0.0.1:${server.address().port}`, discord };
}
async function close(app) { app.server.closeAllConnections(); await new Promise(r => app.server.close(r)); }

async function startLogin(base, { next = '/', headers = {} } = {}) {
  const query = next === null ? '' : `?next=${encodeURIComponent(next)}`;
  const response = await fetch(`${base}/auth/login${query}`, { redirect: 'manual', headers });
  const location = response.headers.get('location');
  const auth = new URL(location), cookies = cookiesOf(response);
  const state = cookieValue(cookies, 'civ13_oauth_state')?.slice('civ13_oauth_state='.length) ?? null;
  return { response, location, auth, query: Object.fromEntries(auth.searchParams), cookies, state, stateCookie: state && `civ13_oauth_state=${state}` };
}

async function finishLogin(base, started, { code = 'good', state = started.state, cookie = started.stateCookie, params = {} } = {}) {
  const query = new URLSearchParams({ code, iss: 'https://discord.com', ...params });
  if (state !== null) query.set('state', state);
  const response = await fetch(`${base}/auth/callback?${query}`, { redirect: 'manual', headers: cookie ? { Cookie: cookie } : {} });
  const cookies = cookiesOf(response), session = cookieValue(cookies, SESSION);
  return { response, location: response.headers.get('location'), cookies, session, cookie: session ? { Cookie: session } : {} };
}

test('the public address for browser sign-in is checked and normalised', () => {
  const good = { application_id: APP, public_key: PUBLIC, group_root: 'a', devtools: 'b' };
  assert.equal(checkConfig(good).public_url, null);
  assert.equal(checkConfig({ ...good, public_url: 'https://discord-app.example/' }).public_url, 'https://discord-app.example');
  for (const public_url of ['', 'x', 'ftp://discord-app.example', 'https://user:pass@discord-app.example', 'https://discord-app.example/path', 'https://discord-app.example?q=1', 'https://discord-app.example#h', 5]) {
    assert.throws(() => checkConfig({ ...good, public_url }), Error, String(public_url));
  }
});

test('the OAuth client uses an S256 PKCE public-client exchange and asks Discord who signed in', async () => {
  const calls = [];
  const oauth = new DiscordOAuth(APP, {
    apiBase: 'https://discord.test/api/v10', authorizeBase: 'https://discord.test/oauth2/authorize',
    fetch: async (url, options) => {
      calls.push({ url: String(url), options });
      if (String(url).endsWith('/oauth2/token')) return new Response(JSON.stringify({ access_token: 'abc' }), { status: 200 });
      if (String(url).endsWith('/users/@me')) return new Response(JSON.stringify({ id: ADA }), { status: 200 });
      if (String(url).endsWith('/users/@me/guilds')) return new Response(JSON.stringify([{ id: SERVER }]), { status: 200 });
      return new Response('{}', { status: 404 });
    },
  });
  const authorize = new URL(oauth.authorizeUrl({ redirectUri: 'https://discord-app.example/auth/callback', state: 'state', challenge: 'challenge', guilds: true }));
  assert.equal(authorize.origin + authorize.pathname, 'https://discord.test/oauth2/authorize');
  assert.deepEqual(Object.fromEntries(authorize.searchParams), { response_type: 'code', client_id: APP, scope: 'identify guilds', redirect_uri: 'https://discord-app.example/auth/callback', state: 'state', code_challenge: 'challenge', code_challenge_method: 'S256' });
  assert.equal(await oauth.exchange({ code: 'code', redirectUri: 'https://discord-app.example/auth/callback', verifier: 'verifier' }), 'abc');
  const form = new URLSearchParams(calls[0].options.body);
  assert.deepEqual(Object.fromEntries(form), { client_id: APP, grant_type: 'authorization_code', code: 'code', redirect_uri: 'https://discord-app.example/auth/callback', code_verifier: 'verifier' });
  assert.equal(form.has('client_secret'), false);
  assert.match(calls[0].options.headers['Content-Type'], /application\/x-www-form-urlencoded/);
  assert.equal(await oauth.user('abc'), ADA);
  assert.deepEqual(await oauth.guilds('abc'), [SERVER]);
  assert.equal(calls[1].options.headers.Authorization, 'Bearer abc');
  assert.equal(calls[2].options.headers.Authorization, 'Bearer abc');
});

test('the OAuth client accepts large guild lists while keeping the 64 KiB cap on user info', async () => {
  const guilds = Array.from({ length: 200 }, (_, i) => ({
    id: String(100000000000000000n + BigInt(i)),
    name: `Guild ${i} `.padEnd(560, 'x'),
  }));
  const guildsJson = JSON.stringify(guilds);
  assert.ok(guildsJson.length > 100000, `expected >100 KB payload, got ${guildsJson.length}`);
  const largeUser = JSON.stringify({ id: ADA, pad: 'x'.repeat(70000) });
  const oauth = new DiscordOAuth(APP, {
    apiBase: 'https://discord.test/api/v10', authorizeBase: 'https://discord.test/oauth2/authorize',
    fetch: async url => {
      if (String(url).endsWith('/users/@me/guilds')) return new Response(guildsJson, { status: 200 });
      if (String(url).endsWith('/users/@me')) return new Response(largeUser, { status: 200 });
      return new Response('{}', { status: 404 });
    },
  });
  const gotGuilds = await oauth.guilds('abc');
  assert.equal(gotGuilds.length, 200);
  assert.equal(gotGuilds[0], '100000000000000000');
  await assert.rejects(() => oauth.user('abc'), /Discord answer too large/);
});

test('a browser signs in with Discord and then uses the page as that Discord user', async () => {
  const discord = pretendDiscord({ guilds: [] }), app = await makeApp({ everyone: true, public_url: 'https://discord-app.example', servers: [SERVER] }, discord);
  try {
    const page = await (await fetch(`${app.base}/`)).text();
    assert.match(page, /id="signin"/);
    assert.match(page, /href="\/auth\/login\?next=%2F"/);
    const unsigned = await fetch(`${app.base}/api/watch`, { method: 'POST', body: '{"slot":1}' });
    assert.equal(unsigned.status, 401);
    assert.deepEqual(await unsigned.json(), { error: 'signed_out', message: 'Sign in with Discord to use this page, or open it from Discord.', login: '/auth/login' });

    const started = await startLogin(app.base, { next: '/hotel/?room=bar' });
    assert.equal(started.response.status, 302);
    assert.equal(started.auth.origin + started.auth.pathname, 'https://discord.test/oauth2/authorize');
    assert.equal(started.query.response_type, 'code');
    assert.equal(started.query.client_id, APP);
    assert.equal(started.query.scope, 'identify');
    assert.equal(started.query.redirect_uri, 'https://discord-app.example/auth/callback');
    assert.equal(started.query.code_challenge_method, 'S256');
    assert.match(started.query.code_challenge, /^[A-Za-z0-9_-]{43}$/);
    assert.match(started.query.state, /^[A-Za-z0-9_-]{43}$/);
    const stateCookie = started.cookies.find(c => c.startsWith('civ13_oauth_state='));
    assert.match(stateCookie, /^civ13_oauth_state=[A-Za-z0-9_-]+; Path=\/; Max-Age=600; HttpOnly; Secure; SameSite=Lax$/);

    const finished = await finishLogin(app.base, started);
    assert.equal(finished.response.status, 302);
    assert.equal(finished.location, '/hotel/?room=bar');
    assert.equal(finished.cookies.some(c => c.startsWith('civ13_oauth_state=;') && /Max-Age=0/.test(c)), true);
    const sessionCookie = finished.cookies.find(c => c.startsWith('civ13_session='));
    assert.match(sessionCookie, /^civ13_session=[A-Za-z0-9_.-]+; Path=\/; Max-Age=604800; HttpOnly; Secure; SameSite=Lax$/);
    const exchange = discord.calls.find(c => c.op === 'exchange'), authorize = discord.calls.find(c => c.op === 'authorize');
    assert.equal(authorize.redirectUri, 'https://discord-app.example/auth/callback');
    assert.equal(exchange.redirectUri, 'https://discord-app.example/auth/callback');
    assert.equal(createHash('sha256').update(exchange.verifier).digest('base64url'), authorize.challenge);
    assert.equal(discord.calls.some(c => c.op === 'guilds'), false); // everyone is in: no need to ask for servers

    const me = await (await fetch(`${app.base}/api/auth/me`, { headers: finished.cookie })).json();
    assert.deepEqual(me, { signed_in: true, user: ADA, login: '/auth/login' });
    const anonymous = await (await fetch(`${app.base}/api/auth/me`)).json();
    assert.deepEqual(anonymous, { signed_in: false, user: null, login: '/auth/login' });

    const watch = await fetch(`${app.base}/api/watch`, { method: 'POST', headers: { ...finished.cookie, 'Content-Type': 'application/json' }, body: JSON.stringify({ slot: 1 }) });
    assert.equal(watch.status, 200);
    const { view } = await watch.json();
    const frame = await (await fetch(`${app.base}/api/frame?view=${view}&got=0`, { headers: finished.cookie })).json();
    assert.equal(frame.name, 'Ada');
    assert.equal(asked[0].discord, ADA);
    assert.equal((await fetch(`${app.base}/api/watch`, { method: 'POST', headers: { Cookie: 'civ13_session=forged' }, body: '{}' })).status, 401);

    const logout = await fetch(`${app.base}/api/auth/logout`, { method: 'POST', headers: finished.cookie });
    assert.equal(logout.status, 200);
    assert.match(logout.headers.get('set-cookie'), /^civ13_session=; Path=\/; Max-Age=0; HttpOnly; Secure; SameSite=Lax$/);
    const old = await fetch(`${app.base}/auth/logout`, { redirect: 'manual', headers: finished.cookie });
    assert.equal(old.status, 302);
    assert.equal(old.headers.get('location'), '/');
  } finally { await close(app); }
});

test('browser sign-in refuses mismatched state cookies, cancelled grants, bad issuers, replayed codes and failed exchanges', async () => {
  const discord = pretendDiscord(), app = await makeApp({ everyone: true, public_url: 'https://discord-app.example' }, discord);
  try {
    const wrongCookie = await startLogin(app.base);
    const mismatched = await finishLogin(app.base, wrongCookie, { cookie: 'civ13_oauth_state=another' });
    assert.equal(mismatched.location, '/?auth=failed');
    assert.equal(mismatched.session, null);
    const noCookie = await startLogin(app.base);
    const missing = await finishLogin(app.base, noCookie, { cookie: null });
    assert.equal(missing.location, '/?auth=failed');
    assert.equal(missing.session, null);

    const cancelled = await startLogin(app.base);
    const denied = await finishLogin(app.base, cancelled, { params: { error: 'access_denied' } });
    assert.equal(denied.location, '/?auth=cancelled');
    assert.equal(denied.session, null);

    const issuer = await startLogin(app.base);
    const badIssuer = await finishLogin(app.base, issuer, { params: { iss: 'https://evil.example' } });
    assert.equal(badIssuer.location, '/?auth=failed');
    assert.equal(badIssuer.session, null);

    const failed = await startLogin(app.base);
    const badCode = await finishLogin(app.base, failed, { code: 'bad' });
    assert.equal(badCode.location, '/?auth=failed');
    assert.equal(badCode.session, null);

    const good = await startLogin(app.base);
    const first = await finishLogin(app.base, good);
    assert.equal(first.location, '/');
    assert.ok(first.session);
    const before = discord.calls.filter(c => c.op === 'exchange').length;
    const replay = await finishLogin(app.base, good);
    assert.equal(replay.location, '/?auth=failed');
    assert.equal(replay.session, null);
    assert.equal(discord.calls.filter(c => c.op === 'exchange').length, before);

    for (const next of ['//evil.example', '/\\evil.example', 'https://evil.example', 'relative']) {
      const started = await startLogin(app.base, { next });
      const finished = await finishLogin(app.base, started);
      assert.equal(finished.location, '/', next);
    }
  } finally { await close(app); }
});

test('a listed server or player lets a browser in, and anyone else is turned away after Discord identifies them', async () => {
  const allowedDiscord = pretendDiscord({ guilds: ['4444444444444444444', SERVER] });
  const allowed = await makeApp({ everyone: false, servers: [SERVER], public_url: 'https://discord-app.example' }, allowedDiscord);
  try {
    const started = await startLogin(allowed.base);
    assert.equal(started.query.scope, 'identify guilds');
    const finished = await finishLogin(allowed.base, started);
    assert.equal(finished.location, '/');
    assert.ok(finished.session);
    assert.deepEqual(allowedDiscord.calls.filter(c => c.op === 'guilds').map(c => c.access), ['access-token']);
    const watch = await fetch(`${allowed.base}/api/watch`, { method: 'POST', headers: finished.cookie, body: '{}' });
    assert.equal(watch.status, 200);
  } finally { await close(allowed); }

  const outsideDiscord = pretendDiscord({ guilds: ['4444444444444444444'] });
  const outside = await makeApp({ everyone: false, servers: [SERVER], public_url: 'https://discord-app.example' }, outsideDiscord);
  try {
    const finished = await finishLogin(outside.base, await startLogin(outside.base));
    assert.equal(finished.location, '/?auth=not_invited');
    assert.equal(finished.session, null);
  } finally { await close(outside); }

  const playerDiscord = pretendDiscord({ user: TOM, guilds: [] });
  const player = await makeApp({ everyone: false, servers: [], players: [TOM], public_url: 'https://discord-app.example' }, playerDiscord);
  try {
    const started = await startLogin(player.base);
    assert.equal(started.query.scope, 'identify');
    const finished = await finishLogin(player.base, started);
    assert.equal(finished.location, '/');
    assert.ok(finished.session);
    assert.equal(playerDiscord.calls.some(c => c.op === 'guilds'), false);
    assert.equal((await fetch(`${player.base}/api/watch`, { method: 'POST', headers: finished.cookie, body: '{}' })).status, 200);
  } finally { await close(player); }
});

test('without public_url the callback follows the public host, and a fixed public_url is not overridden', async () => {
  const derived = await makeApp({ everyone: true }, pretendDiscord());
  try {
    const started = await startLogin(derived.base, { headers: { 'X-Forwarded-Proto': 'https', 'X-Forwarded-Host': 'discord-app.example' } });
    assert.equal(started.query.redirect_uri, 'https://discord-app.example/auth/callback');
    const local = await startLogin(derived.base);
    assert.equal(local.query.redirect_uri, `${derived.base}/auth/callback`);
  } finally { await close(derived); }

  const fixed = await makeApp({ everyone: true, public_url: 'https://discord-app.example' }, pretendDiscord());
  try {
    const started = await startLogin(fixed.base, { headers: { 'X-Forwarded-Proto': 'http', 'X-Forwarded-Host': 'evil.example' } });
    assert.equal(started.query.redirect_uri, 'https://discord-app.example/auth/callback');
  } finally { await close(fixed); }
});

test('browser sign-in does not weaken the signed Discord Activity path', async () => {
  const app = await makeApp({ everyone: true, public_url: 'https://discord-app.example' }, pretendDiscord());
  try {
    const invalid = { ...authHeaders(), 'X-Signature-Ed25519': Buffer.from('bad').toString('base64') };
    assert.equal((await fetch(`${app.base}/api/watch`, { method: 'POST', headers: invalid, body: '{}' })).status, 401);
    const lower = Object.fromEntries(Object.entries(authHeaders()).map(([name, value]) => [name.toLowerCase(), value]));
    assert.equal(signedUser(lower, APP, keys.publicKey)?.user, ADA);
    assert.equal((await fetch(`${app.base}/api/watch`, { method: 'POST', headers: authHeaders(), body: '{}' })).status, 200);
  } finally { await close(app); }
});

test('the hotel page also offers browser sign-in when opened outside Discord', async () => {
  const app = await makeApp({ everyone: true, hotel: 'delphine', public_url: 'https://discord-app.example' }, pretendDiscord());
  try {
    const page = await (await fetch(`${app.base}/hotel/`)).text();
    assert.match(page, /id="signin"/);
    assert.match(page, /href="\/auth\/login\?next=%2Fhotel%2F"/);
    const start = await fetch(`${app.base}/api/hotel/start`);
    assert.equal(start.status, 401);
    assert.deepEqual(await start.json(), { error: 'signed_out', message: 'Sign in with Discord to use this page, or open it from Discord.', login: '/auth/login' });
  } finally { await close(app); }
});
