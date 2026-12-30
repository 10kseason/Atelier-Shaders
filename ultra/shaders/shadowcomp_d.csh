#version 430 compatibility
// Effects 4 of 6: draws sparks and lightning as streaks into a screen-sized image. The nearest streak keeps the pixel.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#define FX_COLLIDE
#include "/lib/fx.glsl"
layout(local_size_x = 64) in;
const ivec3 workGroups = ivec3(584, 1, 1);                                        // 8 x 4096 sparks, then 8 x 576 pieces of lightning
layout(r32ui) uniform uimage2D fxCanvasImg;
#if FX_SMOKE > 0
#include "/lib/fx_noise.glsl"
#include "/lib/fx_smoke.glsl"
#endif
#if FX_ON
// One straight piece of a streak, from a (nearer the head, at share qa of the tail) to b. Positions are camera-relative.
void streak(int slot, vec3 a, vec3 b, float qa, float qb, float power, float heat, float width) {
    vec3 A = (gbufferModelView * vec4(a, 1.0)).xyz, B = (gbufferModelView * vec4(b, 1.0)).xyz;
    if (A.z > -0.15 && B.z > -0.15) return;
    if (A.z > -0.15) A = mix(B, A, (B.z + 0.15) / (B.z - A.z));
    if (B.z > -0.15) B = mix(A, B, (A.z + 0.15) / (A.z - B.z));
    vec4 ca = gbufferProjection * vec4(A, 1.0), cb = gbufferProjection * vec4(B, 1.0);
    vec2 size = vec2(imageSize(fxCanvasImg)), sa = (ca.xy / ca.w * 0.5 + 0.5) * size, sb = (cb.xy / cb.w * 0.5 + 0.5) * size;
    vec2 d = sb - sa;
    if (max(sa.x, sb.x) < -4.0 || max(sa.y, sb.y) < -4.0 || min(sa.x, sb.x) > size.x + 4.0 || min(sa.y, sb.y) > size.y + 4.0) return;
    if (dot(d, d) < 1.0) d = vec2(0.0, 1.0);
    bool wide = abs(d.x) > abs(d.y);
    float len = max(abs(d.x), abs(d.y));
    int steps = int(clamp(len, 1.0, 180.0));
    // Sparks are millimetres across. Below a pixel they keep their energy and lose brightness.
    float distA = length(A), distB = length(B), thick = 0.011 * width * gbufferProjection[1][1] * size.y * 0.5 / distA;
    float half2 = clamp(thick * 0.5, 0.5, 5.0);
    power *= clamp(thick, 0.22, 1.0);
    int reach = int(ceil(half2));
    for (int k = 0; k <= steps; k++) {
        float f = float(k) / float(steps), q = mix(qa, qb, f);
        vec2 c = sa + d * f;
        uint depth = 65535u - uint(clamp(log2(1.0 + mix(distA, distB, f)) / 9.0, 0.0, 1.0) * 65535.0);
        float glow = power * pow(1.0 - q, 1.6), slim = mix(half2, 0.5, q);
        for (int j = -reach; j <= reach; j++) {
            ivec2 px = ivec2(floor(c)) + (wide ? ivec2(0, j) : ivec2(j, 0));
            float off = abs(wide ? float(px.y) + 0.5 - c.y : float(px.x) + 0.5 - c.x);
            float cover = sat(slim + 0.5 - off) * glow;
            if (cover < 0.004 || any(lessThan(px, ivec2(0))) || any(greaterThanEqual(px, ivec2(size)))) continue;
            uint bright = uint(sat(log2(1.0 + 255.0 * min(cover, 1.0)) / 8.0) * 255.0), warm = uint(heat * 31.0);
            imageAtomicMax(fxCanvasImg, px, (depth << 16) | (uint(slot) << 13) | (bright << 5) | warm);
        }
    }
}
void lightning(int e, int i) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), power = fxGet(a + FE_POWER), size = sqrt(power);
    if (fxKind(e) != FK_LIGHTNING || age > 1.2) return;
    vec3 origin = fxOrigin(e), top = fxGet3(a + FE_FROM), n = fxGet3(a + FE_NORMAL);
    float seed = float(fxGetU(a + FE_SERIAL) & 255u) * 1.37, stroke = age < 0.13 ? 0.0 : (age < 0.21 ? 1.0 : (age < 0.36 ? 2.0 : 3.0));
    float flash = max(fxFlash(age), 0.10 * exp(-age * 5.0)), reach = sat(age / 0.045);   // it grows down first
    if (i < 384) {
        const int PART = 128;
        float t0, t1, wide, bright = flash;
        vec3 p0, p1;
        if (i < PART) {                                                            // the channel
            t0 = float(i) / float(PART); t1 = float(i + 1) / float(PART);
            if (t0 > reach) return;
            p0 = kinks(top, vec3(0.0), t0, seed, 0.115); p1 = kinks(top, vec3(0.0), t1, seed, 0.115);
            wide = 6.5;
        } else {                                                                   // eight branches that leave it and die out
            int k = (i - PART) / 32, j = (i - PART) % 32;
            vec4 r = fxRandom(k, 80, uint(seed * 100.0));
            float from = 0.12 + 0.76 * (float(k) + r.x) / 8.0, len = length(top) * mix(0.16, 0.38, r.y) * (1.15 - from * 0.6);
            if (from > reach || stroke > 0.0 && r.w < 0.45) return;
            vec3 foot = kinks(top, vec3(0.0), from, seed, 0.115), way = -normalize(top), side = vec3(cos(r.z * 6.3), 0.1, sin(r.z * 6.3));
            vec3 end = foot + normalize(way * 0.8 + side) * len;
            t0 = float(j) / 32.0; t1 = float(j + 1) / 32.0;
            p0 = kinks(foot, end, t0, seed + float(k) * 3.1 + 5.0, 0.16); p1 = kinks(foot, end, t1, seed + float(k) * 3.1 + 5.0, 0.16);
            wide = mix(3.4, 0.8, t0); bright *= 0.55 * (1.0 - 0.8 * t0);
        }
        streak(e, origin + p0, origin + p1, 0.0, 0.0, bright, 1.0, wide * size * (0.5 + 0.5 * flash));
    } else {                                                                       // tongues that feel their way over the ground
        int k = (i - 384) / 24, j = (i - 384) % 24;
        float beat = floor(age * 17.0), alive = hash13(vec3(float(k), beat, seed));
        if (age < 0.05 || alive < 0.30 + 0.55 * age) return;
        float turn = (float(k) + hash13(vec3(float(k), seed, 3.0))) / 8.0 * 2.0 * PI + 0.35 * (hash13(vec3(beat, float(k), 9.0)) - 0.5);
        float len = mix(1.3, 4.6, hash13(vec3(float(k), beat, seed + 4.0))) * size * smoothstep(0.03, 0.14, age);
        mat3 frame = fxFrame(n);
        vec3 end = frame * vec3(cos(turn), 0.0, sin(turn)) * len, q[2];
        for (int m = 0; m < 2; m++) {
            float t = float(j + m) / 24.0;
            vec3 p = kinks(vec3(0.0), end, t, seed + float(k) + beat * 11.0, 0.20);
            p -= n * dot(p, n);
            FxHit h = fxTrace(origin + p + n * 1.1, -n, 2.6, FX_WATER);           // lies on whatever is there, stairs included
            q[m] = p + n * (h.hit && h.t > 0.0 ? 1.1 - h.t + 0.03 + 0.10 * hash13(vec3(float(j + m), beat, float(k))) : 0.1);
        }
        if (abs(dot(q[1] - q[0], n)) > 1.2) return;
        streak(e, origin + q[0], origin + q[1], 0.0, 0.0, (0.85 * exp(-age * 2.0) + 0.05) * (1.0 - 0.7 * float(j) / 24.0), 0.75, 2.6 * size * (1.0 - 0.6 * float(j) / 24.0));
    }
}
#endif
void main() {
#if FX_ON
    int id = int(gl_GlobalInvocationID.x);
    if (id >= FX_SLOTS * FX_SPARK_ROOM) {
        id -= FX_SLOTS * FX_SPARK_ROOM;
        if (fxAlive(id / 576)) lightning(id / 576, id % 576);
        return;
    }
#endif
#if FX_SPARKS > 0
    int e = id / FX_SPARK_ROOM, i = id % FX_SPARK_ROOM;
    if (i >= FX_SPARKS || !fxAlive(e)) return;
    int a = fxEmitter(e), s = fxSpark(e, i), kind = fxKind(e);
    uint serial = fxGetU(a + FE_SERIAL);
    FxSparkPlan plan = fxSparkPlan(e, i, serial);
    float old = fxGet(a + FE_AGE) - plan.delay;
    if (old < 0.0 || old > plan.life || fxGetU(s + 7) != plan.tag) return;
    vec3 p = fxGet3(s), v = fxGet3(s + 3), origin = fxOrigin(e);
    float left = 1.0 - old / plan.life, bounces = fxGet(s + 6), since = fxGet(s + 14);
    if (bounces >= FX_DEAD) return;
    float heat = sat(pow(left, 0.75) * (1.0 - 0.10 * min(bounces, 4.0)));
    vec4 r = fxRandom(i, e + 50, serial);
    float power = heat * heat * (0.75 + 0.5 * r.x) * (0.82 + 0.18 * sin(frameTimeCounter * 60.0 * (0.5 + r.y) + r.z * 6.3));
#if FX_SMOKE > 0
    power *= fxVeil(origin + p);                                                  // smoke in front of a spark dims it
#endif
    float tail = min(0.042, old + 0.01), width = 0.7 + 0.6 * r.w;
    if (kind == FK_LIGHTNING) power *= 1.3;
    else if (kind == FK_ICE) {                                                    // shards turn over and catch the light
        power = (0.10 + 1.1 * pow(abs(sin(old * mix(5.0, 17.0, r.x) + r.y * 6.3)), 10.0)) * smoothstep(0.0, 0.25, left) * 0.8;
        heat = 0.72; tail = min(0.020, tail); width *= 2.1;
    } else if (kind == FK_CIRCLE) {
        power = sin(PI * sq(1.0 - left)) * (0.55 + 0.45 * sin(old * 9.0 + r.z * 6.3)) * 0.55; heat = 0.35 + 0.5 * r.x; width *= 1.5; tail = 0.030;
    } else if (kind == FK_SHIELD) { power *= 0.9; }
    else if (kind == FK_VOID) { if (i % 4 != 0) { power = smoothstep(0.0, 0.3, old) * 0.42 * (0.4 + 0.6 * r.x); heat = 0.45 + 0.4 * r.x; tail = 0.075; } }
    else if (kind == FK_BEAM) { width *= 1.2; }
    else if (kind == FK_PORTAL) { power *= 0.75; tail = 0.060; }
    else if (kind == FK_HEAL) { power = sin(PI * sq(1.0 - left)) * 0.50; heat = 0.40 + 0.5 * r.x; width *= 1.7; tail = 0.040; }
    else if (kind == FK_LEVITATE) { power = sin(PI * left) * 0.22; heat = 0.3 + 0.3 * r.x; tail = 0.085; }
    else if (kind == FK_METEOR) { width *= 1.7; }
    else if (kind == FK_SLASH) { power *= 0.85; tail = 0.055; }
    else if (kind == FK_FIREWORK) {                                              // slow burn, then a crackle
        float crackle = left < 0.35 ? step(0.55, fract(sin(floor(frameTimeCounter * 22.0) + r.x * 91.0) * 43.7)) * 1.8 : 1.0;
        power = pow(left, 0.6) * crackle * 0.8; heat = i % 6 == 0 ? 0.8 : (i % 3 == 0 ? 0.98 : 0.62); tail = 0.11; width *= 1.3;
    } else if (kind == FK_ERUPTION) { heat = sat(0.30 + 0.72 * left); power = sq(heat) * 1.1; width *= 4.2 * (0.5 + 0.8 * r.w); tail = 0.045; }
    else if (kind == FK_WHIRL) { power = i % 8 == 0 ? sin(PI * left) * 0.13 * (0.3 + 0.7 * r.x) : 0.0; heat = 0.3 + 0.5 * r.y; tail = 0.11; }
    if (since < tail) {                                                           // the tail bends where the spark bounced
        vec3 corner = fxGet3(s + 8), before = fxGet3(s + 11);
        streak(e, origin + p, origin + corner, 0.0, since / tail, power, heat, width);
        streak(e, origin + corner, origin + corner - before * (tail - since), since / tail, 1.0, power, heat, width);
    } else streak(e, origin + p, origin + p - v * tail, 0.0, 1.0, power, heat, width);
#endif
}
