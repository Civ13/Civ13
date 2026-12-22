/**
 * Turns the icons a frame names into the pictures the page needs: for each icon and state in
 * view, the first animation frame in every direction it has. Whole icon files are never sent.
 */
import { readFile, realpath } from 'node:fs/promises';
import path from 'node:path';

const DIRS = [1, 2, 4, 8, 5, 6, 9, 10];
const CACHE_BYTES = 256 * 1024 * 1024;

/** The file of a game icon named by a world, or null when the name leaves the icons folder. */
export async function iconPath(root, source) {
  if (typeof source !== 'string' || !/\.(dmi|png)$/i.test(source)) return null;
  try {
    const base = await realpath(path.join(root, 'icons')), file = await realpath(path.resolve(root, source.replaceAll('\\', '/')));
    return file.startsWith(base + path.sep) ? file : null;
  } catch { return null; }
}

export class IconFiles {
  #cache = new Map(); #bytes = 0;
  /** decodeDmi: byond-devtools' DMI reader. */
  constructor(decodeDmi) { this.decode = decodeDmi; }

  /** One dump icon row decoded, or null when it can't be read. */
  async load(root, row) {
    try {
      if (row?.base64) return this.decode(Buffer.from(row.base64, 'base64'), { plainPng: true });
      const file = await iconPath(root, row?.source);
      if (!file) return null;
      const held = this.#cache.get(file);
      if (held) { this.#cache.delete(file); this.#cache.set(file, held); return held; }
      const icon = this.decode(await readFile(file), { plainPng: true });
      this.#cache.set(file, icon);
      this.#bytes += icon.sheet.width * icon.sheet.height * 4;
      while (this.#bytes > CACHE_BYTES && this.#cache.size > 1) {
        const [old, value] = this.#cache.entries().next().value;
        this.#cache.delete(old);
        this.#bytes -= value.sheet.width * value.sheet.height * 4;
      }
      return icon;
    } catch { return null; }
  }
}

/** The pictures of one icon state: {icon, state, width, height, dirs: {dir: picture number}, pictures: [base64 RGBA]}. */
export function spriteOf(icon, number, name) {
  // As in the game: a state the icon doesn't have shows its unnamed one, which is all a blended body has.
  const state = icon.findState(name) ?? icon.findState('');
  if (!state) return null;
  const seen = new Map(), pictures = [], dirs = {};
  for (const dir of DIRS) {
    const at = icon.frameIndex(state, dir, 1, { display: true });
    if (at < 0) continue;
    if (!seen.has(at)) { seen.set(at, pictures.length); pictures.push(Buffer.from(icon.frame(state, dir, 1, { display: true })).toString('base64')); }
    dirs[dir] = seen.get(at);
  }
  return { icon: number, state: name, width: icon.width, height: icon.height, dirs, pictures };
}
