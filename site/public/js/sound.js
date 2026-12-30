// Every sound on this page is worked out here, in the browser. The app does the opposite: it makes nothing
// and plays only what it finds on your Mac.

export const RATE = 44100;
export const FAMILIES = [
  { name: 'Tones', one: 'tone', from: 0, count: 10 },
  { name: 'Ticks', one: 'tick', from: 10, count: 10 },
  { name: 'Snaps', one: 'snap', from: 20, count: 10 },
  { name: 'Thuds', one: 'thud', from: 30, count: 5 },
  { name: 'Bass', one: 'bass note', from: 35, count: 5 },
];
export const familyOf = key => key < 30 ? Math.floor(key / 10) : key < 35 ? 3 : 4;

// A minor pentatonic, as in the app: any order of these notes sounds intended.
const hz = midi => 440 * 2 ** ((midi - 69) / 12);
const NOTES = [57, 60, 62, 64, 67, 69, 72, 74, 76, 79].map(hz);
const LOWS = [33, 36, 38, 40, 43].map(hz);

export function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6D2B79F5) >>> 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// A sound is a few blows. Each blow is a burst of noise and/or a set of ringing modes.
//   t: when, a: how hard, n: noise [centre Hz, width 0..1, decay s], m: modes [[Hz, level, decay s]...]
const many = (count, gap, f) => Array.from({ length: count }, (_, i) => f(i, gap(i)));

const TONES = [
  ['Bicycle bell', 1.0, f => [{ t: 0, a: 1, m: [[f, 1, .42], [f * 2.76, .5, .26], [f * 5.4, .28, .12]] }]],
  ['Wine glass', 1.1, f => [{ t: 0, a: 1, m: [[f, 1, .5], [f * 2.32, .22, .3]], soft: .018 }]],
  ['Flowerpot', .32, f => [{ t: 0, a: 1, m: [[f, 1, .07], [f * 2.71, .45, .03]], n: [f * 4, .5, .006] }]],
  ['Music box', .8, f => [{ t: 0, a: 1, m: [[f, 1, .28], [f * 2, .2, .2], [f * 6.27, .25, .05]] }]],
  ['Kitchen timer', .9, f => many(9, i => i * .062, (i, t) => ({ t, a: .95 - i * .07, m: [[f, 1, .06], [f * 2.4, .4, .03]] }))],
  ['Doorbell', 1.0, f => [{ t: 0, a: 1, m: [[f, 1, .2], [f * 3, .22, .1]] }, { t: .3, a: .8, m: [[f, 1, .3], [f * 3, .16, .1]] }]],
  ['Milk bottle', .7, f => [{ t: 0, a: 1, m: [[f, 1, .22]], n: [f, .06, .16], soft: .05 }]],
  ['Ruler on a desk', .75, f => many(12, i => i * .034 + i * i * .0012, (i, t) => ({ t, a: .9 ** i, m: [[f, 1, .03], [f * 2.02, .5, .02]] }))],
  ['Kettle lid', .6, f => [{ t: 0, a: 1, m: [[f, 1, .15], [f * 1.51, .5, .12], [f * 2.74, .4, .08], [f * 4.1, .3, .05]] }, { t: .11, a: .4, m: [[f, 1, .1], [f * 2.74, .4, .06]] }]],
  ['Teaspoon', .9, f => [{ t: 0, a: 1, m: [[f, 1, .34], [f * 4.02, .34, .12], [f * 9.1, .18, .04]] }]],
  ['Old telephone', 1.0, f => many(14, i => i * .045, (i, t) => ({ t, a: i < 10 ? .8 : .8 - (i - 9) * .15, m: [[f, 1, .05], [f * 1.335, .55, .05]] }))],
  ['Piano, badly kept', 1.1, f => [{ t: 0, a: 1, m: [[f, 1, .36], [f * 1.006, .7, .3], [f * 2.01, .4, .2], [f * 3.03, .2, .1]], n: [f * 6, .6, .008] }]],
];

