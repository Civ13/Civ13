// Worker for a device without WebGL 2: keeps the pictures and appearances sent so far and draws
// each scene with byond-devtools' renderer, so the page itself stays responsive.
import { renderIngame } from './ingame-render.js';

let icons = [], appearances = [];

/** An icon made of the pictures received, in the shape the renderer reads. */
function icon(sprite) {
  const states = new Map();
  return { width: sprite.width, height: sprite.height, states, findState: name => states.get(name) ?? null, frame: (state, dir) => state.pixels[(state.dirs[dir] ?? state.dirs[2])[0]] };
}

onmessage = ({ data: { news, dump } }) => {
  for (const { reset, sprites, appearances: more } of news) {
    if (reset) { icons = []; appearances = []; }
    for (const sprite of sprites) (icons[sprite.icon - 1] ??= icon(sprite)).states.set(sprite.state, sprite);
    appearances.push(...more);
  }
  const shown = appearances.slice();
  for (const id of dump.still) shown[id - 1] = { ...shown[id - 1], alpha: 255 };
  const { width, height, rgba } = renderIngame({ ...dump, appearances: shown, icons: [] }, icons);
  postMessage({ width, height, rgba, region: dump.region, center: dump.center }, [rgba.buffer]);
};
