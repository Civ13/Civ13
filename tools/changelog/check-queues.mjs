import { readFileSync, readdirSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

// The manifest publisher keeps every waiting run. The merge publisher catches up
// on all unposted merges, so it keeps one waiting run and can never fill its queue.
const publishers = { 'changelog.yml': ['discord-changelog-shipped', true], 'changelog-merge.yml': ['discord-changelog-catch-up', false] };
export function checkQueues(files) {
  for (const [name, [group, max]] of Object.entries(publishers)) {
    const text = files[name];
    if (typeof text !== 'string') throw Error('Missing publisher: ' + name);
    const block = text.match(/^concurrency:\r?\n((?:[ \t]+[^\r\n]*\r?\n)+)/m)?.[1];
    const lines = block?.split(/\r?\n/) ?? [];
    if (!lines.includes('  group: ' + group) || !lines.includes('  cancel-in-progress: false') || lines.includes('  queue: max') !== max) throw Error('Publisher must retain its own non-cancelling queue: ' + name);
  }
  for (const [name, text] of Object.entries(files)) {
    const queues = text.split(/\r?\n/).filter(line => /^\s*queue\s*:/.test(line));
    if (queues.length && (!publishers[name]?.[1] || queues.length !== 1 || queues[0] !== '  queue: max')) throw Error('Unsupported queue configuration: ' + name);
  }
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  checkQueues(Object.fromEntries(readdirSync('.github/workflows').filter(name => /\.ya?ml$/.test(name)).map(name => [name, readFileSync('.github/workflows/' + name, 'utf8')])));
}
