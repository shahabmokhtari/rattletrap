import { make, rng, cut, STEPS, RATE, Player } from './sound.js';

// How a sound becomes a disc: its loudness, drawn as a strip of metal, is bent round until the ends meet.
const TINT = ['#D9A21B', '#C9CED1', '#C93A22', '#2B62A8', '#2F8A5B'], TAU = Math.PI * 2;
const mix = (a, b, t) => a + (b - a) * t, ease = t => t * t * (3 - 2 * t), clamp = t => Math.min(1, Math.max(0, t));
const shade = (hex, f) => { const n = parseInt(hex.slice(1), 16), c = [16, 8, 0].map(s => { const v = n >> s & 255; return Math.round(f < 1 ? v * f : v + (255 - v) * (f - 1)); }); return `rgb(${c})`; };

export class Shape {
  constructor(player) {
    this.box = document.querySelector('#shape'); this.canvas = this.box.querySelector('canvas'); this.g = this.canvas.getContext('2d'); this.slider = this.box.querySelector('input[type=range]');
    this.player = player; this.random = rng(20261229); this.used = new Set(); this.bend = 0; this.started = -10; this.touched = false;
    // Start with something that has teeth, so that the outline has a story to tell.
    do this.sound = make(5, this.random, this.used); while (this.sound.name !== 'Kitchen timer'); this.name();
    this.slider.addEventListener('input', () => { this.touched = true; this.bend = this.slider.value / 100; this.draw(); });
    new ResizeObserver(() => this.size()).observe(this.canvas.parentElement);
    const calm = matchMedia('(prefers-reduced-motion: reduce)').matches; if (calm) this.set(1);
    else new IntersectionObserver((es, o) => { if (es.some(e => e.isIntersecting)) { o.disconnect(); this.roll(); } }, { threshold: .55 }).observe(this.canvas);
    this.size();
  }
  name() { this.box.querySelector('#shape-name').textContent = this.sound.name; const s = this.sound.seconds; this.box.querySelector('#shape-length').textContent = s < 1 ? `${Math.round(s * 1000)} thousandths of a second` : `${s.toFixed(1)} seconds`; this.canvas.setAttribute('aria-label', `The loudness of ${this.sound.name}, bent into a disc`); }
  set(b) { this.bend = b; this.slider.value = Math.round(b * 100); this.draw(); }
  roll() { const t0 = performance.now() + 350, step = t => { if (this.touched) return; const f = clamp((t - t0) / 1700); this.set(ease(f)); if (f < 1) requestAnimationFrame(step); }; requestAnimationFrame(step); }
  another() { const keys = [0, 11, 5, 24, 7, 31, 3, 16, 26, 37, 9]; this.turn = ((this.turn ?? -1) + 1) % keys.length; this.show(make(keys[this.turn], this.random, this.used)); }
  show(sound) { this.sound = sound; this.name(); this.draw(); this.play(); }
  play() { if (!this.player.wake()) return; this.player.play(this.sound, .95); this.started = performance.now() / 1000; const go = () => { this.draw(); if (performance.now() / 1000 - this.started < Math.max(this.sound.seconds, .16) + .1) requestAnimationFrame(go); }; go(); }
  size() { const w = this.canvas.parentElement.clientWidth, h = Math.round(Math.min(w * .78, 460)), d = Math.min(devicePixelRatio || 1, 2); if (!w) return; this.w = w; this.h = h; this.canvas.width = w * d; this.canvas.height = h * d; this.canvas.style.height = h + 'px'; this.g.setTransform(d, 0, 0, d, 0, 0); this.draw(); }

