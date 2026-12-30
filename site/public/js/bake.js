import { STEPS } from './sound.js';

export const SIDE = 128, CORE = .33, REACH = .59;

/** Exact distance to the outline of a disc, so that edge, chamfer and shadow stay clean at any size. */
export function bake(radius) {
  const n = STEPS, px = new Float32Array(n + 1), py = new Float32Array(n + 1), out = new Float32Array(SIDE * SIDE), TAU = Math.PI * 2;
  for (let i = 0; i < n; i++) { const a = i / (n - 1) * TAU, r = CORE + REACH * radius[i]; px[i] = Math.sin(a) * r; py[i] = -Math.cos(a) * r; }
  px[n] = px[0]; py[n] = py[0];
  const dx = new Float32Array(n), dy = new Float32Array(n), q = new Float32Array(n);
  for (let i = 0; i < n; i++) { dx[i] = px[i + 1] - px[i]; dy[i] = py[i + 1] - py[i]; q[i] = 1 / Math.max(dx[i] * dx[i] + dy[i] * dy[i], 1e-9); }
  for (let y = 0; y < SIDE; y++) for (let x = 0; x < SIDE; x++) {
    const X = (x + .5) / SIDE * 2 - 1, Y = (y + .5) / SIDE * 2 - 1; let best = 1e9;
    for (let i = 0; i < n; i++) {
      const ax = X - px[i], ay = Y - py[i]; let t = (ax * dx[i] + ay * dy[i]) * q[i]; t = t < 0 ? 0 : t > 1 ? 1 : t;
      const ex = ax - dx[i] * t, ey = ay - dy[i] * t, d = ex * ex + ey * ey; if (d < best) best = d;
    }
    let a = Math.atan2(X, -Y); if (a < 0) a += TAU;
    const f = a / TAU * (n - 1), k = Math.min(n - 2, Math.floor(f)), edge = CORE + REACH * (radius[k] + (radius[k + 1] - radius[k]) * (f - k));
    out[y * SIDE + x] = (Math.hypot(X, Y) < edge ? -1 : 1) * Math.sqrt(best);
  }
  return out;
}
