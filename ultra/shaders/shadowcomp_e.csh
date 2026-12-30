#version 430 compatibility
// Effects 5 of 6: moves the loose pieces, lets nature drop new ones, and notes which pixels each one covers.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#include "/lib/palette.glsl"
#define FX_WRITER
#define FX_COLLIDE
#include "/lib/fx.glsl"
#include "/lib/fx_pieces.glsl"
layout(local_size_x = 64) in;
const ivec3 workGroups = ivec3(112, 1, 1);                                        // 3072 for nature, 8 x 512 for effects
layout(r32ui) uniform uimage2D fxMatterImg, fxShadeImg;
uniform vec3 relativeEyePosition;
uniform int biome_precipitation;
uniform float thunderStrength;
float gust(vec3 p) { return windGust(p.xz + cameraPosition.xz); }
vec3 breeze(vec3 p) { return fxWind(frameTimeCounter) * (0.9 + 4.4 * sq(gust(p)) + 2.0 * rainStrength); }
vec3 stormWind(vec3 p) {
    float t = frameTimeCounter;
    return vec3(10.5, 0.0, 4.6) * (0.75 + 0.35 * sin(t * 0.9 + p.z * 0.11) + 0.15 * sin(t * 2.3 + p.x * 0.2));
}
uint tone(uint rgb, float by) { vec3 c = vec3((rgb >> 16) & 255u, (rgb >> 8) & 255u, rgb & 255u) * by; uvec3 q = uvec3(clamp(c, vec3(0.0), vec3(255.0))); return q.r << 16 | q.g << 8 | q.b; }
bool skyOver(vec3 p, float high) { return !fxTrace(p, vec3(0.02, 1.0, 0.01), high, FX_DRY).hit; }
vec4 anyPose(vec4 r) { vec4 q = r * 2.0 - 1.0; return dot(q, q) < 0.01 ? vec4(0.0, 0.0, 0.0, 1.0) : normalize(q); }
void lean(inout vec4 q, vec3 from, vec3 to, float by) {                           // turns a direction of the body towards another
    vec3 c = cross(from, to);
    q = normalize(fxTurnBy(normalize(vec4(c * 0.5 * by, 1.0)), q));
}

vec4 heading(vec3 z, vec3 up) {                                                  // a body that looks along z
    vec3 x = normalize(cross(up, z) + vec3(1e-4, 0.0, 0.0)), y = cross(z, x);
    float w = 1.0 + x.x + y.y + z.z;
    if (w > 0.05) return normalize(vec4(y.z - z.y, z.x - x.z, x.y - y.x, w));
    if (x.x > y.y && x.x > z.z) return normalize(vec4(1.0 + x.x - y.y - z.z, x.y + y.x, z.x + x.z, y.z - z.y));
    if (y.y > z.z) return normalize(vec4(x.y + y.x, 1.0 + y.y - x.x - z.z, y.z + z.y, z.x - x.z));
    return normalize(vec4(z.x + x.z, y.z + z.y, 1.0 + z.z - x.x - y.y, x.y - y.x));
}

// ---- pieces that belong to an effect
bool bear(int e, int i, uint serial, float age, out Piece k) {
    int a = fxEmitter(e), kind = fxKind(e);
    float power = fxGet(a + FE_POWER), size = sqrt(power), last = fxGet(a + FE_LAST), flight = fxGet(a + FE_FLIGHT);
    vec4 r = fxRandom(i, e + 90, serial), q = fxRandom(i, e + 91, serial), u = fxRandom(i, e + 92, serial);
    vec3 n = fxGet3(a + FE_NORMAL), origin = fxOrigin(e);
    mat3 frame = fxFrame(n);
    float turn = r.x * 2.0 * PI, up = r.y * 2.0 - 1.0;
    vec3 round3 = vec3(cos(turn), 0.0, sin(turn)), ball = vec3(round3.x * sqrt(1.0 - up * up), up, round3.z * sqrt(1.0 - up * up));
    uint skin = fxGetU(a + FE_SKIN);
    k.type = PT_CHUNK; k.rgb = tone(skin, 0.75 + 0.5 * u.x);
    k.q = anyPose(u); k.w = (q.xyz - 0.5) * 22.0; k.age = 0.0; k.rest = 0.0; k.open = 1.0;
    float due = 0.0;
    if (kind == FK_SHATTER) {
        if (i >= 260) return false;
        vec2 at = r.zw - 0.5;
        k.p = origin + frame * vec3(at.x, 0.10 + 0.12 * q.w, at.y) * 1.02;
        k.v = frame * vec3(at.x * 5.0, mix(1.0, 6.5, q.x * q.x), at.y * 5.0) * size + vec3(0.0, 1.6 * q.y, 0.0) + ball * 0.9;
        k.size = (0.032 + 0.150 * pow(q.z, 2.4)) * size; k.left = 5.0 + 3.0 * u.y;
    } else if (kind == FK_METEOR) {
        if (i >= 240) return false;
        if (i == 0) { due = 0.0; k.type = PT_ROCK; k.rgb = 0x4A403Au; k.size = 0.62 * size; k.p = origin + fxGet3(a + FE_FROM); k.v = vec3(0.0); k.left = flight; k.w = vec3(5.0, 3.0, 4.0); }
        else {
            due = flight + 0.02 * r.w;
            if (age < due) return false;
            float high = mix(0.35, 1.0, r.y);
            k.p = origin + frame * (round3 * 1.7 * sqrt(r.z) + vec3(0.0, 0.25, 0.0)) * size;
            k.v = frame * (round3 * sqrt(1.0 - high * high) + vec3(0.0, high, 0.0)) * mix(4.0, 15.0, q.x) * size;
            k.size = (0.05 + 0.20 * pow(q.z, 3.0)) * size; k.left = 6.0 + 4.0 * u.y;
            if (i % 3 == 0) { k.type = PT_HOT; k.rgb = 0x3A322Eu; }
        }
    } else if (kind == FK_ERUPTION) {
        if (i >= 130) return false;
        due = last * r.w;
        if (age < due) return false;
        k.p = origin + n * 0.3; k.type = PT_HOT; k.rgb = 0x3A302Au;
        k.v = frame * vec3(round3.x * 0.38 * q.w, 1.0, round3.z * 0.38 * q.w) * mix(6.0, 12.5, q.x) * size;
        k.size = (0.035 + 0.10 * q.z * q.z) * size; k.left = 3.5 + 3.0 * u.y;
    } else if (kind == FK_LEVITATE) {
        if (i >= 170) return false;
        due = 0.1 + 1.1 * r.w;
        if (age < due) return false;
        k.p = origin + frame * (round3 * 2.7 * sqrt(r.z) * size + vec3(0.0, 0.3, 0.0));
        FxHit h = fxTrace(k.p + n * 0.8, -n, 3.2, FX_DRY);
        if (h.hit && h.t > 0.0) { k.p += n * (0.8 - h.t + 0.03); uint v = fxBlock(ivec3(floor(toGrid(k.p - n * 0.4)))) & 0xFFFFFFu; if (v != 0u) k.rgb = tone(v, 0.75 + 0.5 * u.x); }
        k.v = n * 0.4; k.w *= 0.12;
        k.size = (0.045 + 0.17 * pow(q.z, 2.5)) * size; k.left = last + 6.5 + 1.5 * u.y - due;
    } else if (kind == FK_SPLASH) {
        if (i >= 500) return false;
        due = 0.10 * r.w * step(0.7, r.z);
        if (age < due) return false;
        float jet = step(0.80, q.w);
        k.p = origin + frame * (round3 * mix(0.55, 0.08, jet) * size);
        k.v = frame * (round3 * mix(mix(1.5, 3.8, q.x), 0.7 * q.x, jet) + vec3(0.0, mix(mix(2.4, 6.2, q.y * q.y), mix(4.0, 8.8, q.y), jet), 0.0)) * size;
        k.type = PT_DROP; k.rgb = 0xBFD8E8u; k.size = (0.013 + 0.050 * pow(q.z, 3.0)) * size; k.left = 2.4;
    } else if (kind == FK_LEAVES) {
        if (i >= 420) return false;
        due = 0.5 * r.w;
        if (age < due) return false;
        const uint fall[5] = uint[5](0xC9561Fu, 0xDB8F22u, 0xA93A1Cu, 0xCDAA2Fu, 0x8C5A2Bu);
        uint hue = fxGetU(a + FE_HUE);
        k.p = origin + round3 * 1.9 * sqrt(r.z) * size + vec3(0.0, 0.2 + 0.7 * q.w, 0.0);
        k.v = vec3(-round3.z, 0.0, round3.x) * 5.5 + vec3(0.0, mix(3.0, 8.5, q.x), 0.0) - round3 * 1.4;
        vec3 c = toSrgb(fxTint(kind, max(hue, 1u)) * 0.6);
        k.type = PT_LEAF; k.rgb = tone(hue > 0u ? uint(c.r * 255.0) << 16 | uint(c.g * 255.0) << 8 | uint(c.b * 255.0) : fall[i % 5], 0.75 + 0.45 * u.x);
        k.size = 0.070 + 0.055 * q.z; k.left = 7.0 + 5.0 * u.y;
    } else return false;
    return age - due < 1.0;                                                        // a late start would pop in half way
}

