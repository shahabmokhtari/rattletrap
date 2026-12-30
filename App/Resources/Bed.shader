#include <metal_stdlib>
using namespace metal;

// Mirrors `BedRenderer.Uniforms` and `BedRenderer.Instance`.
struct Uniforms { float2 size; float scale; float dark; float2 light; float contrast; float pad; };
struct Instance {
    float2 pos; float radius; float kind;   // kind: 0 well, 1 hole, 2 peg, 3 cam, 4 playhead, 5 clamps
    float4 color;
    float rot; float lift; float wobble; float slice;
    float4 grooves;                         // low, mid, high, flash
    float alpha; float zoom; float hover; float kept;
};

constant sampler linearClamp(filter::linear, address::clamp_to_edge);

static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}

// Machine enamel: a slow light falloff and the faint orange peel of sprayed paint.
static float3 paint(float2 w, constant Uniforms &u) {
    float3 base = u.dark > 0.5 ? float3(0.0168, 0.0331, 0.0273) : float3(0.434, 0.527, 0.473);
    float2 q = w * 0.55;
    float h = noise(q), peel = (h - noise(q + float2(0.38, 0))) + (h - noise(q + float2(0, 0.38)));
    float2 c = w / u.size;
    return base * (1.10 - 0.20 * c.y + peel * (u.dark > 0.5 ? 0.13 : 0.075));
}

struct BedOut { float4 position [[position]]; float2 w; };
vertex BedOut bedVertex(uint i [[vertex_id]], constant Uniforms &u [[buffer(0)]]) {
    float2 c = float2((i << 1) & 2, i & 2);
    return { float4(c * float2(2, -2) + float2(-1, 1), 0, 1), c * u.size };
}
fragment float4 bedFragment(BedOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    return float4(paint(in.w, u), 1);
}

struct PartOut { float4 position [[position]]; float2 q; uint id [[flat]]; };
vertex PartOut partVertex(uint v [[vertex_id]], uint id [[instance_id]],
                          constant Uniforms &u [[buffer(0)]], constant Instance *items [[buffer(1)]]) {
    constant Instance &n = items[id];
    float2 c = float2(v & 1, v >> 1) * 2 - 1;
    float reach = n.kind > 2.5 ? 1.55 : 1.25;
    float2 w = n.pos + c * n.radius * reach;
    return { float4(w / u.size * float2(2, -2) + float2(-1, 1), 0, 1), c * reach, id };
}

// Exact distance to the cam outline, baked per part, in units of the well radius.
static float camDistance(texture2d_array<float> t, float2 p, float2 turn, float slice, float zoom) {
    p /= zoom;
    float2 q = float2(p.x * turn.x + p.y * turn.y, -p.x * turn.y + p.y * turn.x);
    float edge = max(max(abs(q.x), abs(q.y)) - 1.0, 0.0);
    return (t.sample(linearClamp, q * 0.5 + 0.5, uint(slice)).r + edge) * zoom;
}

static float th_(float2 p) { return atan2(p.y, p.x); }

