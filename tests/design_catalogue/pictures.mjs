/**
 * Photographs every design in its own designer window: node pictures.mjs <run.py's output> <empty folder>.
 *
 * The windows are the game's (pages.txt); Playwright's Chromium draws them. Each picture is <line>-<n>.png with
 * its caption in captions.json. A sheet with several decks gives one picture a deck. A train is laid out in rows at
 * its sprites' own size. Last comes the instrument display that draws the built one, where there is one. The harbor window draws
 * only a surveyed site, so a harbor's plan is drawn here from the numbers in its code.
 */
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const [from, to] = process.argv.slice(2), lines = name => readFileSync(path.join(from, name), 'utf8').trim().split('\n').map(line => JSON.parse(line));
/** What to photograph in each window, and what in it is only for the drawer. */
const SHEETS = { CAR: '#gw', AIR: '#g', SHIP: '#frame', SUB: '#g', TRAIN: '#strip', RAIL: '#g', STATION: '#g', CRAFT: '#g', SEABASE: '#g', ROCKET: '#g', WATER: '#grid', MECH: '#grid', HARBOR: '#harbor' };
const HIDE = '#frame > :not(canvas), #strip .ring, .car.sel::after, #strip .sub, .t.none .ring { display: none !important } #strip { width: 820px !important; height: auto !important; overflow: visible !important; flex-wrap: wrap; justify-content: flex-start !important; padding: 8px 4px 0 !important } .car { margin: 0 3px 8px !important } .car .no { font-size: 11px !important; line-height: 17px !important; overflow: visible !important; color: #e9dfc8 !important }';
const DECKS = { '-3': 'Lowest deck', '-2': 'Deck under her hold', '-1': 'Hold', 0: 'Main deck', 1: 'Deck above', 2: 'Second deck above', 3: 'Third deck above' };

/** The displays worth a picture. A driver's HULL page shows only wheels, much the same for every design. */
const SCREENS = { train: 'On the cab display', airship: 'On the display at the helm' };

/** A harbor's plan seen from above, its landward end at the bottom. */
function harborPage(code) {
  const [, , part, l, w] = code.split('/'), length = Number(l), width = Number(w), dock = part === 'dock', rows = [];
  for (let y = -2; y <= length + (dock ? 1 : 0); y++) {
    let row = '';
    for (let x = -2; x < width + 2; x++) {
      const inside = x >= 0 && x < width && y >= 0 && y < length + (dock ? 1 : 0), water = dock ? y < 0 : y < length;
      row += `<td class="${inside ? (dock && y === 0 ? 'gate' : dock ? 'basin' : part) : water ? 'water' : 'land'}"></td>`;
    }
    rows.push(`<tr>${row}</tr>`);
  }
  return `<style>body{background:#1b2a33;margin:20px}table{border-collapse:collapse}td{width:24px;height:24px;padding:0;border:1px solid #0004}
    .water{background:#2f6f93}.land{background:#7a6a43}.timber{background:#a8743c}.steel{background:#8b949c}.slip,.boathouse{background:#c9a86a}.basin{background:#5f5a50}.gate{background:#d9a441}</style><table id="harbor">${rows.join('')}</table>`;
}

const designs = lines('designs.txt'), pages = lines('pages.txt'), [display] = lines('display.txt'), captions = [];
mkdirSync(to, { recursive: true });
const browser = await chromium.launch(), waiting = [...designs.entries()];