// ---- pieces nature drops by itself
const ivec3 SIDES[4] = ivec3[4](ivec3(1, 0, 0), ivec3(-1, 0, 0), ivec3(0, 0, 1), ivec3(0, 0, -1));
// The sixth pass counted the places last frame. The more there are, the more comes loose.
float places(int sort) { return float(min(fxGetU(FX_COUNT + sort * 2 + 1 - (frameCounter & 1)), 4000u)); }
bool pick(int sort, float r, out vec3 low, out uint v) {
    uint at = 0u;
    for (int j = 0; j < 64 && at >> 24 != 1u; j++) at = fxGetU(FX_PLACE + (1 - (frameCounter & 1)) * 512 + sort * 64 + ((int(r * 63.99) + j) & 63));   // few places leave gaps
    if (at >> 24 != 1u) return false;
    at = fxUnshuffle(at, uint(frameCounter) - 1u);
    low = fxFromCamera(vec3(at & 255u, (at >> 8) & 255u, (at >> 16) & 255u) + 0.5) - 0.5;
    v = fxBlock(ivec3(floor(toGrid(low + 0.5))));
    return true;
}
bool plain(uint v, uint kind) { return voxLevel(v) == 0u && voxKind(v) == kind && !voxWater(v); }
// Leaves, embers, spray and what a storm drives along.
bool shed(int i, vec4 r, vec4 q, vec4 u, inout Piece k) {
    float snow = fxGet(FX_STORM), sand = fxGet(FX_SANDY), dt = fxStep();
    vec3 low; uint v;
    if (i >= 1200) {
        float storm = max(snow, sand);
        if (storm < 0.05 || r.x > dt * 3.0 * storm || q.w > storm) return false;
        k.p = vec3((r.y * 2.0 - 1.0) * 12.0 - 6.0, r.z * 11.0 - 3.0, (r.w * 2.0 - 1.0) * 12.0 - 2.5);
        if (sand > snow && k.p.y > -0.5 && q.z < 0.6) k.p.y = -1.6 + 1.8 * q.z;      // sand keeps low
        if (fxSolid(k.p) || !skyOver(k.p, 24.0)) return false;
        k.v = stormWind(k.p); k.type = PT_SNOW; k.rgb = sand > snow ? tone(0xD8B67Cu, 0.75 + 0.35 * u.x) : 0xF4F8FFu; k.size = (0.010 + 0.014 * q.x) * (sand > snow ? 0.7 : 1.0); k.left = 1.0 + 1.2 * q.y;
        return true;
    }
    int sort = i < (FX_LEAVES > 1 ? 800 : 500) ? FN_LEAF : i < 900 ? FN_LAVA : FN_FALL, slots = i < 900 ? 400 : 300;
    if (sort == FN_LEAF && FX_LEAVES == 0) return false;
    float many = places(sort);
    if (many < 1.0 || r.x > dt * many * (sort == FN_LEAF ? 1.7 : sort == FN_LAVA ? 1.1 : 110.0) / float(slots) || !pick(sort, q.w, low, v)) return false;
    if (sort == FN_LAVA) {
        if (!voxLava(v)) return false;
        if (u.y < 0.16) {                                                          // a bubble that swells and bursts
            k.p = low + vec3(0.15 + 0.7 * r.y, 0.94, 0.15 + 0.7 * r.z); k.v = vec3(0.0);
            k.type = PT_BALL; k.rgb = 0xF06018u; k.size = 0.02; k.left = 1.1 + 0.9 * u.x;
            return true;
        }
        k.p = low + vec3(r.y, 1.02, r.z); k.v = vec3((q.y - 0.5) * 0.8, 0.8 + 2.4 * r.w * r.w, (q.z - 0.5) * 0.8);
        k.type = PT_EMBER; k.rgb = 0xFF7020u; k.size = 0.011 + 0.015 * u.w; k.left = 1.4 + 2.4 * u.x;
        return true;
    }
    if (sort == FN_FALL) {                                                         // the foot of a waterfall throws drops
        ivec3 c = ivec3(floor(toGrid(low + 0.5))), d = SIDES[0];
        for (int j = 0; j < 4; j++) { d = SIDES[(int(q.x * 3.99) + j) & 3]; if (voxWater(fxBlock(c + d + ivec3(0, 1, 0)))) break; }
        vec3 away = -vec3(d), along = vec3(d.z, 0.0, d.x);
        k.p = low + 0.5 - away * 0.42 + along * (r.y - 0.5) + vec3(0.0, -0.42, 0.0);
        k.v = away * mix(0.2, 2.8, q.y) + vec3(0.0, mix(0.8, 4.4, q.z * q.z), 0.0) + along * (r.w - 0.5) * 2.4;
        k.type = PT_DROP; k.rgb = 0xBFD8E8u; k.size = 0.008 + 0.022 * u.x * u.x; k.left = 1.4;
        return true;
    }
    if (voxPartial(v) || !plain(v, 2u)) return false;
    vec3 rgb = vec3((v >> 16) & 255u, (v >> 8) & 255u, v & 255u) / 255.0;
    float warm = smoothstep(-0.02, 0.10, rgb.r - rgb.g * 0.93);                    // blossom and autumn leaves let go, green ones seldom do
    bool petal = rgb.b > rgb.g * 0.95 && rgb.r > rgb.g;
    if (q.x > (0.05 + (petal ? 1.05 : 0.60) * warm) * (0.25 + 1.25 * gust(low) + 0.5 * rainStrength)) return false;
    k.p = low + vec3(r.y, -0.06, r.z); k.v = breeze(k.p) * 0.5; k.type = PT_LEAF;
    k.rgb = tone(v & 0xFFFFFFu, 0.95 + 0.40 * u.x); k.size = petal ? 0.052 + 0.028 * q.y : 0.060 + 0.045 * q.y;
    k.left = 9.0 + 9.0 * u.y;
    return true;
}
// Seeds, animals, drops off roofs and branches, and the grit of a whirlwind.
bool found(int i, out Piece k) {
    float dt = fxStep(), sunY = sunDirection().y;
    uint f = uint(frameCounter) + uint(frameTimeCounter * 1000.0) * 4096u;             // never the same twice
    vec4 r = fxRandom(i, 200, f), q = fxRandom(i, 201, f), u = fxRandom(i, 202, f);
    vec3 low; uint v;
    k.q = anyPose(u); k.w = vec3(0.0); k.v = vec3(0.0); k.age = 0.0; k.rest = 0.0; k.open = 1.0;
    if (i < 2048) return shed(i, r, q, u, k);
    bool fair = realSky() && rainStrength < 0.15 && sunY > 0.08;
    if (i < 2304) {                                                                // dandelion fluff, let go by a gust
        if (FX_SEEDS == 0 || !fair || r.x > dt * 0.30 * sat(places(FN_PLANT) / 120.0) || !pick(FN_PLANT, q.w, low, v) || !plain(v, 3u) || length(low.xz) > 6.0 + 18.0 * r.w) return false;
        if (q.x > smoothstep(0.25, 0.80, gust(low))) return false;
        k.p = low + vec3(r.y, 0.75, r.z); k.v = breeze(k.p) * 0.5 + vec3(0.0, 0.9, 0.0);
        k.type = PT_SEED; k.rgb = 0xF6F4ECu; k.size = 0.046 + 0.020 * q.y; k.left = 12.0 + 11.0 * u.y;
        return true;
    }
    if (i < 2360) {                                                                // butterflies over plants, dragonflies over water
        bool fly = i >= 2344;
        int sort = fly ? FN_POOL : FN_PLANT;
        if (FX_LIFE == 0 || !fair || r.x > dt * (fly ? 0.030 : 0.20) * sat(places(sort) / (fly ? 40.0 : 90.0)) || !pick(sort, q.w, low, v)) return false;
        if (fly ? !voxWater(v) : !plain(v, 3u)) return false;
        vec3 rgb = vec3((v >> 16) & 255u, (v >> 8) & 255u, v & 255u);
        if (!fly && rgb.g > max(rgb.r, rgb.b) * 1.05 && q.x > 0.35) return false;    // they like flowers better than grass
        k.p = low + vec3(r.y, fly ? 1.5 : 1.0, r.z);
        if (fxSolid(k.p) || !fly && length(k.p.xz) > 4.0 + 12.0 * r.w) return false;   // near enough to be seen
        k.v = vec3(q.y - 0.5, 0.3, q.z - 0.5); k.w = vec3(0.0, -0.4, 0.0);
        const uint wings[5] = uint[5](0xF4D23Cu, 0xF5F2E6u, 0xE8781Eu, 0x4E8CE8u, 0xF0B4D2u), bodies[3] = uint[3](0xC83A22u, 0x2E7FB0u, 0x4F9A3Au);
        k.type = fly ? PT_FLY : PT_BUG; k.rgb = fly ? bodies[int(u.x * 2.99)] : wings[int(u.x * 4.99)]; k.size = fly ? 0.18 : 0.135 + 0.045 * u.y; k.left = 25.0 + 25.0 * u.z;
        return true;
    }
    if (i < 2432) {                                                                // midges dance over water at dusk, a swarm at a time
        int g = (i - 2360) / 24;
        vec4 e = fxRandom(g, 210, f);
        if (FX_LIFE == 0 || !realSky() || rainStrength > 0.15 || sunY > 0.42 || sunY < -0.12 || e.x > dt * 0.12 * sat(places(FN_POOL) / 30.0) || !pick(FN_POOL, e.y, low, v) || !voxWater(v)) return false;
        k.p = low + vec3(0.5, 1.7 + 0.8 * e.z, 0.5) + (r.yzw - 0.5) * 0.7;
        if (fxSolid(k.p)) return false;
        k.w = low + vec3(0.5, 1.7 + 0.8 * e.z, 0.5) - k.p;
        k.type = PT_GNAT; k.rgb = 0x6B5A3Cu; k.size = 0.0075 + 0.004 * q.x; k.left = 16.0 + 10.0 * e.w + 3.0 * q.y;
        return true;
    }
    if (i < 2496) {                                                                // a flock of birds crossing the sky
        int g = (i - 2432) / 16, j = (i - 2432) % 16;
        vec4 e = fxRandom(g, 211, f), w = fxRandom(g, 212, f);
        if (FX_LIFE == 0 || !realSky() || sunY < 0.0 || thunderStrength > 0.2 || rainStrength > 0.5 || e.x > dt / 110.0 || j > 4 + int(w.x * 11.99)) return false;
        float turn = e.y * 6.2832;
        vec3 way = vec3(cos(turn), 0.0, sin(turn)), side = vec3(-way.z, 0.0, way.x);
        float rank = float((j + 1) / 2);
        k.p = -way * 88.0 + side * (e.z - 0.5) * 80.0 + vec3(0.0, 18.0 + 18.0 * e.w, 0.0) - way * rank * 2.0 + side * rank * 1.7 * ((j & 1) == 0 ? 1.0 : -1.0) + (r.yzw - 0.5) * 0.7;
        k.v = way * (8.5 + 2.0 * w.y); k.type = PT_BIRD; k.rgb = w.z < 0.6 ? 0x26262Au : 0xE4E6E8u; k.size = 0.66 + 0.12 * q.x; k.left = 22.0;
        return true;
    }
    if (i < 2528) {                                                                // a fish jumps: itself, and seven drops
        int g = (i - 2496) / 8, j = (i - 2496) % 8;
        vec4 e = fxRandom(g, 213, f), w = fxRandom(g, 214, f);
        if (FX_LIFE == 0 || e.x > dt * 0.045 * sat(places(FN_POOL) / 60.0) || !pick(FN_POOL, e.y, low, v) || !voxWater(v)) return false;
        vec3 way = vec3(cos(e.z * 6.2832), 0.0, sin(e.z * 6.2832));
        k.p = low + vec3(0.5, 0.92, 0.5);
        if (j == 0) {
            k.v = way * (1.2 + 0.7 * w.x) + vec3(0.0, 4.6 + 1.5 * w.y, 0.0); k.q = heading(normalize(k.v), vec3(0.0, 1.0, 0.0));
            k.type = PT_FISH; k.rgb = w.z < 0.55 ? 0x5E6E70u : w.z < 0.8 ? 0xD9672Au : 0x8A7A4Au; k.size = 0.23 + 0.12 * w.w; k.left = 3.0;
            if (FX_RINGS > 0) fxRing(k.p, 0.9);
        } else {
            k.v = way * 0.5 + (r.yzw - 0.5) * vec3(2.6, 1.0, 2.6) + vec3(0.0, 1.6 + 2.0 * q.x, 0.0);
            k.type = PT_DROP; k.rgb = 0xBFD8E8u; k.size = 0.018 + 0.028 * q.y * q.y; k.left = 1.4;
        }
        return true;
    }
    bool snows = fxGetU(FX_SNOWY) > 0u && uint(frameCounter) - fxGetU(FX_SNOWY) < 600u && rainStrength > 0.05;
    if (i < 2784) {                                                                // drops gather under leaves and roofs in the wet, and in caves
        if (FX_DRIPS == 0) return false;
        bool leafy = i < 2656, cave = !leafy && realSky() && cameraPosition.y < 56.0 && eyeBrightnessSmooth.y < 40;
        float wet = cave ? 0.10 : snows || biome_precipitation != 1 ? 0.0 : smoothstep(0.03, 0.6, wetness);
        int sort = leafy ? FN_LEAF : FN_EAVE;
        if (r.x > dt * 1.6 * wet * sat(places(sort) / 60.0) || !pick(sort, q.w, low, v) || v == 0u || voxWater(v) || leafy != plain(v, 2u)) return false;
        k.p = low + vec3(r.y, -0.02, r.z);
        if (!leafy && !cave) {                                                     // along the edge the rain runs off
            ivec3 c = ivec3(floor(toGrid(low + 0.5))), d = ivec3(0);
            for (int j = 0; j < 4; j++) { d = SIDES[(int(q.x * 3.99) + j) & 3]; if (fxBlock(c + d) == 0u) break; }
            k.p = low + vec3(0.5, -0.02, 0.5) + vec3(d) * 0.47 + vec3(d.z, 0.0, d.x) * (r.y - 0.5);
        }
        if (voxPartial(v)) {                                                       // the underside of a slab or a stair
            FxHit h = fxTrace(k.p, vec3(0.0, 1.0, 0.0), 1.1, FX_DRY);
            if (!h.hit || h.n.y > -0.5) return false;
            k.p.y += h.t - 0.02;
        }
        k.type = PT_DROP; k.rgb = 0xBFD8E8u; k.size = 0.010 + 0.012 * q.y; k.left = 4.0; k.rest = 0.25 + 0.5 * q.z;       // rest: how long it still hangs
        return true;
    }
    if (i < 2912) {                                                                // snow slides off a branch, a clod and its powder
        int g = (i - 2784) / 8, j = (i - 2784) % 8;
        vec4 e = fxRandom(g, 215, f);
        if (FX_DRIPS == 0 || biome_precipitation != 2 && !snows || rainStrength + wetness < 0.3 || e.x > dt * 0.08 * sat(places(FN_LEAF) / 60.0) || !pick(FN_LEAF, e.y, low, v) || !plain(v, 2u)) return false;
        k.p = low + vec3(0.2 + 0.6 * e.z, -0.08, 0.2 + 0.6 * e.w) + (r.yzw - 0.5) * vec3(0.45, 0.12, 0.45);
        if (j < 3) { k.type = PT_BALL; k.rgb = 0xF2F6FCu; k.size = (0.045 + 0.055 * q.x) * (j == 0 ? 1.3 : 0.8); k.left = 3.0; }
        else { k.type = PT_DUST; k.rgb = 0xF4F8FFu; k.size = 0.007 + 0.010 * q.x; k.left = 1.4 + 1.6 * q.y; k.v = vec3(0.0, -0.6 * q.z, 0.0); }
        return true;
    }
    float power = fxDevilPower();                                                  // grit
    if (power < 0.05 || r.x > dt * 1.3 * power) return false;
    k.p = fxDevilAt() + vec3(cos(r.y * 6.2832), 0.0, sin(r.y * 6.2832)) * (0.3 + 0.9 * r.z) + vec3(0.0, 0.06 + 0.25 * r.w, 0.0);
    if (fxSolid(k.p)) return false;
    k.type = PT_DUST; k.rgb = tone(fxGetU(FX_DEVIL + 7), 0.8 + 0.6 * u.x); k.size = 0.007 + 0.016 * q.x * q.x; k.left = 1.4 + 2.0 * q.y;
    return true;
}

