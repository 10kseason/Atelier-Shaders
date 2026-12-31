// Loose pieces: rubble, leaves, drops, driven snow and embers. Each one is a small solid with a place, a spin and a colour.
const int FX_PIECES = 532480;
const int FX_LOOSE = 3072;       // the ones nature uses; every effect has 512 of its own after them
const int FX_BITS = 512;
#define PT_CHUNK 1
#define PT_HOT 2
#define PT_LEAF 3
#define PT_DROP 4
#define PT_SNOW 5
#define PT_EMBER 6
#define PT_ROCK 7
#define PT_DUST 8        // grit in a whirlwind, powder off a branch
#define PT_BALL 9        // a clod of snow, or a bubble on lava
#define PT_SEED 10       // dandelion fluff
#define PT_BUG 11        // butterfly
#define PT_FLY 12        // dragonfly
#define PT_BIRD 13
#define PT_FISH 14
#define PT_GNAT 15
bool fxRod(int type) { return type == PT_DROP || type == PT_SNOW || type == PT_EMBER || type == PT_DUST || type == PT_GNAT; }
float fxFlap(int type, float age, int i) {                                        // how far the wings are up
    float t = age + float(i % 61) * 0.37;
    if (type == PT_BIRD) { float glide = smoothstep(-0.2, 0.5, sin(t * 0.9)); return 0.10 + (0.62 * sin(t * 13.0)) * glide; }
    if (type == PT_FLY) return 0.08 + 0.16 * sin(t * 90.0);
    float rest = smoothstep(0.55, 0.85, sin(t * 0.55));                           // now and then it only fans them
    return mix(0.35 + 0.95 * sin(t * 24.0), 0.85 + 0.55 * sin(t * 2.6), rest);
}
struct Piece { vec3 p; vec3 v; vec4 q; vec3 w; int type; uint rgb; float size; float left; float age; float rest; float open; };
int fxPieceAt(int i) { return FX_PIECES + i * 16; }
vec4 fxTurnBy(vec4 a, vec4 b) { return vec4(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz)); }
mat3 fxPose(vec4 q) {
    vec3 a = q.xyz * 2.0, x = q.x * a, y = q.y * a, w = q.w * a;
    return mat3(1.0 - y.y - q.z * a.z, x.y + w.z, x.z - w.y, x.y - w.z, 1.0 - x.x - q.z * a.z, y.z + w.x, x.z + w.y, y.z - w.x, 1.0 - x.x - y.y);
}
vec3 fxSides(int i) { return vec3(0.62, 0.50, 0.55) + vec3(0.38, 0.50, 0.45) * fract(vec3(0.7549, 0.5698, 0.3247) * float(i % 997 + 1)); }   // no two chunks alike
Piece fxPiece2(int i) {
    int s = fxPieceAt(i);
    Piece k;
    k.p = fxFromCamera(fxGet3(s)); k.v = fxGet3(s + 3);
    k.q = vec4(fxGet3(s + 6), fxGet(s + 9));
    vec2 a = unpackHalf2x16(fxGetU(s + 10)), b = unpackHalf2x16(fxGetU(s + 11)), c = unpackHalf2x16(fxGetU(s + 12)), d = unpackHalf2x16(fxGetU(s + 14));
    k.w = vec3(a, b.x); k.open = b.y; k.age = c.x; k.rest = c.y; k.size = d.x; k.left = d.y;
    uint m = fxGetU(s + 13);
    k.type = int(m >> 24); k.rgb = m & 0xFFFFFFu;
    return k;
}
#ifdef FX_WRITER
void fxKeep(int i, Piece k, uint tag) {
    int s = fxPieceAt(i);
    fxPut3(s, mod(k.p + mod(cameraPosition, 256.0), 256.0)); fxPut3(s + 3, k.v);
    fxPut3(s + 6, k.q.xyz); fxPut(s + 9, k.q.w);
    fxPutU(s + 10, packHalf2x16(k.w.xy)); fxPutU(s + 11, packHalf2x16(vec2(k.w.z, k.open))); fxPutU(s + 12, packHalf2x16(vec2(k.age, k.rest)));
    fxPutU(s + 13, uint(k.type) << 24 | k.rgb); fxPutU(s + 14, packHalf2x16(vec2(k.size, k.left)));
    fxPutU(s + 15, tag);
}
#endif
#ifdef FX_PIECE_SHADE
#if LEAF_ART == 1
#include "/lib/leaf_art.glsl"
#endif
// What the ray through this pixel meets, and its colour. a is how much of the scene it hides.
vec4 fxPieceSeen(vec3 dir, float dist, ivec2 px, out float t) {
    t = 1e6;
    uint seen = texelFetch(fxMatter, px, 0).r;
    if (seen == 0u) return vec4(0.0);
    int i = int(seen & 65535u) - 1;
    Piece k = fxPiece2(i);
    float grown = min(1.0, min(k.age * 14.0, k.left * 2.5)), size = k.size * grown;
    vec3 n, base = fxLinear(k.rgb);
    float cover = 1.0, glow = 0.0, thin = 0.0, px3 = 2.0 / (gbufferProjection[1][1] * viewHeight);
    if (k.type == PT_CHUNK || k.type == PT_HOT || k.type == PT_ROCK) {
        mat3 m = fxPose(k.q);
        vec3 half3 = fxSides(i) * size, o = -k.p * m, d = dir * m;
        d = mix(d, vec3(1e-5), lessThan(abs(d), vec3(1e-5)));
        vec3 a = (-half3 - o) / d, b = (half3 - o) / d, lo = min(a, b), hi = max(a, b);
        float t0 = max(lo.x, max(lo.y, lo.z)), t1 = min(hi.x, min(hi.y, hi.z));
        if (t0 > t1 || t0 < 0.02) return vec4(0.0);
        t = t0;
        vec3 face = vec3(equal(lo, vec3(t0))) * -sign(d), q = o + d * t0;
        n = m * normalize(face);
        vec3 texel = floor(q * 16.0 + 0.01) + float(i) * 3.0;                      // the same coarse grain as the blocks it came from
        base *= 0.74 + 0.46 * hash13(texel + face * 7.0);
        if (k.type != PT_CHUNK) {
            float vein = hash13(texel * 1.7 + 5.0), heat = k.type == PT_ROCK ? 1.0 : exp(-k.age * 0.55);
            glow = heat * (0.25 + 1.6 * step(0.45, vein)) * 5.5; base *= 0.35;
        }
    } else if (k.type == PT_LEAF) {
        mat3 m = fxPose(k.q);
        vec3 o = -k.p * m, d = dir * m;
        if (abs(d.y) < 0.02) return vec4(0.0);
        t = -o.y / d.y;
        vec2 q = (o + d * t).xz / size;
        // Four outlines: a pointed oval, a rounder one with a stalk, a lobed one, and a petal with a notch.
        int shape = (k.rgb & 255u) * 20u > ((k.rgb >> 8) & 255u) * 19u ? 3 : i % 3;
        float round2 = sqrt(max(1.0 - q.y * q.y, 0.0)), wide = 0.62 * (1.0 - q.y * q.y) * (1.0 + 0.35 * q.y);
        if (shape == 1) wide = q.y < -0.62 ? 0.045 : 0.70 * sqrt(max(1.0 - sq((q.y - 0.19) / 0.81), 0.0)) * (1.0 - 0.28 * q.y);
        if (shape == 3) wide = 0.80 * round2 * (0.80 + 0.30 * q.y) * step(q.y, 0.96 - 0.40 * exp(-abs(q.x) * 6.0));
#if LEAF_ART == 1
        if (shape != 3) {
            vec3 detail; vec2 slope; float see; uint red = k.rgb >> 16, green = k.rgb >> 8 & 255u;
            cover = max(abs(q.x), abs(q.y)) > 1.0 || t < 0.05 ? 0.0 : leafArt(q, i, t * px3 / (size * max(abs(dot(dir, m[1])), 0.12)), red > green + 12u && i % 3 != 0, detail, slope, see);
            if (cover < 0.05) return vec4(0.0);
            n = normalize(m * vec3(q.x * 0.55 - slope.x * 0.8, 1.0, q.y * 0.45 - slope.y * 0.8)) * -sign(d.y);
            base *= detail; thin = 0.25 + 0.55 * see;
        } else {
#endif
        bool out2 = abs(q.x) > wide;
        if (shape == 2) {
            float a = atan(q.x, q.y + 0.12), r = length(vec2(q.x, q.y + 0.12)), lobe = abs(cos(a * 2.5));
            out2 = r > (0.42 + 0.50 * lobe) * (0.80 + 0.20 * cos(a)) && !(abs(q.x) < 0.04 && q.y < 0.0);
        }
        if (t < 0.05 || abs(q.y) > 1.0 || out2) return vec4(0.0);
        n = normalize(m * vec3(q.x * 0.85, 1.0, q.y * 0.45)) * -sign(d.y);        // slightly curled
        float rib = min(abs(q.x), abs(fract(q.y * 3.0 - abs(q.x) * 1.5) - 0.5) * 0.35 + 0.02);
        if (shape == 3) rib = 0.03 + 0.05 * sat(q.y + 0.6);
        base *= mix(0.72, 1.08, smoothstep(0.0, 0.07, rib));
        thin = 0.55;
#if LEAF_ART == 1
        }
#endif
    } else if (k.type == PT_BALL) {
        float b = dot(k.p, dir), c = b * b - dot(k.p, k.p) + size * size;
        if (c < 0.0) return vec4(0.0);
        t = b - sqrt(c);
        if (t < 0.05) return vec4(0.0);
        n = (dir * t - k.p) / size;
        float lump = hash13(floor((n + 2.0) * 5.0) + float(i));
        cover = sat((size - sqrt(max(dot(k.p, k.p) - b * b, 0.0))) / (t * px3) + 0.5);
        if ((k.rgb >> 16) > (k.rgb & 255u) + 60u) { glow = (1.4 + 3.2 * sq(sat(-dot(n, dir))) * (0.6 + 0.4 * lump)) * 1.6; base *= 0.4; }
        else { n = normalize(n + (lump - 0.5) * 0.7); base *= 0.86 + 0.16 * lump; thin = 0.35; }
    } else if (k.type == PT_SEED) {                                                // a tuft of hairs on a stalk
        t = dot(k.p, dir);
        if (t < 0.12) return vec4(0.0);
        vec3 x = normalize(cross(dir, fxPose(k.q)[1]) + vec3(1e-4, 0.0, 0.0)), y = cross(x, dir), way = dir * t - k.p;
        vec2 q = vec2(dot(way, x), dot(way, y)) / size;
        float px2 = t * px3 / size, a = atan(q.x, q.y), r = length(q), hair = abs(fract(a * 3.5) - 0.5) * r / 3.5;
        float tuft = r < 1.0 && abs(a) < 1.75 ? sat(1.0 - (hair - 0.008) / max(px2, 0.030)) * (0.35 + 0.65 * r) + 0.20 * smoothstep(0.55, 0.95, r) : 0.0;
        float stalk = q.y < 0.0 && q.y > -1.0 ? sat(1.0 - (abs(q.x) - 0.015 - 0.07 * smoothstep(-0.72, -0.86, q.y)) / max(px2, 0.02)) : 0.0;
        cover = max(tuft * 0.85, stalk);
        if (cover < 0.03) return vec4(0.0);
        if (stalk > tuft) base *= vec3(0.55, 0.42, 0.28);
        n = normalize(way / size - dir * 0.8); thin = 0.85;
    } else if (k.type >= PT_BUG && k.type <= PT_FISH) {                            // small animals: a body and a pair of wings, seen in their own frame
        mat3 m = fxPose(k.q);
        vec3 o = -k.p * m / size, d = dir * m / size;
        float px2 = length(k.p) * px3 / size, best = 1e6;
        cover = 0.0; n = vec3(0.0, 1.0, 0.0);
        if (k.type != PT_FISH) {
            float up = fxFlap(k.type, k.age, i);
            for (int s = -1; s < 2; s += 2) {
                vec3 u = vec3(float(s) * cos(up), sin(up), 0.0), wn = vec3(-float(s) * sin(up), cos(up), 0.0);
                float den = dot(d, wn), at = -dot(o, wn) / (abs(den) < 1e-5 ? 1e-5 : den);
                if (at < 0.1 || at > best) continue;
                vec3 q = o + d * at;
                float x = dot(q, u), y = q.z, in2;
                if (k.type == PT_BUG) in2 = max(1.0 - length((vec2(x, y) - vec2(0.50, 0.34)) / vec2(0.54, 0.44)), 1.0 - length((vec2(x, y) - vec2(0.36, -0.36)) / vec2(0.40, 0.38))) * 0.42;
                else if (k.type == PT_FLY) in2 = min(max(0.095 - abs(y - 0.20 - 0.10 * x), 0.115 - abs(y + 0.10 + 0.14 * x)), 1.0 - x);
                else in2 = min(0.27 * (1.0 - 0.72 * x) - abs(y - 0.10 + 0.34 * x * x), 1.0 - x);                     // swept back towards the tips
                float a = sat(in2 / max(px2, 0.01) + 0.5) * step(0.0, x);
                if (k.type == PT_FLY) a *= 0.40;
                if (a < 0.03) continue;
                best = at; cover = a; n = m * wn * -sign(den); thin = k.type == PT_BIRD ? 0.15 : 0.65;
                if (k.type == PT_BUG) base = fxLinear(k.rgb) * mix(0.10, 1.0, smoothstep(0.02, 0.09, in2)) * (0.75 + 0.35 * step(0.3, fract(atan(y, x + 0.05) * 2.2)));
                else if (k.type == PT_FLY) base = vec3(0.75, 0.84, 0.88);
                else base = fxLinear(k.rgb) * (0.75 + 0.5 * step(0.72, x));
            }
        }
        // The body: a line with some thickness along z.
        float front = k.type == PT_BUG ? 0.45 : k.type == PT_FLY ? 0.42 : k.type == PT_BIRD ? 0.50 : 0.72, back = k.type == PT_BUG ? -0.50 : k.type == PT_FLY ? -1.15 : k.type == PT_BIRD ? -0.62 : -0.72;
        float fat = k.type == PT_BUG ? 0.055 : k.type == PT_FLY ? 0.052 : k.type == PT_BIRD ? 0.13 : 0.26, dd = dot(d, d), od = dot(o, d);
        float along = clamp((o.z - d.z * od / dd) / max(1.0 - d.z * d.z / dd, 1e-3), back, front), at = (along * d.z - od) / dd;
        vec3 off = o + d * at - vec3(0.0, 0.0, along);
        if (k.type == PT_FISH) off.x *= 1.7;                                       // flat sided
        float s = (along - back) / (front - back), r = fat * (k.type == PT_FLY ? (s > 0.72 ? 1.5 : 0.62) : k.type == PT_BIRD ? 0.35 + 1.1 * sqrt(max(s * (1.0 - s * s * 0.75), 0.0)) : 0.25 + 1.5 * sqrt(max(s * (1.0 - s), 0.0)));
        float a = sat((r - length(off)) / max(px2, 0.01) + 0.5);
        if (a > 0.1 && at > 0.05 && at < best + 0.2) {
            best = at; cover = max(cover, a); n = m * normalize(off - normalize(d) * 0.35 * r); thin = 0.0;
            vec3 own = fxLinear(k.rgb);
            base = k.type == PT_BUG ? vec3(0.03, 0.025, 0.02) : k.type == PT_FLY ? own * (0.55 + 0.6 * step(0.5, fract(s * 9.0))) : k.type == PT_BIRD ? own * mix(1.0, 1.6, step(off.y, 0.0))
                 : mix(own, vec3(0.72, 0.74, 0.72), smoothstep(0.05, -0.12, off.y)) * (0.85 + 0.3 * step(0.5, fract(s * 7.0 + off.y * 3.0)));
        }
        if (k.type == PT_FISH || k.type == PT_BIRD) {                              // the tail
            bool fish = k.type == PT_FISH;
            float den = fish ? d.x : d.y, at2 = -(fish ? o.x : o.y) / (abs(den) < 1e-5 ? 1e-5 : den);
            vec3 q = o + d * at2;
            float z = back + 0.12 - q.z, w = abs(fish ? q.y : q.x), in2 = min((fish ? 0.05 + 0.85 * z : 0.06 + 0.34 * z) - w, min(z, (fish ? 0.42 : 0.40) - z + (fish ? w * 0.35 : -w * 0.5)));
            float a2 = sat(in2 / max(px2, 0.01) + 0.5);
            if (at2 > 0.05 && at2 < best && a2 > 0.1 && a2 > cover * 0.5) { best = at2; cover = max(cover, a2); n = m * (fish ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)) * -sign(den); base = fxLinear(k.rgb) * 0.9; thin = 0.3; }
        }
        if (cover < 0.05) return vec4(0.0);
        t = best;
    } else {                                                                       // drops and snow: short rods along their way
        bool sand = k.type == PT_SNOW && (k.rgb & 255u) < 200u;
        vec3 tail = k.v * (sand ? 0.012 : k.type == PT_SNOW ? 0.030 : k.type == PT_DROP ? 0.016 : 0.020), mid = k.p - tail * 0.5;
        float len = max(length(tail), 1e-3), s1 = dot(tail / len, dir), den = max(1.0 - s1 * s1, 1e-3);
        float along = clamp((s1 * dot(k.p, dir) - dot(k.p, tail / len)) / den, -len, 0.0);
        vec3 c = k.p + tail / len * along;
        t = dot(c, dir);
        float off = length(c - dir * t), px2 = t * 2.0 / (gbufferProjection[1][1] * viewHeight), r = max(size, px2 * 0.55);
        if (t < 0.12 || off > r + px2 * 0.5) return vec4(0.0);
        cover = sat((r - off) / px2 + 0.5) * min(size / r, 1.0);
        n = normalize(-dir + (dir * t - c) / r);
        if (k.type == PT_DROP) cover *= 0.80; else if (k.type == PT_DUST) { cover *= 0.75; thin = 0.4; } else if (k.type == PT_GNAT) { thin = 0.9; cover *= 0.85; } else if (k.type == PT_SNOW) { cover *= (sand ? 0.42 : 0.62) * smoothstep(0.4, 2.0, t); thin = 0.6; }
        else { glow = 26.0 * sq(sat(k.left / (k.left + k.age))) * (0.7 + 0.3 * sin(k.age * 31.0 + float(i))); cover = 1.0; }
    }
    if (t > dist) return vec4(0.0);
    vec3 p = dir * t, clip = shadowClip(p + n * 0.04) - vec3(0.0, 0.0, 0.0003);
    float ndl = dot(n, L), sun1 = mix(shadowTap(clip), 1.0, shadowEdge(p));
    vec3 light = direct * sun1 * (sat(ndl) * (1.0 - 0.4 * thin) + thin * (0.30 + 0.45 * sat(-ndl) + 0.5 * pow(sat(dot(dir, L)), 5.0)));
    light += ambient * mix(0.12, 1.0, k.open) * (0.72 + 0.28 * n.y);
    vec3 g = toGrid(p);
    if (gridEdge(g) > 0.0) light += lampCurve(lampFetch(g + n * 0.4)) * gridEdge(g);
    FxLamps lamps = fxLamps();
    for (int j = 0; j < lamps.count; j++) {
        vec3 way = lamps.at[j] - p;
        light += lamps.colour[j] * fxFar(dot(way, way)) * (thin + (1.0 - thin) * sat(dot(n, normalize(way)) * 0.8 + 0.2));
    }
    if (k.type == PT_DROP) {                                                       // water: mostly what it mirrors
        vec3 r = reflect(dir, n);
        vec3 sky = textureLod(colortex7, fxSkyUv(vec3(r.x, abs(r.y), r.z)), 0.0).rgb * mix(0.15, 1.0, k.open);
        return vec4(light * 0.42 + sky * 0.75 + direct * sun1 * pow(sat(dot(r, L)), 60.0) * 6.0, cover);
    }
    if (k.type == PT_BIRD) { float haze = 1.0 - exp(-t * 0.0016); return vec4(mix(base * light, textureLod(colortex7, fxSkyUv(dir), 0.0).rgb, haze), cover); }
    vec3 colour = base * light + mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.55, 0.16), sat(glow * 0.12)) * glow;
    return vec4(colour, cover);
}
#endif
