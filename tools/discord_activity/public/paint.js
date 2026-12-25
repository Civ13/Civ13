// Draws a scene (scene.js) with the device's graphics chip, the way a game client composes its
// map: planes, plane masters, blend modes and colour matrices. Everything is redrawn each time,
// so a walk is seen sliding between two frames of the game.
import { LIGHT, maptextLines, pictureAt, VIEW } from './scene.js';
import { RAISED } from './tilt.js';

const SHEET = 1024, GAP = 1, FLOATS = 36, MOST = 12000;
const SHAPES = `#version 300 es
layout(location=0) in vec4 a; layout(location=1) in vec4 b; layout(location=2) in vec4 uv;
layout(location=3) in vec4 r; layout(location=4) in vec4 g; layout(location=5) in vec4 bl; layout(location=6) in vec4 al; layout(location=7) in vec4 plus;
layout(location=8) in vec4 lit;
uniform float view;
out vec3 at; out float above; flat out vec4 mr, mg, mb, ma, mp; out vec3 lamp;
void main() {
  vec2 corner = vec2(gl_VertexID & 1, gl_VertexID >> 1), size = b.zw;
  lamp = vec3((lit.x + corner.x * lit.w) / view, lit.y / view, lit.z);
  vec2 p = corner * size, q = vec2(a.x * p.x + a.y * p.y + b.x, a.z * p.x + a.w * p.y + b.y);
  gl_Position = vec4(q / view * 2. - 1., 0, 1);
  above = q.y - uv.w; // the water line of somebody wading
  at = vec3((uv.xy + vec2(corner.x, 1. - corner.y) * size) / ${SHEET}., uv.z);
  mr = r; mg = g; mb = bl; ma = al; mp = plus;
}`;
const COLOURS = `#version 300 es
precision highp float; precision highp sampler2DArray;
in vec3 at; in float above; flat in vec4 mr, mg, mb, ma, mp; in vec3 lamp;
uniform sampler2DArray sheets; uniform sampler2D light;
out vec4 to;
void main() {
  vec4 c = texture(sheets, at);
  if (c.a == 0. || above < 0.) discard;
  c = clamp(c.r * mr + c.g * mg + c.b * mb + c.a * ma + mp, 0., 1.);
  if (lamp.z > 0.) c.rgb *= texture(light, lamp.xy).rgb;
  to = vec4(c.rgb * c.a, c.a);
}`;
const WHOLE = `#version 300 es
out vec2 at;
void main() { at = vec2(gl_VertexID & 1, gl_VertexID >> 1); gl_Position = vec4(at * 2. - 1., 0, 1); }`;
const LAYER = `#version 300 es
precision highp float;
in vec2 at; uniform sampler2D plane; uniform vec4 m[5];
out vec4 to;
void main() {
  vec4 c = texture(plane, at);
  if (c.a > 0.) c.rgb /= c.a;
  c = clamp(c.r * m[0] + c.g * m[1] + c.b * m[2] + c.a * m[3] + m[4], 0., 1.);
  to = vec4(c.rgb * c.a, c.a);
}`;
const PLAIN = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0];

/** The pictures of a sprite as RGBA bytes, kept for pointing at them too. */
export const unpack = sprite => { sprite.pixels = sprite.pictures.map(text => Uint8Array.from(atob(text), c => c.charCodeAt(0))); sprite.pictures = null; };

