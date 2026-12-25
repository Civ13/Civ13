// Plays the game's sounds: one after another as the frames name them, and the ones that go on and on
// (rain, the hum of a place) for as long as the frames list them.
const KEPT_BYTES = 48 * 1024 * 1024, AT_ONCE = 24, FADE_S = 0.6, VOLUME = 'civ13-volume';

/** How loud a sound is and from which side it comes, `right` and `up` tiles away. It is full up to `near` tiles, then fades with distance. */
export function heard(volume, right, up, near) {
  if (!near) return { gain: volume / 100, pan: 0 };
  const far = Math.hypot(right, up, 1);
  // Twice as loud as in the game, whose sounds a browser plays too quietly beside other pages.
  return { gain: volume / 100 * Math.min(1, 2 * near / far), pan: Math.max(-0.9, Math.min(0.9, right / (far + 2))) };
}

export class Sounds {
  #context = null; #out = null; #files = new Map(); #bytes = 0; #playing = 0; #loops = new Map(); #volume; #unlocked = false;

  constructor() {
    let kept = null;
    try { kept = localStorage.getItem(VOLUME); } catch { /* storage is off */ }
    this.#volume = kept === null ? 70 : Math.max(0, Math.min(100, Number(kept) || 0));
    // Mobile Chrome/Safari/WebViews require a trusted activation gesture (click/touchend/pointerup/keydown).
    for (const type of ['pointerdown', 'pointerup', 'touchend', 'click', 'keydown']) addEventListener(type, () => this.wake(), { capture: true });
    document.addEventListener('visibilitychange', () => { if (document.hidden) this.#context?.suspend(); else this.wake(); });
  }

  get volume() { return this.#volume; }
  set volume(percent) {
    this.#volume = percent;
    try { localStorage.setItem(VOLUME, percent); } catch { /* only for this visit then */ }
    if (percent > 0) this.wake();
    if (this.#out) this.#out.gain.value = percent / 100;
  }

  wake() {
    if (!this.#context) {
      const Context = window.AudioContext ?? window.webkitAudioContext;
      if (!Context) return;
      this.#context = new Context();
      this.#out = this.#context.createGain();
      this.#out.gain.value = this.#volume / 100;
      this.#out.connect(this.#context.createDynamicsCompressor()).connect(this.#context.destination); // a battle stays bearable
    }
    if (this.#context.state !== 'running') this.#context.resume().catch(() => {});
    if (!this.#unlocked && this.#context.createBuffer) {
      try {
        const silent = this.#context.createBuffer(1, 1, this.#context.sampleRate || 22050);
        const src = this.#context.createBufferSource();
        src.buffer = silent;
        src.connect(this.#context.destination);
        src.start(0);
        this.#unlocked = true;
      } catch { /* retry on next gesture */ }
    }
  }

  #ready() { return this.#context?.state === 'running' && this.#volume > 0; }

  /** A decoded file, or null when it can't be had. The ones used longest ago are dropped. */
  #file(land, file) {
    const url = `/sound/${land}/${file.replaceAll('\\', '/').replace(/^sound\//i, '').split('/').map(encodeURIComponent).join('/')}`;
    let held = this.#files.get(url);
    if (held) this.#files.delete(url);
    else {
      held = { size: 0 };
      held.buffer = fetch(url).then(r => r.ok ? r.arrayBuffer() : Promise.reject(new Error(url))).then(bytes => this.#context.decodeAudioData(bytes)).then(buffer => {
        held.size = buffer.length * buffer.numberOfChannels * 4;
        this.#bytes += held.size;
        for (const [old, { size }] of this.#files) { if (this.#bytes <= KEPT_BYTES || old === url) break; this.#files.delete(old); this.#bytes -= size; }
        return buffer;
      }).catch(() => {
        if (this.#files.get(url) === held) this.#files.delete(url);
        return null;
      });
    }
    this.#files.set(url, held);
    return held.buffer;
  }

  /** Plays one sound of a frame: [file, volume, right, up, near, pitch]. */
  async play(land, [file, volume, right, up, near, pitch]) {
    if (this.#volume <= 0 || this.#playing >= AT_ONCE) return;
    if (this.#context && this.#context.state === 'suspended') {
      await this.#context.resume().catch(() => {});
    }
    if (!this.#ready()) return;
    const { gain, pan } = heard(volume, right, up, near), asked = performance.now();
    if (gain < 0.01) return;
    this.#playing++;
    const buffer = await this.#file(land, file);
    if (!buffer || performance.now() - asked > 1500 || !this.#ready()) { this.#playing--; return; } // too late to mean anything
    const source = this.#context.createBufferSource(), level = this.#context.createGain();
    source.buffer = buffer;
    source.playbackRate.value = Math.max(0.25, Math.min(4, pitch || 1));
    level.gain.value = gain;
    source.connect(level);
    if (this.#context.createStereoPanner) { const side = this.#context.createStereoPanner(); side.pan.value = pan; level.connect(side).connect(this.#out); } else level.connect(this.#out);
    source.onended = () => { this.#playing--; };
    source.start();
  }

  /** Keeps what goes on and on as the last frame has it: {channel: [file, volume]}. */
  loops(land, wanted) {
    if (this.#volume > 0 && this.#context?.state === 'suspended') this.#context.resume().catch(() => {});
    if (!this.#ready()) { if (this.#volume === 0) this.#end(() => true); return; }
    this.#end((channel, { file }) => wanted[channel]?.[0] !== file);
    for (const [channel, [file, volume]] of Object.entries(wanted)) {
      const now = this.#loops.get(channel);
      if (now) { if (now.volume !== volume) { now.volume = volume; now.level.gain.setTargetAtTime(volume / 100, this.#context.currentTime, FADE_S); } continue; }
      const loop = { file, volume, level: this.#context.createGain(), source: null };
      loop.level.gain.value = 0;
      loop.level.connect(this.#out);
      this.#loops.set(channel, loop);
      this.#file(land, file).then(buffer => {
        if (!buffer || this.#loops.get(channel) !== loop) return;
        loop.source = this.#context.createBufferSource();
        Object.assign(loop.source, { buffer, loop: true });
        loop.source.connect(loop.level);
        loop.source.start();
        loop.level.gain.setTargetAtTime(loop.volume / 100, this.#context.currentTime, FADE_S);
      });
    }
  }

  #end(which) {
    for (const [channel, loop] of this.#loops) {
      if (!which(channel, loop)) continue;
      this.#loops.delete(channel);
      loop.level.gain.setTargetAtTime(0, this.#context.currentTime, FADE_S / 2);
      loop.source?.stop(this.#context.currentTime + FADE_S * 2);
    }
  }

  /** Nothing goes on any more: the character isn't played. */
  quiet() { this.#end(() => true); }

  /** For the tests: what is playing now. */
  get state() { return { context: this.#context?.state ?? null, playing: this.#playing, loops: [...this.#loops.values()].map(l => [l.file, l.volume, Boolean(l.source)]), files: this.#files.size }; }
}
