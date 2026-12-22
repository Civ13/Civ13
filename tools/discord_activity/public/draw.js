// Worker: keeps the pictures and appearances sent so far and draws each scene with
// byond-devtools' renderer, so the page itself stays responsive.
import { renderIngame } from './ingame-render.js';

let icons = [], appearances = [];

/** An icon made of the pictures received, in the shape the renderer reads. */
function icon(sprite) {
  const states = new Map();
  return { width: sprite.width, height: sprite.height, states, findState: name => states.get(name) ?? null, frame: (state, dir) => state.pictures[state.dirs[dir] ?? state.dirs[2]] };
}

onmessage = ({ data }) => {
  if (data.reset) { icons = []; appearances = []; }
  for (const sprite of data.sprites) {
    const held = icons[sprite.icon - 1] ??= icon(sprite);
    held.states.set(sprite.state, { dirs: sprite.dirs, pictures: sprite.pictures.map(text => Uint8Array.from(atob(text), c => c.charCodeAt(0))) });
  }
  for (const a of data.appearances) appearances.push(a);
  const started = performance.now();
  const { width, height, rgba } = renderIngame({ ...data, appearances, icons: [] }, icons);
  postMessage({ number: data.number, width, height, rgba, region: data.region, center: data.center, ms: performance.now() - started }, [rgba.buffer]);
};
