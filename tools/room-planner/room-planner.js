#!/usr/bin/env node
/**
 * The room planner a service calls: one JSON request on stdin, one JSON answer on stdout. It reads a game
 * checkout's icons and writes nothing. scripts/export-room-planner.js copies it, with what it needs, into Civ13
 * for the Help worker, which is the one that talks to the model.
 *
 *   {"op": "ask", "request": "a small smithy"}              -> {ok, messages, schema}  what to send the model
 *   {"op": "room", "answer": "<the model's form>", ...}     -> the room
 *   {"op": "room", "room": {storeys, width, height, door, walls, wooden}, ...}  -> the same, with no model
 *
 * A room request also takes `seed` (another seed is another layout) and `root` (the checkout whose sprites draw
 * it; none, no pictures). The room is {ok, room, said, cannot, seed, code, pictures: [{storey, purpose, png}]}.
 * A request that cannot be met is {ok: false, reason: 'words' | 'not-a-building' | 'no-room', message}.
 */
import { readFileSync, realpathSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { RoomAskError, readRoomAsk, roomAskMessages, roomAskSchema } from './room-ask.js';
import { ROOM_GEN_PURPOSES, RoomGenError } from './room-gen.js';
import { generateHousePlan } from './house-plan.js';
import { drawHousePlan } from './plan-picture.js';
import { decodeDmi } from './dmi.js';
import { encodePng } from './png.js';
import { scaleImage } from './image.js';

const SCALE = 2, SIDES = ['N', 'S', 'E', 'W'], NAMES = { living: 'Living room', bedroom: 'Bedroom', kitchen: 'Kitchen', workshop: 'Workshop', smithy: 'Smithy', store: 'Store', inn: 'Tavern', hall: 'Meeting hall' };
/** The furniture that takes metal, and what stands in for it: a stove -> an open hearth, a rack -> a wooden shelf. */
const WOODEN = { v: 'h', r: 'f' };

/** Sprites out of a game checkout, each icon file read once. */
export function checkoutSprites(root) {
  const icons = new Map();
  return (file, state, dir) => {
    if (!icons.has(file)) icons.set(file, decodeDmi(readFileSync(path.join(root, file))));
    const icon = icons.get(file), found = icon.findState(state);
    return found && { width: icon.width, height: icon.height, rgba: icon.frame(found, dir, 1, { display: true }) };
  };
}

/** The same plan with nothing made of metal in it. */
export function woodenPlan(code) {
  const parts = code.split('/');
  parts[3] = parts[3].replace(/([-A-Za-z]{3})([a-z])(?=;|$)/g, (all, tile, thing) => tile + (WOODEN[thing] ?? thing));
  return parts.join('/');
}

/** A room somebody picked rather than wrote -> the shape readRoomAsk gives. */
function pickedRoom(room) {
  const { storeys, width, height, door = 'S', walls = 'timber', wooden = false } = room ?? {}, least = storeys?.length > 1 ? 4 : 3;
  if (!Array.isArray(storeys) || !storeys.length || storeys.length > 4 || storeys.some(p => !ROOM_GEN_PURPOSES.includes(p))) throw new RoomAskError('Pick what the room is for');
  if (![width, height].every(n => Number.isSafeInteger(n) && n >= least && n <= 18)) throw new RoomAskError(`A room is ${least} to 18 tiles each way inside`);
  if (!SIDES.includes(door) || !['timber', 'stone'].includes(walls) || typeof wooden !== 'boolean') throw new RoomAskError('Pick the door side and the walls');
  return { brief: { storeys: [...storeys], width, height, door }, material: walls, wooden, said: {}, cannot: [] };
}

/** One request -> one answer (see the top of the file). */
export function planRoom(request, sprites = checkoutSprites) {
  try {
    if (request?.op === 'ask') return { ok: true, messages: roomAskMessages(request.request), schema: roomAskSchema(request.request) };
    if (request?.op !== 'room') throw new RoomAskError('Unknown request');
    const asked = request.room ? pickedRoom(request.room) : readRoomAsk(request.answer);
    if (!asked) return { ok: false, reason: 'not-a-building', message: 'That is not a room or a building' };
    const { brief, material, wooden, said, cannot } = asked, name = brief.storeys.map(p => NAMES[p]).join(' and ').slice(0, 32);
    const plan = generateHousePlan({ ...brief, seed: String(request.seed ?? 1).slice(0, 40) }, { material, name });
    const code = wooden ? woodenPlan(plan.code) : plan.code;
    const pictures = request.root ? drawHousePlan(code, sprites(request.root)).map(img => ({ storey: img.storey, purpose: brief.storeys[img.storey - 1], png: Buffer.from(encodePng(scaleImage(img, SCALE))).toString('base64') })) : [];
    return { ok: true, room: { storeys: brief.storeys, width: brief.width, height: brief.height, door: brief.door, walls: material, wooden }, said, cannot, seed: plan.seed, code, pictures };
  } catch (e) {
    if (e instanceof RoomAskError) return { ok: false, reason: 'words', message: e.message };
    if (e instanceof RoomGenError) return { ok: false, reason: 'no-room', message: 'No layout of that size passes the building rules' };
    throw e;
  }
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) process.stdout.write(`${JSON.stringify(planRoom(JSON.parse(readFileSync(0, 'utf8').slice(0, 65536))))}\n`);