float reachOf(mat3 m, vec3 side, vec3 n) { vec3 k = abs(vec3(dot(m[0], n), dot(m[1], n), dot(m[2], n))); return dot(k, side); }
void tumble(int i, int e, inout Piece k, float dt, vec3 push) {                    // rubble
    bool held = false;
    if (e >= 0 && fxAlive(e) && fxKind(e) == FK_LEVITATE) {
        int a = fxEmitter(e);
        if (fxGet(a + FE_AGE) < fxGet(a + FE_LAST)) {
            vec4 r = fxRandom(i, 95, 1u);
            vec3 n = fxGet3(a + FE_NORMAL), way = k.p - fxOrigin(e), side = way - n * dot(way, n);
            float high = (0.5 + 2.3 * r.x + 0.12 * sin(frameTimeCounter * (0.8 + r.y) + r.z * 6.3)) * sqrt(fxGet(a + FE_POWER));
            k.v += ((n * (high - dot(way, n)) * 5.0 + cross(n, side) * 0.55 - side * 0.05) - k.v * 2.6) * dt;
            k.w += (normalize(r.yzw - 0.5) * 0.9 - k.w) * min(1.4 * dt, 1.0);
            k.rest = 0.0; held = true;
        }
    }
    vec3 side = fxSides(i) * k.size;
    if (k.rest > 0.4) {
        if (dot(push, push) < 1.0 && fxSolid(k.p - vec3(0.0, side.x + side.y + side.z, 0.0) * 0.55 - vec3(0.0, 0.03, 0.0))) return;
        k.rest = 0.0;
    }
    if (!held) k.v.y -= 17.0 * dt;
    if (fxWet(k.p)) k.v *= exp(-3.5 * dt);
    k.v += push * 0.85; k.w += cross(vec3(0.0, 1.0, 0.0), push) * 2.0;
    float left = dt;
    bool touch = false;
    vec3 floor3 = vec3(0.0, 1.0, 0.0);
    for (int j = 0; j < 4 && left > 1e-5; j++) {
        float speed = length(k.v);
        if (speed < 1e-3) break;
        vec3 d = k.v / speed;
        float go = speed * left;
        FxHit h = fxTrace(k.p, d, go + k.size * 1.9, FX_DRY);
        if (!h.hit) { k.p += k.v * left; break; }
        if (dot(h.n, h.n) < 0.5) { fxFree(vec3(0.0), k.p); break; }
        float down = max(-dot(d, h.n), 0.05), gap = h.t * down - reachOf(fxPose(k.q), side, h.n);   // room between the nearest corner and the surface
        if (gap >= go * down) { k.p += k.v * left; break; }
        if (gap < 0.0) k.p += h.n * min(-gap, 2.5 * dt); else { k.p += d * gap / down; left -= left * gap / down / go; }
        float into = -dot(k.v, h.n);
        vec3 along = k.v + h.n * into;
        vec4 r = fxRandom(i, frameCounter & 1023, 3u);
        if (into > 1.1) k.v = along * 0.74 + h.n * into * mix(0.22, 0.42, r.x) + (r.yzw - 0.5) * into * 0.22;
        else { k.v = along * exp(-3.2 * dt); left = min(left, dt * 0.5); }
        k.w = mix(k.w, cross(h.n, along) / max(k.size, 0.02) * 0.9, into > 1.1 ? 0.55 : min(9.0 * dt, 1.0));      // rolls the way it slides
        touch = true; floor3 = h.n;
    }
    k.w *= exp(-(touch ? 2.2 : 0.25) * dt);
    float spin = length(k.w);
    if (spin > 28.0) k.w *= 28.0 / spin;
    k.q = normalize(fxTurnBy(normalize(vec4(k.w * dt * 0.5, 1.0)), k.q));
    if (touch && floor3.y > 0.5) {                                                 // comes to lie on its nearest side
        mat3 m = fxPose(k.q);
        vec3 c = vec3(dot(m[0], floor3), dot(m[1], floor3), dot(m[2], floor3)), b = abs(c);
        vec3 flat3 = b.x > b.y && b.x > b.z ? m[0] * sign(c.x) : (b.y > b.z ? m[1] * sign(c.y) : m[2] * sign(c.z));
        float calm = smoothstep(2.2, 0.3, length(k.v));
        lean(k.q, flat3, floor3, min(16.0 * dt, 1.0) * calm);
        k.w *= exp(-9.0 * calm * dt);
        if (length(k.v) < 0.35 && dot(flat3, floor3) > 0.9995) k.rest += dt;
    }
}
void flutter(int i, inout Piece k, float dt, vec3 push) {                          // leaves and petals
    vec4 r = fxRandom(i, 96, 2u);
    float t = k.age * (1.5 + r.x) + r.y * 6.3;
    if (k.rest > 0.0) {
        k.rest += dt;
        vec3 under = k.p - vec3(0.0, 0.06, 0.0);
        vec3 foot = k.p + relativeEyePosition + vec3(0.0, 1.62, 0.0), step3 = cameraPosition - previousCameraPosition;
        float pace = length(step3.xz) / max(frameTime, 1e-3);
        if (pace > 1.5 && pace < 16.0 && dot(foot.xz, foot.xz) < 0.55 && abs(foot.y) < 0.6 && fxRandom(i, frameCounter, 6u).x < dt * 9.0) push += vec3(step3.x, 0.0, step3.z) / max(frameTime, 1e-3) * 0.30 + vec3(foot.x, 0.0, foot.z) * 1.5;   // kicked up by whoever walks here
        bool lifted = dot(push, push) > 0.15 || gust(k.p) > 0.85 && fxRandom(i, frameCounter, 5u).x < dt * 0.7 * (0.3 + rainStrength);
        if (!lifted && (fxSolid(under) || fxWet(under))) { if (fxWet(under)) k.p += fxWind(frameTimeCounter) * 0.25 * dt; return; }
        k.rest = 0.0; k.v = push + breeze(k.p) * 0.8 + vec3(0.0, lifted ? 1.5 : 0.0, 0.0);
    }
    vec3 aim = breeze(k.p) * (0.8 + 0.4 * r.z) + vec3(sin(t * 1.9), 0.35 * sin(t * 3.7), cos(t * 1.6)) * 0.75 - vec3(0.0, 0.85 + 0.5 * r.w, 0.0);
    k.v += (aim - k.v) * min(dt * 1.9, 1.0) + push * 1.3;
    k.w = vec3(2.6 * sin(t * 1.9 + 0.6), 1.3 * (r.x - 0.5) * 4.0, 2.6 * cos(t * 1.6)) + cross(vec3(0.0, 1.0, 0.0), k.v) * 0.5;
    k.q = normalize(fxTurnBy(normalize(vec4(k.w * dt * 0.5, 1.0)), k.q));
    float speed = length(k.v);
    FxHit h = fxTrace(k.p, k.v / max(speed, 1e-3), speed * dt + 0.02, FX_WATER);
    if (!h.hit) { k.p += k.v * dt; return; }
    if (dot(h.n, h.n) < 0.5) { if (!fxFree(vec3(0.0), k.p)) k.left = 0.0; return; }
    k.p += k.v / max(speed, 1e-3) * max(h.t - 0.015, 0.0);
    if (h.n.y > 0.5) {
        if (FX_RINGS > 0 && fxWet(k.p - vec3(0.0, 0.08, 0.0))) fxRing(k.p, 0.45);
        vec3 up = fxPose(k.q)[1];
        lean(k.q, up * (up.y < 0.0 ? -1.0 : 1.0), normalize(h.n + (r.xyz - 0.5) * 0.24), 1.0);
        lean(k.q, fxPose(k.q)[1] * (up.y < 0.0 ? -1.0 : 1.0), normalize(h.n + (r.xyz - 0.5) * 0.24), 1.0);
        k.v = vec3(0.0); k.rest = 0.01;
    } else k.v += h.n * -dot(k.v, h.n) * 1.05;
}