const TICKS = [
  ['Light switch', r => [{ t: 0, a: 1, n: [5200, .5, .006], m: [[3100 + r() * 900, .4, .008]] }, { t: .045, a: .45, n: [3800, .5, .006] }]],
  ['Pen', r => [{ t: 0, a: .7, n: [6500, .4, .004] }, { t: .03 + r() * .02, a: 1, n: [4800, .5, .006] }]],
  ['Key in a lock', r => many(4, i => i * .038 + r() * .012, (i, t) => ({ t, a: .5 + r() * .5, n: [4200 + r() * 3000, .4, .007], m: [[5200 + r() * 2400, .25, .012]] }))],
  ['Match', () => [{ t: 0, a: 1, n: [6800, .9, .055], soft: .012 }]],
  ['Zip', () => many(16, i => i * .013 - i * i * .00025, (i, t) => ({ t, a: .35 + i * .04, n: [2600 + i * 330, .35, .005] }))],
  ['Coin', r => [{ t: 0, a: 1, m: [[4700 + r() * 1200, 1, .07], [7900 + r() * 1500, .6, .05]], n: [8000, .5, .004] }]],
  ['Scissors', () => [{ t: 0, a: .8, n: [7200, .5, .035], soft: .01 }, { t: .055, a: 1, n: [6000, .4, .008], m: [[6400, .3, .02]] }]],
  ['Egg timer', r => [{ t: 0, a: 1, n: [3400, .3, .004], m: [[2900 + r() * 800, .8, .012]] }]],
  ['Bubble wrap', r => [{ t: 0, a: 1, n: [3000 + r() * 2200, .25, .009] }]],
  ['Spray can', r => many(3, i => i * .05 + r() * .01, (i, t) => ({ t, a: .9 - i * .25, m: [[4100 + r() * 1400, .7, .016]], n: [6000, .5, .008] }))],
  ['Matchbox, half full', r => many(6, i => i * .017 + r() * .008, (i, t) => ({ t, a: .4 + r() * .6, n: [5400 + r() * 2600, .5, .008] }))],
  ['Glasses case', r => [{ t: 0, a: 1, n: [4200, .6, .012], m: [[2400 + r() * 500, .3, .012]] }]],
];

const SNAPS = [
  ['Toaster', () => [{ t: 0, a: 1, n: [1900, .6, .03], m: [[820, .7, .05], [1970, .5, .07], [3150, .3, .05]] }]],
  ['Cutlery drawer', r => many(6, i => i * .022 + r() * .01, (i, t) => ({ t, a: .5 + r() * .5, m: [[1900 + r() * 2600, .5, .05], [3100 + r() * 1800, .4, .04]], n: [2600, .7, .014] }))],
  ['Book, shut', () => [{ t: 0, a: 1, n: [1250, .9, .04], m: [[240, .5, .03]] }]],
  ['Mousetrap', () => [{ t: 0, a: 1, n: [2600, .8, .016], m: [[1150, .8, .03]] }, { t: .034, a: .35, n: [1800, .6, .012] }]],
  ['Ring binder', () => [{ t: 0, a: 1, n: [2300, .5, .018], m: [[1480, .8, .05], [2690, .6, .06]] }]],
  ['Wet towel', () => many(3, i => i * .012, (i, t) => ({ t, a: [.6, .75, 1][i], n: [1650, .9, i === 2 ? .06 : .006] }))],
  ['Bin lid', () => [{ t: 0, a: 1, n: [1500, .8, .03], m: [[610, .6, .11], [987, .5, .09], [1733, .4, .07]] }]],
  ['Door latch', r => [{ t: 0, a: .55, n: [2400, .5, .012] }, { t: .06 + r() * .02, a: 1, n: [1300, .7, .025], m: [[540, .7, .035]] }]],
  ['Umbrella', () => [{ t: 0, a: .4, n: [2100, .9, .05], soft: .04 }, { t: .075, a: 1, n: [1700, .9, .035] }]],
  ['Packing tape', r => many(14, i => i * .009 + r() * .003, (i, t) => ({ t, a: .45 + r() * .55, n: [1900 + r() * 1400, .7, .008] }))],
  ['Stapler', () => [{ t: 0, a: 1, n: [2100, .6, .014], m: [[930, .6, .02]] }, { t: .07, a: .5, n: [2900, .5, .012] }]],
  ['Deck chair', r => [{ t: 0, a: 1, n: [1450, .7, .022], m: [[690 + r() * 160, .8, .035]] }, { t: .1, a: .6, n: [1100, .7, .02], m: [[520, .7, .03]] }]],
];

