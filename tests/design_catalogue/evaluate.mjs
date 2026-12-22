/**
 * Scores a model on requests.json: does each request reach the right designer, with the wishes it states and no others?
 *   node tests/design_catalogue/evaluate.mjs <endpoint> <model> [practice|test]
 * The endpoint is Ollama's /api/chat. Tune words.js on `practice` only; `test` is for the score. Needs the model, so CI does not run it.
 */
import { readFileSync } from 'node:fs';
import { plan } from '../../tools/design-planner/design-planner.js';

const [endpoint, model, set = 'test'] = process.argv.slice(2);
const cases = JSON.parse(readFileSync(new URL('./requests.json', import.meta.url), 'utf8'))[set];
const NONE = ['size', 'power', 'made', 'people', 'cargo'];

async function fill({ messages, schema }) {
  const reply = await fetch(endpoint, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ model, messages, format: schema, stream: false, think: false, keep_alive: '30m', options: { num_predict: 300, num_ctx: 8192, temperature: 0 } }) });
  if (!reply.ok) throw new Error(`The model answered ${reply.status}`);
  return (await reply.json()).message.content;
}

let right = 0, calls = 0;
const start = Date.now();
for (const { request, designer, wish = {}, cannot = [] } of cases) {
  const job = { request, seed: '1' }, said = [];
  let made = plan(job);
  while (made.ask && said.length < 3) {
    job.answer = await fill(made.ask); calls++; said.push(job.answer);
    if (made.designer) job.designer = made.designer;
    made = plan(job);
  }
  const wrong = [];
  if ((made.ok ? made.designer : null) !== designer) wrong.push(`designer ${made.ok ? made.designer : made.reason}`);
  else if (designer && designer !== 'house') {
    const got = made.picked.wish;
    if (wish.role && got.role !== wish.role) wrong.push(`role ${got.role}`);
    for (const key of NONE) if ((got[key] ?? null) !== (wish[key] ?? null)) wrong.push(`${key} ${got[key]}`);
    for (const word of cannot) if (!got.cannot.some(c => c.includes(word))) wrong.push(`did not say it left out ${word}`);
    if (!cannot.length && got.cannot.length) wrong.push(`left out ${got.cannot.join(', ')}`);
  }
  if (!wrong.length) right++;
  console.log(`${wrong.length ? 'MISS' : 'ok  '} ${request} -> ${made.title ?? made.reason}${wrong.length ? `  [${wrong.join('; ')}] ${said.join(' ')}` : ''}`);
}
console.log(`${set}: ${right} of ${cases.length} right, ${calls} model calls, ${((Date.now() - start) / 1000 / Math.max(1, calls)).toFixed(1)} s each`);