/** Photographs designs from the shared list until none is left. */
async function photograph() {
  const tab = await browser.newPage({ viewport: { width: 2000, height: 950 } });
  let page;
  // A window may still be sending its last word to the game, which cancels the next page: ask again.
  const show = async next => {
    page = next;
    for (let tries = 1; ; tries++) {
      try { await tab.goto('http://designs.test/page', { waitUntil: 'load' }); break; } catch (e) { if (tries === 5) throw e; }
    }
  };
  await tab.route('**/*', route => {
    const name = decodeURIComponent(new URL(route.request().url()).pathname.slice(1)), file = page.pictures?.[name];
    if (name === 'page') return route.fulfill({ contentType: 'text/html; charset=utf-8', body: page.html });
    const mfdMatch = /^mfd-([a-z]+)\.[0-9a-f]{12}\.(css|js)$/.exec(name);
    if (mfdMatch) return route.fulfill({ path: path.join(ROOT, 'interface', 'mfd', `mfd-${mfdMatch[1]}.${mfdMatch[2]}`) });
    return file ? route.fulfill({ path: path.join(ROOT, file) }) : route.fulfill({ status: 404, body: '' });
  });
  while (waiting.length) {
    const [line, { kind, code, display: shown }] = waiting.shift();
    await tab.setViewportSize({ width: kind === 'TRAIN' ? 2000 : 1100, height: kind === 'SHIP' ? 1100 : 950 });
    await show(kind === 'HARBOR' ? { html: harborPage(code) } : pages[line]);
    await tab.addStyleTag({ content: HIDE });
    await tab.evaluate(() => { for (const car of document.querySelectorAll('.car.sel')) car.classList.remove('sel'); });
    // Each car at 32 pixels a tile, with its name under it.
    if (kind === 'TRAIN') await tab.evaluate(() => {
      strip(32);
      for (const car of document.querySelectorAll('#strip .car')) { car.classList.remove('sel'); car.querySelector('.no').textContent = car.title; }
    });
    await tab.waitForTimeout(80);
    const shoot = async caption => {
      const file = `${line}-${captions.filter(c => c.line === line).length + 1}.png`, sheet = tab.locator(SHEETS[kind]).first();
      // A grid of module slots is cut to the slots in use.
      const used = await tab.evaluate(() => [...document.querySelectorAll('.t:not(.none)')].map(slot => slot.getBoundingClientRect()).map(r => [r.left, r.top, r.right, r.bottom]));
      if (['STATION', 'CRAFT', 'SEABASE'].includes(kind) && used.length) {
        const side = i => Math.min(...used.map(r => r[i])) - 8, x = side(0), y = side(1);
        await tab.screenshot({ path: path.join(to, file), clip: { x, y, width: Math.max(...used.map(r => r[2])) + 8 - x, height: Math.max(...used.map(r => r[3])) + 8 - y } });
      } else await sheet.screenshot({ path: path.join(to, file) });
      captions.push({ line, file, caption });
    };
    if (kind === 'SHIP') {
      const drawn = new Set(['0', ...(code.split('/')[4]?.split(';') ?? []).map(tile => tile.split(',')[0])]);
      for (const level of ['1', '2', '3', '0', '-1', '-2', '-3']) {
        if (!drawn.has(level)) continue;
        await tab.locator('#levels button', { hasText: new RegExp(`^${DECKS[level]}`) }).first().click();
        await tab.waitForTimeout(60);
        await shoot(DECKS[level]);
      }
    } else if (kind === 'CRAFT') {
      const decks = [...new Set(code.split('/')[3].split(';').map(cell => Number(cell.split(',')[0])))].sort((a, b) => b - a);
      for (const deck of decks) {
        await tab.locator('#dks button').nth(deck - 1).click();
        await shoot(decks.length > 1 ? `Deck ${deck}` : '');
      }
    } else {
      // The contraption window lists its cords; here they are drawn.
      if (kind === 'MECH') await tab.evaluate(cords => {
        const grid = document.querySelector('#grid'), box = grid.getBoundingClientRect(), svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
        svg.setAttribute('style', `position:absolute;left:${box.left + scrollX}px;top:${box.top + scrollY}px;width:${box.width}px;height:${box.height}px`);
        const middle = (x, y) => { const cell = grid.rows[y].cells[x].getBoundingClientRect(); return [cell.left + cell.width / 2 - box.left, cell.top + cell.height / 2 - box.top]; };
        svg.innerHTML = cords.map(([a, b, c, d]) => { const [p, q] = [middle(a, b), middle(c, d)]; const long = Math.hypot(q[0] - p[0], q[1] - p[1]), cut = 13 / long, at = (n, i) => p[i] + (q[i] - p[i]) * n; return `<line x1="${at(cut, 0)}" y1="${at(cut, 1)}" x2="${at(1 - cut, 0)}" y2="${at(1 - cut, 1)}" stroke="#a03c28" stroke-width="3" stroke-dasharray="6 4"/>`; }).join('');
        document.body.append(svg);
      }, code.split('/')[4].split(';').map(cord => cord.split(',').map(Number)));
      await shoot('');
    }
    if (SCREENS[shown?.kind]) {
      const html = display.replace('@@DATA@@', () => JSON.stringify({ REF: '', FIRST: { ...shown, slot: 1, slots: 2, pages: [shown.page], other: false } }).replaceAll('<', '\\u003c'));
      await tab.setViewportSize({ width: 900, height: 640 });
      await show({ html });
      await tab.waitForTimeout(80);
      const file = `${line}-screen.png`;
      await tab.screenshot({ path: path.join(to, file) });
      captions.push({ line, file, caption: SCREENS[shown.kind], screen: true });
    }
  }
}
await Promise.all(Array.from({ length: 4 }, photograph));
await browser.close();
writeFileSync(path.join(to, 'captions.json'), JSON.stringify(captions));
