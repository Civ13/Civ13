// Zero-dependency Web Audio API soundscape for Hotel Delphine.
// Synthesizes the reception bell, piano notes, ambient radio stations, and subtle UI/world foley.

const NOTE_FREQ = {
  C4: 261.63, 'C#4': 277.18, Db4: 277.18,
  D4: 293.66, 'D#4': 311.13, Eb4: 311.13,
  E4: 329.63,
  F4: 349.23, 'F#4': 369.99, Gb4: 369.99,
  G4: 392.00, 'G#4': 415.30, Ab4: 415.30,
  A4: 440.00, 'A#4': 466.16, Bb4: 466.16,
  B4: 493.88,
  C5: 523.25, 'C#5': 554.37, Db5: 554.37,
  D5: 587.33, 'D#5': 622.25, Eb5: 622.25,
  E5: 659.25,
  F5: 698.46,
  G5: 783.99,
};

export const PIANO_KEYS = [
  { note: 'C4', label: 'C', key: 'z', black: false },
  { note: 'C#4', label: 'C#', key: 's', black: true },
  { note: 'D4', label: 'D', key: 'x', black: false },
  { note: 'D#4', label: 'D#', key: 'd', black: true },
  { note: 'E4', label: 'E', key: 'c', black: false },
  { note: 'F4', label: 'F', key: 'v', black: false },
  { note: 'F#4', label: 'F#', key: 'g', black: true },
  { note: 'G4', label: 'G', key: 'b', black: false },
  { note: 'G#4', label: 'G#', key: 'h', black: true },
  { note: 'A4', label: 'A', key: 'n', black: false },
  { note: 'A#4', label: 'A#', key: 'j', black: true },
  { note: 'B4', label: 'B', key: 'm', black: false },
  { note: 'C5', label: 'C5', key: ',', black: false },
];

export class Soundscape {
  #ctx = null;
  #master = null;
  #radioGain = null;
  #noiseBuf = null;
  #radioTimer = 0;
  #radioStep = 0;
  #beat = 0; // when the club's next sixteenth note is due
  #radioOn = false;
  #station = 'lounge';
  #muted = false;
  #volume = 0.6;
  #lastStep = 0;

  constructor() {
    try {
      this.#muted = localStorage.getItem('hotel-audio-muted') === '1';
      const saved = parseFloat(localStorage.getItem('hotel-audio-vol'));
      if (!Number.isNaN(saved) && saved >= 0 && saved <= 1) this.#volume = saved;
    } catch { /* storage unavailable in sandboxed frame */ }
  }

