// Draws pictures with the graphics chip: every picture lies in one large sheet, and a frame is one list of four-cornered
// pieces. Pixels stay square and sharp at any size, with soft edges between them.
const SHEET = 2048, MOST = 6000, STRIDE = 20;
const VERTEX = `#version 300 es
layout(location=0) in vec2 at; layout(location=1) in vec2 from; layout(location=2) in vec4 tint;
uniform vec2 view; out vec2 uv; out vec4 color;
void main() { gl_Position = vec4(at.x / view.x * 2.0 - 1.0, 1.0 - at.y / view.y * 2.0, 0, 1); uv = from; color = tint; }`;
const FRAGMENT = `#version 300 es
precision highp float;
uniform sampler2D sheet; in vec2 uv; in vec4 color; out vec4 made;
void main() {
  if (uv.x < 0.0) { made = texture(sheet, -uv / ${SHEET}.0) * color; return; } // a light: no pixels to keep sharp
  vec2 cell = floor(uv), width = max(fwidth(uv), 1e-5);
  made = texture(sheet, (cell + 0.5 + clamp((uv - cell - 0.5) / width, -0.5, 0.5)) / ${SHEET}.0) * color;
}`;

export class Painter {
  turn = 0; // how often the sheet was begun again
  #sheet = new Uint8Array(SHEET * SHEET * 4); #x = 0; #y = 0; #row = 0; #count = 0;
  #data = new ArrayBuffer(MOST * 4 * STRIDE); #floats = new Float32Array(this.#data); #bytes = new Uint8Array(this.#data);

