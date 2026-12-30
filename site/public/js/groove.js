import { rng } from './sound.js';

// Two bars of sixteen steps, one lane per row, one peg per hole: { k: key within the row, v: 0..1 }.
export const LEN = 32;
const FROM = [0, 10, 20, 30, 35], COUNT = [10, 10, 10, 5, 5];

// The app's own six styles. The digits are the chance of a hit on each sixteenth, 0 to 9.
const STYLES = [
  ['Hand crank', 84, 94, .45, .7, '9000003090500020', '0000900100009003', '9292929392929395', '9002003050300200', .36],
  ['Drop forge', 120, 127, 0, .12, '9000900090009001', '0000900000009002', '2090209120902093', '0090009100900293', .42],
  ['Loose belt', 96, 108, .25, .5, '9002001090200000', '0000910000109010', '9391939193919396', '9000301090030020', .40],
  ['Slow press', 70, 78, .1, .35, '9000000200900010', '0000000090000002', '9494959494959499', '9000003000900000', .30],
  ['Cross-threaded', 132, 144, 0, .15, '9000001000900000', '0000902001209000', '9191939191919391', '9000000300900300', .34],
  ['Conveyor', 106, 114, .05, .2, '9001009000901000', '0009000900090090', '9393939393939393', '9009009000900900', .46],
];
export const STYLE_NAMES = STYLES.map(s => s[0]);

const blank = () => Array.from({ length: 5 }, () => Array(LEN).fill(null));

export function generate(seed, style) {
  const r = rng(seed), int = n => Math.floor(r() * n);
  const [name, t0, t1, s0, s1, thud, snap, tick, bass, tones] = STYLES.find(s => s[0] === style) || STYLES[int(STYLES.length)];
  const g = { name, tempo: Math.round(t0 + r() * (t1 - t0)), swing: s0 + r() * (s1 - s0), lanes: blank(), mutes: 0 };
  const odds = (t, i) => +t[i % 16] / 9, hit = p => r() < p;
  const pair = f => { const a = int(COUNT[f]); return [a, (a + 1 + int(COUNT[f] - 1)) % COUNT[f]]; };
  const kick = int(2), [sn, sn2] = pair(2), [ti, ti2] = pair(1), L = g.lanes;
  for (let n = 0; n < LEN; n++) {
    const i = n % 16, so = odds(snap, i);
    if (hit(odds(thud, i))) L[3][n] = { k: kick, v: .8 + .2 * (i % 4 === 0 ? 1 : .8) };
    if (hit(so)) L[2][n] = { k: so > .9 ? sn : sn2, v: so > .9 ? .95 : .4 };
    if (hit(odds(tick, i))) L[1][n] = { k: i === 14 ? ti2 : ti, v: i % 4 === 2 ? .95 : .45 + .25 * r() };
  }
  // Bass: the root on the one, answers elsewhere, the second bar repeated with a change.
  const walk = [0, 0, 3, 4, 2, 1];
  for (let i = 0; i < 16; i++) if (hit(odds(bass, i))) {
    const k = i === 0 ? 0 : walk[int(6)];
    for (let bar = 0; bar < 2; bar++) L[4][bar * 16 + i] = { k: bar && i > 7 ? walk[int(6)] : k, v: i === 0 ? 1 : .8 };
  }
  // Tones: a short phrase that steps through neighbours, said twice, the ending changed.
  let at = 3 + int(4), phrase = [];
  const clamp = x => Math.min(9, Math.max(0, x));
  for (let i = 0; i < 16; i++) if (hit(i % 4 === 2 || i % 8 === 3 ? tones * 1.6 : tones * .75)) {
    phrase.push([i, at, .55 + .4 * r()]); at = clamp(at + [-2, -1, -1, 1, 1, 2, 3][int(7)]);
  }
  if (!phrase.length) phrase = [[2, 4, .8], [6, 6, .7], [11, 5, .6]];
  for (let bar = 0; bar < 2; bar++) phrase.forEach(([i, k, v], j) => {
    const last = bar === 1 && j >= phrase.length - 2;
    L[0][bar * 16 + i] = { k: last ? clamp(k + (hit(.5) ? 1 : -2)) : k, v };
  });
  return g;
}

export const keyOf = (lane, peg) => FROM[lane] + peg.k;
/** Seconds from one step to the next, swing included. */
export const gap = (g, step) => { const s = 15 / g.tempo; return s + (step % 2 ? -1 : 1) * s * g.swing / 3; };

// A groove as a link: which holes are filled, then one letter for each peg. No audio, like the app's work orders.
const ABC = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
export function encode(g) {
  let out = '1' + ABC[g.tempo >> 6] + ABC[g.tempo & 63] + ABC[Math.round(g.swing * 63)] + ABC[g.mutes] + ABC[Math.max(0, STYLE_NAMES.indexOf(g.name))];
  for (const lane of g.lanes) {
    for (let i = 0; i < 36; i += 6) { let b = 0; for (let j = 0; j < 6; j++) if (lane[i + j]) b |= 1 << j; out += ABC[b]; }
    for (const p of lane) if (p) out += ABC[p.k * 6 + Math.round(Math.min(1, Math.max(0, p.v)) * 5)];
  }
  return out;
}
export function decode(s) {
  if (!/^1[\w-]{35,195}$/.test(s)) return null;
  const v = [...s].map(c => ABC.indexOf(c)), g = { tempo: v[1] * 64 + v[2], swing: v[3] / 63, mutes: v[4], name: STYLE_NAMES[v[5]], lanes: blank() };
  let at = 6;
  for (let l = 0; l < 5; l++) {
    const holes = [];
    for (let i = 0; i < 36; i += 6) { const b = v[at++]; if (b === undefined) return null; for (let j = 0; j < 6; j++) if (b >> j & 1) holes.push(i + j); }
    for (const h of holes) {
      const c = v[at++], k = Math.floor(c / 6);
      if (c === undefined || h >= LEN || k >= COUNT[l]) return null;
      g.lanes[l][h] = { k, v: (c % 6) / 5 };
    }
  }
  return at === v.length && g.name && g.tempo >= 60 && g.tempo <= 180 && g.mutes < 32 ? g : null;
}