export class Painter {
  /** Throws where the browser has no WebGL 2. */
  constructor(canvas) {
    const gl = this.gl = canvas.getContext('webgl2', { alpha: false, antialias: false, preserveDrawingBuffer: true });
    if (!gl) throw new Error('no WebGL 2');
    this.canvas = canvas;
    this.lost = false;
    canvas.addEventListener('webglcontextlost', event => { event.preventDefault(); this.lost = true; });
    canvas.addEventListener('webglcontextrestored', () => { this.#start(); this.lost = false; this.onRestored?.(); });
    this.#start();
  }

  #program(vertex, fragment) {
    const gl = this.gl, program = gl.createProgram();
    for (const [type, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, text);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(shader));
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    return program;
  }

  #start() {
    const gl = this.gl;
    this.shapes = this.#program(SHAPES, COLOURS);
    this.layer = this.#program(WHOLE, LAYER);
    gl.useProgram(this.shapes);
    gl.uniform1i(gl.getUniformLocation(this.shapes, 'light'), 1);
    this.data = new Float32Array(MOST * FLOATS);
    this.buffer = gl.createBuffer();
    this.quads = gl.createVertexArray();
    gl.bindVertexArray(this.quads);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer);
    gl.bufferData(gl.ARRAY_BUFFER, this.data.byteLength, gl.DYNAMIC_DRAW);
    for (let i = 0; i < 9; i++) { gl.enableVertexAttribArray(i); gl.vertexAttribDivisor(i, 1); }
    this.empty = gl.createVertexArray();
    this.surfaces = [];
    this.sheets = null;
    this.depth = 0;
    this.clear();
  }

  /** Forgets every picture. */
  clear() {
    this.kept = []; // [sheet, x, y, width, height, pixels], to fill a larger pile of sheets
    this.shelves = []; // [sheet, y, height, next x]
    this.used = 0; // sheets begun
    this.floor = SHEET; // where the last sheet is free
    this.texts = new Map();
    if (!this.depth) this.#grow(8);
  }

  #grow(depth) {
    const gl = this.gl;
    if (this.sheets) gl.deleteTexture(this.sheets);
    this.sheets = gl.createTexture();
    this.depth = depth;
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.sheets);
    gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.RGBA8, SHEET, SHEET, depth);
    for (const name of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D_ARRAY, name, gl.NEAREST);
    for (const row of this.kept) this.#send(row);
  }

  #send([sheet, x, y, width, height, pixels]) {
    const gl = this.gl;
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.sheets);
    gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, 0, x, y, sheet, width, height, 1, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
  }

  /** Puts one picture on a sheet: [x, y, sheet], or null when it is larger than one. */
  #put(width, height, pixels) {
    if (width > SHEET || height > SHEET) return null;
    let shelf = this.shelves.find(s => s[2] >= height && s[2] <= height * 1.5 && s[3] + width <= SHEET);
    if (!shelf) {
      if (this.floor + height > SHEET) { this.used++; this.floor = 0; if (this.used > this.depth) this.#grow(this.depth * 2); }
      shelf = [this.used - 1, this.floor, height, 0];
      this.shelves.push(shelf);
      this.floor += height + GAP;
    }
    const row = [shelf[0], shelf[3], shelf[1], width, height, pixels];
    shelf[3] += width + GAP;
    this.kept.push(row);
    this.#send(row);
    return [row[1], row[2], row[0]];
  }

  add(sprite) { sprite.spots = sprite.pixels.map(pixels => this.#put(sprite.width, sprite.height, pixels)); }

  /** Words over a thing or on the HUD, drawn once and kept as a picture. */
  #text(draw) {
    const key = `${draw.width}x${draw.height}\n${draw.text}`;
    if (this.texts.has(key)) return this.texts.get(key);
    const { lines, color, align, valign } = maptextLines(draw.text), px = Number(/font-size\s*:\s*(\d+)/i.exec(draw.text)?.[1]) || 8;
    const size = Math.max(8, Math.min(24, px + 1)), step = size + 1, w = Math.min(SHEET, draw.width), h = Math.min(SHEET, draw.height);
    const canvas = new OffscreenCanvas(w, h), g = canvas.getContext('2d', { willReadFrequently: true });
    g.font = `${size}px "Segoe UI", Verdana, sans-serif`;
    g.textBaseline = 'top';
    g.textAlign = align;
    g.lineJoin = 'round';
    g.lineWidth = 2;
    g.strokeStyle = '#000';
    g.fillStyle = `rgb(${color.map(v => Math.round(v * 255))})`;
    const x = align === 'right' ? w - 1 : align === 'center' ? w / 2 : 1, tall = lines.length * step;
    let y = valign === 'bottom' ? h - tall : valign === 'middle' ? (h - tall) / 2 : 0;
    for (const line of lines) { g.strokeText(line, x, y); g.fillText(line, x, y); y += step; }
    const spot = this.#put(w, h, new Uint8Array(g.getImageData(0, 0, w, h).data.buffer));
    this.texts.set(key, spot);
    return spot;
  }

  #surface(n) {
    const gl = this.gl, size = this.canvas.width;
    let s = this.surfaces[n];
    if (s?.size === size) return s;
    if (s) { gl.deleteTexture(s.texture); gl.deleteFramebuffer(s.frame); }
    s = this.surfaces[n] = { size, texture: gl.createTexture(), frame: gl.createFramebuffer() };
    gl.bindTexture(gl.TEXTURE_2D, s.texture);
    gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA8, size, size);
    for (const name of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, name, gl.NEAREST);
    gl.bindFramebuffer(gl.FRAMEBUFFER, s.frame);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, s.texture, 0);
    return s;
  }

  #onto(surface, empty) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, surface?.frame ?? null);
    if (empty) { gl.clearColor(0, 0, 0, surface ? 0 : 1); gl.clear(gl.COLOR_BUFFER_BIT); }
  }

  #blend(mode) {
    const gl = this.gl;
    gl.blendEquationSeparate(mode === 3 ? gl.FUNC_REVERSE_SUBTRACT : gl.FUNC_ADD, gl.FUNC_ADD);
    const [from, to] = mode === 2 || mode === 3 ? [gl.ONE, gl.ONE] : mode === 4 ? [gl.DST_COLOR, gl.ONE_MINUS_SRC_ALPHA] : mode === 5 ? [gl.DST_ALPHA, gl.ONE_MINUS_SRC_ALPHA] : [gl.ONE, gl.ONE_MINUS_SRC_ALPHA];
    gl.blendFuncSeparate(from, to, mode === 5 ? gl.DST_ALPHA : gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }

  /** Lays a finished surface on `target` with a colour matrix. */
  #lay(surface, target, matrix, mode) {
    const gl = this.gl;
    this.#onto(target);
    gl.useProgram(this.layer);
    gl.bindVertexArray(this.empty);
    gl.bindTexture(gl.TEXTURE_2D, surface.texture);
    gl.uniform4fv(gl.getUniformLocation(this.layer, 'm'), matrix ?? PLAIN);
    this.#blend(mode);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }

  /** Draws the scene as it is at `now` on a canvas `size` pixels wide. */
  paint(scene, now, size) {
    if (this.lost) return;
    const gl = this.gl, canvas = this.canvas, data = this.data;
    if (canvas.width !== size) canvas.width = canvas.height = size;
    gl.viewport(0, 0, size, size);
    gl.enable(gl.BLEND);
    // On whole device pixels, or the seams between tiles would show.
    const fine = size / VIEW, snap = v => Math.round(v * fine) / fine, corner = scene.corner(now).map(snap);
    const list = scene.list(now), runs = [];
    for (const sprite of scene.cuts.splice(0)) this.add(sprite);
    let n = 0, run = null;
    for (const item of list) {
      const { draw } = item, spot = draw.text ? this.#text(draw) : draw.sprite.spots?.[pictureAt(draw.sprite, draw.dir, now, item.since)];
      if (!spot || n === MOST) continue;
      const [x, y] = scene.spot(item, corner, now), [a, b, c, d, e, f] = scene.shape(item, now), m = draw.matrix ?? PLAIN, o = n * FLOATS;
      const left = snap(x + c), low = snap(y + f), reach = draw.width + draw.height;
      if (left > VIEW + reach || low > VIEW + reach || left < -2 * reach || low < -2 * reach) continue;
      data.set([a, b, d, e, left, low, draw.width, draw.height, spot[0], spot[1] + (draw.sprite ? draw.sprite.height - draw.height : 0), spot[2], item.wet ? snap(y + item.wet) : -VIEW], o);
      data.set(m, o + 12);
      const plane = item.plane ?? draw.plane;
      // What stands is in the light of the ground at its foot, a wall in that along it.
      if (plane === RAISED) data.set([item.lit ? x + 1 : x + 16, y - (item.up ?? 0) - (item.lit ?? -10), 1, item.lit ? 30 : 0], o + 32); else data.fill(0, o + 32, o + 36);
      if (!run || run.plane !== plane || run.blend !== draw.blend || run.group !== item.group) runs.push(run = { plane, blend: draw.blend, group: item.group, from: n, count: 0 });
      run.count++;
      n++;
    }
    gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, data, 0, n * FLOATS);
    this.#onto(null, true);
    if (scene.bricks) { this.#onto(this.#surface(2)); gl.clearColor(1, 1, 1, 1); gl.clear(gl.COLOR_BUFFER_BIT); }
    let plane = null, master = null, group = null;
    const base = () => master ? this.#surface(0) : null;
    const endGroup = () => { if (group) this.#lay(this.#surface(1), base(), null, group.blend); group = null; };
    // The light on the ground is kept, for what stands on it.
    const endPlane = () => { endGroup(); if (master && scene.bricks && plane === LIGHT) this.#lay(this.#surface(0), this.#surface(2), master.matrix, master.blend); if (master) this.#lay(this.#surface(0), null, master.matrix, master.blend); master = null; };
    for (const r of runs) {
      if (r.plane !== plane) { endPlane(); plane = r.plane; master = scene.masters.get(plane) ?? null; if (master) this.#onto(this.#surface(0), true); }
      if (r.group !== group) { endGroup(); group = r.group; if (group) this.#onto(this.#surface(1), true); }
      this.#onto(group ? this.#surface(1) : base());
      gl.useProgram(this.shapes);
      gl.uniform1f(gl.getUniformLocation(this.shapes, 'view'), VIEW);
      if (r.plane === RAISED) {
        gl.activeTexture(gl.TEXTURE1);
        gl.bindTexture(gl.TEXTURE_2D, this.#surface(2).texture);
        gl.activeTexture(gl.TEXTURE0);
      }
      gl.bindVertexArray(this.quads);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer);
      for (let i = 0; i < 9; i++) gl.vertexAttribPointer(i, 4, gl.FLOAT, false, FLOATS * 4, r.from * FLOATS * 4 + i * 16);
      gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.sheets);
      this.#blend(r.blend);
      gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, r.count);
    }
    endPlane();
  }
}
