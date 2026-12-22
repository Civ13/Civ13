'use strict';
// "Place pillars" of the house planner, run as the window runs it (test_sources.py; node pillars_check.js <house_designer.dm> <data.json>).
// Prints one JSON line. The checks here read the roof rules again on their own: a tile is held from one tile away, or
// three tiles away by a roof support, and upstairs from two sides or from right beside it.
const fs = require('fs');
const page = fs.readFileSync(process.argv[2], 'utf8').split('/proc/house_designer_page()\n\treturn @{"')[1].split('"}\n\n#undef')[0];
const input = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
const script = page.split('<script>')[1].split('</script>')[0].replace('@@MARKS@@', input.marks_script || 'function markHtml(){return "";}function markPaint(){}function drawMark(){}').replace('@@DATA@@', JSON.stringify(input.data));
// A page that takes every call and keeps nothing.
const any = new Proxy(function () {}, { get: (t, k) => k === Symbol.toPrimitive ? () => 0 : k === 'length' ? 0 : any, set: () => true, apply: () => any, construct: () => any });
let said = '';
const status = { set innerHTML(t) { said = t; }, get innerHTML() { return said; } };
const document = new Proxy({}, { get: (t, k) => k === 'getElementById' ? id => id === 'st' ? status : any : any, set: () => true });
const window = new Proxy({}, { get: () => any, set: () => true });
const P = new Function('document', 'window', 'setTimeout', 'clearTimeout', 'location', script + `
return {load:load,place:function(k){cur=k?{l:'p',k:k}:{l:'p',k:'T'};placePillars();},undo:undo,cells:function(){return cells;},pieces:PIECES,marks:marksOf};`)(document, window, () => 0, () => {}, any);

const SIDE = input.data.SIDE, faults = [];
const at = (c, s, x, y) => c[s + ',' + x + ',' + y] || ['', '', '', ''];
const info = k => P.pieces.find(r => r[0] === k);
const STEPS = [[0, -1], [0, 1], [-1, 0], [1, 0]];
function unheld(c, top) {
  let bad = 0;
  for (let s = 1; s <= top; s++) for (let y = 1; y <= SIDE; y++) for (let x = 1; x <= SIDE; x++) {
    if (!at(c, s, x, y)[2]) continue;
    const sides = new Set(); let near = false;
    for (let dy = -3; dy <= 3; dy++) for (let dx = -3; dx <= 3; dx++) {
      const r = info(at(c, s, x + dx, y + dy)[1]), far = Math.max(Math.abs(dx), Math.abs(dy));
      if (!r || !r[3] || far > r[4]) continue;
      if (s > 1 && !at(c, s - 1, x + dx, y + dy)[2]) continue;
      if (far <= 1) near = true; else sides.add(Math.sign(dx) + ',' + Math.sign(dy));
    }
    if (!near && sides.size < (s > 1 ? 2 : 1)) bad++;
  }
  return bad;
}
// The floor of a storey that can be walked, in one piece or several, and the furniture that can be stood beside.
function walk(c, s) {
  const open = (x, y) => { const t = at(c, s, x, y), k = t[1] && info(t[1])[2]; return x >= 1 && y >= 1 && x <= SIDE && y <= SIDE && t[2] !== undefined && (t[2] || k === 'stairs' || k === 'ladder' || k === 'door') && !(k === 'wall' || k === 'window' || k === 'pillar') && !(t[3] && P.marks({ l: 'u', k: t[3] }).includes('blocks')) && (s < 2 || at(c, s - 1, x, y)[2]); };
  const part = {}; let parts = 0, used = 0;
  for (let y = 1; y <= SIDE; y++) for (let x = 1; x <= SIDE; x++) {
    if (!open(x, y) || part[x + ',' + y]) continue;
    parts++; const todo = [[x, y]]; part[x + ',' + y] = parts;
    while (todo.length) { const [a, b] = todo.pop(); for (const [dx, dy] of STEPS) { const k = (a + dx) + ',' + (b + dy); if (open(a + dx, b + dy) && !part[k]) { part[k] = parts; todo.push([a + dx, b + dy]); } } }
  }
  for (let y = 1; y <= SIDE; y++) for (let x = 1; x <= SIDE; x++) if (at(c, s, x, y)[3] && STEPS.some(([dx, dy]) => part[(x + dx) + ',' + (y + dy)])) used++;
  return { parts, used };
}
const out = { plans: 0, pillars: [], said: [], slowest: 0, codes: [] };
for (const plan of input.plans) {
  P.load(['room', plan.tiles, [], []]);
  const before = JSON.parse(JSON.stringify(P.cells())), top = Math.max(0, ...Object.keys(before).filter(k => before[k][2]).map(k => +k.split(',')[0]));
  const clock = Date.now(); P.place(plan.piece); out.slowest = Math.max(out.slowest, Date.now() - clock);
  const after = P.cells(); let n = 0;
  for (const k of Object.keys(after)) {
    const was = before[k] || ['', '', '', ''], is = after[k];
    if (was[1] !== is[1]) { n++; const [s, x, y] = k.split(',').map(Number); if (was[1] || was[3]) faults.push(`${plan.name}: a pillar took the place of something at ${k}`);
      if (STEPS.some(([dx, dy]) => { const r = info(at(before, s, x + dx, y + dy)[1]); return r && r[2] === 'door'; })) faults.push(`${plan.name}: a pillar stands before a door at ${k}`); }
    if (was[0] !== is[0] || was[2] !== is[2] || was[3] !== is[3]) faults.push(`${plan.name}: ${k} changed`);
  }
  if (!plan.open && unheld(after, top)) faults.push(`${plan.name}: ${unheld(after, top)} roof tiles not held`);
  for (let s = 1; s <= top; s++) { const was = walk(before, s), is = walk(after, s); if (is.parts > was.parts) faults.push(`${plan.name}: storey ${s} is cut in ${is.parts}, was ${was.parts}`); if (is.used < was.used) faults.push(`${plan.name}: furniture on storey ${s} cannot be reached any more`); }
  if (plan.most !== undefined && n > plan.most) faults.push(`${plan.name}: ${n} pillars, ${plan.most} would do`);
  out.plans++; out.pillars.push(n); out.said.push(said); out.codes.push(Object.entries(after).map(([k, t]) => [...k.split(',').map(Number), ...t]));
  if (n) { P.undo(); if (Object.keys(P.cells()).some(k => P.cells()[k][1] !== before[k][1])) faults.push(`${plan.name}: Undo did not take the pillars down`); }
}
out.faults = faults; console.log(JSON.stringify(out));