const THUDS = [
  ['Fridge door', () => ({ from: 118, to: 52, fall: .035, ring: .17, n: [420, .8, .02, .35] })],
  ['Boot', () => ({ from: 170, to: 60, fall: .022, ring: .11, n: [900, .8, .012, .4] })],
  ['Suitcase', () => ({ from: 140, to: 70, fall: .03, ring: .12, n: [650, .9, .035, .5], again: [[.05, .25], [.24, .3]] })],
  ['Car door', () => ({ from: 105, to: 46, fall: .05, ring: .22, n: [520, .9, .03, .5], again: [[.075, .55]] })],
  ['Cardboard box', () => ({ from: 190, to: 88, fall: .02, ring: .08, n: [760, .9, .028, .6], again: [[.09, .6], [.16, .35], [.21, .2]] })],
  ['Fourth stair', () => ({ from: 150, to: 58, fall: .028, ring: .14, n: [340, .6, .03, .4], again: [[.12, .8]] })],
  ['Sofa, moved', () => ({ from: 96, to: 48, fall: .06, ring: .2, n: [260, .9, .06, .4], again: [[.06, .7], [.12, .9], [.19, .5], [.26, .3]] })],
  ['Dropped phone book', () => ({ from: 205, to: 55, fall: .03, ring: .15, n: [1100, .9, .018, .45] })],
];

const BASSES = [
  ['Boiler', f => ({ m: [[f, 1, .3], [f * 2, .5, .2], [f * 3, .25, .1]], drive: 1.6 })],
  ['Long pipe', f => ({ m: [[f, 1, .4], [f * 2.02, .35, .3], [f * 5.1, .18, .06]], drive: 1.1 })],
  ['Oil drum', f => ({ m: [[f, 1, .22], [f * 1.5, .4, .14], [f * 2.65, .35, .1]], drive: 1.8 })],
  ['Radiator', f => ({ m: [[f, 1, .18], [f * 2, .7, .12], [f * 4, .4, .06]], drive: 2.2 })],
  ['Lift, going down', f => ({ m: [[f, 1, .34], [f * 1.004, .7, .3], [f * 2, .4, .24]], drive: 1.5, soft: .02 })],
  ['Garage door spring', f => ({ m: [[f, 1, .28], [f * 2, .6, .2], [f * 3, .5, .14], [f * 5, .3, .07]], drive: 1.4 })],
  ['Water tank', f => ({ m: [[f, 1, .26], [f * 2.4, .25, .1]], drive: 1.2 })],
  ['Washing machine', f => ({ m: [[f, 1, .42], [f * 2, .5, .34], [f * 3, .3, .2]], drive: 1.7, pulse: [9, .75] })],
  ['Extractor fan', f => ({ m: [[f, 1, .4], [f * 2, .6, .3], [f * 4, .3, .2]], drive: 1.5, pulse: [15, .55] })],
  ['Loose cable', f => ({ m: [[f, 1, .2], [f * 2, .6, .1], [f * 3, .5, .06]], drive: 1.8, again: [.14, .6] })],
];

const CATALOGUE = [TONES, TICKS, SNAPS, THUDS, BASSES];

function modes(out, at, list, amp, soft) {
  for (const [f, level, decay] of list) {
    if (f > RATE * .45) continue;
    const k = Math.exp(-1 / (decay * RATE)), w = 2 * Math.PI * f / RATE, c = 2 * k * Math.cos(w), kk = k * k;
    let a = 0, b = -Math.sin(w) * level * amp / k;     // starts as a sine, so there is no click
    const end = Math.min(out.length, at + Math.ceil(decay * 7 * RATE)), ramp = soft * RATE;
    for (let i = at; i < end; i++) {
      const y = c * a - kk * b; b = a; a = y;
      out[i] += ramp ? y * Math.min(1, (i - at) / ramp) : y;
    }
  }
}

function burst(out, at, [fc, width, decay], amp, soft, r) {
  // A two-pole band-pass; the width runs from a whistle to a hiss.
  const g = Math.tan(Math.PI * Math.min(fc, RATE * .42) / RATE), k = .12 + 1.5 * width, a1 = 1 / (1 + g * (g + k));
  let s1 = 0, s2 = 0;
  const end = Math.min(out.length, at + Math.ceil((decay * 7 + soft) * RATE)), ramp = soft * RATE, d = Math.exp(-1 / (decay * RATE));
  let env = amp;
  for (let i = at; i < end; i++) {
    const x = (r() * 2 - 1) * env, v1 = a1 * (s1 + g * (x - s2)), v2 = s2 + g * v1;
    s1 = 2 * v1 - s1; s2 = 2 * v2 - s2;
    if (ramp && i - at < ramp) out[i] += v1 * k * (i - at) / ramp; else { out[i] += v1 * k; env *= d; }
  }
}

