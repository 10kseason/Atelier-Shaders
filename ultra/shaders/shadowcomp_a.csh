#version 430 compatibility
// Effects 1 of 6: reads the signals and keeps one record per effect.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#include "/lib/palette.glsl"
#define FX_WRITER
#define FX_COLLIDE
#include "/lib/fx.glsl"
layout(local_size_x = 1) in;
const ivec3 workGroups = ivec3(8, 1, 1);
uniform vec3 relativeEyePosition;
uniform int biome_precipitation;
uniform float thunderStrength;
struct Call { int kind; uint hue; uint serial; float power; float seconds; vec3 thrower; vec3 aim; };   // thrower: seen from the camera
float lasts(int kind, float seconds) {                                           // the main part, before it fades
    if (kind == FK_ICE || kind == FK_LEVITATE) return seconds > 0.0 ? seconds : 5.0;
    if (kind == FK_BEAM) return seconds > 0.0 ? seconds : 2.6;
    if (kind == FK_HEAL || kind == FK_ERUPTION) return seconds > 0.0 ? seconds : 4.0;
    if (kind == FK_CIRCLE || kind == FK_SHIELD || kind == FK_VOID || kind == FK_WHIRL || kind == FK_PORTAL) return seconds > 0.0 ? seconds : 7.0;
    return 0.0;
}
float leftover(int kind) {
    if (kind == FK_BLAST) return 15.0;
    if (kind == FK_FIREBALL) return 5.5;
    if (kind == FK_LIGHTNING) return 4.2;
    if (kind == FK_METEOR) return 11.0;
    if (kind == FK_SHATTER || kind == FK_LEVITATE) return 9.0;
    if (kind == FK_ERUPTION) return 7.0;
    if (kind == FK_LEAVES) return 13.0;
    if (kind == FK_FIREWORK) return 3.8;
    if (kind == FK_SHOCK || kind == FK_SPLASH) return 3.4;
    if (kind == FK_BEAM) return 2.6;
    return kind == FK_ICE ? 3.2 : 1.6;
}
void start(int a, Call c, vec3 rel, vec3 n) {
    fxPut3(a + FE_ORIGIN, mod(rel + mod(cameraPosition, 256.0), 256.0));
    fxPut3(a + FE_GOAL, mod(rel + mod(cameraPosition, 256.0), 256.0));
    fxPut(a + FE_AGE, 0.0);
    fxPutU(a + FE_SERIAL, c.serial);
    fxPut(a + FE_POWER, c.power);
    fxPut3(a + FE_CENTRE, n);
    fxPut(a + FE_HALF, 0.0);
    fxPut3(a + FE_NORMAL, n);
    fxPutU(a + FE_KIND, uint(c.kind));
    fxPutU(a + FE_HUE, c.hue);
    fxPut(a + FE_LAST, lasts(c.kind, c.seconds));
    vec3 from = c.thrower - rel;
    float far2 = length(from), flight = 0.0;
    if (c.kind == FK_FIREBALL && far2 > 0.8) flight = far2 / 26.0;
    if (c.kind == FK_SLASH && far2 > 0.8) flight = far2 / 30.0;
    if (c.kind == FK_METEOR) {
        vec3 up = normalize(vec3(0.62 * sin(float(c.serial) * 2.4 + 0.6), 1.0, 0.62 * cos(float(c.serial) * 1.7)));
        if (far2 < 0.8) from = up * max(fxTrace(rel + n * 0.3, up, 40.0, FX_DRY).t, 3.0);
        flight = max(length(from) / 36.0, 0.25);
    }
    vec3 tip = vec3(0.0);
    if (c.kind == FK_FIREWORK) { tip = vec3(0.0, max(fxTrace(rel + n * 0.2, vec3(0.0, 1.0, 0.0), 13.0 * sqrt(c.power), FX_DRY).t - 1.0, 1.0), 0.0); flight = 0.35 + 0.05 * tip.y; }
    fxPut3(a + FE_TIP, tip);
    fxPut3(a + FE_AIM, c.aim);
    uint skin = fxBlock(ivec3(floor(toGrid(rel - n * 0.5)))) & 0xFFFFFFu;
    fxPutU(a + FE_SKIN, skin == 0u ? 0x8A8480u : skin);
    if (c.kind == FK_LIGHTNING && far2 < 0.8) {                                    // from the sky, or from the ceiling of a cave
        vec3 up = normalize(vec3(0.16 * sin(float(c.serial) * 2.4), 1.0, 0.16 * cos(float(c.serial) * 1.7)));
        from = up * max(fxTrace(rel + n * 0.1, up, 26.0, FX_DRY).t, 1.0);
    }
    fxPut(a + FE_FLIGHT, flight);
    fxPut3(a + FE_FROM, from);
    for (int i = 0; i < 4; i++) fxPut(a + FE_HITS + i * 4 + 3, -99.0);
    fxPutU(a + FE_HIT_COUNT, 0u); fxPutU(a + FE_HIT_SEEN, 0u); fxPutU(a + FE_AUTO, 0u);
    fxPutU(a + FE_ALIVE, 1u);
}
// The mod only knows which block the player looks at. The exact surface, half way up a slab or on a snow layer, is found here.
void settle(int a, Call c, vec3 rel, vec3 d, float reach) {
    vec3 n = vec3(0.0, 1.0, 0.0);
    if (IS(c.kind, 1 << FK_PORTAL | 1 << FK_HEAL | 1 << FK_LEVITATE | 1 << FK_FIREWORK | 1 << FK_ERUPTION | 1 << FK_LEAVES)) {   // these stand on the ground
        FxHit wall = fxTrace(rel, d, reach, FX_WATER);
        if (d.y > -0.9) rel += d * (wall.t - 0.6);
        d = vec3(0.0, -1.0, 0.0); reach = max(reach, 6.0);
    }
    if (fxSolid(rel)) {                                                           // inside a block: use the side the camera sees
        float away = length(rel);
        d = rel / max(away, 1e-3);
        rel = d * max(fxTrace(vec3(0.0), d, away, FX_WATER).t - 0.05, 0.0);
    }
    FxHit h = fxTrace(rel, d, reach, FX_WATER);
    if (!h.hit) {                                                                 // looked past an edge or into plants: drop to the ground
        vec3 over = rel + d * min(reach, 0.6);
        FxHit down = fxTrace(over, vec3(0.0, -1.0, 0.0), 1.6, FX_WATER);
        if (down.hit || c.kind != FK_FIREBALL) { rel = over; d = vec3(0.0, -1.0, 0.0); h = down; }
    }
    if (h.hit && dot(h.n, h.n) > 0.5) { rel += d * h.t + h.n * 0.04; n = h.n; }
    start(a, c, rel, n);
}
// A beam is held: its near end follows the hand, its far end is wherever the first block stands.
void sweep(int a, float k) {
    vec3 origin = fxFromCamera(fxGet3(a + FE_ORIGIN)), hand = fxGet3(a + FE_FROM), way = normalize(mix(fxGet3(a + FE_AIM), fxGet3(a + FE_HITS), k) + vec3(1e-5));
    vec3 goal = fxFromCamera(fxGet3(a + FE_GOAL)) - origin;
    hand = length(goal - hand) > 6.0 ? goal : mix(hand, goal, k);
    FxHit h = fxTrace(origin + hand, way, fxGet(a + FE_HITS + 3), FX_WATER);
    fxPut3(a + FE_FROM, hand); fxPut3(a + FE_AIM, way); fxPut3(a + FE_TIP, hand + way * max(h.t - 0.03, 0.1));
    fxPut3(a + FE_NORMAL, h.hit && dot(h.n, h.n) > 0.5 ? h.n : -way);
}
void aimBeam(int a, vec3 hand, vec3 way, float reach) {
    fxPut3(a + FE_GOAL, mod(hand + mod(cameraPosition, 256.0), 256.0));
    fxPut3(a + FE_HITS, way); fxPut(a + FE_HITS + 3, reach + 1.5);
}
void blow(int a, vec3 from, float age) {
    uint k = fxGetU(a + FE_HIT_COUNT), j = k % 4u;
    fxPut3(a + FE_HITS + int(j) * 4, normalize(from + vec3(0.0, 1e-4, 0.0)));
    fxPut(a + FE_HITS + int(j) * 4 + 3, age);
    fxPutU(a + FE_HIT_TAG + int(j), k + 1u);
    fxPutU(a + FE_HIT_COUNT, k + 1u);
}
// Colour, strength and place of the light an effect gives off.
void shine(int e, int a, int kind, float age) {
    float power = fxGet(a + FE_POWER), last = fxGet(a + FE_LAST), t = frameTimeCounter, bright = 0.0;
    vec3 n = fxGet3(a + FE_NORMAL), at = n * 0.8, hue = fxTintOf(e);
    float waver = 0.86 + 0.14 * sin(t * 23.0 + float(e)) * sin(t * 37.0 + 1.7);
    if (kind == FK_BLAST) bright = 46.0 * exp(-age * 6.0) + 5.0 * exp(-age * 1.7) * waver;
    else if (kind == FK_FIREBALL) {
        float after = age - fxGet(a + FE_FLIGHT);
        if (after < 0.0) { at = fxThrown(a, age); bright = 9.0 * waver * smoothstep(0.0, 0.08, age); }
        else bright = 44.0 * exp(-after * 5.0) + 8.0 * waver * (1.0 - smoothstep(1.6, 4.2, after));
    } else if (kind == FK_LIGHTNING) { at = n * 1.3; bright = 95.0 * fxFlash(age) + 2.2 * step(0.04, age) * exp(-age * 2.6) * (0.4 + 0.6 * step(0.5, fract(age * 13.0))); }
    else if (kind == FK_ICE) { at = n * 1.0; bright = 1.7 * smoothstep(0.0, 0.4, age) * (1.0 - smoothstep(last, last + 0.25, age)) + 9.0 * exp(-abs(age - last - 0.05) * 14.0) + 6.0 * exp(-abs(age - 0.16) * 12.0); }
    else if (kind == FK_CIRCLE) { at = n * 0.75; bright = 4.6 * smoothstep(0.1, 1.0, age) * (0.9 + 0.1 * sin(t * 3.0)) * (1.0 - smoothstep(last, last + 0.25, age)) + 26.0 * smoothstep(last - 0.5, last, age) * exp(-max(age - last, 0.0) * 9.0); }
    else if (kind == FK_SHIELD) {
        at = vec3(0.0, 0.7, 0.0);
        bright = 1.8 * smoothstep(0.0, 0.8, age) * (1.0 - smoothstep(last - 0.4, last + 0.1, age));
        for (int i = 0; i < 4; i++) {
            float since = age - fxGet(a + FE_HITS + i * 4 + 3);
            if (since < 0.0 || since > 1.0) continue;
            bright += 9.0 * exp(-since * 9.0); at = mix(at, fxGet3(a + FE_HITS + i * 4) * fxShieldSize(power) * 1.1, exp(-since * 7.0));
        }
    } else if (kind == FK_VOID) { at = fxVoidAt(n, power); bright = 9.0 * smoothstep(0.1, 1.2, age) * (1.0 - smoothstep(last - 0.35, last, age)) + 60.0 * step(last, age) * exp(-(age - last) * 8.0); }
    else if (kind == FK_WHIRL) { at = n * 1.6; bright = 0.8 * smoothstep(0.0, 1.0, age) * (1.0 - smoothstep(last - 0.6, last, age)); }
    else if (kind == FK_BEAM) { at = fxGet3(a + FE_TIP) + n * 0.5; bright = 15.0 * waver * smoothstep(0.15, 0.30, age) * (1.0 - smoothstep(last - 0.05, last + 0.15, age)); }
    else if (kind == FK_PORTAL) { at = vec3(0.0, 1.5, 0.0) + fxPortalFrame(a)[2] * 0.5; bright = 6.5 * fxPortalOpen(age, last) * (0.92 + 0.08 * sin(t * 5.0)); }
    else if (kind == FK_HEAL) { at = vec3(0.0, 1.0, 0.0); bright = 3.6 * smoothstep(0.0, 0.7, age) * (1.0 - smoothstep(last - 0.6, last, age)); }
    else if (kind == FK_METEOR) {
        float after = age - fxGet(a + FE_FLIGHT);
        if (after < 0.0) { at = fxThrown(a, age); bright = 34.0 * waver; }
        else { at = n * 1.4; bright = 150.0 * exp(-after * 4.2) + 11.0 * waver * (1.0 - smoothstep(2.6, 6.0, after)); }
    } else if (kind == FK_SLASH) {
        float after = age - fxGet(a + FE_FLIGHT);
        at = fxThrown(a, age) + n * 0.4; bright = after < 0.0 ? 5.0 : 20.0 * exp(-after * 10.0);
    } else if (kind == FK_LEVITATE) { at = n * 0.4; bright = 2.4 * smoothstep(0.0, 0.8, age) * (1.0 - smoothstep(last - 0.1, last + 0.1, age)); }
    else if (kind == FK_FIREWORK) {
        float after = age - fxGet(a + FE_FLIGHT);
        at = fxThrown(a, age); bright = after < 0.0 ? 4.0 : 120.0 * exp(-after * 3.4);
    } else if (kind == FK_ERUPTION) { at = n * 1.6; bright = (16.0 * waver * smoothstep(0.0, 0.3, age) + 6.0) * (1.0 - smoothstep(last, last + 2.5, age)); }
    else if (kind == FK_SHOCK) { at = n * 0.8; bright = 10.0 * exp(-age * 9.0); hue = vec3(0.8, 0.9, 1.0); }
    fxPut3(a + FE_LIGHT, hue * bright * power);
    fxPut3(a + FE_LIGHT_AT, at);
}
// ---- weather and wind that nature brings by itself
void ease(int word, float goal, float up, float down) {
    float was = fxGet(word);
    if (!(was >= 0.0 && was <= 1.0)) was = 0.0;
    fxPut(word, clamp(was + clamp(goal - was, -down * fxStep(), up * fxStep()), 0.0, 1.0));
}
void weather() {
    float t = frameTimeCounter, wave = smoothstep(0.30, 0.95, 0.5 + 0.38 * sin(t * 0.17) + 0.30 * sin(t * 0.071 + 1.3));
    bool snows = uint(frameCounter) - fxGetU(FX_SNOWY) < 5u;
    ease(FX_STORM, FX_BLIZZARD > 0 && snows ? (FX_BLIZZARD > 1 ? 1.0 : wave) * smoothstep(0.2, 0.9, rainStrength) : 0.0, 0.22, 0.35);   // snow that is being drawn becomes a storm, in waves
    ease(FX_RAINY, FX_SQUALL > 0 && !snows && realSky() && biome_precipitation == 1 ? (0.25 + 0.75 * smoothstep(0.35, 0.85, 0.5 + 0.34 * sin(t * 0.23 + 2.0) + 0.30 * sin(t * 0.093))) * smoothstep(0.35, 0.95, rainStrength) * (0.72 + 0.28 * thunderStrength) : 0.0, 0.25, 0.25);
    ease(FX_SANDY, FX_SAND > 0 && fxDesert() ? max(smoothstep(0.2, 0.8, rainStrength) * (0.70 + 0.30 * wave), 0.20 * smoothstep(0.55, 0.95, 0.5 + 0.5 * sin(t * 0.13 + 4.0))) : 0.0, 0.15, 0.15);
}
void whirl() {                                                                   // one small whirlwind at a time
    int a = FX_DEVIL;
    float dt = fxStep(), t = frameTimeCounter, age = fxGet(a + 3), life = fxGet(a + 4);
    vec3 down = vec3(0.0, -1.0, 0.0);
    if (!(life > 0.0 && life < 60.0 && age >= 0.0 && age < life)) {
        if (life != 0.0) fxPut(a + 4, 0.0);
        if (FX_WHIRLS == 0 || !realSky() || rainStrength > 0.1 || sunDirection().y < 0.10 || eyeBrightnessSmooth.y < 150) return;
        vec4 r = fxRandom(7, frameCounter, uint(frameTimeCounter * 1000.0));
        if (r.x > dt / ((FX_WHIRLS > 1 ? 7.0 : 80.0) * (fxDesert() ? 0.4 : 1.0))) return;
        vec3 at = vec3(cos(r.y * 6.2832), 0.0, sin(r.y * 6.2832)) * (6.0 + 10.0 * r.z) + vec3(0.0, 4.0, 0.0);
        FxHit h = fxTrace(at, down, 14.0, FX_WATER);
        if (!h.hit || h.n.y < 0.9) return;
        at.y -= h.t - 0.02;
        uint v = fxBlock(ivec3(floor(toGrid(at - vec3(0.0, 0.25, 0.0)))));
        if (v == 0u || voxWater(v) || voxLevel(v) > 0u || fxTrace(at, vec3(0.02, 1.0, 0.01), 26.0, FX_DRY).hit) return;
        fxPut3(a, mod(at + mod(cameraPosition, 256.0), 256.0)); fxPut(a + 3, 0.0); fxPut(a + 4, 13.0 + 11.0 * r.w);
        fxPut(a + 5, 0.0); fxPut(a + 6, 0.0); fxPutU(a + 7, v & 0xFFFFFFu); fxPut(a + 8, r.z * 40.0);
        return;
    }
    vec3 at = fxDevilAt();
    float seed = fxGet(a + 8);
    vec2 v = vec2(fxGet(a + 5), fxGet(a + 6)), goal = WIND_WAY * 0.55 + vec2(sin(t * 0.71 + seed), cos(t * 0.53 + seed * 2.0)) * 0.9;
    v += (goal - v) * min(dt * 0.9, 1.0);
    at.xz += v * dt;
    FxHit h = fxTrace(at + vec3(0.0, 1.3, 0.0), down, 3.4, FX_WATER);
    if (h.hit && h.n.y > 0.5) at.y += (1.32 - h.t) * min(dt * 9.0, 1.0); else age = max(age, life - 2.5);      // ran into a wall or over an edge
    fxPut3(a, mod(at + mod(cameraPosition, 256.0), 256.0)); fxPut(a + 3, length(at) > 45.0 ? life : age + dt); fxPut(a + 5, v.x); fxPut(a + 6, v.y);
}
void wade() {                                                                    // someone walking through water leaves rings
    vec3 eye = -relativeEyePosition, step3 = cameraPosition - previousCameraPosition;
    float t = frameTimeCounter, speed = length(step3.xz) / max(frameTime, 1e-3);
    if (speed > 0.8 && speed < 14.0 && int(t * 3.4) != int((t - frameTime) * 3.4) && fxWet(eye - vec3(0.0, 1.5, 0.0)) && !fxWet(eye)) fxRing(eye, 0.55 + 0.05 * speed);
}
void main() {
#if FX_ON
    int e = int(gl_GlobalInvocationID.x), a = fxEmitter(e), s = e * 8;
    fxPutU(FX_COUNT + e * 2 + (frameCounter & 1), 0u);
    for (int i = 0; i < 64; i++) fxPutU(FX_PLACE + (frameCounter & 1) * 512 + e * 64 + i, 0u);
    if (e == 0) weather(); else if (e == 1) whirl(); else if (e == 2 && FX_RINGS > 0) wade();
    uint bit = 1u << e;
    if (fxGetU(a + FE_MAGIC) != FX_MAGIC) {                                       // fresh image: contents are not promised to be zero
        for (int i = 0; i < 64; i++) fxPutU(a + i, 0u);
        fxPutU(a + FE_MAGIC, FX_MAGIC);
        for (int i = 0; i < 8; i++) fxPutU(s + i, 0u);
        imageAtomicAnd(fxStateImg, fxCell(FX_LIVE), 0xFFu & ~bit);
        return;
    }
    uint w[8], least = 0xFFFFFFFFu;
    for (int i = 0; i < 8; i++) { w[i] = fxGetU(s + i); least = min(least, w[i]); }
    bool fresh = false;
    if (least >= 0x10000u) {
        for (int i = 0; i < 8; i++) fxPutU(s + i, 0u);
        Call c;
        c.serial = (w[3] >> 8) & 255u;
        c.power = 0.5 + float(w[3] & 255u) / 128.0;
        c.kind = min(int((w[5] >> 12) & 15u) + int((w[5] >> 17) & 1u) * 16, FX_KINDS - 1);
        c.aim = octDecode(vec2((w[4] >> 8) & 255u, w[4] & 255u) / 255.0);
        c.hue = w[5] & 255u;
        uint span = (w[5] >> 8) & 15u;                                            // two seconds a step, 15 means stop now
        c.seconds = span < 15u ? float(span) * 2.0 : 0.0;
        vec3 at = fxFromCamera(vec3(w[0] & 65535u, w[1] & 65535u, w[2] & 65535u) / 256.0);
        vec3 from = octDecode(vec2((w[6] >> 8) & 255u, w[6] & 255u) / 255.0);
        c.thrower = at + from * float(w[7] & 65535u) / 256.0;
        if (c.serial != (fxGetU(a + FE_SERIAL) & 255u)) {
            if (span < 15u) {
                if (c.kind == FK_SHIELD || c.kind == FK_HEAL && c.aim.y < -0.999) start(a, c, at, vec3(0.0, 1.0, 0.0));
                else if (c.kind == FK_BEAM) {                                      // told where the hand is and which way it points
                    c.thrower = at; start(a, c, at, vec3(0.0, 1.0, 0.0));
                    aimBeam(a, at, from, float(w[7] & 65535u) / 256.0); sweep(a, 1.0);
                } else settle(a, c, at, c.aim, 2.0);
                fresh = true;
            }
        } else if (fxGetU(a + FE_ALIVE) == 1u) {                                   // news of one that is already running
            float age = fxGet(a + FE_AGE);
            if (span == 15u) fxPut(a + FE_LAST, min(fxGet(a + FE_LAST), age + 0.6));
            if (c.kind == FK_BEAM) aimBeam(a, at, from, float(w[7] & 65535u) / 256.0);
            if (c.kind == FK_HEAL) fxPut3(a + FE_GOAL, vec3(w[0] & 65535u, w[1] & 65535u, w[2] & 65535u) / 256.0);
            if (c.kind == FK_SHIELD) {
                fxPut3(a + FE_GOAL, vec3(w[0] & 65535u, w[1] & 65535u, w[2] & 65535u) / 256.0);
                uint blows = w[7] & 255u;
                if (blows != fxGetU(a + FE_HIT_SEEN)) { fxPutU(a + FE_HIT_SEEN, blows); blow(a, from, age); }
            }
        }
    }
#if FX_DEMO > 0
    if (e == 7 && !fresh) {                                                        // no mod needed: one effect ahead of the camera every nine seconds
        uint beat = uint(frameTimeCounter / 9.0) + 1u;
        if (beat != fxGetU(a + FE_DEMO)) {
            fxPutU(a + FE_DEMO, beat);
            Call c;
            c.kind = FX_DEMO == 1 ? int(beat) % FX_KINDS : FX_DEMO - 2;
            c.hue = 0u; c.serial = 256u + beat; c.power = 1.0; c.seconds = c.kind == FK_BEAM ? 4.0 : IS(c.kind, 1 << FK_ICE | 1 << FK_HEAL | 1 << FK_LEVITATE | 1 << FK_ERUPTION) ? 5.0 : 6.6;
            // Where the crosshair points, or the ground below if nothing is near.
            vec3 d = normalize(-gbufferModelViewInverse[2].xyz);
            FxHit h = fxTrace(d * 0.4, d, 16.0, FX_WATER);
            if (!h.hit) { d = normalize(vec3(d.x, 0.0, d.z) + vec3(1e-4, 0.0, 0.0)); h = fxTrace(vec3(0.0), d, 9.0, FX_WATER); }
            vec3 p = d * max(h.t - 0.3, 0.0);
            vec3 hand = gbufferModelViewInverse[0].xyz * 0.45 - gbufferModelViewInverse[1].xyz * 0.35 + d * 0.6;
            c.thrower = c.kind == FK_FIREBALL || c.kind == FK_SLASH ? hand : p;
            c.aim = d;
            if (c.kind == FK_BEAM) {
                c.thrower = hand; start(a, c, hand, vec3(0.0, 1.0, 0.0));
                aimBeam(a, hand, normalize(p - hand), max(length(p - hand), 6.0)); sweep(a, 1.0);
            } else if (h.hit && (c.kind <= FK_ICE || c.kind == FK_SLASH || c.kind == FK_SHATTER || c.kind == FK_METEOR)) settle(a, c, p, d, 1.2);
            else settle(a, c, p, vec3(0.0, -1.0, 0.0), 24.0);
            fxPutU(a + FE_AUTO, 1u);
            fresh = true;
        }
    }
#endif
    if (!fresh) {
        if (fxGetU(a + FE_ALIVE) != 1u) { imageAtomicAnd(fxStateImg, fxCell(FX_LIVE), 0xFFu & ~bit); return; }
        fxPut(a + FE_AGE, fxGet(a + FE_AGE) + fxStep());
    }
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST) + fxGet(a + FE_FLIGHT);
    int kind = fxKind(e);
    if (age > last + leftover(kind) || (!fresh && length(cameraPosition - previousCameraPosition) > 32.0)) {
        fxPutU(a + FE_ALIVE, 0u);
        imageAtomicAnd(fxStateImg, fxCell(FX_LIVE), 0xFFu & ~bit);
        return;
    }
    if (kind == FK_BEAM && !fresh) sweep(a, 1.0 - exp(-fxStep() * 30.0));
    if (kind == FK_SHIELD || kind == FK_HEAL) {                                    // follows whoever carries it
        vec3 at = fxGet3(a + FE_ORIGIN), way = mod(fxGet3(a + FE_GOAL) - at + 128.0, 256.0) - 128.0;
        fxPut3(a + FE_ORIGIN, mod(at + way * (length(way) > 6.0 ? 1.0 : 1.0 - exp(-fxStep() * 22.0)), 256.0));
        if (kind == FK_SHIELD && fxGetU(a + FE_AUTO) == 1u) {
            uint k = fxGetU(a + FE_HIT_COUNT);
            if (age > 1.3 + 0.95 * float(k) && age < last - 0.8) {
                vec4 r = fxRandom(int(k), 70, fxGetU(a + FE_SERIAL));
                vec3 to = normalize(-fxOrigin(e));                                 // towards the camera, so the blows can be seen
                blow(a, normalize(to + vec3(0.0, 0.25, 0.0) + (r.xyz - 0.5) * 1.5), age);
            }
        }
    }
    shine(e, a, kind, age);