void live(int i, inout Piece k, float dt, vec3 push) {                             // whatever flies or swims
    float t = frameTimeCounter + float(i) * 1.7;
    if (k.type == PT_BIRD) {
        k.v.y = 0.35 * sin(t * 0.8); k.p += k.v * dt;
        k.q = heading(normalize(k.v), normalize(vec3(0.10 * sin(t * 0.9), 1.0, 0.10 * cos(t * 0.7))));
        return;
    }
    if (k.type == PT_FISH) {
        k.v.y -= 14.0 * dt; k.v += push * 0.5;
        float speed = length(k.v);
        FxHit h = fxTrace(k.p, k.v / max(speed, 1e-3), speed * dt, k.age < 0.15 ? FX_DRY : FX_WATER);
        k.p += k.v * min(dt, h.hit ? h.t / max(speed, 1e-3) : dt);
        k.q = heading(normalize(k.v + vec3(0.0, 0.0, 0.25 * sin(k.age * 38.0))), vec3(0.0, 1.0, 0.0));
        if (h.hit) {                                                               // back in, with a splash
            if (FX_RINGS > 0) { fxRing(k.p, 1.0); }
            k.type = PT_DROP; k.rgb = 0xBFD8E8u; k.size = 0.022; k.v = vec3(0.3, 2.6, 0.1); k.p.y += 0.05; k.left = 1.0; k.age = 0.0;
        }
        return;
    }
    if (rainStrength > 0.3 && k.left > 2.0) k.left = 2.0;
    if (k.type == PT_GNAT) {
        vec3 c = k.p + k.w, at = c + vec3(sin(t * 2.7) + 0.5 * sin(t * 6.1), 0.9 * sin(t * 3.9 + 1.0), cos(t * 3.1) + 0.5 * cos(t * 5.3)) * 0.30;
        k.v += ((at - k.p) * 9.0 - k.v) * min(8.0 * dt, 1.0) + push;
        k.p += k.v * dt; k.w = c - k.p;
        return;
    }
    bool fly = k.type == PT_FLY;
    float beat = fly ? 1.1 : 0.42, n = floor(t / beat);
    vec3 r = hash33(vec3(n, float(i), 3.0)) - 0.5, goal;
    float rest = smoothstep(0.55, 0.85, sin((k.age + float(i % 61) * 0.37) * 0.55));
    if (fly) goal = r * vec3(1.0, 0.25, 1.0) * (hash12(vec2(n, float(i))) < 0.55 ? 9.0 : 0.5);                       // hangs still, then darts
    else goal = vec3(r.x * 4.2, r.y * 3.0 + 0.5 * sin(t * 9.0), r.z * 4.2) * (1.0 - rest) + breeze(k.p) * 0.12 - vec3(0.0, 0.35 * rest, 0.0);
    float away = length(k.w);
    goal += k.w * (away > 3.0 ? 1.0 : 0.22);
    k.v += (goal - k.v) * min((fly ? 6.0 : 4.0) * dt, 1.0) + push * 1.2;
    float speed = length(k.v);
    vec3 d = k.v / max(speed, 1e-3), was = k.p;
    FxHit h = fxTrace(k.p, d, speed * dt + 0.10, FX_WATER);
    if (h.hit && dot(h.n, h.n) > 0.5) { k.v += h.n * (0.6 - 1.6 * dot(k.v, h.n)); k.p += h.n * 0.01; }
    else if (h.hit) k.p.y += 0.6 * dt;
    else k.p += k.v * dt;
    k.w -= k.p - was;
    vec3 nose = fxPose(k.q)[2], to = vec3(k.v.x, 0.0, k.v.z);
    if (length(to) > 0.25) nose = normalize(mix(nose, normalize(to), min((fly ? 10.0 : 7.0) * dt, 1.0)) + vec3(1e-4));
    k.q = heading(normalize(vec3(nose.x, fly ? 0.05 : 0.35 * (1.0 - rest), nose.z)), vec3(0.0, 1.0, 0.0));
}

