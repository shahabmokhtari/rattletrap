import { SIDE } from './bake.js';

// The bench, drawn on the graphics chip. This is the app's own shader, moved from Metal to WebGL.

const VERT = `#version 300 es
layout(location=0) in vec4 a0; layout(location=1) in vec4 a1; layout(location=2) in vec4 a2; layout(location=3) in vec4 a3; layout(location=4) in vec4 a4;
uniform vec2 uSize; out vec2 q; flat out vec4 v0, v1, v2, v3, v4;
void main(){ vec2 c = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2. - 1.; float reach = a0.w > 2.5 ? 1.55 : 1.25;
  vec2 w = a0.xy + c * a0.z * reach; q = c * reach; v0=a0; v1=a1; v2=a2; v3=a3; v4=a4;
  gl_Position = vec4(w / uSize * vec2(2,-2) + vec2(-1,1), 0, 1); }`;

// v0: position, radius, kind (0 well, 1 hole, 2 peg, 3 disc, 4 playhead). v1: colour, turn. v2: lift, wobble, slice, zoom. v3: grooves, flash. v4: alpha, hover, outline.
const FRAG = `#version 300 es
precision highp float; precision highp sampler2DArray;
in vec2 q; flat in vec4 v0, v1, v2, v3, v4; out vec4 o_; uniform float uScale, uDark; uniform sampler2DArray uCams;
const vec2 L = vec2(-.5524, -.8336);
float hash(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float cam(vec2 p, vec2 t, float s, float z){ p /= z; vec2 r = vec2(p.x*t.x + p.y*t.y, -p.x*t.y + p.y*t.x);
  float e = max(max(abs(r.x), abs(r.y)) - 1., 0.); return (texture(uCams, vec3(r * .5 + .5, s)).r + e) * z; }
#define SS(a,b,x) smooth_(a,b,x)
float smooth_(float a, float b, float x){ float t = clamp((x - a) / (b - a), 0., 1.); return t * t * (3. - 2. * t); }   // also with the edges the other way round
void main(){
  vec2 p = q; float r = length(p), radius = v0.z, kind = v0.w, aa = .75 / (radius * uScale), side = dot(p / max(r, 1e-4), L);
  bool dark = uDark > .5; vec3 col = v1.rgb; float rot = v1.w, lift = v2.x, wobble = v2.y, slice = v2.z, flash = v3.w, alpha = v4.x, hover = v4.y, outline = v4.z;
  if (kind < 1.5) {
    bool well = kind < .5; float edge = well ? 1. : .86, inside = SS(aa, -aa, r - edge), bevel = well ? .055 : .14, lip = SS(edge + bevel, edge, r) * (1. - inside);
    vec4 o = side < 0. ? vec4(vec3(dark ? .20 : .92), 1) * lip * -side * .62 : vec4(0, 0, 0, 1) * lip * side * .34;
    vec3 fl = dark ? vec3(.0085, .0135, .0118) : vec3(.150, .190, .172); float shade = SS(edge, edge - .42, r + .24 * side);
    vec3 c = fl * (.34 + .66 * shade); c = mix(c, c * 1.9 + .01, hover * (well ? .15 : .8)); o = mix(o, vec4(c, 1), inside);
    if (well) { float s = SS(aa, -aa, r - .105), th = atan(p.y, p.x); o.rgb = mix(o.rgb, vec3(.06) + .30 * pow(abs(cos(th + .98)), 14.), s);
      if (flash > 0.) o.rgb = mix(o.rgb, vec3(.93), SS(.030 + aa, .030 - aa, abs(r - .955)) * flash); }
    o_ = o * alpha; return;
  }
  if (kind > 3.5) { vec2 at = vec2(abs(p.x) * radius, (abs(p.y) - 1.) * radius); float h = 1.25 + .75 * flash, d = length(max(vec2(at.x, at.y + h), 0.)) - h;
    o_ = vec4(vec3(dark ? .80 : .012), 1) * SS(.5, -.5, d * uScale); return; }
  float th = atan(p.y, p.x);
  if (kind < 2.5) {
    float R = .84 * v2.w; vec2 sp = p + L * (.13 + .25 * lift); float shadow = SS(R + .24 + .2 * lift, R - .20, length(sp)) * .5;
    vec4 o = vec4(0, 0, 0, shadow); float a = SS(aa, -aa, r - R), ch = SS(R - .22, R - .06, r), wedge = pow(abs(cos(th + .98 + wobble)), 9.);
    vec3 c = col * mix(.52 + .85 * wedge, .38 + 1.15 * max(0., side), ch);
    c += vec3(1) * (.09 * wedge * (1. - ch) + .32 * pow(max(0., side), 3.) * ch); c *= 1. + 1.7 * flash;
    c = mix(c, vec3(.95), flash * SS(.075 + aa, .075 - aa, abs(r - R + .07))); c = mix(c, c * 1.35, hover);
    c = mix(c, vec3(.95), hover * SS(.055 + aa, .055 - aa, abs(r - R + .05)));
    if (outline > 0.) { o_ = vec4(col * (dark ? 1.3 : .9), 1) * a * SS(R - .20 - aa, R - .20 + aa, r) * alpha; return; }
    o_ = mix(o, vec4(c, 1), a) * alpha; return;
  }
  vec2 turn = vec2(cos(rot), sin(rot)); float zoom = v2.w * (1. + .05 * lift), nearer = max(v2.w - 1., 0.);
  vec2 toward = -L * (.045 + .11 * lift + .35 * nearer); float soft = .05 + .07 * lift + .30 * nearer;
  float ds = cam(p - toward, turn, slice, zoom), shadow = SS(soft, -soft, ds) * .62 * SS(1. + aa, 1. - aa, r / mix(1., 1.35, clamp((v2.w - 1.) * 4., 0., 1.)));
  float d = cam(p, turn, slice, zoom), a = SS(aa, -aa, d); if (a <= 0. && shadow <= 0.) discard;
  float e = .013; vec2 g = vec2(cam(p + vec2(e,0), turn, slice, zoom) - cam(p - vec2(e,0), turn, slice, zoom), cam(p + vec2(0,e), turn, slice, zoom) - cam(p - vec2(0,e), turn, slice, zoom));
  vec2 nor = g / max(length(g), 1e-4);
  float hl = th + .98 + wobble, w1 = pow(abs(cos(hl)), 24.), w2 = pow(abs(cos(hl + 1.15 - wobble * .6)), 56.) * .5;
  float px = r * radius * uScale / max(zoom, .1), lathe = mix(.94, 1.06, hash(vec2(floor(px * .45), slice))), cutt = 0.;
  for (int k = 0; k < 3; k++) { float at = (.205 + .05 * float(k)) * zoom, wide = .004 + .012 * v3[k]; cutt += SS(wide + aa, wide, abs(r - at)) * (.18 + .5 * v3[k]); }
  vec3 warm = vec3(1, .99, .96), c = col * (.44 + 1.12 * w1 + .8 * w2) * lathe + warm * (.20 * w1 + .11 * w2);
  c *= 1. - .5 * min(cutt, 1.); c *= 1. + flash * (.22 + 1.15 * w1 + .9 * w2); c += warm * flash * (.30 * w1 + .16 * w2);
  float cl = dot(nor, L); c = mix(c, col * (.40 + .85 * max(0., cl)) + vec3(.62) * pow(max(0., cl), 4.), SS(-.042, -.026, d));
  float bore = .125 * zoom; c = mix(c, col * (.3 + .9 * max(0., -side)) + .22 * pow(max(0., -side), 3.), SS(bore + .036, bore + .018, r));
  vec2 s = vec2(p.x*turn.x + p.y*turn.y, -p.x*turn.y + p.y*turn.x);
  vec3 screw = vec3(1) * (.055 + .36 * pow(abs(cos(th + .98)), 14.)); screw *= 1. - .92 * SS(.022, .012, abs(s.x)); screw = mix(vec3(.004), screw, SS(bore - .010, bore - .028, r));
  c = mix(c, screw, SS(aa, -aa, r - bore)); c *= 1. + hover * .30; o_ = mix(vec4(0, 0, 0, shadow), vec4(c, 1), a) * alpha;
}`;