#if FX_SMOKE > 0
    // Fit the smoke box to last frame's puffs, with a little room for this frame's movement.
    uint serial = fxGetU(a + FE_SERIAL);
    vec3 lo = vec3(1e5), hi = vec3(-1e5);
    bool due = false;
    if (fxSmoky(kind)) for (int i = 0; i < FX_PUFFS; i++) {
        int p = fxPuff(e, i);
        FxPuffPlan plan = fxPuffPlan(e, i, serial);
        if (age < plan.delay || age - plan.delay > plan.life) continue;
        due = true;
        if (fxGetU(p + 7) != serial + 1u) continue;
        vec3 c = fxGet3(p);
        float r = fxGet(p + 6);
        lo = min(lo, c - r); hi = max(hi, c + r);
    }
    if (lo.x < hi.x) {
        vec3 half3 = (hi - lo) * 0.5 + 0.35;
        fxPut3(a + FE_CENTRE, (hi + lo) * 0.5);
        fxPut(a + FE_HALF, max(half3.x, max(half3.y, half3.z)));
    } else { fxPut3(a + FE_CENTRE, fxGet3(a + FE_NORMAL)); fxPut(a + FE_HALF, due ? 2.5 : 0.0); }
#endif
    imageAtomicOr(fxStateImg, fxCell(FX_LIVE), bit);
#endif
}