// ---- which pixels it covers
void cover(int i, Piece k) {
    float dist = length(k.p), size = k.size * 1.75;
    vec2 full = vec2(imageSize(fxMatterImg));
    float unit = gbufferProjection[1][1] * full.y * 0.5 / max(dist, 0.1);
    bool rod = fxRod(k.type);
    vec3 tail = rod ? k.v * (k.type == PT_SNOW ? 0.030 : 0.020) : vec3(0.0);
    vec3 A = (gbufferModelView * vec4(k.p, 1.0)).xyz, B = (gbufferModelView * vec4(k.p - tail, 1.0)).xyz;
    if (A.z > -0.12 || B.z > -0.12) return;
    vec4 ca = gbufferProjection * vec4(A, 1.0), cb = gbufferProjection * vec4(B, 1.0);
    vec2 sa = (ca.xy / ca.w * 0.5 + 0.5) * full, sb = (cb.xy / cb.w * 0.5 + 0.5) * full;
    float r = (rod ? k.size : size) * unit + 1.3;
    if (r < 1.36 && !rod) return;                                                  // too far away to make out
    r = min(r, 400.0);
    if (max(sa.x, sb.x) < -r || max(sa.y, sb.y) < -r || min(sa.x, sb.x) > full.x + r || min(sa.y, sb.y) > full.y + r) return;
    uint word = (65535u - uint(clamp(log2(1.0 + dist) / 9.0, 0.0, 1.0) * 65535.0)) << 16 | uint(i + 1);
    if (!rod) {                                                                    // the smallest upright box round its corners
        vec3 h = k.type == PT_LEAF ? vec3(0.86, 0.0, 1.0) * k.size : fxSides(i) * k.size;
        if (k.type == PT_BALL) h = vec3(k.size); else if (k.type == PT_SEED) h = vec3(1.05 * k.size);
        else if (k.type == PT_BUG) h = vec3(1.05, 0.98, 0.82) * k.size; else if (k.type == PT_FLY) h = vec3(1.02, 0.30, 1.2) * k.size;
        else if (k.type == PT_BIRD) h = vec3(1.02, 0.62, 0.95) * k.size; else if (k.type == PT_FISH) h = vec3(0.24, 0.50, 1.15) * k.size;
        mat3 m = fxPose(k.q);
        vec2 lo = vec2(1e5), hi = vec2(-1e5);
        for (int j = 0; j < 8; j++) {
            vec4 c = gbufferProjection * (gbufferModelView * vec4(k.p + m * (h * (vec3(j & 1, (j >> 1) & 1, j >> 2) * 2.0 - 1.0)), 1.0));
            vec2 s = (c.xy / max(c.w, 0.05) * 0.5 + 0.5) * full;
            lo = min(lo, s); hi = max(hi, s);
        }
        ivec2 a = ivec2(floor(clamp(lo - 1.3, max(sa - r, vec2(0.0)), full))), b = ivec2(ceil(clamp(hi + 1.3, vec2(0.0), min(sa + r, full))));
        for (int y = a.y; y < b.y; y++) for (int x = a.x; x < b.x; x++) imageAtomicMax(fxMatterImg, ivec2(x, y), word);
        return;
    }
    int steps = int(clamp(length(sb - sa) / max(r, 1.0), 0.0, 60.0)), wide = int(ceil(r));
    for (int s = 0; s <= steps; s++) {
        vec2 c = steps == 0 ? sa : mix(sa, sb, float(s) / float(steps));
        for (int y = -wide; y <= wide; y++) for (int x = -wide; x <= wide; x++) {
            ivec2 px = ivec2(floor(c)) + ivec2(x, y);
            vec2 off = vec2(px) + 0.5 - c;
            if (dot(off, off) > r * r || any(lessThan(px, ivec2(0))) || any(greaterThanEqual(px, ivec2(full)))) continue;
            imageAtomicMax(fxMatterImg, px, word);
        }
    }
}
// A soft spot on the ground, where the piece stands in the light. Drawn from above the surface it falls on.
void shade(Piece k, vec3 L) {
    float dist = length(k.p), grown = min(1.0, min(k.age * 14.0, k.left * 2.5));
    if (dist > 22.0 || k.size < 0.035 || k.type > PT_LEAF && k.type != PT_BUG && k.type != PT_BALL && k.type != PT_FISH) return;
    FxHit h = fxTrace(k.p, -L, 7.0, FX_WATER);
    if (!h.hit || dot(h.n, h.n) < 0.5) return;
    vec3 at = k.p - L * h.t;
    float soft = 0.02 + 0.055 * h.t, r = k.size * (k.type == PT_LEAF ? 0.75 : 0.95) * grown + soft, dark = sq(sat(k.size * grown / r)) * 0.9 * sat(-dot(-L, h.n) * 3.0);
    vec3 V = (gbufferModelView * vec4(at, 1.0)).xyz;
    if (V.z > -0.2 || dark < 0.03) return;
    vec4 c = gbufferProjection * vec4(V, 1.0);
    vec2 full = vec2(imageSize(fxShadeImg)), s = (c.xy / c.w * 0.5 + 0.5) * full;
    int wide = int(min(ceil(r * 1.3 * gbufferProjection[1][1] * full.y * 0.5 / -V.z), 120.0));
    for (int y = -wide; y <= wide; y++) for (int x = -wide; x <= wide; x++) {
        ivec2 px = ivec2(floor(s)) + ivec2(x, y);
        if (any(lessThan(px, ivec2(0))) || any(greaterThanEqual(px, ivec2(full)))) continue;
        vec2 clip = (vec2(px) + 0.5) / full * 2.0 - 1.0;
        vec3 d = mat3(gbufferModelViewInverse) * normalize(vec3(clip.x / gbufferProjection[0][0], clip.y / gbufferProjection[1][1], -1.0));
        vec3 eye = gbufferModelViewInverse[3].xyz;
        float den = dot(d, h.n);
        if (abs(den) < 0.01) continue;
        float t = dot(at - eye, h.n) / den;
        vec3 q = eye + d * t - at;
        float a = dark * smoothstep(r, max(r - 2.0 * soft, 0.0), length(q - L * dot(q, L)));
        if (t < 0.0 || a < 0.01) continue;
        imageAtomicMax(fxShadeImg, px, ((65535u - uint(clamp(log2(1.0 + length(eye + d * t)) / 9.0, 0.0, 1.0) * 65535.0)) & 0xFFF0u) << 16 | uint(a * 255.0));
    }
}
void main() {
#if FX_ON
    int i = int(gl_GlobalInvocationID.x), s = fxPieceAt(i), e = i < FX_LOOSE ? -1 : (i - FX_LOOSE) / FX_BITS;
    uint tag = 1u, was = fxGetU(s + 15);
    float dt = fxStep();
    Piece k;
    if (fxGetU(64 + FE_MAGIC) != FX_MAGIC) { fxPutU(s + 15, 0u); return; }
    if (e >= 0) {
        if (!fxAlive(e) || !IS(fxKind(e), FX_PIECED)) { if (was != 0u) fxPutU(s + 15, 0u); return; }
        uint serial = fxGetU(fxEmitter(e) + FE_SERIAL);
        tag = serial + 2u;
        if (was != tag && was != tag + 0x10000u) {                                 // the second mark: this one has had its turn
            if (!bear(e, (i - FX_LOOSE) % FX_BITS, serial, fxGet(fxEmitter(e) + FE_AGE), k)) return;
            fxKeep(i, k, tag);
        } else if (was != tag) return;
        else k = fxPiece2(i);
    } else {
        if (was != 1u) {
            if (!found(i, k)) { if (was != 0u) fxPutU(s + 15, 0u); return; }
        } else k = fxPiece2(i);
    }
    k.age += dt; k.left -= dt;
    float far2 = length(k.p);
    if (!(k.left > 0.0) || !(far2 < 125.0) || i < FX_LOOSE && far2 > (k.type == PT_BIRD ? 124.0 : 40.0)) { fxPutU(s + 15, e >= 0 ? tag + 0x10000u : 0u); return; }
    if (k.type == PT_ROCK) {
        k.p = fxOrigin(e) + fxThrown(fxEmitter(e), fxGet(fxEmitter(e) + FE_AGE));
        k.q = normalize(fxTurnBy(normalize(vec4(k.w * dt * 0.5, 1.0)), k.q));
    } else {
        vec3 push = fxPush(k.p, dt) + (e < 0 && k.type != PT_BIRD ? fxDevilPush(k.p, dt) : vec3(0.0));
        if (k.type == PT_CHUNK || k.type == PT_HOT) tumble(i, e, k, dt, push);
        else if (k.type == PT_LEAF) flutter(i, k, dt, push);
        else if (k.type >= PT_BUG) live(i, k, dt, push);
        else if (k.type == PT_DROP && k.rest > 0.0 && e < 0) k.rest -= dt;           // still hanging
        else if (k.type == PT_BALL && (k.rgb >> 16) > (k.rgb & 255u) + 60u) {        // a lava bubble
            k.size += 0.085 * dt;
            if (k.left < 0.42) { k.type = PT_EMBER; k.size = 0.022; k.v = vec3(0.3 * sin(float(i)), 3.2, 0.3 * cos(float(i))); k.p.y += 0.1; k.age = 0.2; k.left = 1.3; }
        } else {
            if (k.type == PT_DROP) k.v.y -= 14.0 * dt;
            else if (k.type == PT_BALL) k.v.y -= 12.0 * dt;
            else if (k.type == PT_DUST) k.v += ((e < 0 && i >= 2912 ? vec3(0.0, -0.5, 0.0) : breeze(k.p) * 0.5 + vec3(0.4 * sin(k.age * 4.0 + float(i)), -0.75, 0.4 * cos(k.age * 3.3 + float(i)))) - k.v) * min(1.5 * dt, 1.0);
            else if (k.type == PT_SEED) {
                k.v += (breeze(k.p) * 0.75 + vec3(0.35 * sin(k.age * 1.1 + float(i)), 0.30 * sin(k.age * 0.8 + float(i) * 0.7) + 0.35 * gust(k.p) - 0.20, 0.35 * cos(k.age * 0.9 + float(i))) - k.v) * min(1.3 * dt, 1.0);
                k.q = heading(vec3(0.0, 0.0, 1.0), normalize(vec3(0.0, 1.0, 0.0) + k.v * 0.22 + 0.15 * vec3(sin(k.age * 2.1), 0.0, cos(k.age * 1.7))));
            }
            else if (k.type == PT_SNOW) k.v += (stormWind(k.p) + 2.4 * vec3(sin(k.p.y * 0.7 + k.age * 3.0 + float(i)), 0.7 * sin(k.age * 4.1 + float(i)) - 0.45, cos(k.p.x * 0.6 + k.age * 3.3 + float(i))) - k.v) * min(3.0 * dt, 1.0);
            else k.v += (fxWind(frameTimeCounter) * 0.8 + vec3(sin(k.age * 3.1 + float(i)) * 0.7, 1.0, cos(k.age * 2.7 + float(i) * 1.3) * 0.7) - k.v) * min(1.6 * dt, 1.0);
            k.v += push * (k.type == PT_DUST ? 1.6 : 0.7);
            float speed = length(k.v);
            vec3 d = k.v / max(speed, 1e-3);
            FxHit h = fxTrace(k.p, d, speed * dt, k.age < 0.12 ? FX_DRY : FX_WATER);
            k.p += d * (h.hit ? max(h.t - 0.01, 0.0) : speed * dt);
            if (h.hit) {
                bool sound = h.n.y > 0.5, wet = sound && fxWet(k.p - vec3(0.0, 0.06, 0.0)), drip = e < 0 && k.type == PT_DROP && i >= 2528;
                if (FX_RINGS > 0 && wet && e < 0 && (drip || k.type == PT_BALL || k.type == PT_DROP && fxRandom(i, frameCounter, 8u).x < 0.05)) fxRing(k.p, drip ? 0.40 : 0.55);
                if (drip && sound && k.size > 0.0095) { k.size *= 0.55; k.v = vec3(0.7 * sin(float(i) * 7.0), 1.5, 0.7 * cos(float(i) * 5.0)); k.age = 0.0; k.left = 0.35; }     // splashes once
                else if (k.type == PT_BALL) { k.type = PT_DUST; k.rgb = 0xF4F8FFu; k.v = vec3(0.6 * sin(float(i)), 0.9, 0.6 * cos(float(i))); k.size *= 0.22; k.left = 0.8; k.age = 0.2; }
                else if (k.type == PT_SEED && sound) { k.v = vec3(0.0); k.left = min(k.left, 3.0); }
                else k.left = 0.0;
            }
        }
    }
    if ((i + frameCounter) % 12 == 0 || k.age <= dt) k.open = mix(k.open, skyOver(k.p + vec3(0.0, 0.05, 0.0), 20.0) ? 1.0 : 0.0, k.age <= dt ? 1.0 : 0.6);
    fxKeep(i, k, tag);
    cover(i, k);
    if (k.type <= PT_LEAF && FX_SHADOW > 0) shade(k, lightDirection());
#endif
}
