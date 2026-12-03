/*
 * MIT License
 *
 * Copyright (c) 2026 eakbulut and Foley contributors
 * https://github.com/eakbulut/foley (v2.9.0, commit 251fa6d8e970f47bf196c5305efd166a325a71a5)
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

/* ============================================================
   foley — trimmed Web Audio sound engine for Slide Puzzle.
   12 interaction cues synthesized live with zero audio files,
   per-voice node cleanup, and the _slidePuzzleFoley bridge.
   Adapted from https://github.com/eakbulut/foley (v2.9.0).
   ============================================================ */

function disconnectNode(node) {
  if (!node) return;
  try {
    node.disconnect();
  } catch {
    /* already disconnected */
  }
}

function resumeContext(ctx) {
  try {
    const result = ctx.resume();
    if (result && typeof result.catch === "function") {
      result.catch(() => {});
    }
  } catch {
    /* resume may require a user gesture */
  }
}

function clampFreq(ctx, freq) {
  const nyquist = (ctx.sampleRate || 44100) * 0.49;
  return Math.max(20, Math.min(nyquist, freq));
}

function clampPan(value) {
  const n = Number(value);
  return Number.isFinite(n) ? Math.min(1, Math.max(-1, n)) : 0;
}

/* ---------------- engine ---------------- */
const T = {
  ctx: null,
  master: null,
  limiter: null,
  dry: null,
  verb: null,
  wet: null,
  settings: {
    volume: 0.7,
    transpose: 0,
    space: 0.22,
    muted: false,
    theme: "default",
  },
  _scale: 1,
  _cool: Object.create(null),
  _noise: null,

  applyGain() {
    if (!this.ctx) return;
    const gain = this.settings.muted ? 0 : this.settings.volume;
    this.master.gain.setTargetAtTime(gain, this.ctx.currentTime, 0.02);
  },

  ensure() {
    if (this.ctx) {
      if (this.ctx.state === "closed") return false;
      if (this.ctx.state === "suspended") resumeContext(this.ctx);
      return true;
    }

    const AC =
      typeof globalThis.AudioContext === "function"
        ? globalThis.AudioContext
        : typeof globalThis.webkitAudioContext === "function"
          ? globalThis.webkitAudioContext
          : null;
    if (!AC) return false;

    let ctx;
    try {
      ctx = new AC();
    } catch {
      return false;
    }

    this.ctx = ctx;
    this.master = ctx.createGain();
    this.master.gain.value = this.settings.muted ? 0 : this.settings.volume;

    /* brick-wall safety: overlapping arpeggios and rapid slides never clip */
    this.limiter = ctx.createDynamicsCompressor();
    this.limiter.threshold.value = -10;
    this.limiter.knee.value = 4;
    this.limiter.ratio.value = 12;
    this.limiter.attack.value = 0.002;
    this.limiter.release.value = 0.12;
    this.master.connect(this.limiter);
    this.limiter.connect(ctx.destination);

    this.dry = ctx.createGain();
    this.dry.connect(this.master);

    this.verb = ctx.createConvolver();
    this.verb.buffer = this.makeIR(1.4, 3.2);
    this.wet = ctx.createGain();
    this.wet.gain.value = this.settings.space;
    this.verb.connect(this.wet);
    this.wet.connect(this.master);

    if (ctx.state === "suspended") resumeContext(ctx);
    return true;
  },

  makeIR(dur, decay) {
    const rate = this.ctx.sampleRate;
    const len = Math.floor(rate * dur);
    const buf = this.ctx.createBuffer(2, len, rate);
    for (let ch = 0; ch < 2; ch++) {
      const data = buf.getChannelData(ch);
      for (let i = 0; i < len; i++) {
        data[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, decay);
      }
    }
    return buf;
  },

  noiseBuf() {
    if (this._noise) return this._noise;
    const rate = this.ctx.sampleRate;
    const buf = this.ctx.createBuffer(1, rate, rate);
    const data = buf.getChannelData(0);
    for (let i = 0; i < rate; i++) {
      data[i] = Math.random() * 2 - 1;
    }
    this._noise = buf;
    return buf;
  },

  pitch(freq) {
    return freq * Math.pow(2, this.settings.transpose / 12);
  },
};

/* ---------------- themes: one transform reshapes every spec ---------------- */
function mkTheme(overrides) {
  return Object.assign(
    {
      wave: null,
      pitch: 1,
      attack: 1,
      decay: 1,
      send: 1,
      noiseLvl: 1,
      noiseF: 1,
      q: 1,
      shimmer: false,
    },
    overrides,
  );
}