  /** Throws when the device can't draw this way. */
  constructor(canvas) {
    this.canvas = canvas;
    const gl = this.gl = canvas.getContext('webgl2', { antialias: true, alpha: false, powerPreference: 'low-power' });
    if (!gl) throw new Error('no graphics');
    canvas.addEventListener('webglcontextlost', event => event.preventDefault());
    canvas.addEventListener('webglcontextrestored', () => this.#set());
    this.#set();
    this.white = this.add(new Uint8Array(4 * 4 * 4).fill(255), 4, 4);
    this.white = { ...this.white, u: this.white.u + 1, v: this.white.v + 1, w: 2, h: 2 };
    this.soft = this.#round(t => 0.42 * Math.min(1, (1 - t) * 1.6));
    this.glow = { ...this.#round(t => (1 - t) ** 2), smooth: true };
  }

  #set() {
    const gl = this.gl, program = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) || 'no graphics');
    gl.useProgram(program);
    this.view = gl.getUniformLocation(program, 'view');
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, this.#data.byteLength, gl.DYNAMIC_DRAW);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, STRIDE, 0);
    gl.vertexAttribPointer(1, 2, gl.FLOAT, false, STRIDE, 8);
    gl.vertexAttribPointer(2, 4, gl.UNSIGNED_BYTE, true, STRIDE, 16);
    for (const i of [0, 1, 2]) gl.enableVertexAttribArray(i);
    const corners = new Uint16Array(MOST * 6);
    for (let i = 0; i < MOST; i++) corners.set([0, 1, 2, 0, 2, 3].map(k => i * 4 + k), i * 6);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, corners, gl.STATIC_DRAW);
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, SHEET, SHEET, 0, gl.RGBA, gl.UNSIGNED_BYTE, this.#sheet);
    for (const key of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, key, gl.LINEAR);
    for (const key of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, key, gl.CLAMP_TO_EDGE);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }

  /** A soft round spot; strength goes by the distance from its middle, 0 to 1. */
  #round(strength) {
    const size = 48, rgba = new Uint8Array(size * size * 4);
    for (let i = 0; i < size * size; i++) {
      const t = Math.hypot(i % size - 23.5, Math.floor(i / size) - 23.5) / 23.5;
      rgba.set([255, 255, 255, t < 1 ? strength(t) * 255 : 0], i * 4);
    }
    return this.add(rgba, size, size);
  }

  /**
   * Puts a picture on the sheet, cut to what shows of it: {u, v, w, h, x, y} with x, y how far its lower left corner
   * lies from the picture's. null for an empty one, undefined when the sheet is full. solid: its edges stay hard, so that
   * pieces laid side by side show no seam.
   */
  add(rgba, width, height, solid = false) {
    let left = width, right = -1, top = height, low = -1;
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) if (rgba[(y * width + x) * 4 + 3]) { left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); low = Math.max(low, y); }
    if (right < 0) return null;
    const w = right - left + 1, h = low - top + 1;
    if (this.#x + w + 2 > SHEET) { this.#x = 0; this.#y += this.#row; this.#row = 0; }
    if (this.#y + h + 2 > SHEET) return undefined;
    const u = this.#x + 1, v = this.#y + 1, cut = new Uint8Array((w + 2) * (h + 2) * 4);
    this.#x += w + 2;
    this.#row = Math.max(this.#row, h + 2);
    const rim = solid ? 1 : 0, within = (v, most) => Math.min(most - 1, Math.max(0, v));
    for (let y = -rim; y < h + rim; y++) for (let x = -rim; x < w + rim; x++) {
      const from = ((within(y, h) + top) * width + within(x, w) + left) * 4, to = ((y + 1) * (w + 2) + x + 1) * 4, a = rgba[from + 3];
      for (let k = 0; k < 3; k++) cut[to + k] = Math.round(rgba[from + k] * a / 255);
      cut[to + 3] = a;
    }
    for (let y = 0; y < h + 2; y++) this.#sheet.set(cut.subarray(y * (w + 2) * 4, (y + 1) * (w + 2) * 4), ((v - 1 + y) * SHEET + u - 1) * 4);
    this.gl.texSubImage2D(this.gl.TEXTURE_2D, 0, u - 1, v - 1, w + 2, h + 2, this.gl.RGBA, this.gl.UNSIGNED_BYTE, cut);
    return { u, v, w, h, x: left, y: height - 1 - low };
  }

  /** Starts a frame of the canvas in one plain colour. The camera: {x, y} the point in the middle, scale pixels to one. */
  begin([r, g, b], camera) {
    this.camera = camera;
    this.gl.viewport(0, 0, this.canvas.width, this.canvas.height);
    this.gl.uniform2f(this.view, this.canvas.width, this.canvas.height);
    this.gl.clearColor(r / 255, g / 255, b / 255, 1);
    this.gl.clear(this.gl.COLOR_BUFFER_BIT);
  }

  /** Draws a picture whose own points x, y (up from its lower left) go to m. alpha 0 to 1; added puts it on as light. */
  piece(r, m, red = 1, green = 1, blue = 1, alpha = 1, added = false) {
    if (!r) return;
    if (this.#count === MOST) this.end();
    const { x: cx, y: cy, scale } = this.camera, middle = this.canvas.width / 2, half = this.canvas.height / 2;
    const way = r.smooth ? -1 : 1;
    let i = this.#count++ * 4 * STRIDE / 4;
    for (let k = 0; k < 4; k++, i += STRIDE / 4) {
      const right = k === 1 || k === 2, up = k > 1, x = r.x + (right ? r.w : 0), y = r.y + (up ? r.h : 0);
      this.#floats[i] = middle + (m[0] * x + m[1] * y + m[2] - cx) * scale;
      this.#floats[i + 1] = half - (m[3] * x + m[4] * y + m[5] - cy) * scale;
      this.#floats[i + 2] = way * (r.u + (right ? r.w : 0));
      this.#floats[i + 3] = way * (r.v + (up ? 0 : r.h));
      const at = (i + 4) * 4;
      this.#bytes[at] = red * alpha * 255;
      this.#bytes[at + 1] = green * alpha * 255;
      this.#bytes[at + 2] = blue * alpha * 255;
      this.#bytes[at + 3] = added ? 0 : alpha * 255;
    }
  }

  /** Fills a surface whose colour goes over from corner to corner. corners: four of [x, y, red, green, blue], in order round it. */
  shade(corners, alpha = 1) {
    if (this.#count === MOST) this.end();
    const { x: cx, y: cy, scale } = this.camera, { u, v } = this.white;
    let i = this.#count++ * 4 * STRIDE / 4;
    for (const [x, y, red, green, blue] of corners) {
      this.#floats[i] = this.canvas.width / 2 + (x - cx) * scale;
      this.#floats[i + 1] = this.canvas.height / 2 - (y - cy) * scale;
      this.#floats[i + 2] = u + 1;
      this.#floats[i + 3] = v + 1;
      this.#bytes.set([red * alpha * 255, green * alpha * 255, blue * alpha * 255, alpha * 255], (i + 4) * 4);
      i += STRIDE / 4;
    }
  }

  /** Sends what was drawn so far. */
  end() {
    const gl = this.gl;
    if (this.#count) {
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.#bytes.subarray(0, this.#count * 4 * STRIDE));
      gl.drawElements(gl.TRIANGLES, this.#count * 6, gl.UNSIGNED_SHORT, 0);
    }
    this.#count = 0;
  }

  /** Forgets every picture added after the painter was made. */
  clear() {
    this.#x = 0; this.#y = 50; this.#row = 0;
    this.turn++;
  }
}
