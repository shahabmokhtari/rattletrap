import { FAMILIES, familyOf, rng, finish, cut, Player, RATE } from './sound.js';
import { bake } from './bake.js';
import { generate, keyOf, gap, encode, LEN } from './groove.js';
import { Renderer, COLORS } from './stage.js';

export const CODES = ['Digit1', 'Digit2', 'Digit3', 'Digit4', 'Digit5', 'Digit6', 'Digit7', 'Digit8', 'Digit9', 'Digit0',
  'KeyQ', 'KeyW', 'KeyE', 'KeyR', 'KeyT', 'KeyY', 'KeyU', 'KeyI', 'KeyO', 'KeyP', 'KeyA', 'KeyS', 'KeyD', 'KeyF', 'KeyG', 'KeyH', 'KeyJ', 'KeyK', 'KeyL', 'Semicolon',
  'KeyZ', 'KeyX', 'KeyC', 'KeyV', 'KeyB', 'KeyN', 'KeyM', 'Comma', 'Period', 'Slash'];
export const LETTERS = [...'1234567890QWERTYUIOPASDFGHJKL;ZXCVBNM,./'];
const DROP = .42, STAGGER = [0, .5, .75, 1.25], LONGEST = [1.4, .35, .5, .7, 1.2];
const $ = s => document.querySelector(s), now = () => performance.now() / 1000, TAU = Math.PI * 2;
const calm = matchMedia('(prefers-reduced-motion: reduce)');
export const touch = matchMedia('(hover: none) and (pointer: coarse)');

export class Bench {
  constructor({ seed, groove }) {
    this.root = $('#bench'); this.canvas = $('#bench canvas'); this.player = new Player();
    this.gl = Renderer.on(this.canvas); this.root.classList.toggle('no-gl', !this.gl);
    this.random = rng(seed); this.sounds = Array(40).fill(null); this.lastHit = [4, 0, 0, 0, 0];
    this.parts = Array.from({ length: 40 }, (_, k) => ({ slice: k, has: false, struck: -100, strength: 0, carried: 0, lands: -100, old: null, leaves: -100, loose: null }));
    this.pegStruck = Array.from({ length: 5 }, () => Array(LEN).fill(-100)); this.pegSince = Array.from({ length: 5 }, () => Array(LEN).fill(-100));
    this.stepAt = Array(LEN).fill(-100); this.playhead = -1; this.order = 0; this.busy = 0; this.playing = false; this.held = null; this.hover = null; this.marks = [];
    this.groove = groove || generate(Math.floor(this.random() * 1e9));
    this.build(); this.layout();
    new ResizeObserver(() => this.layout()).observe(this.root);
    if (this.gl) this.gl.onRestore = () => this.wake();
    document.addEventListener('visibilitychange', () => { if (document.hidden) this.stop(); });
    this.maker = new Worker('/js/maker.js', { type: 'module' }); this.maker.onmessage = ({ data: d }) => { if (d.id === this.order) this.set(d.key, d.sound, this.due[d.key], d.field); };
    this.greet(); this.showGroove(); this.fill(true);
  }