  get muted() { return this.#muted; }
  get volume() { return this.#volume; }
  get station() { return this.#station; }
  get radioOn() { return this.#radioOn; }

  /** Lazily creates and resumes the AudioContext on a user gesture. */
  unlock() {
    if (typeof window === 'undefined') return null;
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return null;
    if (!this.#ctx) {
      this.#ctx = new AudioCtx();
      this.#master = this.#ctx.createGain();
      this.#master.gain.value = this.#muted ? 0 : this.#volume;
      this.#master.connect(this.#ctx.destination);
      this.#radioGain = this.#ctx.createGain();
      this.#radioGain.gain.value = 0.22;
      this.#radioGain.connect(this.#master);
    }
    if (this.#ctx.state === 'suspended') this.#ctx.resume().catch(() => {});
    if (this.#radioOn && !this.#radioTimer) this.#startRadioLoop();
    return this.#ctx;
  }

  setMuted(muted) {
    this.#muted = Boolean(muted);
    try { localStorage.setItem('hotel-audio-muted', this.#muted ? '1' : '0'); } catch { /* ignore */ }
    if (this.#master && this.#ctx) {
      this.#master.gain.setTargetAtTime(this.#muted ? 0 : this.#volume, this.#ctx.currentTime, 0.04);
    }
  }

  toggleMute() {
    this.unlock();
    this.setMuted(!this.#muted);
    return this.#muted;
  }

  setVolume(vol) {
    this.#volume = Math.max(0, Math.min(1, Number(vol) || 0));
    try { localStorage.setItem('hotel-audio-vol', String(this.#volume)); } catch { /* ignore */ }
    if (this.#volume > 0 && this.#muted) this.#muted = false;
    if (this.#master && this.#ctx) {
      this.#master.gain.setTargetAtTime(this.#muted ? 0 : this.#volume, this.#ctx.currentTime, 0.04);
    }
  }

  #ready() {
    if (this.#muted) return null;
    if (!this.#ctx || this.#ctx.state !== 'running') return null;
    return this.#ctx;
  }

  #noise(ctx) {
    if (this.#noiseBuf) return this.#noiseBuf;
    const len = ctx.sampleRate * 1.5;
    const buf = ctx.createBuffer(1, len, ctx.sampleRate);
    const data = buf.getChannelData(0);
    let b0 = 0, b1 = 0, b2 = 0;
    for (let i = 0; i < len; i++) {
      const white = Math.random() * 2 - 1;
      b0 = 0.997 * b0 + white * 0.029;
      b1 = 0.985 * b1 + white * 0.032;
      b2 = 0.950 * b2 + white * 0.048;
      data[i] = (b0 + b1 + b2 + white * 0.015) * 0.7;
    }
    this.#noiseBuf = buf;
    return buf;
  }

  /** Reception brass desk bell ding. */
  bell() {
    const ctx = this.#ready();
    if (!ctx) return;
    const now = ctx.currentTime;
    const partials = [[1046.5, 0.32, 1.35], [2793.8, 0.14, 0.85], [4186.0, 0.06, 0.45]];
    for (const [freq, amp, decay] of partials) {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq, now);
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(amp, now + 0.005);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + decay);
      osc.connect(gain);
      gain.connect(this.#master);
      osc.start(now);
      osc.stop(now + decay + 0.05);
    }
  }

  /** Playable hotel piano note. */
  note(noteName, quiet = false) {
    const ctx = this.#ready();
    if (!ctx) return;
    const freq = typeof noteName === 'number' ? noteName : NOTE_FREQ[noteName];
    if (!freq) return;
    const now = ctx.currentTime;
    const vol = quiet ? 0.16 : 0.28;
    const osc1 = ctx.createOscillator();
    const osc2 = ctx.createOscillator();
    const filter = ctx.createBiquadFilter();
    const gain = ctx.createGain();
    osc1.type = 'triangle';
    osc2.type = 'sine';
    osc1.frequency.setValueAtTime(freq, now);
    osc2.frequency.setValueAtTime(freq * 2, now);
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(Math.min(4800, freq * 6), now);
    filter.frequency.exponentialRampToValueAtTime(Math.max(400, freq * 1.5), now + 0.7);
    gain.gain.setValueAtTime(0.0001, now);
    gain.gain.linearRampToValueAtTime(vol, now + 0.008);
    gain.gain.exponentialRampToValueAtTime(vol * 0.35, now + 0.22);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 1.15);
    const over = ctx.createGain();
    over.gain.value = 0.25;
    osc1.connect(filter);
    osc2.connect(over);
    over.connect(filter);
    filter.connect(gain);
    gain.connect(this.#master);
    osc1.start(now);
    osc2.start(now);
    osc1.stop(now + 1.2);
    osc2.stop(now + 1.2);
  }

  /** Subtle drink sip sound. */
  sip() {
    const ctx = this.#ready();
    if (!ctx) return;
    const now = ctx.currentTime;
    const src = ctx.createBufferSource();
    src.buffer = this.#noise(ctx);
    const filter = ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(900, now);
    filter.frequency.exponentialRampToValueAtTime(2100, now + 0.14);
    filter.Q.value = 3;
    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.14, now + 0.04);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.16);
    src.connect(filter);
    filter.connect(gain);
    gain.connect(this.#master);
    src.start(now);
    src.stop(now + 0.18);
  }

  /** Soft footstep tap, rate-limited. */
  step() {
    const ctx = this.#ready();
    if (!ctx) return;
    const nowMs = performance.now();
    if (nowMs - this.#lastStep < 260) return;
    this.#lastStep = nowMs;
    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(115 + Math.random() * 25, now);
    osc.frequency.exponentialRampToValueAtTime(52, now + 0.045);
    gain.gain.setValueAtTime(0.045, now);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.05);
    osc.connect(gain);
    gain.connect(this.#master);
    osc.start(now);
    osc.stop(now + 0.06);
  }

  /** Chat bubble pop (whisper = softer higher chime). */
  pop(whisper = false) {
    const ctx = this.#ready();
    if (!ctx) return;
    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    if (whisper) {
      osc.frequency.setValueAtTime(660, now);
      osc.frequency.exponentialRampToValueAtTime(880, now + 0.08);
      gain.gain.setValueAtTime(0.08, now);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.12);
    } else {
      osc.frequency.setValueAtTime(420, now);
      osc.frequency.exponentialRampToValueAtTime(590, now + 0.05);
      gain.gain.setValueAtTime(0.065, now);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.075);
    }
    osc.connect(gain);
    gain.connect(this.#master);
    osc.start(now);
    osc.stop(now + 0.14);
  }

  /** Short dice rattle. */
  dice() {
    const ctx = this.#ready();
    if (!ctx) return;
    const now = ctx.currentTime;
    for (let i = 0; i < 4; i++) {
      const t = now + i * 0.055;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'square';
      osc.frequency.setValueAtTime(240 + i * 70 + Math.random() * 40, t);
      gain.gain.setValueAtTime(0.04, t);
      gain.gain.exponentialRampToValueAtTime(0.0001, t + 0.03);
      osc.connect(gain);
      gain.connect(this.#master);
      osc.start(t);
      osc.stop(t + 0.035);
    }
  }

  /** Syncs the synthesized background radio with room state. */
  setRadio(on, station) {
    const nextOn = Boolean(on);
    const nextStation = station || this.#station || 'lounge';
    const changed = nextOn !== this.#radioOn || nextStation !== this.#station;
    this.#radioOn = nextOn;
    this.#station = nextStation;
    if (!nextOn) {
      this.#stopRadioLoop();
      return;
    }
    if (changed) {
      this.#stopRadioLoop();
      this.#radioStep = 0;
    }
    if (this.#ctx && !this.#radioTimer) this.#startRadioLoop();
  }

  #stopRadioLoop() {
    if (this.#radioTimer) {
      clearInterval(this.#radioTimer);
      this.#radioTimer = 0;
    }
  }

  #startRadioLoop() {
    this.#stopRadioLoop();
    const id = String(this.#station).toLowerCase();
    const interval = id.includes('club') ? 120
      : id.includes('synth') || id.includes('disco') ? 360
      : id.includes('coast') || id.includes('ambient') || id.includes('sea') ? 900
      : 540; // lounge / jazz
    this.#tickRadio();
    this.#radioTimer = setInterval(() => this.#tickRadio(), interval);
  }

  #tickRadio() {
    const ctx = this.#ready();
    if (!ctx || !this.#radioOn) return;
    const id = String(this.#station).toLowerCase();
    if (id.includes('club')) { this.#playClub(ctx); return; }
    const step = this.#radioStep++;
    const now = ctx.currentTime + 0.02;

    if (id.includes('coast') || id.includes('ambient') || id.includes('sea')) {
      // Coastal Ambient: dreamy pentatonic pads + soft surf
      const chords = [
        [220.0, 261.63, 329.63, 392.0],
        [174.61, 220.0, 261.63, 349.23],
        [196.0, 246.94, 293.66, 392.0],
        [164.81, 220.0, 246.94, 329.63],
      ];
      if (step % 4 === 0) {
        const chord = chords[(step / 4) % chords.length];
        for (const f of chord) this.#padTone(ctx, f, now, 3.2, 0.09, 'sine');
      }
      if (step % 8 === 0) {
        const src = ctx.createBufferSource();
        src.buffer = this.#noise(ctx);
        const lp = ctx.createBiquadFilter();
        lp.type = 'lowpass';
        lp.frequency.setValueAtTime(340, now);
        lp.frequency.linearRampToValueAtTime(620, now + 1.4);
        lp.frequency.linearRampToValueAtTime(280, now + 3.0);
        const g = ctx.createGain();
        g.gain.setValueAtTime(0.001, now);
        g.gain.linearRampToValueAtTime(0.09, now + 1.2);
        g.gain.linearRampToValueAtTime(0.001, now + 3.0);
        src.connect(lp);
        lp.connect(g);
        g.connect(this.#radioGain);
        src.start(now);
        src.stop(now + 3.1);
      }
      return;
    }

    if (id.includes('synth') || id.includes('disco')) {
      // Synthwave: warm arpeggio + bass pulse
      const arp = [220, 261.63, 329.63, 392, 329.63, 261.63, 196, 246.94, 293.66, 392, 293.66, 246.94, 174.61, 220, 261.63, 349.23];
      const bass = [110, 110, 98, 87.31];
      this.#padTone(ctx, arp[step % arp.length], now, 0.34, 0.12, 'triangle', 1400);
      if (step % 2 === 0) {
        this.#padTone(ctx, bass[Math.floor(step / 4) % bass.length], now, 0.45, 0.16, 'sawtooth', 320);
      }
      return;
    }

    // Lounge Jazz (default): Rhodes chords + walking bass
    const chords = [
      [261.63, 329.63, 392.0, 493.88], // Cmaj7
      [220.0, 261.63, 329.63, 392.0],  // Am7
      [293.66, 349.23, 440.0, 523.25], // Dm7
      [246.94, 293.66, 392.0, 440.0],  // G9
    ];
    const bass = [130.81, 146.83, 164.81, 146.83, 110.0, 123.47, 130.81, 146.83, 146.83, 164.81, 174.61, 164.81, 196.0, 174.61, 164.81, 146.83];
    if (step % 4 === 0) {
      const chord = chords[Math.floor(step / 4) % chords.length];
      for (const f of chord) this.#padTone(ctx, f, now, 1.9, 0.085, 'triangle', 1100);
    }
    this.#padTone(ctx, bass[step % bass.length], now, 0.48, 0.16, 'sine');
  }

  /** Club House, a tune of the hotel's own: every note due soon is given its exact time, so that the beat stays even. */
  #playClub(ctx) {
    const sixteenth = 60 / 118 / 4, chords = [[220, 261.63, 329.63], [174.61, 220, 261.63], [196, 246.94, 293.66], [164.81, 196, 246.94]], roots = [55, 43.65, 49, 41.2];
    if (this.#beat < ctx.currentTime) this.#beat = ctx.currentTime + 0.05;
    for (; this.#beat < ctx.currentTime + 0.4; this.#beat += sixteenth) {
      const step = this.#radioStep++, at = this.#beat, bar = Math.floor(step / 16), inBar = step % 16, chord = chords[bar % 4], root = roots[bar % 4], quiet = bar % 16 >= 14; // two bars of rest from the drum
      if (inBar % 4 === 0 && !quiet) this.#drum(ctx, at);
      if (inBar % 8 === 4 && !quiet) this.#hiss(ctx, at, 0.13, 0.2, 1500);
      if (inBar % 4 === 2) this.#hiss(ctx, at, 0.05, 0.12, 7000);
      if (inBar % 4 === 2 || inBar === 15) this.#padTone(ctx, root * 2, at, 0.2, 0.34, 'sawtooth', 340);
      if (inBar === 0) for (const f of chord) this.#padTone(ctx, f, at, 16 * sixteenth, 0.07, 'triangle', 900);
      if (bar % 8 >= 2 && [0, 3, 6, 8, 11, 14].includes(inBar)) this.#padTone(ctx, chord[(inBar + bar) % 3] * 2, at, 0.26, 0.085, 'triangle', 2200);
    }
  }

  #drum(ctx, at) {
    const osc = ctx.createOscillator(), gain = ctx.createGain();
    osc.frequency.setValueAtTime(130, at);
    osc.frequency.exponentialRampToValueAtTime(46, at + 0.09);
    gain.gain.setValueAtTime(0.7, at);
    gain.gain.exponentialRampToValueAtTime(0.0001, at + 0.24);
    osc.connect(gain);
    gain.connect(this.#radioGain);
    osc.start(at);
    osc.stop(at + 0.26);
  }

  #hiss(ctx, at, length, loud, above) {
    const src = ctx.createBufferSource(), filter = ctx.createBiquadFilter(), gain = ctx.createGain();
    src.buffer = this.#noise(ctx);
    filter.type = 'highpass';
    filter.frequency.value = above;
    gain.gain.setValueAtTime(loud, at);
    gain.gain.exponentialRampToValueAtTime(0.0001, at + length);
    src.connect(filter);
    filter.connect(gain);
    gain.connect(this.#radioGain);
    src.start(at, Math.random());
    src.stop(at + length + 0.02);
  }

  #padTone(ctx, freq, start, dur, amp, type = 'sine', cutoff = 0) {
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, start);
    gain.gain.setValueAtTime(0.0001, start);
    gain.gain.linearRampToValueAtTime(amp, start + Math.min(0.08, dur * 0.25));
    gain.gain.exponentialRampToValueAtTime(0.0001, start + dur);
    if (cutoff > 0) {
      const lp = ctx.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = cutoff;
      osc.connect(lp);
      lp.connect(gain);
    } else {
      osc.connect(gain);
    }
    gain.connect(this.#radioGain);
    osc.start(start);
    osc.stop(start + dur + 0.05);
  }
}