const THEMES = {
  default: mkTheme({}),
  soft: mkTheme({
    wave: { sawtooth: "triangle", square: "sine", triangle: "sine" },
    pitch: 0.8,
    attack: 2.6,
    decay: 1.45,
    send: 1.5,
    noiseLvl: 0.5,
    noiseF: 0.7,
    q: 0.7,
  }),
  mechanical: mkTheme({
    attack: 0.55,
    decay: 0.5,
    send: 0.25,
    noiseLvl: 1.6,
    noiseF: 1.25,
    q: 1.6,
  }),
  glass: mkTheme({
    pitch: 1.45,
    attack: 0.7,
    decay: 1.6,
    send: 1.7,
    noiseLvl: 0.45,
    noiseF: 1.9,
    q: 3.2,
    shimmer: true,
  }),
};

let theme = THEMES.default;

/* ---------------- synth voices ---------------- */
function connectSend(ctx, sourceGain, sendAmt) {
  if (sendAmt <= 0.01) return null;
  const send = ctx.createGain();
  send.gain.value = sendAmt;
  sourceGain.connect(send);
  send.connect(T.verb);
  return send;
}

function tone(o, session) {
  const th = theme;
  const ctx = T.ctx;
  const t0 = o.t0;
  const a = (o.a != null ? o.a : 0.004) * th.attack;
  const d = (o.d != null ? o.d : 0.15) * th.decay;
  const peak = (o.peak != null ? o.peak : 0.18) * T._scale;
  if (peak <= 0.0001) return;

  /* glass grows a quiet inharmonic partial on every pitched voice */
  if (th.shimmer && !o._plain) {
    tone(
      Object.assign({}, o, {
        f: o.f * 2.99,
        f2: o.f2 ? o.f2 * 2.99 : null,
        peak: (o.peak != null ? o.peak : 0.18) * 0.16,
        d: (o.d != null ? o.d : 0.15) * 0.8,
        _plain: true,
      }),
      session,
    );
  }

  const osc = ctx.createOscillator();
  osc.type = (th.wave && th.wave[o.type || "sine"]) || o.type || "sine";
  osc.frequency.setValueAtTime(clampFreq(ctx, T.pitch(o.f) * th.pitch), t0);
  if (o.f2) {
    osc.frequency.exponentialRampToValueAtTime(
      clampFreq(ctx, T.pitch(o.f2) * th.pitch),
      t0 + (o.glide || 0.06),
    );
  }

  const g = ctx.createGain();
  g.gain.setValueAtTime(0.0001, t0);
  g.gain.linearRampToValueAtTime(peak, t0 + a);
  g.gain.exponentialRampToValueAtTime(0.0001, t0 + a + d);
  osc.connect(g);
  g.connect(session.dest);

  const send = connectSend(ctx, g, (o.send || 0) * th.send);
  const stopAt = t0 + a + d + 0.15;
  session.track(osc, stopAt, () => {
    disconnectNode(osc);
    disconnectNode(g);
    disconnectNode(send);
  });
  osc.start(t0);
  osc.stop(stopAt);
}

function noise(o, session) {
  const th = theme;
  const ctx = T.ctx;
  const t0 = o.t0;
  const a = (o.a != null ? o.a : 0.002) * th.attack;
  const d = (o.d != null ? o.d : 0.05) * (th.decay * 0.7 + 0.3);
  const peak = (o.peak != null ? o.peak : 0.15) * T._scale * th.noiseLvl;
  if (peak <= 0.0001) return;

  const src = ctx.createBufferSource();
  src.buffer = T.noiseBuf();
  src.loop = true;

  const fl = ctx.createBiquadFilter();
  fl.type = o.type || "bandpass";
  fl.frequency.setValueAtTime(clampFreq(ctx, (o.f || 2000) * th.noiseF), t0);
  if (o.f2) {
    fl.frequency.exponentialRampToValueAtTime(
      clampFreq(ctx, o.f2 * th.noiseF),
      t0 + (o.glide || 0.1),
    );
  }
  fl.Q.value = (o.q != null ? o.q : 1) * th.q;

  const g = ctx.createGain();
  g.gain.setValueAtTime(0.0001, t0);
  g.gain.linearRampToValueAtTime(peak, t0 + a);
  g.gain.exponentialRampToValueAtTime(0.0001, t0 + a + d);
  src.connect(fl);
  fl.connect(g);
  g.connect(session.dest);

  const send = connectSend(ctx, g, (o.send || 0) * th.send);
  const stopAt = t0 + a + d + 0.1;
  session.track(src, stopAt, () => {
    disconnectNode(src);
    disconnectNode(fl);
    disconnectNode(g);
    disconnectNode(send);
  });
  src.start(t0);
  src.stop(stopAt);
}