  // ---------- the controls that lie over the drawing ----------
  build() {
    const wells = $('#wells'), rail = $('#rail');
    this.wells = LETTERS.map((letter, k) => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'well'; b.tabIndex = k ? -1 : 0; b.dataset.key = k;
      const s = document.createElement('span'); s.textContent = letter; b.append(s); wells.append(b); return b;
    });
    navigator.keyboard?.getLayoutMap?.().then(map => CODES.forEach((c, k) => { const l = map.get(c); if (l) this.wells[k].firstChild.textContent = l.toUpperCase(); })).catch(() => {});
    this.lanes = FAMILIES.map((f, l) => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'lane'; b.textContent = f.name; b.title = `Mute the ${f.name.toLowerCase()}`;
      b.setAttribute('aria-label', `Mute ${f.name.toLowerCase()}`); b.onclick = () => { this.groove.mutes ^= 1 << l; this.showGroove(); }; rail.append(b); return b;
    });
    this.holes = FAMILIES.map((f, l) => Array.from({ length: LEN }, (_, s) => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'hole'; b.tabIndex = l || s ? -1 : 0; b.dataset.at = `${l},${s}`; rail.append(b); return b;
    }));
    wells.addEventListener('pointerdown', e => { const b = e.target.closest('.well'); if (!b || e.button) return; e.preventDefault(); this.press(+b.dataset.key); });
    wells.addEventListener('click', e => { const b = e.target.closest('.well'); if (b && !e.detail) this.press(+b.dataset.key); });
    this.roving(wells, '.well', (b, dx, dy) => { const k = +b.dataset.key, n = this.narrow ? k + dx + dy * 5 : k + dx + dy * 10; return this.wells[n]; });
    this.roving(rail, '.hole', (b, dx, dy) => { const [l, s] = b.dataset.at.split(',').map(Number); return this.holes[l + dy]?.[(s + dx + LEN) % LEN]; });
    let paint = null;
    const over = e => document.elementFromPoint(e.clientX, e.clientY)?.closest?.('.hole');
    rail.addEventListener('pointerdown', e => {
      const b = e.target.closest('.hole'); if (!b || e.button) return; e.preventDefault(); b.releasePointerCapture?.(e.pointerId);
      const [l, s] = b.dataset.at.split(',').map(Number); paint = { on: !this.groove.lanes[l][s] }; this.peg(l, s, paint.on, true);
    });
    addEventListener('pointermove', e => { if (!paint) return; const b = over(e); if (b) { const [l, s] = b.dataset.at.split(',').map(Number); if (!!this.groove.lanes[l][s] !== paint.on) this.peg(l, s, paint.on); } });
    for (const t of ['pointerup', 'pointercancel']) addEventListener(t, () => { paint = null; });
    rail.addEventListener('click', e => { const b = e.target.closest('.hole'); if (b && !e.detail) { const [l, s] = b.dataset.at.split(',').map(Number); this.peg(l, s, !this.groove.lanes[l][s], true); } });
    this.root.addEventListener('pointerover', e => { if (e.pointerType === 'touch') return; const b = e.target.closest?.('.well,.hole'); this.setHover(b ? b.dataset.key ?? b.dataset.at : null, b); });
    this.root.addEventListener('pointerleave', () => this.setHover(null));
  }
  roving(box, what, next) {
    box.addEventListener('keydown', e => {
      const d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key], b = e.target.closest(what); if (!d || !b) return;
      const n = next(b, ...d); e.preventDefault(); if (n) { b.tabIndex = -1; n.tabIndex = 0; n.focus(); }
    });
  }
  setHover(at, el) {
    if (at === this.hover) return; this.hover = at; this.wake(.1);
    if (this.held || this.playing) return;
    if (el?.dataset.at) { const [l, s] = at.split(',').map(Number), p = this.groove.lanes[l][s], snd = this.sounds[keyOf(l, p || { k: this.lastHit[l] })]; if (snd) this.say(snd.name, p ? 'This peg plays it. Click to take the peg out.' : 'Click to play it here.'); }
    else if (el) { const s = this.sounds[+at]; if (s) this.say(s.name, `The ${FAMILIES[s.family].one} on ${this.letter(+at)}`); }
  }
  letter(k) { return this.wells[k].firstChild.textContent; }
  say(title, line) { $('#plate-title').textContent = title; $('#plate-line').textContent = line; }

  layout() {
    const w = this.root.clientWidth; if (!w) return;
    const narrow = this.narrow = w < 640; this.root.classList.toggle('narrow', narrow);
    const P = narrow ? w / 5 : w / 11.25, R = this.R = P * (narrow ? .44 : .455);
    this.well = Array.from({ length: 40 }, (_, k) => narrow ? [(k % 5 + .5) * P, (Math.floor(k / 5) + .5) * P * 1.02] : [(k % 10 + .5 + STAGGER[Math.floor(k / 10)]) * P, (Math.floor(k / 10) + .5) * P]);
    const top = narrow ? P * 1.02 * 8 + 22 : P * 4.32, lane = this.lane = narrow ? 26 : P * .285, left = narrow ? 50 : Math.max(P * .78, 52), group = narrow ? 4 : P * .06;
    const across = narrow ? 16 : 32, step = (w - left - (narrow ? 3 : 9) * group) / across; this.r = Math.min(lane * .44, step * (narrow ? .45 : .42));
    this.hole = FAMILIES.map((_, l) => Array.from({ length: LEN }, (_, s) => { const bar = narrow ? Math.floor(s / 16) : 0, i = narrow ? s % 16 : s;
      return [left + (i + .5) * step + (Math.floor(i / 4) + (narrow ? 0 : Math.floor(i / 16) * 2)) * group, top + (l + .5) * lane + bar * (lane * 5 + 16)]; }));
    const h = this.h = Math.ceil(top + lane * 5 * (narrow ? 2 : 1) + (narrow ? 16 : 0) + 4); this.root.style.height = h + 'px';
    const put = (el, x, y, ww, hh) => { el.style.cssText = `left:${x - ww / 2}px;top:${y - hh / 2}px;width:${ww}px;height:${hh}px`; };
    this.wells.forEach((b, k) => put(b, ...this.well[k], R * 2, R * 2));
    this.holes.forEach((row, l) => row.forEach((b, s) => put(b, ...this.hole[l][s], step, lane)));
    this.lanes.forEach((b, l) => { b.style.cssText = `left:0;top:${top + l * lane}px;height:${lane}px`; });
    const pad = this.pad = 14; this.canvas.style.cssText = `left:${-pad}px;top:${-pad}px;width:${w + 2 * pad}px;height:${h + 2 * pad}px`;
    this.gl?.resize(w + 2 * pad, h + 2 * pad, Math.min(devicePixelRatio || 1, 2)); this.wake(); this.frame();
  }

  // ---------- sounds ----------
  /** Forty new sounds, none of them just heard. Asking again before they are here counts as one request. */
  fill(first = false) {
    const used = first ? [] : this.sounds.filter(Boolean).map(s => s.name), t = now();
    this.due = Array.from({ length: 40 }, (_, k) => t + (first ? .15 + k % 10 * .055 + Math.floor(k / 10) * .07 : (k * 7) % 10 * .016 + Math.floor(k / 10) * .03));
    if (!first && !calm.matches) this.parts.forEach((p, k) => { if (p.has) p.loose = t + (k * 7) % 10 * .006; });
    this.maker.postMessage({ id: ++this.order, seed: Math.floor(this.random() * 2 ** 32), used }); this.wake(1.5);
  }
  set(key, sound, at = 0, field = null) {
    const p = this.parts[key], old = this.sounds[key], t = now(); if (old) this.player.forget(old);
    this.sounds[key] = sound; const slice = p.has ? (p.slice === key ? key + 40 : key) : key;
    if (this.gl) this.gl.put(slice, field || bake(sound.cam.radius));
    p.old = p.has ? p.slice : null; p.wasLoose = p.loose !== null; p.loose = null; p.slice = slice; p.has = true; p.struck = -100; p.carried = 0;
    const start = calm.matches ? t : Math.max(at, t + .02); p.leaves = start; p.lands = calm.matches ? t : start + DROP; this.wake(p.lands - t + .6);
    this.wells[key].setAttribute('aria-label', `${sound.name}, ${FAMILIES[sound.family].one}, key ${this.letter(key)}`); this.label(sound.family);
  }
  /** A sound of the visitor's own waits for a key. */
  hold(sound) { this.held = sound; this.root.classList.add('placing'); this.say(sound.name, touch.matches ? 'Tap the disc it should replace.' : 'Press the key it should live on. Escape puts it back.'); this.wake(.2); }
  drop() { if (!this.held) return; this.held = null; this.root.classList.remove('placing'); this.greet(); this.wake(.2); }
  greet() { touch.matches ? this.say('Tap a disc', 'It tells you its name.') : this.say('Press any key', 'Or click a disc.'); }

  press(key, velocity = .95) {
    this.player.wake(); if (this.held) {
      const fam = familyOf(key), data = finish(this.held.raw.slice(0, Math.floor(LONGEST[fam] * RATE)), fam), s = { name: this.held.name, key, family: fam, data, seconds: data.length / RATE, cam: cut(data) };
      this.held = null; this.root.classList.remove('placing'); this.set(key, s); this.lastHit[fam] = key - FAMILIES[fam].from; this.say(s.name, touch.matches ? 'Now on the machine' : `Now on ${this.letter(key)}`);
      setTimeout(() => { if (this.sounds[key] === s) this.strike(key, velocity); }, calm.matches ? 0 : DROP * 1000); return;
    }
    if (this.strike(key, velocity)) { const s = this.sounds[key]; this.say(s.name, touch.matches ? `One of the ${FAMILIES[s.family].name.toLowerCase()}` : `The ${FAMILIES[s.family].one} on ${this.letter(key)}`); }
  }
  strike(key, velocity, when = 0) {
    const s = this.sounds[key]; if (!s) return false; const fam = s.family; if (!when) this.lastHit[fam] = key - FAMILIES[fam].from;
    this.player.play(s, velocity, when); this.turn(key, velocity, now() + (when ? Math.max(0, when - this.player.now) + this.player.delay : 0)); return true;
  }
  turn(key, velocity, at) {
    const p = this.parts[key], go = () => { p.carried = this.angle(p, this.sounds[key], at) % TAU; p.struck = at; p.strength = velocity; };
    if (at - now() > .01) this.marks.push({ at, go }); else go();
    this.wake(at - now() + Math.max(this.sounds[key].seconds, 1.1));
  }
  angle(p, s, t) {
    const dt = t - p.struck; if (dt < 0) return p.carried; let left = p.carried; if (left > Math.PI) left -= TAU;
    return Math.min(1, dt / Math.max(s ? s.seconds : .3, .16)) * TAU + left * Math.exp(-dt * 14);
  }

  // ---------- the groove ----------
  setGroove(g) { const keep = this.groove?.mutes || 0; this.groove = g; if (!g.mutes) g.mutes = keep; const t = now(); this.pegSince = this.pegSince.map((row, l) => row.map((_, s) => t + (calm.matches ? 0 : s * .012 + l * .01))); this.showGroove(); this.wake(1.2); }
  newGroove() { this.setGroove(generate(Math.floor(this.random() * 1e9))); }
  showGroove() {
    $('#groove-name').textContent = `${this.groove.name}, ${this.groove.tempo} beats a minute`;
    this.lanes.forEach((b, l) => b.setAttribute('aria-pressed', !!(this.groove.mutes >> l & 1))); FAMILIES.forEach((_, l) => this.label(l)); this.wake(.4);
  }
  label(l) { this.holes[l].forEach((b, s) => { const p = this.groove.lanes[l][s], snd = p && this.sounds[keyOf(l, p)]; b.setAttribute('aria-pressed', !!p); b.setAttribute('aria-label', `${FAMILIES[l].name}, step ${s + 1}${snd ? ', ' + snd.name : ''}`); }); }
  peg(l, s, on, loud) {
    this.groove.lanes[l][s] = on ? { k: this.lastHit[l], v: .95 } : null; this.pegSince[l][s] = now(); this.label(l); this.wake(.6);
    if (on && loud && !this.playing) { this.player.wake(); this.strike(keyOf(l, this.groove.lanes[l][s]), .9); }
  }
  link() { return `${location.origin}/#g=${encode(this.groove)}`; }

  start() {
    const c = this.player.wake(); if (!c || this.playing) return; this.playing = true; this.next = 0; this.nextAt = 0; this.show();
    const tick = () => {
      if (!this.playing || !this.player.ready) return; if (!this.nextAt) this.nextAt = c.currentTime + .06;
      while (this.nextAt < c.currentTime + .14) {
        const s = this.next, at = Math.max(this.nextAt, c.currentTime), seen = now() + at - c.currentTime + this.player.delay;
        this.marks.push({ at: seen, go: () => { if (!this.playing) return; this.playhead = s; this.stepAt[s] = seen; } });
        this.groove.lanes.forEach((lane, l) => { const p = lane[s]; if (!p || this.groove.mutes >> l & 1) return; this.strike(keyOf(l, p), p.v, at); this.marks.push({ at: seen, go: () => { this.pegStruck[l][s] = seen; } }); });
        this.nextAt = at + gap(this.groove, s); this.next = (s + 1) % LEN; this.wake(.8);
      }
    };
    this.timer = setInterval(tick, 25); tick();
  }
  stop() { if (!this.playing) return; this.playing = false; clearInterval(this.timer); this.player.silence(); this.playhead = -1; this.marks = []; this.show(); this.wake(1); }
  toggle() { this.playing ? this.stop() : this.start(); }
  show() { this.root.classList.toggle('playing', this.playing); this.onPlay?.(this.playing); }

  // ---------- drawing ----------
  wake(seconds = 0) { this.busy = Math.max(this.busy, now() + seconds); if (!this.ticking) { this.ticking = true; requestAnimationFrame(() => this.loop()); } }
  loop() { this.frame(); if (now() < this.busy || this.marks.length) requestAnimationFrame(() => this.loop()); else this.ticking = false; }
  frame() {
    const t = now(); if (this.marks.length) { const due = this.marks.filter(m => m.at <= t + .004); if (due.length) { this.marks = this.marks.filter(m => m.at > t + .004); due.sort((a, b) => a.at - b.at).forEach(m => m.go()); } }
    const g = this.gl; if (!g || !this.well) return;
    const { R, r, pad } = this, still = calm.matches, exp = Math.exp, sin = Math.sin, over = this.hover; g.begin();
    for (let k = 0; k < 40; k++) {
      const p = this.parts[k], dt = t - p.struck, lit = dt >= 0 && dt < 3 ? (.4 + .6 * p.strength) * exp(-Math.max(0, dt - .14) * 7) : 0, on = over === String(k);
      g.add(this.well[k][0] + pad, this.well[k][1] + pad, R, 0, { flash: this.held && on ? 1 : lit, hover: on ? 1 : 0 });
    }
    for (let l = 0; l < 5; l++) for (let s = 0; s < LEN; s++) {
      const [x, y] = this.hole[l][s], peg = this.groove.lanes[l][s], on = over === `${l},${s}`; g.add(x + pad, y + pad, r, 1, { hover: on && peg ? 1 : 0 });
      if (on && !peg) g.add(x + pad, y + pad, r, 2, { color: COLORS[l], zoom: .95, outline: 1 });
    }
    if (this.playhead >= 0) {
      const s = this.playhead, dt = t - this.stepAt[s], [x, y] = this.hole[0][s], H = this.lane * 5 / 2, ring = still ? 0 : exp(-dt * 26) * sin(dt * 70) * r * .42;
      g.add(x + ring + pad, y - this.lane / 2 + H + pad, H, 4, { flash: exp(-dt * 8) });
    }
    for (let l = 0; l < 5; l++) for (let s = 0; s < LEN; s++) {
      const peg = this.groove.lanes[l][s]; if (!peg) continue; const since = t - this.pegSince[l][s]; if (since < 0) continue;
      const [x, y] = this.hole[l][s], on = over === `${l},${s}` ? 1 : 0, hit = Math.max(0, t - this.pegStruck[l][s]), grow = still ? 1 : 1 - exp(-since * 26) * Math.cos(since * 34), hop = still ? 0 : exp(-hit * 13) * Math.abs(sin(hit * 21));
      g.add(x + pad, y - hop * r * .55 + pad, r, 2, { color: COLORS[l], lift: hop + on * .7, wobble: still ? 0 : exp(-hit * 6) * sin(hit * 40) * .5, flash: exp(-hit * 7), alpha: this.groove.mutes >> l & 1 ? .28 : 1, zoom: Math.max(.01, grow) * (.46 + .54 * peg.v) * (1 + .1 * on), hover: on });
    }
    for (let k = 0; k < 40; k++) {
      const p = this.parts[k]; if (!p.has) continue; const x = this.well[k][0] + pad, y = this.well[k][1] + pad, color = COLORS[familyOf(k)], s = this.sounds[k];
      if (p.old !== null) {
        const a = still ? 1 : Math.max(0, Math.min(1, (t - p.leaves) / .2));   // the old disc goes down the hole
        if (a < 1) { const f = p.wasLoose ? 1 : 0; g.add(x, y - f * (1 - a) * .07 * R, R, 3, { color: color.map(c => c * (1 - .8 * a)), lift: f * (1 - a), slice: p.old, grooves: [.5, .5, .5], alpha: Math.min(1, (1 - a) * 8), zoom: 1 + .09 * f * (1 - a) - .72 * a * a }); } else p.old = null;
      }
      const drop = DROP * .62, left = p.lands - t; if (left > drop && !still) continue;
      let zoom = 1, alpha = 1, lift = 0, wobble = 0, raised = 0, flash = 0, rot = 0;
      if (left > 0 && !still) { const f = left / drop; zoom = 1 + .17 * f * (2 - f) * f; lift = f; alpha = Math.min(1, (1 - f) * 200); }
      else if (!still) { const u = -left; lift = exp(-u * 11) * Math.abs(sin(u * 17)) * .35; wobble = exp(-u * 5) * sin(u * 34) * .35; }
      if (p.loose !== null && t > p.loose) { const u = t - p.loose, up = 1 - exp(-u * 30); lift += up; zoom *= 1 + .09 * up; raised = up * R * .07; wobble += .16 * sin(u * 36) * exp(-u * 3); }
      const dt = t - p.struck;
      if (dt >= 0 && dt < 6) { if (still) flash = p.strength * exp(-dt * 5); else { flash = p.strength * exp(-dt * 16) * .75; lift += p.strength * exp(-dt * 9) * Math.abs(sin(dt * 15 + .35)); wobble += p.strength * exp(-dt * 3.4) * sin(dt * 46) * .42; } }
      if (!still) rot = this.angle(p, s, t);
      const on = over === String(k); g.add(x, y - raised, R, 3, { color, rot, lift, wobble, slice: p.slice, zoom, grooves: s.cam.grooves, flash, alpha: this.held && !on ? alpha * .4 : alpha, hover: on ? 1 : 0 });
    }
    g.end(document.documentElement.dataset.lamp === 'off');
  }
}
