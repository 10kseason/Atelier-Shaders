#version 430 compatibility
// Effects 2 of 6: moves every spark and smoke puff, and bounces them off the block grid.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#define FX_WRITER
#define FX_COLLIDE
#include "/lib/fx.glsl"
#if ENV_RESPONSE > 0 && FX_SMOKE > 0
#include "/lib/shove.glsl"
#endif
layout(local_size_x = 64) in;
const ivec3 workGroups = ivec3(519, 1, 1);                                        // 8 x 4096 sparks, then the puffs

// Where a spark starts and how fast. Written for flat ground; main turns it onto the surface unless it is free in space.
void birth(int kind, int e, int i, uint serial, int a, float power, FxSparkPlan plan, out vec3 p, out vec3 v) {
    vec4 r = fxRandom(i, e, serial ^ (plan.tag & 0xFFFF0000u)), q = fxRandom(i, e + 4, serial);
    float turn = r.x * 2.0 * PI, size = sqrt(power);
    vec3 round3 = vec3(cos(turn), 0.0, sin(turn));
    float up = r.y * 2.0 - 1.0;
    vec3 ball = vec3(round3.x * sqrt(1.0 - up * up), up, round3.z * sqrt(1.0 - up * up));
    mat3 frame = fxFrame(fxGet3(a + FE_NORMAL));
    float flight = fxGet(a + FE_FLIGHT);
    p = vec3(0.0);
    if (kind == FK_FIREBALL && plan.delay < flight) {                             // shed along the way
        p = fxThrown(a, plan.delay) + ball * 0.22 * size;
        v = normalize(fxGet3(a + FE_FROM)) * mix(-7.0, 2.0, r.z) + ball * mix(0.6, 2.6, q.x) + vec3(0.0, 0.8, 0.0);
    } else if (kind == FK_FIREBALL) {
        float high = mix(0.10, 1.0, q.y);
        v = frame * (vec3(round3.x, 0.0, round3.z) * sqrt(1.0 - high * high) + vec3(0.0, high, 0.0)) * mix(2.5, 13.0, pow(r.z, 1.6)) * size;
    } else if (kind == FK_LIGHTNING) {
        float high = mix(0.05, 0.85, q.y * q.y);
        turn = (floor(r.x * 9.0) + 0.5 + (q.x - 0.5) * 0.35) / 9.0 * 2.0 * PI + float(serial);
        v = frame * vec3(cos(turn) * sqrt(1.0 - high * high), high, sin(turn) * sqrt(1.0 - high * high)) * mix(4.0, 21.0, r.z * r.z) * size;
    } else if (kind == FK_ICE && i % 6 == 0) {
        p = frame * (round3 * 1.6 * sqrt(r.y) * size + vec3(0.0, 0.1, 0.0));
        v = frame * (round3 * mix(0.6, 3.0, r.z) + vec3(0.0, mix(2.0, 7.0, q.x), 0.0)) * size;
    } else if (kind == FK_ICE) {                                                   // the crystals fly apart
        FxCrystal c = fxCrystal(i % FX_CRYSTALS, serial, plan.delay, power);
        p = frame * (c.foot + c.axis * c.tall * mix(0.08, 0.95, q.x) + ball * c.wide * 0.8);
        v = frame * (c.axis * 1.6 + normalize(c.foot + vec3(0.0, 0.3, 0.0)) * mix(0.5, 5.0, r.z * r.z) + ball * 1.7) * size;
    } else if (kind == FK_CIRCLE) {
        float far2 = fxCircleSize(power) * (q.x < 0.6 ? mix(0.80, 1.0, r.y) : sqrt(r.y) * 0.8);
        p = frame * (round3 * far2 + vec3(0.0, 0.03, 0.0));
        v = frame * vec3(-round3.z * 0.55, mix(0.35, 1.7, r.z * r.z), round3.x * 0.55);
    } else if (kind == FK_SHIELD) {
        float R = fxShieldSize(power);
        if (i % 3 == 0) { ball.y = abs(ball.y); p = ball * R; v = ball * mix(0.3, 2.4, r.z) + vec3(0.0, 0.7, 0.0); }
        else {
            vec3 to = fxGet3(a + FE_HITS + ((i / 3) % 4) * 4);
            p = to * (R + 0.06);
            v = to * mix(1.0, 6.5, r.z) + (ball - to * dot(ball, to)) * mix(1.5, 7.5, q.x);
        }
    } else if (kind == FK_VOID) {
        vec3 n = fxGet3(a + FE_NORMAL), at = fxVoidAt(n, power);
        float R = fxVoidSize(power);
        if (i % 4 == 0) { p = at + ball * R * 0.6; v = ball * mix(3.0, 15.0, r.z * r.z) * size; }
        else {
            float far2 = R * mix(4.0, 8.0, sqrt(q.x));
            vec3 off = frame * vec3(round3.x, (q.y - 0.5) * 0.35, round3.z) * far2;
            p = at + off;
            v = normalize(cross(frame[1], off)) * sqrt(34.0 * R / far2) * mix(0.55, 0.85, r.z);
        }
    } else if (kind == FK_BEAM) {
        p = fxGet3(a + FE_TIP);
        v = normalize(fxGet3(a + FE_NORMAL) * 0.9 - fxGet3(a + FE_AIM) * 0.35 + ball * 0.95) * mix(1.5, 11.0, r.z * r.z) * size;
        p += fxGet3(a + FE_NORMAL) * 0.05;
    } else if (kind == FK_PORTAL) {
        mat3 door = fxPortalFrame(a);
        vec2 rim = fxPortalSize(power) * fxPortalOpen(plan.delay, fxGet(a + FE_LAST));
        p = door * vec3(cos(turn) * rim.x, sin(turn) * rim.y, 0.0) + vec3(0.0, rim.y + 0.12, 0.0);
        v = door * vec3(-sin(turn) * 3.4 + cos(turn) * mix(0.0, 2.2, q.x), cos(turn) * 3.4 + sin(turn) * mix(0.0, 2.2, q.x), (q.y - 0.5) * 1.6) * mix(0.5, 1.2, r.z);
    } else if (kind == FK_HEAL) {
        p = round3 * mix(0.35, 1.15, r.y) * size + vec3(0.0, 0.05 + 0.5 * r.z, 0.0);
        v = vec3(-round3.z * 0.9, mix(0.5, 1.5, r.w), round3.x * 0.9);
    } else if (kind == FK_METEOR && i % 4 == 0) {
        p = fxThrown(a, plan.delay) + ball * 0.7 * size;
        v = normalize(fxGet3(a + FE_FROM)) * mix(-12.0, 1.0, r.z) + ball * mix(0.6, 3.5, q.x);
    } else if (kind == FK_METEOR) {
        float high = mix(0.12, 1.0, pow(q.y, 0.8));
        v = frame * (round3 * sqrt(1.0 - high * high) + vec3(0.0, high, 0.0)) * mix(4.0, 24.0, pow(r.z, 1.5)) * size;
    } else if (kind == FK_SLASH && i % 8 == 0) {
        vec3 way = normalize(fxGet3(a + FE_FROM) + vec3(1e-4));
        float x = (r.y * 2.0 - 1.0) * 1.5 * size;
        p = fxThrown(a, plan.delay) + fxSlashSide(a, way) * x + way * x * x * 0.30;
        v = way * -5.0 + ball * 1.3;
    } else if (kind == FK_SLASH) {
        v = normalize(fxSlashSide(a, normalize(fxGet3(a + FE_FROM) + vec3(1e-4))) * (r.y * 2.0 - 1.0) * 2.2 + fxGet3(a + FE_NORMAL) * 0.8 + ball * 0.45) * mix(3.0, 14.0, r.z * r.z);
    } else if (kind == FK_FIREWORK && i % 6 == 0) {
        p = fxThrown(a, plan.delay);
        v = vec3(ball.x * 1.2, -4.0 - 3.0 * r.z, ball.z * 1.2);
    } else if (kind == FK_FIREWORK) {                                             // two shells, the inner one slower
        p = fxGet3(a + FE_TIP) + ball * 0.1;
        v = ball * (i % 3 == 0 ? mix(4.6, 5.6, r.z) : mix(10.5, 12.0, r.z)) * size;
    } else if (kind == FK_ERUPTION) {
        float lean = 0.30 * sqrt(r.y), pulse = 0.72 + 0.28 * sin(plan.delay * 7.0 + 1.0) * sin(plan.delay * 2.3);
        p = frame * (round3 * 0.32 * sqrt(r.z) * size + vec3(0.0, 0.1, 0.0));
        v = frame * vec3(round3.x * lean, 1.0, round3.z * lean) * mix(5.0, 14.0, q.x) * pulse * size;
    } else if (kind == FK_LEVITATE) {
        p = frame * (round3 * 2.5 * sqrt(r.y) * size + vec3(0.0, 0.05, 0.0));
        v = frame * vec3(0.0, mix(1.2, 3.2, r.z), 0.0);
    } else if (kind == FK_WHIRL) {
        p = round3 * (r.y < 0.75 ? mix(0.2, 0.6, r.y) : mix(1.0, 2.6, r.w)) * size + vec3(0.0, r.y < 0.75 ? 2.6 * r.w : 0.1, 0.0);
        v = vec3(-round3.z, 0.0, round3.x) * 4.0;
    } else {
        up = mix(0.12, 1.0, pow(r.y, 0.8));
        // Loose clusters: jets that share a heading read as a blast, an even fan reads as a fountain.
        vec4 jet = fxRandom(i % 11, e + 8, serial);
        if (q.x < 0.45) { turn = (jet.x + (r.x - 0.5) * 0.10) * 2.0 * PI; up = mix(0.18, 0.95, jet.y) + (r.y - 0.5) * 0.14; }
        float flat2 = sqrt(max(1.0 - up * up, 0.0));
        v = vec3(cos(turn) * flat2, up, sin(turn) * flat2) * mix(3.5, 17.0, pow(r.z, 1.7)) * size;
        if (plan.delay > 0.0) v *= vec3(0.45, 0.62, 0.45);
        v = frame * v;
    }
}
void spark(int e, int i) {
    if (!fxAlive(e)) return;
    int a = fxEmitter(e), s = fxSpark(e, i), kind = fxKind(e);
    uint serial = fxGetU(a + FE_SERIAL);
    float age = fxGet(a + FE_AGE), power = fxGet(a + FE_POWER), dt = fxStep();
    FxSparkPlan plan = fxSparkPlan(e, i, serial);
    if (age < plan.delay || age - plan.delay > plan.life) return;
    vec3 origin = fxOrigin(e), p, v, corner = vec3(0.0), before = vec3(0.0);
    float bounces = 0.0, since = 9.0;                                             // where, how fast and how long ago it last bounced
    if (fxGetU(s + 7) != plan.tag) {                                              // born now
        birth(kind, e, i, serial, a, power, plan, p, v);
        dt = mix(0.004, 0.016, fxRandom(i, e + 4, serial).y);                     // a head start, so they do not all leave as one point
        fxPutU(s + 7, plan.tag);
    } else {
        p = fxGet3(s); v = fxGet3(s + 3); bounces = fxGet(s + 6);
        corner = fxGet3(s + 8); before = fxGet3(s + 11); since = fxGet(s + 14) + dt;
        if (bounces >= FX_DEAD) return;
    }
    float fall = 12.5, thin = 0.30, spring = 1.0;                                  // weight, drag, liveliness
    if (kind == FK_FIREBALL) { fall = age < fxGet(a + FE_FLIGHT) + 0.05 ? 4.0 : 7.5; thin = 0.9; }
    else if (kind == FK_LIGHTNING) { fall = 10.0; thin = 1.6; }
    else if (kind == FK_ICE) { fall = 11.0; thin = 0.25; spring = 0.75; }
    else if (kind == FK_BEAM) { fall = 13.0; thin = 0.8; }
    else if (kind == FK_PORTAL) { fall = 5.0; thin = 0.6; }
    else if (kind == FK_METEOR) { fall = age < fxGet(a + FE_FLIGHT) + 0.05 ? 3.0 : 13.0; thin = 0.35; }
    else if (kind == FK_SLASH) { fall = 7.0; thin = 1.6; }
    else if (kind == FK_FIREWORK) { fall = 2.6; thin = 1.35; }
    else if (kind == FK_ERUPTION) { fall = 13.0; thin = 0.12; spring = 0.55; }
    else if (kind == FK_SHIELD) { fall = i % 3 == 0 ? -0.5 : 8.0; thin = 1.2; }
    if (IS(kind, 1 << FK_CIRCLE | 1 << FK_VOID | 1 << FK_WHIRL | 1 << FK_HEAL | 1 << FK_LEVITATE)) {   // carried by the spell, not by the air
        vec4 r = fxRandom(i, e + 6, serial);
        vec3 n = fxGet3(a + FE_NORMAL);
        if (kind == FK_HEAL) {
            float far2 = max(length(p.xz), 0.1);
            vec3 aim = vec3(-p.z, 0.0, p.x) / far2 * 1.7 + vec3(p.x, 0.0, p.z) / far2 * (0.85 * sqrt(power) - far2) * 2.0 + vec3(0.0, 0.8 + 1.1 * r.x, 0.0);
            v += (aim - v) * min(3.0 * dt, 1.0);
        } else if (kind == FK_LEVITATE) v += (n * (1.4 + 2.2 * r.x) - v) * min(2.0 * dt, 1.0);
        else if (kind == FK_CIRCLE) {
            vec3 side = p - n * dot(p, n);
            v += (cross(n, side) * 0.30 - side * 0.10 + n * (0.5 + 1.3 * r.x) + 0.5 * vec3(sin(p.y * 2.1 + r.y * 6.3 + age), 0.0, cos(p.y * 1.9 + r.z * 6.3 - age)) - v) * min(2.2 * dt, 1.0);
        } else if (kind == FK_VOID) {
            float R = fxVoidSize(power);
            vec3 way = fxVoidAt(n, power) - p;
            float far2 = max(length(way), R * 0.5);
            if (i % 4 != 0) {
                if (far2 < R * 1.25) { fxPut(s + 6, FX_DEAD); return; }            // gone behind the edge
                v += way / far2 * min(34.0 * R / (far2 * far2) * dt, 6.0) - v * min(0.55 * dt, 1.0);
            } else v *= exp(-1.8 * dt);
        } else {
            float high = max(p.y, 0.0), rim = (0.22 + 0.36 * high) * sqrt(power) * (0.8 + 0.6 * r.x);
            vec3 side = vec3(p.x, 0.0, p.z);
            float far2 = max(length(side), 0.05);
            vec3 aim = cross(vec3(0.0, 1.0, 0.0), side / far2) * -mix(9.0, 6.0, sat(high / 5.0)) + side / far2 * (rim - far2) * 5.0 + vec3(0.0, 1.6 + 3.4 * r.y, 0.0);
            v += (aim - v) * min(7.0 * dt, 1.0);
        }
        if (kind != FK_WHIRL) {                                                    // light, not matter: nothing to bounce off
            p += v * dt;
            fxPut3(s, p); fxPut3(s + 3, v); fxPut(s + 6, bounces);
            fxPut3(s + 8, corner); fxPut3(s + 11, before); fxPut(s + 14, since);
            return;
        }
    } else {
        v.y -= fall * dt;
        v += (fxWind(frameTimeCounter) * (bounces > 0.0 ? 0.3 : 1.0) - v) * min((thin + 0.012 * length(v)) * dt, 1.0);
    }
    // Spend the frame's time surface by surface, so a fast spark cannot skip a block and a slow one stops on it, not near it.
    float left = dt;
    for (int k = 0; k < 5 && left > 1e-5; k++) {
        float speed = length(v);
        if (speed < 1e-4) break;
        vec3 d = v / speed;
        FxHit h = fxTrace(origin + p, d, speed * left, FX_DRY);
        if (!h.hit) { p += v * left; break; }
        if (dot(h.n, h.n) < 0.5) {                                                // a block appeared around it
            if (!fxFree(origin, p)) bounces = FX_DEAD;
            break;
        }
        p += d * max(h.t - FX_SKIN / max(-dot(d, h.n), 0.05), 0.0);
        left -= left * h.t / (speed * left);
        float into = -dot(v, h.n);
        vec3 along = v + h.n * into;
        if (into > 0.7) {
            vec4 r = fxRandom(i, int(bounces) + 40, serial);
            corner = p; before = v; since = left;
            vec3 side = (r.yzw - 0.5) * into * 0.36;                              // rough ground scatters them
            v = along * 0.74 + (side - h.n * dot(side, h.n)) + h.n * into * mix(0.26, 0.58, r.x) * spring;
            bounces += 1.0;
        } else v = along * exp(-7.0 * dt);                                        // too slow to bounce: slides and stops
    }
    if (fxWet(origin + p)) bounces = FX_DEAD;                                      // water puts them out
    fxPut3(s, p); fxPut3(s + 3, v); fxPut(s + 6, bounces);
    fxPut3(s + 8, corner); fxPut3(s + 11, before); fxPut(s + 14, since);
}

