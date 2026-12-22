/**
 * The game's design sheets for the page (agent_discord_plan.dm): the world draws each planner
 * and checks each design; this passes them on, makes the pages work outside the game and
 * serves the pictures they name. Designs are kept by the page in the visitor's own browser.
 */
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { iconPath } from './sprites.mjs';
import { GameError } from './topic.mjs';

const PAGE_MS = 10 * 60 * 1000; // a blank planner is asked for again after this
const KIND = /^[A-Z]{3,8}$/;

// What the pages say about the paper sheet in a character's hand, said for the app.
const WORDS = [
  [/ title=(\\?['"])Save the drawing on the sheet and show its design code to copy\1/g, ' title=$1Show the design code to copy$1'],
  [/Save (to the|to|on this|on) sheet/g, 'Save in the app'],
  [/Saved on the sheet\./g, 'Saved in the app.'],
  [/it replaces what is drawn on this sheet/g, 'it replaces this drawing'],
  [/The sheet keeps its last save until you save again\./g, 'The app keeps your last save until you save again.'],
  [/ The saved sheet stays as it was until you save\./g, ''],
  [/Example loaded\. The sheet has not changed\./g, 'Example loaded.'],
  [/Once saved, use the sheet in your hand to peg/g, 'Import the code on a design sheet in the game to peg'],
  [/Once saved, close the editor and use the sheet to peg the route\./g, 'Import the code on a design sheet in the game to peg the route.'],
  [/Draw, survey and save a relative layout\. This sheet never builds/g, 'Draw and save a layout. The plan never builds'],
  [/Stand at the south-west grid corner\. North is up\. Only tiles you can see in good light can be surveyed and pegged\./g, 'North is up. In the game, stand at the south-west grid corner to peg the route.'],
  [/>Preview site</g, '>Check layout<'],
  [/Preview for quantities\. Unsurveyed pieces are counted as unbuilt\./g, 'Check the layout for quantities.'],
  [/Drawing changed locally\. Preview or save it\./g, 'Not checked yet.'],
  [/No planner findings at this site\./g, 'Nothing found wrong with the layout.'],
  [/Stand at the proposed site and use/g, 'In the game, stand at the proposed site and use'],
  [/>Export last saved design</g, '>Show the design code<'],
];
export const forApp = text => WORDS.reduce((t, [from, to]) => t.replaceAll(from, to), text);

/**
 * A page made for a window in the game, ready for a frame here: its links to the game are led to
 * `script`, and its pictures are found under `base`.
 */
export function pageForFrame(html, base, script) {
  const page = html.replace(/\b(?:window\.)?location(?:\.href)?\s*=(?!=)/g, 'civ13.go=');
  // Discord runs no script written inside a page, so page-shim.js runs these.
  const still = page.replace(/<script(?:\s+type=(['"])text\/javascript\1)?\s*>/gi, '<script type="text/game">');
  const head = `<head><base href="${base}"><script src="/page-shim.js"></script><script src="${script}"></script>`;
  return /<head>/i.test(still) ? still.replace(/<head>/i, () => head) : `${head}</head>${still}`;
}
export const pageForApp = (html, kind) => pageForFrame(forApp(html), `/plan/${kind}/`, '/plan-page.js');

const text = (v, max) => v === undefined || v === null ? undefined : typeof v === 'string' && v.length <= max ? v : NaN;

/** The world's arguments for what a visitor sent, or null when it isn't a planner request. */
export function planRequest(body) {
  const { op } = body ?? {};
  if (!['page', 'check', 'room', 'step'].includes(op) || typeof body.kind !== 'string' || !KIND.test(body.kind)) return null;
  const ask = { op, kind: body.kind };
  // Every field is text: a design code, its name, one link of a planner or one choice of room.
  const limits = { code: 16000, name: 80, save: 1, action: 12, value: 24, tool: 8, selection: 12, size: 24, layout: 8, side: 8, stone: 1, wooden: 1, room: 40 };
  for (const [key, max] of Object.entries(limits)) {
    const value = text(body[key], max);
    if (Number.isNaN(value)) return null;
    if (value) ask[key] = value;
  }
  return ask;
}

export class Planners {
  #pages = new Map(); #pictures = new Map();
  constructor(game, root) { this.game = game; this.root = root; }

  /** The answer of the first awake land that gives one. Every land draws and checks alike. */
  async #ask(ask) {
    let last = new GameError('offline');
    for (const land of await this.game.lands()) {
      try { return { land, got: await this.game.plan(land.port, ask) }; }
      catch (error) {
        if (!(error instanceof GameError) || error.code === 'bad_design' || error.code === 'unconfigured') throw error;
        last = error; // not updated yet, restarting or busy
      }
    }
    throw last;
  }

  async answer(ask) {
    const blank = ask.op === 'page' && !ask.code, held = blank && this.#pages.get(ask.kind);
    if (held && Date.now() - held.at < PAGE_MS) return held.page;
    const { land, got } = await this.#ask(ask);
    for (const [name, file] of Object.entries(got.pictures ?? {})) this.#pictures.set(`/plan/${ask.kind}/${name}`, { land: land.id, file });
    const { pictures, ...page } = got;
    if (page.html) page.html = pageForApp(page.html, ask.kind);
    if (page.calls) page.calls = page.calls.map(([fn, said]) => [fn, typeof said === 'string' ? forApp(said) : said]);
    if (blank) this.#pages.set(ask.kind, { at: Date.now(), page });
    return page;
  }

  /** A picture some planner page named, or null. */
  async picture(url) {
    const at = this.#pictures.get(url), file = at && await iconPath(path.join(this.root, at.land), at.file);
    return file && /\.png$/i.test(file) ? readFile(file) : null;
  }
}
