// The village as a grid of blocks around the camera, plus the coloured light that spreads through it.
#define VOXEL_Y 96
const ivec3 VOX = ivec3(VOXEL_XZ, VOXEL_Y, VOXEL_XZ);
const float LAMP_FALL = 0.80;

vec3 toGrid(vec3 player) { return player + fract(cameraPosition) + vec3(VOX / 2); }
float gridEdge(vec3 g) {
    vec3 d = min(g, vec3(VOX) - g);
    return smoothstep(2.0, 12.0, min(d.x, min(d.y * 1.5, d.z)));
}
// Bits: 31 partial block, 30-27 light level, 26-24 kind, 23-0 colour.
bool voxPartial(uint v) { return (v & 0x80000000u) != 0u; }
bool voxWater(uint v) { return v == 0x83000000u; }
// Unlit kind 6 was unused. Lit kind 6 still denotes a green froglight.
const uint VOX_LAVA = 0x06000000u;
bool voxLava(uint v) { return (v & 0x7f000000u) == VOX_LAVA; }
uint voxLevel(uint v) { return voxLava(v) ? 15u : (v >> 27) & 15u; }
uint voxKind(uint v) { return voxLava(v) ? 1u : (v >> 24) & 7u; }
vec3 voxColor(uint v) { return toLinear(vec3((v >> 16) & 255u, (v >> 8) & 255u, v & 255u) / 255.0); }

vec3 lampHue(uint kind) {
    if (kind == 1u) return vec3(1.00, 0.44, 0.17);  // shroomlight, campfire, fire
    if (kind == 2u) return vec3(1.00, 0.76, 0.43);  // ochre froglight, glowstone
    if (kind == 3u) return vec3(0.52, 0.92, 1.00);  // sea lantern
    if (kind == 4u) return vec3(0.18, 0.62, 1.00);  // soul fire
    if (kind == 5u) return vec3(1.00, 0.16, 0.10);  // redstone
    if (kind == 6u) return vec3(0.42, 1.00, 0.48);  // verdant froglight
    if (kind == 7u) return vec3(1.00, 0.56, 0.90);  // pearlescent froglight, amethyst
    return vec3(1.00, 0.645, 0.345);                // lanterns and candles
}
#ifndef VOXEL_WRITER
uniform usampler3D voxelTex;
uniform sampler3D lampTexA, lampTexB;
// RGB is ordinary lighting. Alpha carries lava independently, never mixed into free-space fog.
vec4 lampField(vec3 g) {
    vec3 t = g / vec3(VOX);
    return (frameCounter & 1) == 0 ? textureLod(lampTexA, t, 0.0) : textureLod(lampTexB, t, 0.0);
}
vec3 lampFetch(vec3 g) { return lampField(g).rgb; }
vec3 surfaceLamp(vec3 g, float cap) {
    vec4 field = lampField(g);
    return max(field.rgb, lampHue(1u) * min(field.a, cap));
}
vec3 lampCurve(vec3 c) {
    float i = max(c.r, max(c.g, c.b));
    if (i < 0.004) return vec3(0.0);
    vec3 hue = c / i;
    float l = sat(1.0 + log(i) / (15.0 * 0.22314));
    hue = pow(hue, vec3(1.0 + 0.45 * (1.0 - l)));                                // embers at the rim
    hue = mix(vec3(luma(hue)) * 1.25, hue, min(LAMP_WARMTH, 1.0) * 0.6 + 0.4);
    return hue * (l * l * (0.16 + 0.84 * l * l) + pow(l, 9.0)) * 1.75 * LAMP_I;
}
struct Hit { bool solid; bool open; uint v; vec3 n; float t; vec3 tint; };
#if DETAIL_MODE > 0
uniform usampler3D shapeTex;
#include "/lib/subcell.glsl"
#endif
// Walks block by block. Glass colours the ray, leaves let some rays through.
Hit walk(vec3 o, vec3 d, int steps, float seed) {
    Hit h; h.solid = false; h.open = false; h.v = 0u; h.n = vec3(0.0); h.t = 0.0; h.tint = vec3(1.0);
    d = mix(d, vec3(1e-5), lessThan(abs(d), vec3(1e-5)));
    ivec3 c = ivec3(floor(o)), s = ivec3(sign(d));
    vec3 inv = 1.0 / abs(d), side = (vec3(c) + max(sign(d), 0.0) - o) * sign(d) * inv;
    for (int i = 0; i < steps; i++) {
        vec3 m = step(side.xyz, side.yzx) * step(side.xyz, side.zxy);
        if (m.x > 0.5) m = vec3(1.0, 0.0, 0.0); else if (m.y > 0.5) m = vec3(0.0, 1.0, 0.0); else m = vec3(0.0, 0.0, 1.0);
        h.t = dot(side, m);
        side += m * inv; c += ivec3(m) * s;
        if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, VOX))) { h.open = true; return h; }
        uint v = texelFetch(voxelTex, c, 0).r;
#if DETAIL_MODE > 0
        if (v == 0u || voxWater(v)) continue;
        vec3 face = -m * vec3(s);
        if (voxPartial(v) && !shapeHit(c, o, d, h.t, face)) continue;
#else
        if (v == 0u || voxPartial(v)) continue;
#endif
        if (voxLevel(v) == 0u) {
            uint k = voxKind(v);
            if (k == 1u) { vec3 g = voxColor(v); h.tint *= mix(vec3(0.96), g / max(max(g.r, max(g.g, g.b)), 0.05), 0.75); continue; }
            if (k == 2u && fract(seed * 91.7 + float(i) * 0.618) < 0.34) continue;
        }
        h.solid = true; h.v = v; h.n = -m * vec3(s);
#if DETAIL_MODE > 0
        h.n = face;
#endif
        return h;
    }
    return h;
}
#endif