// Distance to the first surface along an axis, no further than reach.
float room(vec3 at, vec3 d, float reach) { return fxTrace(at, d, reach, FX_AIR).t; }
void puff(int e, int i) {
    if (!fxAlive(e)) return;
    int a = fxEmitter(e), s = fxPuff(e, i), kind = fxKind(e);
    if (!fxSmoky(kind)) return;
    uint serial = fxGetU(a + FE_SERIAL);
    float age = fxGet(a + FE_AGE), power = fxGet(a + FE_POWER), dt = fxStep();
    FxPuffPlan plan = fxPuffPlan(e, i, serial);
    float old = age - plan.delay;
    if (old < 0.0 || old > plan.life) return;
    vec3 origin = fxOrigin(e), p, v, near3, far3;
    bool born = fxGetU(s + 7) != serial + 1u;
    if (born) {
        vec4 r = fxRandom(i, e + 30, serial);
        vec3 n = fxGet3(a + FE_NORMAL);
        float turn = (r.x + float(i) * 0.618) * 2.0 * PI;
        if (i < FX_BURST) {
            float up = mix(0.02, 0.95, sq(r.y)), flat2 = sqrt(1.0 - up * up);
            v = fxOrient(vec3(cos(turn) * flat2, up, sin(turn) * flat2) * mix(3.0, 13.0, r.z) * sqrt(power), n);
        } else v = vec3(cos(turn) * 0.7, n.y < -0.5 ? -0.4 : mix(2.4, 4.2, r.y), sin(turn) * 0.7) + n * vec3(1.6, 0.0, 1.6);
        p = n * 0.35 * room(origin, n, 0.7) / 0.7;
        vec3 out2 = vec3(cos(turn), 0.0, sin(turn));
        if (kind == FK_FIREBALL) {
            float up = mix(0.05, 0.95, r.y), size = sqrt(power);
            if (i < 28) v = fxOrient(vec3(out2.x * sqrt(1.0 - up * up), up, out2.z * sqrt(1.0 - up * up)) * mix(2.0, 9.0, r.z) * size, n) + vec3(0.0, 1.0, 0.0);
            else {                                                                 // the ground it hit keeps burning
                vec3 foot = fxOrient(out2 * 1.25 * sqrt(r.w) * size, n);
                float far2 = max(length(foot), 1e-3);
                p += foot / far2 * max(min(far2, room(origin + p, foot / far2, far2 + 0.2) - 0.2), 0.0) - n * 0.20;
                v = vec3(0.0, mix(1.2, 2.4, r.y), 0.0) - foot * 0.35;
            }
        } else if (kind == FK_LIGHTNING) v = fxOrient(out2 * mix(1.5, 5.0, r.z) + vec3(0.0, 0.7 * r.y, 0.0), n) * sqrt(power);
        else if (kind == FK_BEAM) { p = fxGet3(a + FE_TIP) + n * 0.12; v = n * mix(0.6, 2.4, r.z) + out2 * 0.7; }
        else if (kind == FK_METEOR) {
            float up = mix(0.03, 0.95, r.y), size = sqrt(power);
            if (i < 18) { p = fxThrown(a, plan.delay) + out2 * 0.35 * size; v = normalize(fxGet3(a + FE_FROM)) * -5.0 + out2 * 0.8; }
            else if (i < 44) v = fxOrient(vec3(out2.x * sqrt(1.0 - up * up), up, out2.z * sqrt(1.0 - up * up)) * mix(3.5, 16.0, r.z) * size, n) + vec3(0.0, 1.5, 0.0);
            else { p = n * 0.15 + fxOrient(out2 * 1.9 * sqrt(r.w) * size, n) * room(origin + n * 0.3, normalize(fxOrient(out2, n)), 2.0) / 2.0; v = vec3(0.0, mix(1.6, 3.0, r.y), 0.0); }
        } else if (kind == FK_SHATTER) { p += fxOrient(out2 * 0.35 * r.w, n); v = fxOrient(out2 * mix(1.0, 4.6, r.z) + vec3(0.0, mix(0.2, 2.2, r.y), 0.0), n); }
        else if (kind == FK_SHOCK) { p = n * 0.3; v = fxOrient(out2 * mix(12.0, 16.0, r.z) + vec3(0.0, 0.5 * r.y, 0.0), n) * sqrt(power); }
        else if (kind == FK_SPLASH) { p += fxOrient(out2 * 0.5 * r.w, n); v = fxOrient(out2 * mix(0.8, 4.0, r.z) + vec3(0.0, mix(0.6, 4.6, r.y), 0.0), n) * sqrt(power); }
        else if (kind == FK_FIREWORK) { float up = r.y * 2.0 - 1.0; p = fxGet3(a + FE_TIP); v = vec3(out2.x * sqrt(1.0 - up * up), up, out2.z * sqrt(1.0 - up * up)) * 5.0; }
        else if (kind == FK_ERUPTION) { p = n * 0.4 + out2 * 0.25 * r.w; v = fxOrient(out2 * 0.9 * r.z + vec3(0.0, mix(4.5, 8.5, r.y), 0.0), n) * sqrt(power); }
        else if (kind == FK_ICE) {
            p = n * 0.25;
            v = fxOrient(out2 * mix(1.2, 6.5, r.z) + vec3(0.0, i < 34 ? 0.25 * r.y : 1.6 * r.y, 0.0), n) * sqrt(power);
        }
        near3 = far3 = vec3(0.4);
        fxPutU(s + 7, serial + 1u);
    } else { p = fxGet3(s); v = fxGet3(s + 3); near3 = fxGet3(s + 8); far3 = fxGet3(s + 11); }
    float t = frameTimeCounter;
    vec4 r = fxRandom(i, e + 34, serial);
    float hot = exp(-old * 0.9);
    vec3 swirl = vec3(sin(p.y * 0.9 + r.x * 6.3 + t * 0.7), 0.35 * sin(p.x * 0.8 + r.y * 6.3 + t * 0.5), cos(p.y * 0.8 + r.z * 6.3 - t * 0.6));
    vec3 aim = fxWind(t) * smoothstep(0.0, 3.0, old) + swirl * 0.34 + vec3(0.0, mix(0.42, 0.95, hot) * (0.75 + 0.5 * r.w), 0.0);
    if (kind == FK_ERUPTION) aim += vec3(0.0, 1.3 * exp(-old * 0.5), 0.0);
    else if (kind == FK_METEOR && old > 0.0) aim += vec3(0.0, i < 44 ? 1.1 * exp(-old * 0.7) : 1.7, 0.0);
    else if (kind == FK_SPLASH) aim -= vec3(0.0, 1.1, 0.0);
    else if (kind == FK_SHOCK) aim *= vec3(1.0, 0.4, 1.0);
    if (kind == FK_FIREBALL) aim += vec3(0.0, i < 28 ? 0.9 * exp(-old) : 1.5, 0.0);
    else if (kind == FK_ICE) aim = fxWind(t) * 0.25 + swirl * vec3(0.30, 0.05, 0.30) - vec3(0.0, 0.42, 0.0);        // cold air stays low
    v += (aim - v) * (1.0 - exp(-dt * mix(1.1, 3.6, exp(-old * 1.6))));
#if ENV_RESPONSE > 0 && FX_SMOKE > 0
    // The emitter already supplies its own launch velocity. A later, nearby
    // blast should roll the plume away before the normal wall collision step.
    if (!born && kind != FK_WHIRL && (fxLive() & 255u & ~(1u << e)) != 0u) {
        vec4 front = fxFront(origin + p, e);
        v += (front.xyz * 3.4 + vec3(0.0, 0.65 * front.w, 0.0)) * frontStrength();
    }
#endif
    float radius = plan.size * power * (0.32 + 1.15 * (1.0 - exp(-old * 1.7)) + 0.10 * old);
    if (kind == FK_WHIRL) {                                                        // on rails: round and up, then again from the foot
        float climb = pow(fract((float(i) + r.x) / float(FX_PUFFS) + age * 0.30), 1.35), high = 5.2 * climb * sqrt(power);
        float rim = (0.16 + 0.34 * high) * (0.7 + 0.5 * r.y), turn = float(i) * 2.39996 - age * mix(7.5, 4.2, climb) - high * 0.9;
        p = vec3(cos(turn) * rim + 0.22 * high * sin(age * 0.9 + high * 0.35), 0.12 + high, sin(turn) * rim + 0.18 * high * cos(age * 0.7 + high * 0.4));
        radius = plan.size * power * (0.62 + 1.35 * climb);
        fxPut3(s, p); fxPut3(s + 3, vec3(climb)); fxPut(s + 6, radius);
        fxPut3(s + 8, vec3(radius)); fxPut3(s + 11, vec3(radius));
        return;
    }
    if (fxSolid(origin + p)) fxFree(origin, p);
    for (int axis = 0; axis < 3; axis++) {                                        // puffs keep their middle off walls and slide along them
        vec3 d = vec3(0.0);
        d[axis] = v[axis] < 0.0 ? -1.0 : 1.0;
        float keep = min(radius * 0.35, 0.45), go = abs(v[axis]) * dt;
        FxHit h = fxTrace(origin + p, d, go + keep, FX_AIR);
        if (h.hit) { p += d * max(h.t - keep, 0.0); v[axis] *= -0.12; } else p += d * go;
    }
    // How far the puff may spread each way. Eased, so passing a corner does not pop.
    vec3 at = origin + p;
    vec3 lowRoom = vec3(room(at, vec3(-1, 0, 0), radius), room(at, vec3(0, -1, 0), radius), room(at, vec3(0, 0, -1), radius));
    vec3 highRoom = vec3(room(at, vec3(1, 0, 0), radius), room(at, vec3(0, 1, 0), radius), room(at, vec3(0, 0, 1), radius));
    if (born) { near3 = lowRoom; far3 = highRoom; }
    near3 += clamp(lowRoom - near3, vec3(-7.0 * dt), vec3(2.6 * dt));
    far3 += clamp(highRoom - far3, vec3(-7.0 * dt), vec3(2.6 * dt));
    fxPut3(s, p); fxPut3(s + 3, v); fxPut(s + 6, radius);
    fxPut3(s + 8, near3); fxPut3(s + 11, far3);
}
void main() {
#if FX_ON
    int id = int(gl_GlobalInvocationID.x), room4 = FX_SLOTS * FX_SPARK_ROOM;
    if (id < room4) {
#if FX_SPARKS > 0
        int i = id % FX_SPARK_ROOM;
        if (i < FX_SPARKS) spark(id / FX_SPARK_ROOM, i);
#endif
    } else {
#if FX_SMOKE > 0
        id -= room4;
        if (id < FX_SLOTS * FX_PUFFS) puff(id / FX_PUFFS, id % FX_PUFFS);
#endif
    }
#endif
}