/* ---------------- specs: cues as data ---------------- */
function mulberry32(seed) {
  let s = seed >>> 0;
  return function () {
    s |= 0;
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function L(kind, at, o) {
  return Object.assign({ kind, at }, o);
}

function runSpec(spec, t0, session) {
  for (const lay of spec) {
    const at = t0 + (lay.at || 0);
    if (lay.kind === "tone") {
      tone(
        {
          t0: at,
          type: lay.wave,
          f: lay.f,
          f2: lay.f2 || null,
          glide: lay.glide,
          a: lay.a,
          d: lay.d,
          peak: lay.peak,
          send: lay.send || 0,
        },
        session,
      );
    } else if (lay.kind === "noise") {
      noise(
        {
          t0: at,
          type: lay.filter,
          f: lay.f,
          f2: lay.f2 || null,
          glide: lay.glide,
          q: lay.q,
          a: lay.a,
          d: lay.d,
          peak: lay.peak,
          send: lay.send || 0,
        },
        session,
      );
    } else if (lay.kind === "cluster") {
      const rnd = mulberry32(lay.seed != null ? lay.seed : 1);
      for (let i = 0; i < lay.n; i++) {
        tone(
          {
            t0: at + i * lay.step,
            type: "sine",
            f: lay.fMin + rnd() * (lay.fMax - lay.fMin),
            a: 0.004,
            d: lay.d,
            peak: lay.peak,
            send: lay.send || 0,
          },
          session,
        );
      }
    }
  }
}

/* ---------------- the 12 Slide Puzzle cues ---------------- */
const CUES = {
  /* pointer */
  tick: [
    L("noise", 0, { filter: "bandpass", f: 5200, q: 2.5, a: 0.002, d: 0.018, peak: 0.1 }),
    L("tone", 0, { wave: "sine", f: 2400, a: 0.004, d: 0.02, peak: 0.05 }),
  ],
  pop: [
    L("tone", 0, { wave: "sine", f: 640, f2: 190, glide: 0.05, a: 0.004, d: 0.06, peak: 0.2 }),
    L("noise", 0, { filter: "bandpass", f: 3000, q: 1, a: 0.002, d: 0.012, peak: 0.06 }),
  ],

  /* press */
  tap: [
    L("noise", 0, { filter: "bandpass", f: 2200, q: 1.4, a: 0.002, d: 0.02, peak: 0.16 }),
    L("tone", 0, { wave: "sine", f: 1100, a: 0.004, d: 0.025, peak: 0.07 }),
  ],

  /* toggle */
  on: [
    L("tone", 0, { wave: "sine", f: 660, a: 0.004, d: 0.05, peak: 0.14 }),
    L("tone", 0.07, { wave: "sine", f: 990, a: 0.004, d: 0.09, peak: 0.16, send: 0.15 }),
  ],
  off: [
    L("tone", 0, { wave: "sine", f: 990, a: 0.004, d: 0.05, peak: 0.14 }),
    L("tone", 0.07, { wave: "sine", f: 620, a: 0.004, d: 0.09, peak: 0.15 }),
  ],
  switch: [
    L("noise", 0, { filter: "bandpass", f: 2600, q: 3, a: 0.002, d: 0.015, peak: 0.18 }),
    L("tone", 0.01, { wave: "sine", f: 520, a: 0.004, d: 0.05, peak: 0.12 }),
  ],

  /* feedback */
  denied: [
    L("tone", 0, { wave: "triangle", f: 160, f2: 120, glide: 0.05, a: 0.004, d: 0.08, peak: 0.26 }),
    L("noise", 0, { filter: "lowpass", f: 400, q: 1, a: 0.002, d: 0.04, peak: 0.14 }),
  ],

  /* notify */
  ping: [
    L("tone", 0, { wave: "sine", f: 1318.5, a: 0.004, d: 0.28, peak: 0.12, send: 0.35 }),
    L("tone", 0, { wave: "sine", f: 1324, a: 0.004, d: 0.24, peak: 0.05, send: 0.3 }),
  ],

  /* motion */
  swoosh: [
    L("noise", 0, { filter: "bandpass", f: 350, f2: 3400, glide: 0.22, q: 1.6, a: 0.03, d: 0.22, peak: 0.14, send: 0.25 }),
  ],

  /* state */
  ready: [
    L("tone", 0, { wave: "sine", f: 440, a: 0.004, d: 0.3, peak: 0.1, send: 0.25 }),
    L("tone", 0, { wave: "sine", f: 554.37, a: 0.004, d: 0.3, peak: 0.09, send: 0.25 }),
  ],
  complete: [
    L("tone", 0, { wave: "sine", f: 523.25, a: 0.004, d: 0.16, peak: 0.12, send: 0.3 }),
    L("tone", 0.08, { wave: "sine", f: 659.25, a: 0.004, d: 0.21, peak: 0.12, send: 0.3 }),
    L("tone", 0.16, { wave: "sine", f: 783.99, a: 0.004, d: 0.26, peak: 0.12, send: 0.3 }),
    L("tone", 0.24, { wave: "sine", f: 1046.5, a: 0.004, d: 0.31, peak: 0.12, send: 0.3 }),
    /* C7 E7 G7 C8 shimmer two octaves above the C major arpeggio */
    L("tone", 0.34, { wave: "sine", f: 2093, a: 0.004, d: 0.09, peak: 0.03, send: 0.5 }),
    L("tone", 0.37, { wave: "sine", f: 2637, a: 0.004, d: 0.09, peak: 0.03, send: 0.5 }),
    L("tone", 0.4, { wave: "sine", f: 3135.96, a: 0.004, d: 0.09, peak: 0.03, send: 0.5 }),
    L("tone", 0.43, { wave: "sine", f: 4186, a: 0.004, d: 0.09, peak: 0.03, send: 0.5 }),
  ],
  sparkle: [
    L("cluster", 0, { n: 6, step: 0.035, fMin: 1600, fMax: 4600, d: 0.1, peak: 0.045, send: 0.5, seed: 11 }),
  ],
};

/* ---------------- playback & bridge ---------------- */
function play(name, opts) {
  if (T.settings.muted || !Object.hasOwn(CUES, name)) return;
  opts = opts || {};
  const vol =
    opts.volume != null && Number.isFinite(opts.volume)
      ? Math.max(0, opts.volume)
      : 1;
  if (vol === 0) return;

  const nowMs =
    typeof performance !== "undefined" ? performance.now() : Date.now();
  const lastMs = T._cool[name];
  if (lastMs != null && nowMs - lastMs < 60) return;
  if (!T.ensure()) return;
  T._cool[name] = nowMs;

  const pitchOffset = Number.isFinite(opts.pitch) ? opts.pitch : 0;
  const ctx = T.ctx;
  const pan = clampPan(opts.pan);
  let place = null;
  if (pan && typeof ctx.createStereoPanner === "function") {
    place = ctx.createStereoPanner();
    place.pan.value = pan;
    place.connect(T.dry);
  }

  let remaining = 0;
  let maxStopAt = ctx.currentTime;
  const cleanups = [];
  let fallbackTimer = null;

  const finishIfDone = () => {
    if (remaining > 0) return;
    if (fallbackTimer !== null) {
      clearTimeout(fallbackTimer);
      fallbackTimer = null;
    }
    cleanups.length = 0;
    disconnectNode(place);
    place = null;
  };

  const session = {
    dest: place || T.dry,
    track(source, stopAt, disconnectVoice) {
      remaining += 1;
      if (stopAt > maxStopAt) maxStopAt = stopAt;
      let done = false;
      const cleanup = () => {
        if (done) return;
        done = true;
        source.onended = null;
        disconnectVoice();
        remaining -= 1;
        finishIfDone();
      };
      cleanups.push(cleanup);
      source.onended = cleanup;
    },
  };

  const t0 = ctx.currentTime + 0.015;
  const prevTranspose = T.settings.transpose;
  /* humanization: +/-30 cents and +/-8% level per performance - whole cue shifts together */
  const drift = Math.random() * 0.6 - 0.3;
  T.settings.transpose = prevTranspose + pitchOffset + drift;
  T._scale = vol * (0.92 + Math.random() * 0.16);
  try {
    runSpec(CUES[name], t0, session);
  } catch {
    for (const cleanup of cleanups.slice()) {
      cleanup();
    }
    remaining = 0;
    finishIfDone();
    return;
  } finally {
    T._scale = 1;
    T.settings.transpose = prevTranspose;
  }

  if (remaining === 0) {
    finishIfDone();
    return;
  }

  const fallbackDelayMs = Math.max(
    500,
    Math.ceil((maxStopAt - ctx.currentTime + 1.0) * 1000),
  );
  fallbackTimer = setTimeout(() => {
    fallbackTimer = null;
    for (const cleanup of cleanups.slice()) {
      cleanup();
    }
    remaining = 0;
    finishIfDone();
  }, fallbackDelayMs);
}

function setMuted(muted) {
  T.settings.muted = Boolean(muted);
  T.applyGain();
}

function setTheme(name) {
  if (typeof name === "string" && Object.hasOwn(THEMES, name)) {
    T.settings.theme = name;
    theme = THEMES[name];
  }
}

if (typeof document !== "undefined") {
  for (const eventName of ["pointerdown", "keydown"]) {
    document.addEventListener(eventName, () => T.ensure(), {
      once: true,
      capture: true,
    });
  }
}

globalThis._slidePuzzleFoley = {
  play(cue, pitch, volume, pan) {
    play(cue, { pitch, volume, pan });
  },
  setMuted(muted) {
    setMuted(muted);
  },
  setTheme(themeName) {
    setTheme(themeName);
  },
};