const LEVEL = [.17, .10, .20, .34, .27], PEAK = .82;

/** Trims the silence, sets the loudest 60 ms to the level of its row and keeps the peaks in bounds. */
export function finish(x, family) {
  let peak = 0; for (const v of x) peak = Math.max(peak, Math.abs(v));
  if (!peak) return x.slice(0, 64);
  let a = 0, b = x.length - 1;
  while (Math.abs(x[a]) < peak * .01) a++;
  while (Math.abs(x[b]) < peak * .006) b--;
  a = Math.max(0, a - 8); const y = x.slice(a, b + 1), n = y.length, win = Math.min(n, Math.floor(.06 * RATE));
  let sum = 0, best = 0;
  for (let i = 0; i < n; i++) { sum += y[i] * y[i]; if (i >= win) sum -= y[i - win] * y[i - win]; if (i >= win - 1) best = Math.max(best, sum); }
  const gain = Math.min(LEVEL[family] / Math.max(Math.sqrt(best / win), 1e-6), PEAK / peak), fade = Math.min(n >> 2, Math.floor(.05 * RATE));
  for (let i = 0; i < n; i++) y[i] *= gain * (i > n - fade ? (n - i) / fade : 1);
  return y;
}

/** One sound for one key. `used` holds the names already on the bench, so that no row repeats itself, and `heard` the ones to leave out if there are others. */
export function make(key, r, used = new Set(), heard = new Set()) {
  const fam = familyOf(key), list = CATALOGUE[fam], free = list.filter(s => !used.has(s[0])), fresh = free.filter(s => !heard.has(s[0])), pool = fresh.length ? fresh : free.length ? free : list;
  const pick = pool[Math.floor(r() * pool.length)], name = pick[0];
  used.add(name);
  const f = fam === 0 ? NOTES[key] : fam === 4 ? LOWS[key - 35] : 0;
  let x;
  if (fam === 3) {
    const s = pick[1](), bend = .92 + r() * .16; x = new Float32Array(RATE * .7);
    const hit = (at, amp) => {
      let ph = 0;
      for (let i = at; i < x.length; i++) {
        const t = (i - at) / RATE, w = (s.to + (s.from - s.to) * Math.exp(-t / s.fall)) * bend;
        ph += 2 * Math.PI * w / RATE; x[i] += Math.sin(ph) * amp * Math.exp(-t / s.ring) * Math.min(1, t * 900);
      }
      burst(x, at, s.n, amp * s.n[3] * 2.2, 0, r);
    };
    hit(0, 1); for (const [t, a] of s.again || []) hit(Math.floor(t * RATE), a);
  } else if (fam === 4) {
    const s = pick[1](f); x = new Float32Array(RATE * 1.0);
    modes(x, 0, s.m, 1, s.soft || .002); burst(x, 0, [f * 9, .6, .006], .3, 0, r);
    if (s.again) modes(x, Math.floor(s.again[0] * RATE), s.m, s.again[1], .002);
    for (let i = 0; i < x.length; i++) x[i] = Math.tanh(x[i] * s.drive) * (s.pulse ? 1 - s.pulse[1] * (.5 - .5 * Math.cos(2 * Math.PI * s.pulse[0] * i / RATE)) : 1);
  } else {
    const blows = fam === 0 ? pick[2](f) : pick[1](r); x = new Float32Array(Math.ceil(RATE * (fam === 0 ? pick[1] : .5)));
    for (const h of blows) {
      const at = Math.max(0, Math.floor(h.t * RATE)), soft = h.soft || 0;
      if (h.m) modes(x, at, h.m, h.a * (fam ? .8 : 1), soft);
      if (h.n) burst(x, at, h.n, h.a * (fam ? 1.4 : .5), soft, r);
    }
  }
  const data = finish(x, fam);
  return { name, key, family: fam, data, seconds: data.length / RATE, cam: cut(data) };
}

