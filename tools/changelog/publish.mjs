import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

export const channel = '468980578289713176';
const guild = '468979034571931648';
const shaPattern = /^[a-f0-9]{40}$/;
const idPattern = /^[a-z0-9][a-z0-9-]{0,79}$/;
const hash = x => createHash('sha256').update(JSON.stringify(x)).digest('hex');
function requireValue(ok, message) { if (!ok) throw new Error(message); }
// "No announcement" filler such as `none (Help text refresh only).`, `n/a`,
// `Not player-facing` or `Internal only` means the author wanted no post. The
// publisher treats it as blank; the PR check asks for a truly blank field.
const fillerHead = /^(?:none|nil|nothing|n\/?a|not applicable|no changelog(?: entry| needed)?|no changes?|skip(?:ped)?|internal|docs?|documentation|tests?|test data|ci|tooling|build(?: fix)?|refactor(?:ing)?|maintenance|dev(?:eloper)?)(?: changes?)?(?: only)?(?=$|\s*[.,;:!?(\[\-\u2013\u2014])/u;
const fillerPhrase = /^(?:no|not|non)[\s-]+(?:a[\s-]+)?(?:player|user)[\s-]+(?:facing|visible)\b/u;
export function isNoChangeFiller(entry) {
  const text = String(entry ?? '').normalize('NFKC').toLowerCase()
    .replace(/^[\s`*_()[\]{}:]+|[\s`*_()[\]{}:.!?]+$/g, '').trim();
  return text === '' || /^[-\u2013\u2014]+$/u.test(text) || fillerHead.test(text) || fillerPhrase.test(text);
}
export function changelogLine(body, { rejectFiller = false } = {}) {
  if (body == null) return null;
  requireValue(typeof body === 'string' && body.length <= 65536, 'Invalid PR body');
  // Examples inside comments or fenced code are not opt-ins.
  const visible = body.replace(/<!--[\s\S]*?(?:-->|$)/g, '');
  let fence = null;
  const entries = [];
  // Repeated Windows newline translation can produce CRCRLF. Only consume
  // CRs immediately before LF; embedded CRs remain invalid line content.
  for (const line of visible.split(/\r*\n/)) {
    const delimiter = line.match(/^\s*(`{3,}|~{3,})/);
    if (delimiter) {
      if (!fence) fence = delimiter[1];
      else if (delimiter[1][0] === fence[0] && delimiter[1].length >= fence.length) fence = null;
      continue;
    }
    if (fence) continue;
    const match = line.match(/^Changelog:[ \t]*(.*)$/i);
    if (match) entries.push(match[1].trim());
  }
  requireValue(entries.length <= 1, 'Use only one Changelog: line');
  if (!entries[0]) return null;
  if (isNoChangeFiller(entries[0])) {
    requireValue(!rejectFiller, 'Changelog filler such as "none (...)" or "n/a" is not announcement text; leave the Changelog: line blank when nothing changes for players');
    return null;
  }
  // A template marker is not announcement copy, even if prose follows on
  // later lines. Do not silently publish the marker or guess at that prose.
  const marker = entries[0].normalize('NFKC').toLowerCase()
    .replace(/^[\s`*_[\]{}:]+|[\s`*_[\]{}:.!?]+$/g, '').trim();
  const placeholders = new Set(['required', 'optional', 'todo', 'to do', 'tbd',
    'to be determined', 'fixme', 'pending', 'placeholder', 'example', 'your changelog here',
    'changelog text here', 'player-facing text here']);
  // A flattened second label must not turn a template marker into copy.
  const nestedMarker = marker.split(/\s+player changelog\s*:/u)[0]
    .replace(/[\s`*_[\]{}:.!?]+$/g, '').trim();
  requireValue(!placeholders.has(nestedMarker) &&
    !/^(?:enter|insert|write|add|fill in|describe|replace)(?: the| your| a)? (?:changelog|player-facing|player-visible)(?:\b|$)/u.test(marker),
  'Changelog placeholder is not announcement text; fill in the same line or leave it blank');
  format({ schema: 1, id: 'validation', commit: 'a'.repeat(40), heading: '', entries, skip: '' });
  return entries[0];
}
export function format(m) {
  requireValue(m && m.schema === 1 && idPattern.test(m.id) && shaPattern.test(m.commit), 'Invalid manifest identity/commit');
  requireValue(Array.isArray(m.entries) && m.entries.length <= 40, 'Invalid entries');
  requireValue(typeof m.skip === 'string' && m.skip.length <= 300, 'skip must be a reason string');
  requireValue((m.entries.length === 0) === (m.skip.length > 0), 'Use entries OR an explicit skip reason');
  requireValue(typeof m.heading === 'string' && m.heading.length <= 120, 'Invalid heading');
  const safe = s => typeof s === 'string' && s.length > 0 && s.length <= 1500 && !/[\r\n\x00-\x1f\x7f@<>\u202e\u202d]/u.test(s);
  requireValue(!m.heading || safe(m.heading), 'Unsafe heading');
  requireValue(m.entries.every(safe), 'Unsafe/oversized entry; mentions and multiline entries are forbidden');
  if (!m.entries.length) return [];
  const chunks = [];
  let current = m.heading ? '## ' + m.heading : '';
  for (const entry of m.entries) {
    const line = '- ' + entry;
    if (current && current.length + line.length + 1 > 1900) { chunks.push(current); current = ''; }
    current += (current ? '\n' : '') + line;
  }
  if (current) chunks.push(current);
  return chunks;
}
const maxAttempts = 5;
const newRateBudget = () => ({ remaining: 180_000 });
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
class RateLimitRejected extends Error {
  constructor(service) {
    super(service + ' rate limit: retry later (request was rejected, not delivered).');
    this.service = service;
  }
}
function secondsDelay(value) {
  if ((typeof value !== 'number' && typeof value !== 'string') || String(value).trim() === '') return null;
  const seconds = Number(value);
  return Number.isFinite(seconds) && seconds >= 0 ? Math.ceil(seconds * 1000) : null;
}
function headerDelay(value, now) {
  const seconds = secondsDelay(value);
  if (seconds !== null) return seconds;
  const date = typeof value === 'string' && /^[A-Z][a-z]{2}, .* GMT$/.test(value) ? Date.parse(value) : NaN;
  return Number.isFinite(date) ? Math.max(0, date - now) : null;
}
function rateLimitDelay(service, response, body, now, count) {
  const retries = [headerDelay(response.headers.get('retry-after'), now)];
  if (service === 'GitHub') {
    if (response.headers.get('x-ratelimit-remaining') === '0') {
      const reset = secondsDelay(response.headers.get('x-ratelimit-reset'));
      if (reset !== null) retries.push(Math.max(0, reset - now) + 1000);
    }
    // GitHub's secondary limit may not advertise a retry time.
    if (retries.every(delay => delay === null)) return 60_000 * 2 ** count;
  } else {
    retries.push(secondsDelay(body?.retry_after));
  }
  const valid = retries.filter(delay => delay !== null);
  return valid.length ? Math.max(250, ...valid) : null;
}
export async function request(url, options = {}, { fetcher = fetch, sleep = wait, now = Date.now, rateBudget = newRateBudget(), onThrottle = () => {} } = {}) {
  const host = new URL(url).hostname;
  const service = host === 'api.github.com' ? 'GitHub' : host === 'discord.com' ? 'Discord' : 'HTTP';
  const method = options.method ?? 'GET';
  let rateCount = 0;
  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    let response;
    try { response = await fetcher(url, { ...options, redirect: 'error', signal: AbortSignal.timeout(15000) }); }
    catch { throw new Error('Transport failed; delivery may be uncertain. Inspect receipt before retrying.'); }
    const body = await response.json().catch(() => null);
    if (response.status === 404 && options.allowNotFound) return null;
    const githubLimited = service === 'GitHub' && response.status === 403 &&
      (response.headers.get('x-ratelimit-remaining') === '0' ||
       /(?:secondary rate limit|api rate limit exceeded)/i.test(typeof body?.message === 'string' ? body.message : ''));
    if (response.status === 429 || githubLimited) {
      const delay = rateLimitDelay(service, response, body, now(), rateCount++);
      if (attempt + 1 === maxAttempts || delay === null || delay > rateBudget.remaining)
        throw new RateLimitRejected(service);
      rateBudget.remaining -= delay;
      onThrottle(service, delay);
      await sleep(delay);
      continue;
    }
    // 409 on a GitHub write means the branch moved under it: nothing was written.
    if (response.status === 409 && service === 'GitHub' && method !== 'GET' && attempt + 1 < maxAttempts) {
      await sleep(1000 * 2 ** attempt);
      continue;
    }
    if (response.status >= 500 && method === 'GET' && attempt + 1 < maxAttempts) {
      await sleep(1000 * 2 ** attempt);
      continue;
    }
    requireValue(response.ok, 'HTTP ' + response.status + '; inspect receipt before retrying');
    return body;
  }
}
export async function deliver(m, { load, save, post, verify, remove }) {
  const chunks = format(m), digest = hash(m);
  let receipt = await load(m.id);
  if (receipt) {
    requireValue(receipt.digest === digest, 'Manifest changed after delivery began');
    requireValue(receipt.messages.every(x => x.state === 'sent'), 'Uncertain delivery: reconcile pending receipt manually');
  } else receipt = { schema: 1, digest, commit: m.commit, messages: [], skip: m.skip };
  if (!chunks.length) { await save(m.id, receipt); return receipt; }
  if (receipt.messages.length === chunks.length) return receipt;
  await verify();
  for (let i = receipt.messages.length; i < chunks.length; i++) {
    receipt.messages.push({ state: 'pending', chunk: i, contentHash: hash(chunks[i]) });
    await save(m.id, receipt); // Durable reservation BEFORE external side effect.
    let message;
    try { message = await post(chunks[i]); }
    catch (error) {
      // All POST attempts returned a definite throttle rejection. Persist removal
      // of only this unsent reservation so a rerun can pick up after sent chunks.
      // A failed cleanup write, timeout, or 5xx still fails closed.
      if (error instanceof RateLimitRejected && error.service === 'Discord') {
        receipt.messages.pop();
        // The catch-up skips every PR that has a receipt, so an empty one goes.
        if (remove && !receipt.messages.length) await remove(m.id);
        else await save(m.id, receipt);
      }
      throw error;
    }
    requireValue(/^\d+$/.test(message?.id) && message.channel_id === channel, 'Invalid Discord confirmation; delivery uncertain');
    receipt.messages[i] = { ...receipt.messages[i], state: 'sent', id: message.id };
    await save(m.id, receipt); // Failure leaves pending and forbids automatic replay.
  }
  return receipt;
}
// Checks the switches and the webhook, then returns the function that delivers one manifest.
async function openPublisher(env, enabled, { api, http }) {
  requireValue(enabled === 'true', 'Publishing disabled');
  requireValue(env.DISCORD_CHANGELOG_WEBHOOK, 'Missing DISCORD_CHANGELOG_WEBHOOK');
  const url = new URL(env.DISCORD_CHANGELOG_WEBHOOK);
  requireValue(url.protocol === 'https:' && url.hostname === 'discord.com' && /^\/api\/webhooks\/\d+\/[A-Za-z0-9_-]+$/.test(url.pathname) && !url.search && !url.hash && !url.username && !url.password, 'Invalid webhook URL');
  // Branch must be explicitly provisioned. Never silently fall back to ephemeral state.
  await api('git/ref/heads/' + stateBranch);
  const shas = new Map();
  const load = async id => {
    const f = await api('contents/receipts/' + id + '.json?ref=' + stateBranch, { allowNotFound: true });
    if (f === null) return null;
    requireValue(f.type === 'file' && f.size <= 70000, 'Invalid receipt file');
    shas.set(id, f.sha);
    return JSON.parse(Buffer.from(f.content, 'base64').toString('utf8'));
  };
  const save = async (id, value) => {
    const result = await api('contents/receipts/' + id + '.json', { method: 'PUT', body: JSON.stringify({
      branch: stateBranch, message: 'Record changelog delivery ' + id,
      content: Buffer.from(JSON.stringify(value, null, 2) + '\n').toString('base64'), ...(shas.has(id) ? { sha: shas.get(id) } : {})
    }) });
    shas.set(id, result.content.sha);
  };
  const remove = async id => {
    await api('contents/receipts/' + id + '.json', { method: 'DELETE', body: JSON.stringify({
      branch: stateBranch, message: 'Release unsent changelog delivery ' + id, sha: shas.get(id)
    }) });
    shas.delete(id);
  };
  let verified = false;
  return m => deliver(m, {
    load, save, remove,
    verify: async () => {
      if (verified) return;
      const webhook = await http(url.href);
      requireValue(webhook.type === 1 && webhook.channel_id === channel && webhook.guild_id === guild, 'Webhook destination mismatch');
      verified = true;
    },
    post: content => http(url.href + '?wait=true', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ content, allowed_mentions: { parse: [], users: [], roles: [], replied_user: false } }) })
  });
}
const stateBranch = 'discord-changelog-receipts';
// Merges before this one were posted, or left out on purpose, by the older
// one-run-per-merge publisher. Never look further back.
const catchUpStart = Date.parse('2026-12-22T05:00:00Z');
const catchUpWindow = 7 * 24 * 3600 * 1000;
const postInterval = 3000; // Discord allows about 30 webhook posts a minute.
// Merged PRs of the window, oldest first.
async function recentMerges(api, branch, since) {
  const found = new Map();
  for (let page = 1; page <= 50; page++) {
    const pulls = await api('pulls?state=closed&base=' + encodeURIComponent(branch) + '&sort=updated&direction=desc&per_page=100&page=' + page);
    requireValue(Array.isArray(pulls), 'Invalid pull request list');
    for (const pr of pulls)
      if (pr?.merged_at && Date.parse(pr.merged_at) >= since) found.set(pr.number, pr);
    // A PR is never updated before it merges, so older pages hold nothing newer.
    if (pulls.length < 100 || Date.parse(pulls.at(-1).updated_at) < since) break;
  }
  return [...found.values()].sort((a, b) => Date.parse(a.merged_at) - Date.parse(b.merged_at) || a.number - b.number);
}
// Posts the line of every recently merged PR that has no receipt yet. One run
// covers any number of merges, so it does not matter that GitHub drops the
// waiting runs in between when the runner queue is full.
export async function catchUp(env, { api, http, sleep = wait, now = Date.now }) {
  const branch = (await api('')).default_branch;
  requireValue(env.GITHUB_REF === 'refs/heads/' + branch, 'Catch-up must run on the default branch');
  const merges = await recentMerges(api, branch, Math.max(catchUpStart, now() - catchUpWindow));
  const folder = (await api('git/trees/' + stateBranch)).tree?.find(entry => entry.path === 'receipts' && entry.type === 'tree');
  requireValue(folder, 'Missing receipts folder');
  const listing = await api('git/trees/' + folder.sha);
  requireValue(Array.isArray(listing?.tree) && listing.truncated === false, 'Receipt list is incomplete');
  const receipts = new Set(listing.tree.map(file => file.path));
  let publish, posted = 0;
  for (const listed of merges) {
    const { number } = listed;
    if (receipts.has('pr-' + number + '.json')) continue;
    let entry;
    try { entry = changelogLine(listed.body); }
    catch (error) { console.log('::warning::PR #' + number + ' was not announced: ' + error.message); continue; }
    if (!entry) continue;
    publish ??= await openPublisher(env, env.MERGE_CHANGELOG_ENABLED, { api, http });
    const pr = await api('pulls/' + number);
    requireValue(pr.number === number && pr.merged === true && pr.base?.ref === branch && pr.base?.repo?.full_name === env.GITHUB_REPOSITORY &&
      shaPattern.test(pr.merge_commit_sha) && pr.merge_commit_sha === listed.merge_commit_sha, 'PR merge confirmation mismatch');
    const comparison = await api('compare/' + pr.merge_commit_sha + '...' + encodeURIComponent(branch));
    requireValue(['ahead', 'identical'].includes(comparison.status), 'Commit must be on default branch history');
    if (posted) await sleep(postInterval);
    const id = 'pr-' + number;
    await publish({ schema: 1, id, commit: pr.merge_commit_sha, heading: '', entries: [entry], skip: '' });
    posted++;
    console.log('Announced ' + id);
  }
  console.log(posted + ' changelog line(s) posted.');
  return posted;
}
export async function run(env, event, deps = {}) {
  requireValue(env.GITHUB_REPOSITORY === 'Civ13/Civ13', 'Unexpected repository');
  // Bound accumulated rate-limit waiting across both services for this run.
  const transport = {
    fetcher: deps.fetcher, sleep: deps.sleep, now: deps.now, rateBudget: newRateBudget(),
    onThrottle: deps.onThrottle ?? ((service, delay) => console.log(service + ' rate limit: waiting ' + delay + ' ms'))
  };
  const http = deps.http ?? ((url, options) => request(url, options, transport));
  const api = deps.api ?? ((path, options) => request('https://api.github.com/repos/Civ13/Civ13' + (path ? '/' + path : ''), {
    ...options, headers: { Authorization: 'Bearer ' + env.GITHUB_TOKEN, Accept: 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28', 'Content-Type': 'application/json' }
  }, transport));
  if (env.GITHUB_EVENT_NAME === 'push' || env.GITHUB_EVENT_NAME === 'schedule')
    return catchUp(env, { api, http, sleep: deps.sleep, now: deps.now });
  const repo = await api('');
  const branch = repo.default_branch;
  let commit, name;
  const dry = env.GITHUB_EVENT_NAME === 'workflow_dispatch' && event.inputs?.dry_run !== 'false';
  if (env.GITHUB_EVENT_NAME === 'workflow_dispatch') {
    requireValue(env.GITHUB_REF === 'refs/heads/' + branch, 'Dispatch must run on default branch');
    commit = event.inputs?.commit; name = event.inputs?.manifest;
    requireValue(dry || event.inputs?.confirm_live === 'true', 'Explicit live confirmation required');
  } else {
    requireValue(env.GITHUB_EVENT_NAME === 'deployment_status' && event.deployment_status?.state === 'success', 'Not a successful deployment');
    const deployment = await api('deployments/' + event.deployment?.id);
    requireValue(deployment.environment === 'production' && deployment.production_environment === true, 'Not production');
    requireValue(deployment.ref === branch && deployment.task === 'deploy', 'Untrusted deployment ref/task');
    const statuses = await api('deployments/' + deployment.id + '/statuses');
    requireValue(statuses[0]?.id === event.deployment_status.id && statuses[0]?.state === 'success', 'Stale deployment event');
    commit = deployment.sha;
    name = deployment.payload?.changelog;
  }
  requireValue(shaPattern.test(commit) && idPattern.test(name), 'Full SHA and manifest ID required');
  const comparison = await api('compare/' + commit + '...' + encodeURIComponent(branch));
  requireValue(['ahead', 'identical'].includes(comparison.status), 'Commit must be on default branch history');
  const file = await api('contents/changelogs/' + name + '.json?ref=' + encodeURIComponent(branch));
  requireValue(file.type === 'file' && file.size <= 70000, 'Manifest must be a bounded file');
  const m = JSON.parse(Buffer.from(file.content, 'base64').toString('utf8'));
  requireValue(m.id === name && m.commit === commit, 'Manifest/ship commit mismatch');
  const chunks = format(m);
  if (dry) { console.log(JSON.stringify({ dry_run: true, manifest: name, commit, chunks, skip: m.skip }, null, 2)); return; }
  const publish = await openPublisher(env, env.CHANGELOG_ENABLED, { api, http });
  const receipt = await publish(m);
  console.log(JSON.stringify({ manifest: name, commit, receipt }));
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    if (process.argv.includes('--validate')) {
      for (const file of readdirSync('changelogs').filter(x => x.endsWith('.json'))) {
        const m = JSON.parse(readFileSync('changelogs/' + file, 'utf8'));
        requireValue(file === m.id + '.json', 'Filename/ID mismatch'); format(m);
      }
    } else await run(process.env, JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8')));
  } catch (error) { console.error(error.message); process.exitCode = 1; }
}
