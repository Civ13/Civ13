#!/usr/bin/env node
/**
 * Designs from plain words, for the Discord bot's `/civ design`: one JSON request on stdin, one JSON answer on stdout.
 * Reads this checkout and writes nothing. Houses are laid out new by ../room-planner; every other designer picks from
 * designs.json, ready designs the game itself drew and checked (tests/design_catalogue).
 *
 *   {"request": "a diesel truck", "designer"?: "car", "seed"?: "1", "root"?: "<checkout>"}
 *       -> {ok, ask: {messages, schema}, designer?}   ask a model, then send the same again with `answer` (the
 *                                                     model's text) and the `designer` that came with the ask
 *       -> {ok, designer, title, facts, parts, built, left, code, more, picked, pictures: [{caption, png}]}
 *   {"picked": <a design's>, "seed": "2", "root"?}   -> the next design for the same wishes, with no model
 *
 * A request that cannot be met is {ok: false, reason: 'words' | 'not-a-design' | 'not-a-building' | 'no-room'}.
 */
import { readFileSync, realpathSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { planRoom } from '../room-planner/room-planner.js';
import { ASK_MAX, DESIGNERS, askForm, choices, namedDesigner, pickDesigner, readForm } from './words.js';

const HERE = path.dirname(fileURLToPath(import.meta.url)), SIZES = ['small', 'medium', 'large'];
const PURPOSES = { living: 'living room', bedroom: 'bedroom', kitchen: 'kitchen', workshop: 'workshop', smithy: 'smithy', store: 'store', inn: 'tavern', hall: 'meeting hall' };
const DOORS = { N: 'north', S: 'south', E: 'east', W: 'west' }, FLOORS = ['Ground floor', 'Second floor', 'Third floor', 'Fourth floor'];
// Buildings the room planner has no kind for, by the nearest it has.
const NEAREST = [[/\b(barn|garage|granary|shed|silo|stables?|warehouse)\b/i, 'store'], [/\b(bakery|bakehouse|brewery)\b/i, 'kitchen'], [/\b(chapel|church|library|school|courtroom)\b/i, 'hall'], [/\b(barracks|dormitory)\b/i, 'bedroom'], [/\b(cabin|cottage|farmhouse|house|hut)\b/i, 'living']];
const NAMES = { gasoline: 'gasoline', oars: 'oars', sail: 'sails' };
const upper = text => text.charAt(0).toUpperCase() + text.slice(1), fail = reason => ({ ok: false, reason });
let ready;
const designsOf = designer => (ready ??= JSON.parse(readFileSync(path.join(HERE, 'designs.json'), 'utf8'))).filter(d => d.planner === designer);

/** What a design does not meet of the wishes, in words. */
function missed(design, wish) {
  const out = [];
  if (wish.size && design.size !== wish.size) out.push(`you asked for ${wish.size}, this one is ${design.size}`);
  if (wish.power && design.power !== wish.power) out.push(`no ${NAMES[wish.power] ?? wish.power} one fits, this one ${design.power === 'oars' || design.power === 'sail' ? 'uses' : 'runs on'} ${NAMES[design.power] ?? design.power}`);
  if (wish.made && design.made !== wish.made) out.push(!design.made ? `not made of ${wish.made}` : design.planner === 'underwater base' ? `none here is built for ${wish.made}` : `none comes in ${wish.made}, this one is ${design.made}`);
  if (wish.people && (design.people ?? 0) < wish.people) out.push(`you asked for room for ${wish.people}, this one takes ${design.people ?? 0}`);
  if (wish.cargo && (design.cargo ?? 0) < wish.cargo) out.push(`you asked to carry ${wish.cargo}, this one holds ${design.cargo ?? 0}`);
  return out;
}

/** The designs for these wishes, best first. Every one after the first meets as many of them and looks different. */
export function matches(designs, wish) {
  const role = wish.role ?? designs[0].role, size = d => SIZES.indexOf(d.size), order = key => choices(designs)[key];
  const score = d => {
    let n = missed(d, wish).length * 100;
    if (wish.size) n += Math.abs(size(d) - SIZES.indexOf(wish.size)) * 10;
    // Room to spare is worth less than a snug fit; with no numbers and no size said, a middling one.
    for (const [key, step] of [['people', 5], ['cargo', 0.5]]) if (wish[key]) n += Math.min(60, Math.abs((d[key] ?? 0) - wish[key]) * step);
    if (!wish.size && !wish.people && !wish.cargo) n += Math.abs(size(d) - 1) * 4;
    for (const key of ['power', 'made']) if (!wish[key]) n += Math.max(0, order(key).indexOf(d[key]));
    return n;
  };
  const ranked = designs.filter(d => d.role === role).map(d => ({ d, n: score(d), lost: missed(d, wish).length })).sort((a, b) => a.n - b.n), seen = new Set();
  return ranked.filter(({ d, lost }) => { const look = d.pictures.map(p => p[1]).join(); return lost <= ranked[0].lost && !seen.has(look) && seen.add(look); }).map(r => r.d);
}

function pickedDesign({ designer, wish }, seed) {
  const designs = designsOf(designer);
  if (!designs.length || !wish || typeof wish !== 'object' || (wish.role && !designs.some(d => d.role === wish.role))) return fail('words');
  const found = matches(designs, wish), d = found[(Math.max(1, Number.parseInt(seed, 10) || 1) - 1) % found.length], facts = [...d.facts];
  if (d.people && d.planner !== 'train') facts.push(`${{ airship: 'Lifts a crew of', ship: 'Beds for', submarine: 'Beds for' }[d.planner] ?? 'Seats for'} ${d.people}.`);
  if (d.cargo && ['car', 'tank', 'plane'].includes(d.planner)) facts.push(`Holds ${d.cargo} items.`);
  const varied = designs.filter(o => o.role === d.role), sized = new Set(varied.map(o => o.size)).size > 1;
  return {
    ok: true, designer, title: upper(sized ? `${d.name}, ${d.size}` : d.name), facts, parts: d.parts, built: d.built, left: [...(wish.cannot ?? []), ...missed(d, wish)], code: d.code, more: found.length > 1, picked: { designer, wish },
    pictures: [...d.pictures, ...(d.screen ?? [])].map(([caption, file]) => ({ caption, png: readFileSync(path.join(HERE, 'pictures', file)).toString('base64') })),
  };
}

/** The model's room form, with the nearest kind of room when it found none for a building the request names. */
function named(job) {
  let form;
  try { form = JSON.parse(job.answer); } catch { return job; }
  if (form?.is_building !== true || !Array.isArray(form.storeys) || form.storeys.length) return job;
  const [found, kind] = NEAREST.map(([words, purpose]) => [job.request.match(words)?.[0], purpose]).find(([word]) => word) ?? [];
  return found ? { ...job, answer: JSON.stringify({ ...form, storeys: [kind] }), nearest: `there is no plan for a ${found.toLowerCase()}, this is a ${PURPOSES[kind]}` } : job;
}

function house(asked) {
  const job = asked.picked ? asked : named(asked);
  const plan = planRoom({ op: 'room', seed: job.seed, root: job.root, ...(job.picked ? { room: job.picked.room } : { answer: job.answer }) });
  if (!plan.ok) return fail(plan.reason);
  const { room } = plan, left = job.picked ? (job.picked.cannot ?? []).filter(c => typeof c === 'string').slice(0, 5) : [...plan.cannot, ...(job.nearest ? [job.nearest] : [])];
  return {
    ok: true, designer: 'house', title: upper(room.storeys.map(p => PURPOSES[p]).join(', ')),
    facts: [`Inside ${room.width} by ${room.height} tiles, ${room.walls} walls, door to the ${DOORS[room.door]}${room.wooden ? ', wooden furniture only' : ''}.`],
    parts: '', built: 'Peg the house out from the sheet.', left, code: plan.code, more: true, picked: { designer: 'house', room, cannot: left },
    pictures: plan.pictures.map(p => ({ caption: `${FLOORS[p.storey - 1]}: ${PURPOSES[p.purpose]}`, png: p.png })),
  };
}

/** One request -> one answer (see the top of the file). */
export function plan(job) {
  if (job?.picked) return job.picked.designer === 'house' ? house(job) : pickedDesign(job.picked, job.seed);
  const request = typeof job?.request === 'string' ? job.request.trim() : '';
  if (!request || request.length > ASK_MAX || (job.designer !== undefined && !Object.hasOwn(DESIGNERS, job.designer))) return fail('words');
  let designer = job.designer ?? null, answer = null;
  if (job.answer !== undefined) {
    try { answer = JSON.parse(job.answer); } catch { return fail('words'); }
    if (!answer || typeof answer !== 'object') return fail('words');
  }
  if (!designer && answer) {
    if (!Object.hasOwn(DESIGNERS, answer.designer)) return fail('not-a-design');
    designer = answer.designer; answer = null;
  }
  designer ??= namedDesigner(request);
  if (!designer) return { ok: true, ask: pickDesigner(request) };
  if (designer === 'house') {
    if (answer) return house(job);
    const { messages, schema } = planRoom({ op: 'ask', request });
    return { ok: true, designer, ask: { messages, schema } };
  }
  const designs = designsOf(designer);
  return answer ? pickedDesign({ designer, wish: readForm(request, answer, designs) }, job.seed) : { ok: true, designer, ask: askForm(request, designer, designs) };
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) process.stdout.write(`${JSON.stringify(plan(JSON.parse(readFileSync(0, 'utf8').slice(0, 65536))))}\n`);