  draw() {
    const { g, w, h, bend: b, sound } = this; if (!w) return; const dark = document.documentElement.dataset.lamp === 'off', tint = TINT[sound.family];
    const R = h * .46, r0 = R * .33, reach = R * .59, n = STEPS, flat = Math.min(w * .92, 620), len = mix(flat, TAU * r0, ease(b)), A = b * TAU, tall = mix(h * .42, reach, b), low = mix(h * .2, -r0, b), thick = mix(9, r0, b ** 3), roll = ease(b) * Math.PI;
    const secs = Math.max(sound.seconds, .16), f = clamp((performance.now() / 1000 - this.started) / secs), live = f > 0 && f < 1, round = b > .985, spin = live && round ? f * TAU : 0;
    g.clearRect(0, 0, w, h); g.save(); g.translate(w / 2, h / 2);
    const dish = clamp((b - .55) / .45);
    if (dish > 0) { g.globalAlpha = dish; const q = g.createRadialGradient(R * .1, R * .16, R * .3, 0, 0, R); q.addColorStop(0, dark ? '#1b2421' : '#7c8a83'); q.addColorStop(1, dark ? '#0f1513' : '#525f59'); g.fillStyle = q; g.beginPath(); g.arc(0, 0, R, 0, TAU); g.fill(); g.lineWidth = 1.5; g.strokeStyle = dark ? 'rgba(255,255,255,.14)' : 'rgba(255,255,255,.55)'; g.beginPath(); g.arc(0, 0, R + 1, .1 * Math.PI, .9 * Math.PI); g.stroke(); g.globalAlpha = 1; }
    const place = (s, out) => {
      let x, y; if (A < .001) { x = (s - .5) * len; y = low - out; } else { const rad = len / A, a = (s - .5) * A; x = (rad + out) * Math.sin(a); y = low + rad - (rad + out) * Math.cos(a); }
      const c = Math.cos(roll + spin), d = Math.sin(roll + spin); return [x * c - y * d, x * d + y * c];
    };
    // While it rolls up the strip swings about: keep all of it in the picture.
    if (!round) {
      let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; for (let i = 0; i < n; i += 5) for (const o of [sound.cam.radius[i] * tall, -thick]) { const [x, y] = place(i / (n - 1), o); x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
      const m = 22, k = Math.min(1, (w - 2 * m) / (x1 - x0), (h - 2 * m) / (y1 - y0)), push = (a, b, half) => Math.max(0, -half + m - a * k) + Math.min(0, half - m - b * k);
      g.translate(push(x0, x1, w / 2) * (1 - dish ** 4), push(y0, y1, h / 2) * (1 - dish ** 4)); g.scale(k, k);
    }
    const path = () => { g.beginPath(); for (let i = 0; i < n; i++) g.lineTo(...place(i / (n - 1), sound.cam.radius[i] * tall)); for (let i = n - 1; i >= 0; i -= 3) g.lineTo(...place(i / (n - 1), -thick)); g.closePath(); };
    path(); g.save(); g.shadowColor = 'rgba(0,0,0,.45)'; g.shadowBlur = 16; g.shadowOffsetX = 5; g.shadowOffsetY = 8; g.fillStyle = shade(tint, .82); g.fill(); g.restore();
    if (g.createConicGradient) {
      g.save(); g.globalAlpha = ease(clamp((b - .6) / .35)); const c = g.createConicGradient(0, 0, 0), stops = 48;   // light in wedges, as on turned metal
      for (let i = 0; i <= stops; i++) { const a = i / stops * TAU, w1 = Math.abs(Math.cos(a + .98)) ** 24, w2 = Math.abs(Math.cos(a + 2.13)) ** 56 * .5; c.addColorStop(i / stops, shade(tint, .66 + .74 * w1 + .5 * w2)); }
      path(); g.fillStyle = c; g.fill(); g.restore();
    }
    path(); g.lineWidth = 2; g.lineJoin = 'round'; g.strokeStyle = shade(tint, 1.38); g.stroke();
    if (dish > .5) {
      const o = (dish - .5) * 2, bore = R * .125; g.globalAlpha = o; g.fillStyle = '#262b2a'; g.beginPath(); g.arc(0, 0, bore, 0, TAU); g.fill(); const m = g.createLinearGradient(-bore, -bore, bore, bore); m.addColorStop(0, '#c4c9c7'); m.addColorStop(.5, '#6d7472'); m.addColorStop(1, '#aeb4b1');
      g.fillStyle = m; g.beginPath(); g.arc(0, 0, bore * .84, 0, TAU); g.fill(); g.rotate(spin); g.fillStyle = '#141716'; g.fillRect(-bore * .11, -bore * .8, bore * .22, bore * 1.6); g.rotate(-spin); g.globalAlpha = 1;
    }
    // Where the sound begins, and where it has got to.
    const ink = dark ? '#E6ECE8' : '#1E2A26'; g.strokeStyle = g.fillStyle = ink; g.lineWidth = 2; g.lineCap = 'round';
    if (live && !round) { const [x1, y1] = place(f, -thick - 6), [x2, y2] = place(f, tall + 10); g.beginPath(); g.moveTo(x1, y1); g.lineTo(x2, y2); g.stroke(); }
    if (round) { g.beginPath(); g.moveTo(0, -R - 1); g.lineTo(-6, -R - 11); g.lineTo(6, -R - 11); g.closePath(); g.fill(); }
    g.restore();
  }
}

/** Reads a sound file here in the page. Nothing is sent anywhere. */
export async function open(file) {
  if (file.size > 40e6) throw new Error('That file is over 40 MB. Try a shorter sound.');
  const C = window.OfflineAudioContext || window.webkitOfflineAudioContext; let b;
  try { b = await new C(1, 1, RATE).decodeAudioData(await file.arrayBuffer()); } catch { throw new Error(`This browser can’t read ${file.name} as sound. Try a WAV, MP3 or M4A.`); }
  let peak = 0; const all = new Float32Array(b.length);
  for (let c = 0; c < b.numberOfChannels; c++) { const d = b.getChannelData(c); for (let i = 0; i < d.length; i++) all[i] += d[i] / b.numberOfChannels; }
  for (const v of all) peak = Math.max(peak, Math.abs(v)); if (peak < 1e-4) throw new Error(`${file.name} is silent.`);
  let a = 0; while (Math.abs(all[a]) < peak * .02) a++;
  const raw = all.slice(Math.max(0, a - 60), a + Math.floor(1.6 * RATE)); for (let i = 0; i < raw.length; i++) raw[i] *= .7 / peak;
  const tail = Math.min(raw.length >> 1, 3000); if (a + 1.6 * RATE < all.length) for (let i = 0; i < tail; i++) raw[raw.length - 1 - i] *= i / tail;
  let end = raw.length; while (end > 64 && Math.abs(raw[end - 1]) < .004) end--;
  const data = raw.slice(0, end), name = file.name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' ').slice(0, 40) || 'Your sound';
  return { name, key: 5, family: 0, data, raw: data, seconds: data.length / RATE, cam: cut(data) };
}