const QUAD = `#version 300 es
out vec2 u; void main(){ vec2 c = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2); u = c; gl_Position = vec4(c * 2. - 1., 0, 1); }`;
// The parts are mixed in linear light, as in the app, and turned into screen colours here.
const COPY = `#version 300 es
precision highp float; in vec2 u; out vec4 o; uniform sampler2D t;
void main(){ vec4 c = texture(t, u); vec3 l = c.a > 0. ? min(c.rgb / c.a, 1.) : vec3(0); vec3 s = mix(l * 12.92, 1.055 * pow(max(l, 1e-6), vec3(1. / 2.4)) - .055, step(.0031308, l)); o = vec4(s * c.a, c.a); }`;

export const COLORS = [0xD9A21B, 0xC9CED1, 0xC93A22, 0x2B62A8, 0x2F8A5B].map(h => [16, 8, 0].map(s => ((h >> s & 255) / 255) ** 2.2));
const FLOATS = 20, MOST = 640;

export class Renderer {
  /** Null when this browser cannot draw it; the page then shows a picture instead. */
  static on(canvas) { try { return new Renderer(canvas); } catch { return null; } }
  constructor(canvas) {
    this.canvas = canvas; this.items = new Float32Array(FLOATS * MOST); this.count = 0; this.fields = new Map();
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; });
    canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.setUp(); for (const [s, f] of this.fields) this.put(s, f); this.onRestore?.(); });
    this.setUp();
  }
  setUp() {
    const gl = this.gl = this.canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, powerPreference: 'low-power' });
    if (!gl) throw new Error('no WebGL 2');
    const program = (v, f) => {
      const p = gl.createProgram();
      for (const [type, src] of [[gl.VERTEX_SHADER, v], [gl.FRAGMENT_SHADER, f]]) {
        const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s));
        gl.attachShader(p, s);
      }
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p));
      return p;
    };
    this.parts = program(VERT, FRAG); this.copy = program(QUAD, COPY);
    this.at = Object.fromEntries(['uSize', 'uScale', 'uDark', 'uCams'].map(n => [n, gl.getUniformLocation(this.parts, n)]));
    this.empty = gl.createVertexArray(); this.vao = gl.createVertexArray(); gl.bindVertexArray(this.vao);
    this.vbo = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, this.vbo); gl.bufferData(gl.ARRAY_BUFFER, this.items.byteLength, gl.DYNAMIC_DRAW);
    for (let i = 0; i < 5; i++) { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, 4, gl.FLOAT, false, FLOATS * 4, i * 16); gl.vertexAttribDivisor(i, 1); }
    this.cams = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.cams); gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.R16F, SIDE, SIDE, 80);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D_ARRAY, k, v);
    this.target = null; this.fbo = gl.createFramebuffer(); this.w = this.h = 0;
  }
  put(slice, field) {
    const gl = this.gl; this.fields.set(slice, field); gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.cams);
    gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, 0, 0, 0, slice, SIDE, SIDE, 1, gl.RED, gl.FLOAT, field);
  }
  resize(w, h, scale) {
    this.cssW = w; this.cssH = h; this.scale = scale; const W = Math.round(w * scale), H = Math.round(h * scale);
    if (this.canvas.width !== W || this.canvas.height !== H) { this.canvas.width = W; this.canvas.height = H; }
  }
  begin() { this.count = 0; }
  add(x, y, radius, kind, { color = [0, 0, 0], rot = 0, lift = 0, wobble = 0, slice = 0, zoom = 1, grooves = [0, 0, 0], flash = 0, alpha = 1, hover = 0, outline = 0 } = {}) {
    if (this.count >= MOST) return;
    this.items.set([x, y, radius, kind, color[0], color[1], color[2], rot, lift, wobble, slice, zoom, grooves[0], grooves[1], grooves[2], flash, alpha, hover, outline, 0], this.count++ * FLOATS);
  }
  end(dark) {
    const gl = this.gl, W = this.canvas.width, H = this.canvas.height;
    if (this.lost || !W || !H) return;
    if (this.w !== W || this.h !== H) {
      gl.deleteTexture(this.target); this.target = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, this.target); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.SRGB8_ALPHA8, W, H);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.target, 0); this.w = W; this.h = H;
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo); gl.viewport(0, 0, W, H); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
    gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.useProgram(this.parts); gl.bindVertexArray(this.vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.vbo); gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.items.subarray(0, this.count * FLOATS));
    gl.uniform2f(this.at.uSize, this.cssW, this.cssH); gl.uniform1f(this.at.uScale, this.scale); gl.uniform1f(this.at.uDark, dark ? 1 : 0); gl.uniform1i(this.at.uCams, 0);
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.cams); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, this.count);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.disable(gl.BLEND); gl.useProgram(this.copy); gl.bindVertexArray(this.empty); gl.bindTexture(gl.TEXTURE_2D, this.target); gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
}