export const STEPS = 256;
/** The outline of a disc: loudness around one turn, starting at the attack. The same sums as in the app. */
export function cut(x) {
  const env = new Float32Array(STEPS), radius = new Float32Array(STEPS);
  for (let i = 0; i < STEPS; i++) {
    const a = Math.floor(i * x.length / STEPS), b = Math.max(a + 1, Math.floor((i + 1) * x.length / STEPS));
    let s = 0; for (let j = a; j < b; j++) s += x[j] * x[j];
    env[i] = Math.sqrt(s / (b - a));
  }
  let top = 1e-6;
  for (let i = 0; i < STEPS; i++) {
    let s = 0, w = 0;
    for (let k = -5; k <= 5; k++) { const j = i + k; if (j < 0 || j >= STEPS) continue; const g = Math.exp(-k * k / 9); s += env[j] * g; w += g; }
    radius[i] = s / w; top = Math.max(top, radius[i]);
  }
  for (let i = 0; i < STEPS; i++) radius[i] = (radius[i] / top) ** .55;
  let l1 = 0, l2 = 0, low = 0, mid = 0, high = 0;
  for (const v of x) { l1 += .035 * (v - l1); l2 += .35 * (v - l2); low += l1 * l1; mid += (l2 - l1) ** 2; high += (v - l2) ** 2; }
  const m = Math.max(low, mid, high, 1e-9);
  return { radius, grooves: [low / m, mid / m, high / m].map(Math.sqrt) };
}

// ---------- playing ----------

export class Player {
  constructor() { this.ctx = null; this.buffers = new Map(); this.live = new Map(); }
  get ready() { return !!this.ctx && this.ctx.state === 'running'; }
  /** Browsers only allow sound after somebody has pressed something, so this is called from every press. */
  wake() {
    if (!this.ctx) {
      const C = window.AudioContext || window.webkitAudioContext;
      if (!C) return null;
      const c = this.ctx = new C({ latencyHint: 'interactive' });
      this.out = c.createGain(); this.out.gain.value = .9;
      const squash = c.createDynamicsCompressor();
      squash.threshold.value = -9; squash.ratio.value = 5; squash.attack.value = .003; squash.release.value = .12; squash.knee.value = 8;
      this.out.connect(squash).connect(c.destination);
      // One small room for everything.
      const n = Math.floor(c.sampleRate * .9), room = c.createBuffer(2, n, c.sampleRate), r = rng(7);
      for (let ch = 0; ch < 2; ch++) {
        const d = room.getChannelData(ch); let s = 0;
        for (let i = 0; i < n; i++) { const t = i / c.sampleRate; s += .42 * ((r() * 2 - 1) - s); d[i] = t < .012 ? 0 : s * Math.exp(-t * 7); }
      }
      this.room = c.createConvolver(); this.room.buffer = room; this.room.connect(this.out);
    }
    if (this.ctx.state !== 'running') this.ctx.resume();
    return this.ctx;
  }
  get now() { return this.ctx ? this.ctx.currentTime : 0; }
  /** How long after its scheduled time a sound is really heard. */
  get delay() { return this.ctx ? (this.ctx.outputLatency || this.ctx.baseLatency || 0) : 0; }
  buffer(sound) {
    let b = this.buffers.get(sound);
    if (!b) { b = this.ctx.createBuffer(1, sound.data.length, RATE); b.copyToChannel(sound.data, 0); this.buffers.set(sound, b); }
    return b;
  }
  forget(sound) { this.buffers.delete(sound); }
  play(sound, velocity = 1, when = 0) {
    if (!this.ctx) return;
    const c = this.ctx, t = Math.max(when, c.currentTime), src = c.createBufferSource(), g = c.createGain(), p = c.createStereoPanner(), wet = c.createGain();
    src.buffer = this.buffer(sound);
    const column = ((sound.key % 10) / 9) * 2 - 1, fam = sound.family;
    p.pan.value = [column * .55, -column * .5, column * .25, 0, 0][fam]; wet.gain.value = [.26, .07, .14, .02, .02][fam] * 1.6;
    g.gain.value = velocity * velocity * .35 + velocity * .65;
    src.connect(g).connect(p); p.connect(this.out); p.connect(wet).connect(this.room);
    // The same disc cannot turn twice at once: a new blow takes over from the last.
    const old = this.live.get(sound.key);
    if (old) { old.g.gain.setTargetAtTime(0, t, .008); old.src.stop(t + .06); }
    const me = { src, g }; this.live.set(sound.key, me);
    src.onended = () => { src.disconnect(); g.disconnect(); p.disconnect(); wet.disconnect(); if (this.live.get(sound.key) === me) this.live.delete(sound.key); };
    src.start(t);
  }
  silence() {
    if (!this.ctx) return;
    for (const { src, g } of this.live.values()) { g.gain.cancelScheduledValues(0); g.gain.setTargetAtTime(0, this.ctx.currentTime, .012); src.stop(this.ctx.currentTime + .08); }
    this.live.clear();
  }
}
