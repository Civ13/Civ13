import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { changelogLine, isNoChangeFiller, request, run, channel } from './publish.mjs';
import { checkQueues } from './check-queues.mjs';
import { checkPR } from './check-pr.mjs';
import { readFileSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

// Exact malformed tail from PR #3184 before its description was corrected.
const incidentTail = 'Changelog: required\nLauncher update failures now include safe diagnostic codes to help identify connection problems without exposing private error text.';
const flattenedTail = 'Changelog: required  Player changelog: Nomads TEST gains automatic updates that save the world before restarting and restore the saved round afterward. Update failures stop the updater for investigation. Availability remains pending installation and runtime verification.';

test('actual edited PR event CLI rejects the incident and accepts corrected same-line text', () => {
  const dir = mkdtempSync(join(tmpdir(), 'changelog-pr-'));
  try {
    const eventPath = join(dir, 'event.json');
    for (const newline of ['\n', '\r\n', '\r\r\n']) {
      const invalid = incidentTail.replaceAll('\n', newline);
      const corrected = invalid.replace('required' + newline, '');
      for (const [body, status] of [[invalid, 1], [flattenedTail, 1], [corrected, 0], ['Changelog:', 0]]) {
        writeFileSync(eventPath, JSON.stringify({ action: 'edited', pull_request: { body } }));
        const result = spawnSync(process.execPath, ['tools/changelog/check-pr.mjs'], {
          env: { ...process.env, GITHUB_EVENT_PATH: eventPath }, encoding: 'utf8',
        });
        assert.equal(result.status, status, result.stderr);
        if (status === 1) assert.match(result.stderr, /placeholder/);
      }
    }
  } finally { rmSync(dir, { recursive: true, force: true }); }
});

test('publisher queue guard keeps the manifest queue and the self-emptying merge queue', () => {
  const manifest = 'concurrency:\n  group: discord-changelog-shipped\n  cancel-in-progress: false\n  queue: max\njobs:\n';
  const merge = 'concurrency:\n  group: discord-changelog-catch-up\n  cancel-in-progress: false\njobs:\n';
  const files = { 'changelog.yml': manifest, 'changelog-merge.yml': merge };
  checkQueues(files);
  for (const invalid of [manifest.replace('max', 'single'), manifest.replace('false', 'true'), manifest.replace('  queue: max\n', ''), manifest.replace('discord-changelog-shipped', 'another-group')]) assert.throws(() => checkQueues({ ...files, 'changelog.yml': invalid }));
  for (const invalid of [manifest, merge.replace('false', 'true'), merge.replace('jobs:', '  queue: max\njobs:'), merge.replace('-catch-up', '')]) assert.throws(() => checkQueues({ ...files, 'changelog-merge.yml': invalid }));
  assert.throws(() => checkQueues({ ...files, 'other.yml': 'concurrency:\n  queue: nonsense\n' }));
});

test('only an explicit visible single line opts in', () => {
  for (const body of [null, '', 'Ordinary description', 'Changelog:', 'Changelog:  ', '<!-- Changelog: example -->', '```md\nChangelog: example\n```', '> Changelog: quoted', '    Changelog: code']) assert.equal(changelogLine(body), null);
  assert.equal(changelogLine('Details\r\nChangelog: Fixed crafting.\r\nMore details'), 'Fixed crafting.');
  for (const body of ['Changelog: one\nChangelog: two', 'Changelog: @everyone', 'Changelog: <@123>', 'Changelog: ' + 'x'.repeat(1501)]) assert.throws(() => changelogLine(body));
});

test('placeholder markers and template prompts fail the publisher and PR description check', () => {
  for (const marker of ['required', 'REQUIRED.', '**required**', '[TODO]', '`TBD`', 'to be determined',
    'FIXME', 'optional', 'placeholder', 'example', 'your changelog here',
    'Enter your changelog here', 'Describe the player-visible change', 'Replace the changelog text']) {
    const body = `Changelog: ${marker}\nLauncher update failures now include safe diagnostic codes.`;
    assert.throws(() => changelogLine(body), /placeholder/);
    assert.throws(() => checkPR({ pull_request: { body } }), /placeholder/);
  }
  const text = 'Launcher update failures now include safe diagnostic codes to help identify connection problems without exposing private error text.';
  assert.equal(checkPR({ pull_request: { body: `Changelog: ${text}\n\nVerification: offline checks passed.` } }), text);
  assert.equal(changelogLine('Changelog: Required tools are shown before crafting.'), 'Required tools are shown before crafting.');
  assert.equal(changelogLine('Changelog: Added a TODO list to the journal.'), 'Added a TODO list to the journal.');
  assert.throws(() => checkPR({}), /PR event/);
});

test('no-change filler is never published and the PR check asks for a blank field', () => {
  // Exact lines merged on 2026-11-22 (#6882, #6840, #6805, #6796); three of them posted.
  const filler = ['none (Help text refresh only).', 'none (test data only)', 'none.', 'none (build fix).',
    'None', '(none)', '*None*', 'N/A', 'n/a - tooling only', 'NA', 'nil', 'Nothing.', 'not applicable',
    'No changelog', 'No changelog needed.', 'No changes', 'No player-facing changes.', 'Not player-facing (CI)',
    'Non-player-facing change', 'No player visible change', 'Internal only', 'Internal: refactor', 'Docs only.',
    'Documentation', 'Tests only', 'Test data only', 'CI', 'Tooling', 'Build fix', 'Refactor', 'Maintenance.',
    'Developer only', 'Skip', '-', '\u2014', '`none`'];
  for (const entry of filler) {
    const body = `Summary\n\nChangelog: ${entry}\n\nChecks passed.`;
    assert.equal(isNoChangeFiller(entry), true, entry);
    assert.equal(changelogLine(body), null, entry);
    assert.throws(() => checkPR({ pull_request: { body } }), /leave the Changelog: line blank/, entry);
  }
  // Ordinary announcements that merely start with similar words still post.
  for (const text of ['None of your stored food spoils in a cellar any more.', 'Nothing burns in a stone oven unless it is lit.',
    'No more lag when many players stand near water.', 'Internal combustion engines now need oil.',
    'Documents can now be sealed with wax.', 'Tests of strength at the training post give smaller gains.',
    'Build menus show which tools each recipe needs.', 'Maintenance kits repair worn tools.',
    'Not every tree drops seeds now.', 'Skipping stones across water is now possible.']) {
    assert.equal(isNoChangeFiller(text), false, text);
    assert.equal(changelogLine(`Changelog: ${text}`), text);
    assert.equal(checkPR({ pull_request: { body: `Changelog: ${text}` } }), text);
  }
});

test('installed template and documented placeholder labels do not become announcements', () => {
  const template = readFileSync('.github/pull_request_template.md', 'utf8');
  assert.equal(checkPR({ pull_request: { body: template } }), null);
  assert.equal(changelogLine('## Changelog: required\n<!-- Changelog: TODO -->\n```text\nChangelog: required\n```'), null);
  const filled = template.replace(/Changelog:\s*$/, 'Changelog: Fixed crafting cancellation.');
  assert.equal(checkPR({ pull_request: { body: filled } }), 'Fixed crafting cancellation.');
});

test('flattened placeholder with a second player changelog label is rejected', () => {
  // The actual PR #3174 paragraph is not an opt-in; moving its field onto a
  // separate line must not make its required marker publishable.
  assert.equal(changelogLine('Description.  ' + flattenedTail), null);
  for (const body of [flattenedTail, flattenedTail.replace('required', '**TODO**'),
    flattenedTail.replace('required  Player changelog:', 'TBD. PLAYER CHANGELOG :')]) {
    assert.throws(() => changelogLine(body), /placeholder/);
    assert.throws(() => checkPR({ pull_request: { body } }), /placeholder/);
  }
});

test('repeated CR before LF preserves explicit single-line changelogs', () => {
  const newline = '\r\r\n'; // Windows text output can translate an existing CRLF again.
  assert.equal(changelogLine(`Details${newline}changelog: Fixed crafting.${newline}`), 'Fixed crafting.');
  assert.throws(() => changelogLine(`Changelog: one${newline}Changelog: two${newline}`), /only one/);
  assert.equal(changelogLine(`\`\`\`md${newline}Changelog: example${newline}\`\`\`${newline}`), null);
  assert.equal(changelogLine(`> Changelog: quoted${newline}`), null);
  assert.equal(changelogLine(`Changelog: first\rsecond${newline}`), null);
});

const sha = n => String(n).padStart(40, 'b');
const merged = (number, body, at = '2026-12-23T00:00:00Z', change = {}) => ({ number, merged: true, merged_at: at, updated_at: at, body, merge_commit_sha: sha(number), base: { ref: 'master', repo: { full_name: 'Civ13/Civ13' } }, ...change });
const env = { GITHUB_REPOSITORY: 'Civ13/Civ13', GITHUB_EVENT_NAME: 'push', GITHUB_REF: 'refs/heads/master', MERGE_CHANGELOG_ENABLED: 'true', DISCORD_CHANGELOG_WEBHOOK: 'https://discord.com/api/webhooks/123/token' };
const now = () => Date.parse('2026-12-23T12:00:00Z');

// A fake GitHub and Discord. receipts maps a receipt ID to its content.
function harness(prs, { receipts = {}, authoritative = {}, perPage = 100, post } = {}) {
  const posts = [], calls = [], sleeps = [];
  const api = async (path, options = {}) => {
    calls.push((options.method ?? 'GET') + ' ' + path);
    if (path === '') return { default_branch: 'master' };
    if (path.startsWith('pulls?')) {
      const page = Number(path.match(/&page=(\d+)/)[1]);
      return structuredClone(prs.toSorted((a, b) => Date.parse(b.updated_at) - Date.parse(a.updated_at)).slice((page - 1) * perPage, page * perPage));
    }
    if (path.startsWith('pulls/')) { const n = Number(path.slice(6)); return structuredClone({ ...prs.find(pr => pr.number === n), ...authoritative[n] }); }
    if (path === 'git/trees/discord-changelog-receipts') return { truncated: false, tree: [{ path: 'receipts', type: 'tree', sha: 'folder' }] };
    if (path === 'git/trees/folder') return { truncated: false, tree: Object.keys(receipts).map(id => ({ path: id + '.json', type: 'blob' })) };
    if (path.startsWith('compare/')) return { status: 'ahead' };
    if (path.startsWith('git/ref/')) return {};
    const id = path.match(/^contents\/receipts\/([^.]+)\.json/)?.[1];
    if (!id) throw Error('Unexpected API path: ' + path);
    if (options.method === 'DELETE') { delete receipts[id]; return {}; }
    if (options.method === 'PUT') { receipts[id] = JSON.parse(Buffer.from(JSON.parse(options.body).content, 'base64')); return { content: { sha: 'receipt' } }; }
    return receipts[id] ? { type: 'file', size: 100, sha: 'receipt', content: Buffer.from(JSON.stringify(receipts[id])).toString('base64') } : null;
  };
  const http = async (_, options) => {
    if (!options) return { type: 1, channel_id: channel, guild_id: '468979034571931648' };
    const body = JSON.parse(options.body);
    assert.deepEqual(body.allowed_mentions.parse, []);
    assert.ok(Object.values(receipts).some(receipt => receipt.messages?.[0]?.state === 'pending'), 'reserved before posting');
    if (post) await post(body.content);
    posts.push(body.content);
    return { id: String(posts.length), channel_id: channel };
  };
  return { api, http, now, sleep: async ms => { sleeps.push(ms); }, posts, calls, sleeps, receipts };
}

test('one run posts every missed merge once, oldest first, and a second run posts nothing', async () => {
  const h = harness([merged(3, 'Changelog: Third.', '2026-12-23T03:00:00Z'), merged(1, 'Changelog: First.', '2026-12-23T01:00:00Z'),
    merged(2, 'Changelog:', '2026-12-23T02:00:00Z'), merged(4, 'Changelog: Already posted.', '2026-12-23T04:00:00Z')], { receipts: { 'pr-4': { schema: 1 } } });
  await run(env, {}, h);
  assert.deepEqual(h.posts, ['- First.', '- Third.']);
  assert.deepEqual(h.sleeps, [3000]);
  assert.deepEqual(Object.keys(h.receipts).sort(), ['pr-1', 'pr-3', 'pr-4']);
  assert.equal(h.receipts['pr-3'].messages[0].state, 'sent');
  await run({ ...env, GITHUB_EVENT_NAME: 'schedule' }, {}, h);
  assert.equal(h.posts.length, 2);
});

test('a backlog run of the older publisher finds the same receipt content', async () => {
  // Its digest covered exactly these fields, in this order.
  const h = harness([merged(7, 'Changelog: Same.')]);
  await run(env, {}, h);
  const digest = createHash('sha256').update(JSON.stringify({ schema: 1, id: 'pr-7', commit: sha(7), heading: '', entries: ['Same.'], skip: '' })).digest('hex');
  assert.equal(h.receipts['pr-7'].digest, digest);
});

test('merges before the catch-up start, or older than a week, are left alone', async () => {
  const early = harness([merged(1, 'Changelog: Old.', '2026-12-22T04:59:59Z', { updated_at: '2026-12-23T00:00:00Z' }), merged(2, 'Changelog: New.', '2026-12-22T05:09:27Z')]);
  await run(env, {}, early);
  assert.deepEqual(early.posts, ['- New.']);
  const later = harness([merged(1, 'Changelog: Old.', '2027-01-01T00:00:00Z'), merged(2, 'Changelog: New.', '2027-01-08T00:00:00Z')]);
  later.now = () => Date.parse('2027-01-09T00:00:00Z');
  await run(env, {}, later);
  assert.deepEqual(later.posts, ['- New.']);
});

test('every page of the window is read, and closed unmerged PRs are ignored', async () => {
  const prs = Array.from({ length: 230 }, (_, i) => merged(i + 1, i % 100 ? 'Changelog:' : 'Changelog: Line ' + i + '.', new Date(Date.parse('2026-12-23T00:00:00Z') + i * 1000).toISOString()));
  prs.push(merged(999, 'Changelog: Never merged.', undefined, { merged_at: null }));
  const h = harness(prs);
  await run(env, {}, h);
  assert.deepEqual(h.posts, ['- Line 0.', '- Line 100.', '- Line 200.']);
});

test('a line that fails validation is skipped without holding up the others', async () => {
  for (const body of [incidentTail, flattenedTail, 'Changelog: @everyone']) {
    const h = harness([merged(1, body, '2026-12-23T01:00:00Z'), merged(2, 'Changelog: Good.', '2026-12-23T02:00:00Z')]);
    await run(env, {}, h);
    assert.deepEqual(h.posts, ['- Good.']);
    assert.deepEqual(Object.keys(h.receipts), ['pr-2']);
  }
});

test('an uncertain delivery stops the run and is never repeated; the rest follow next time', async () => {
  let fail = true;
  const h = harness([merged(1, 'Changelog: One.', '2026-12-23T01:00:00Z'), merged(2, 'Changelog: Two.', '2026-12-23T02:00:00Z')], { post: async () => { if (fail) throw Error('Transport failed'); } });
  await assert.rejects(run(env, {}, h), /Transport/);
  assert.equal(h.receipts['pr-1'].messages[0].state, 'pending');
  fail = false;
  await run(env, {}, h);
  assert.deepEqual(h.posts, ['- Two.']);
});

test('a line Discord definitely refused leaves no receipt and posts next time', async () => {
  const h = harness([merged(1, 'Changelog: One.')]);
  const { http, api } = h;
  const limited = async (url, options) => options?.method === 'POST'
    ? { ok: false, status: 429, headers: new Headers({ 'retry-after': '999' }), json: async () => ({}) }
    : { ok: true, status: 200, headers: new Headers(), json: async () => http(url) };
  await assert.rejects(run(env, {}, { api, now, sleep: h.sleep, fetcher: limited }), /Discord rate limit/);
  assert.deepEqual(h.receipts, {});
  await run(env, {}, h);
  assert.deepEqual(h.posts, ['- One.']);
});

test('a GitHub 409 write is retried because nothing was written', async () => {
  const replies = [409, 409, 200], sleeps = [];
  const fetcher = async () => { const status = replies.shift(); return { ok: status === 200, status, headers: new Headers(), json: async () => ({ done: true }) }; };
  assert.deepEqual(await request('https://api.github.com/x', { method: 'PUT' }, { fetcher, sleep: async ms => sleeps.push(ms) }), { done: true });
  assert.deepEqual(sleeps, [1000, 2000]);
  await assert.rejects(request('https://discord.com/x', { method: 'POST' }, { fetcher: async () => ({ ok: false, status: 409, headers: new Headers(), json: async () => ({}) }) }), /409/);
});

test('blank or filler fields need no credentials and cause no external effects', async () => {
  for (const body of [null, 'Description', 'Changelog:', 'Help refresh.\n\nChangelog: none (Help text refresh only).\n', 'Changelog: N/A\nFixed crafting.']) {
    const h = harness([merged(1, body)]);
    h.http = async () => { throw Error('Must not call Discord'); };
    await run({ ...env, MERGE_CHANGELOG_ENABLED: '', DISCORD_CHANGELOG_WEBHOOK: '' }, {}, h);
    assert.ok(h.calls.every(call => call.startsWith('GET ') && !call.startsWith('GET contents')));
  }
});

test('other branches, mismatched PRs, cut-short receipt lists and disabled publishing fail closed', async () => {
  const prs = [merged(1, 'Changelog: One.')];
  let h = harness(prs);
  await assert.rejects(run({ ...env, GITHUB_REF: 'refs/heads/other' }, {}, h), /default branch/);
  for (const change of [{ merged: false }, { base: { ref: 'other', repo: prs[0].base.repo } }, { base: { ref: 'master', repo: { full_name: 'other/repo' } } }, { merge_commit_sha: sha(9) }, { number: 43 }]) {
    h = harness(prs, { authoritative: { 1: change } });
    await assert.rejects(run(env, {}, h), /confirmation mismatch/); assert.equal(h.posts.length, 0);
  }
  h = harness(prs);
  const api = h.api;
  h.api = async (path, options) => path === 'git/trees/folder' ? { truncated: true, tree: [] } : api(path, options);
  await assert.rejects(run(env, {}, h), /incomplete/);
  h = harness(prs);
  await assert.rejects(run({ ...env, MERGE_CHANGELOG_ENABLED: 'false' }, {}, h), /disabled/); assert.equal(h.posts.length, 0);
});