fragment float4 partFragment(PartOut in [[stage_in]], constant Uniforms &u [[buffer(0)]],
                             constant Instance *items [[buffer(1)]], texture2d_array<float> cams [[texture(0)]]) {
    constant Instance &n = items[in.id];
    float2 p = in.q, L = u.light;
    float r = length(p), aa = 0.75 / (n.radius * u.scale), side = dot(p / max(r, 1e-4), L);
    bool dark = u.dark > 0.5;

    if (n.kind < 1.5) {                      // milled well or drilled hole
        float edge = n.kind < 0.5 ? 1.0 : 0.86;
        float inside = smoothstep(aa, -aa, r - edge);
        float bevel = n.kind < 0.5 ? 0.055 : 0.14;
        float lip = smoothstep(edge + bevel, edge, r) * (1 - inside);
        float4 o = side < 0 ? float4(float3(dark ? 0.20 : 0.92), 1) * lip * -side * 0.62 : float4(0, 0, 0, 1) * lip * side * 0.34;
        float3 floorColor = dark ? float3(0.0085, 0.0135, 0.0118) : float3(0.150, 0.190, 0.172);
        float shade = smoothstep(edge, edge - 0.42, r + 0.24 * side);
        float3 c = floorColor * (0.34 + 0.66 * shade);
        c = mix(c, c * 1.9 + 0.01, n.hover * (n.kind < 0.5 ? 0.15 : 0.8));
        o = mix(o, float4(c, 1), inside);
        if (n.kind < 0.5) {
            // Spindle, visible while the well is empty.
            float s = smoothstep(aa, -aa, r - 0.105);
            float th = atan2(p.y, p.x);
            o.rgb = mix(o.rgb, float3(0.06) + 0.30 * pow(abs(cos(th + 0.98)), 14.0), s);
        }
        if (n.kind < 0.5 && n.grooves.w > 0)     // the rim of a struck well, or of one waiting for a part
            o.rgb = mix(o.rgb, float3(0.93), smoothstep(0.030 + aa, 0.030 - aa, abs(r - 0.955)) * n.grooves.w);
        if (n.kind > 0.5 && n.kept > 0) {      // around a hole, a ring is the keyboard's place on the rail
            float3 ink = float3(dark ? 0.80 : 0.012);
            float ring = smoothstep(0.085 + aa, 0.085 - aa, abs(r - 1.10));
            o = mix(o, float4(ink, 1), ring * n.kept);
        }
        return o * n.alpha;
    }

    if (n.kind > 4.5) {                      // three clamps hold a kept part down
        float4 o = 0;
        for (int k = 0; k < 3; k++) {
            float a = 1.5708 + 2.0944 * k;     // one straight down, two above
            float2 along = float2(cos(a), sin(a)), across = float2(-along.y, along.x);
            float2 s = p + L * 0.055;          // its shadow, on disc and bed alike
            float2 q = float2(dot(p, along) - 0.915, dot(p, across)), qs = float2(dot(s, along) - 0.915, dot(s, across));
            float2 half_ = float2(0.155, 0.080);
            float2 b = abs(q) - half_, bs = abs(qs) - half_;
            float d = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.028, ds = length(max(bs, 0.0)) + min(max(bs.x, bs.y), 0.0) - 0.028;
            float shadow = smoothstep(0.05, -0.04, ds) * 0.5;
            o = float4(o.rgb * (1 - shadow), max(o.a, shadow));
            float2 out_ = b.x > b.y ? along * sign(q.x) : across * sign(q.y);
            float lit = dot(out_, L);
            float3 steel = float3(dark ? 0.56 : 0.040) * (0.86 + 0.24 * pow(abs(cos(th_(p) + 0.98)), 6.0));
            float3 edge = steel + (lit > 0 ? float3(dark ? 0.40 : 0.26) * lit : float3(dark ? 0.34 : 0.030) * lit);
            float3 c = mix(steel, max(edge, 0.0), smoothstep(-0.034, -0.020, d));
            float bolt = length(q - float2(0.055, 0));
            c = mix(c, c * (dark ? 0.35 : 0.2), smoothstep(aa, -aa, abs(bolt - 0.036) - 0.006));
            o = mix(o, float4(c, 1), smoothstep(aa, -aa, d));
        }
        return o * n.alpha;
    }

    if (n.kind > 3.5) {                      // playhead: a thin bar, end to end across the lanes
        float2 at = float2(abs(p.x) * n.radius, (abs(p.y) - 1) * n.radius);
        float half_ = 1.25 + 0.75 * n.grooves.w, d = length(max(float2(at.x, at.y + half_), 0.0)) - half_;
        return float4(float3(dark ? 0.80 : 0.012), 1) * smoothstep(0.5, -0.5, d * u.scale) ;
    }

    float th = atan2(p.y, p.x);
    if (n.kind < 2.5) {                      // peg
        float R = 0.84 * n.zoom, lift = n.lift;
        float2 sp = p + L * (0.13 + 0.25 * lift);
        float shadow = smoothstep(R + 0.24 + 0.2 * lift, R - 0.20, length(sp)) * 0.5;
        float4 o = float4(0, 0, 0, shadow);
        float a = smoothstep(aa, -aa, r - R), chamfer = smoothstep(R - 0.22, R - 0.06, r);
        float wedge = pow(abs(cos(th + 0.98 + n.wobble)), 9.0);
        float3 c = n.color.rgb * mix(0.52 + 0.85 * wedge, 0.38 + 1.15 * max(0.0, side), chamfer);
        c += float3(1) * (0.09 * wedge * (1 - chamfer) + 0.32 * pow(max(0.0, side), 3.0) * chamfer);
        // Struck: more light on the same colour, and a bright rim. White in the colour would look switched off.
        c *= 1 + 1.7 * n.grooves.w;
        c = mix(c, float3(0.95), n.grooves.w * smoothstep(0.075 + aa, 0.075 - aa, abs(r - R + 0.07)));
        // Under the pointer: polished, with a bright rim. Adding white would make it look switched off.
        c = mix(c, c * 1.35, n.hover);
        c = mix(c, float3(0.95), n.hover * smoothstep(0.055 + aa, 0.055 - aa, abs(r - R + 0.05)));
        // A peg that is not there yet is only its outline.
        if (n.kept > 0) return float4(n.color.rgb * (dark ? 1.3 : 0.9), 1) * a * smoothstep(R - 0.20 - aa, R - 0.20 + aa, r) * n.alpha;
        return mix(o, float4(c, 1), a) * n.alpha;
    }

    // Cam
    float2 turn = float2(cos(n.rot), sin(n.rot));
    float lift = n.lift, zoom = n.zoom * (1 + 0.05 * lift);
    // Only what comes nearer throws a wider shadow. Below zero the edge would turn inside out and darken the whole well.
    float nearer = max(n.zoom - 1, 0.0);
    float2 toward = -L * (0.045 + 0.11 * lift + 0.35 * nearer);
    float soft = 0.05 + 0.07 * lift + 0.30 * nearer;
    float ds = camDistance(cams, p - toward, turn, n.slice, zoom);
    // The shadow falls into the well, not across the bed around it.
    float shadow = smoothstep(soft, -soft, ds) * 0.62 * smoothstep(1.0 + aa, 1.0 - aa, r / mix(1.0, 1.35, saturate((n.zoom - 1) * 4)));
    float d = camDistance(cams, p, turn, n.slice, zoom);
    float a = smoothstep(aa, -aa, d);
    if (a <= 0 && shadow <= 0) discard_fragment();

    float e = 0.013;
    float2 g = float2(camDistance(cams, p + float2(e, 0), turn, n.slice, zoom) - camDistance(cams, p - float2(e, 0), turn, n.slice, zoom),
                      camDistance(cams, p + float2(0, e), turn, n.slice, zoom) - camDistance(cams, p - float2(0, e), turn, n.slice, zoom));
    float2 normal = g / max(length(g), 1e-4);

    // Turned on a lathe: the light sits in wedges that stay put while the part spins beneath them.
    float hl = th + 0.98 + n.wobble;
    float w1 = pow(abs(cos(hl)), 24.0), w2 = pow(abs(cos(hl + 1.15 - n.wobble * 0.6)), 56.0) * 0.5;
    float px = r * n.radius * u.scale / max(zoom, 0.1);
    float lathe = mix(0.94, 1.06, hash(float2(floor(px * 0.45), n.slice)));
    float cut = 0;
    for (int k = 0; k < 3; k++) {
        float at = (0.205 + 0.05 * k) * zoom, wide = 0.004 + 0.012 * n.grooves[k];
        cut += smoothstep(wide + aa, wide, abs(r - at)) * (0.18 + 0.5 * n.grooves[k]);
    }
    float3 c = n.color.rgb * (0.44 + 1.12 * w1 + 0.8 * w2) * lathe + float3(1, 0.99, 0.96) * (0.20 * w1 + 0.11 * w2);
    c *= 1 - 0.5 * min(cut, 1.0);
    // A blow catches the light. It does not fog the metal, so the shaded side stays dark.
    c *= 1 + n.grooves.w * (0.22 + 1.15 * w1 + 0.9 * w2);
    c += float3(1, 0.99, 0.96) * n.grooves.w * (0.30 * w1 + 0.16 * w2);

    float cl = dot(normal, L);
    float3 edgeLit = n.color.rgb * (0.40 + 0.85 * max(0.0, cl)) + float3(0.62) * pow(max(0.0, cl), 4.0);
    c = mix(c, edgeLit, smoothstep(-0.042, -0.026, d));

    float bore = 0.125 * zoom;
    float3 lipLit = n.color.rgb * (0.3 + 0.9 * max(0.0, -side)) + 0.22 * pow(max(0.0, -side), 3.0);
    c = mix(c, lipLit, smoothstep(bore + 0.036, bore + 0.018, r));
    // The screw turns with the part; its slot is the index mark.
    float2 q = float2(p.x * turn.x + p.y * turn.y, -p.x * turn.y + p.y * turn.x);
    // Punch marks tell copies of one sound apart, like the numbers struck into a set of keys.
    for (int k = 0; k < int(n.kept); k++) {
        float at = 0.62 + 0.60 * k;
        float2 m = q / zoom - 0.262 * float2(sin(at), -cos(at));
        float hole = length(m), w = aa / zoom;
        c = mix(c, c * 1.5 + 0.10, smoothstep(0.062 + w, 0.062 - w, length(m + L * 0.012)) * 0.8);
        c = mix(c, n.color.rgb * 0.10, smoothstep(0.050 + w, 0.050 - w, hole));
    }
    float3 screw = float3(1) * (0.055 + 0.36 * pow(abs(cos(th + 0.98)), 14.0));
    screw *= 1 - 0.92 * smoothstep(0.022, 0.012, abs(q.x));
    screw = mix(float3(0.004), screw, smoothstep(bore - 0.010, bore - 0.028, r));
    c = mix(c, screw, smoothstep(aa, -aa, r - bore));
    c *= 1 + n.hover * 0.30;   // more light on the metal. Adding grey would make it look like glass.
    if (u.contrast > 0.5) c = mix(c, float3(dark ? 1.0 : 0.0), smoothstep(-0.05, -0.03, d) * 0.85);
    return mix(float4(0, 0, 0, shadow), float4(c, 1), a) * n.alpha;
}
