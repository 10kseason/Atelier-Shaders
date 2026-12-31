#version 430 compatibility
// Trodden grass on a grid of quarter blocks, 64 blocks wide, fixed in the world. Also deals out the places for flags and wipes the page of touches.
#include "/lib/common.glsl"
#define MOVE_WRITER
#include "/lib/fx.glsl"
#include "/lib/move.glsl"
#include "/lib/shove.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#if MOVE_ANY
const ivec3 workGroups = ivec3(32, 32, 1);
#include "/lib/touch.glsl"
layout(rgba32f) uniform image2D moveImg;
layout(r32ui) uniform writeonly uimage2D waveTouchImg;
uniform vec3 relativeEyePosition;
#if FLAG_CLOTH == 1
// Flags keep their place while they are seen. New ones take a free place, the nearest first come by chance.
void dealFlags() {
    int o = moveOld(), page = frameCounter & 1; float now = mod(float(frameCounter), 65536.0);
    vec4 slot[FLAGS]; bool fresh = frameCounter < 2;
    for (int s = 0; s < FLAGS; s++) {
        slot[s] = fresh ? vec4(0.0) : imageLoad(moveImg, flagTexel(s, o, 0));
        if (!(slot[s].x > 0.0) || mod(now - slot[s].y + 65536.0, 65536.0) > 90.0) slot[s] = vec4(0.0);
    }
    for (int i = 0; i < 256; i++) {
        float key = float(texelFetch(waveTouch, ivec2(i, 512 + page), 0).r);
        if (key == 0.0) continue;
        int free = -1; bool known = false;
        for (int s = 0; s < FLAGS; s++) {
            if (slot[s].x == key) { slot[s].y = now; known = true; break; }
            if (slot[s].x == 0.0 && free < 0) free = s;
        }
        if (!known && free >= 0) slot[free] = vec4(key, now, 0.0, 0.0);
    }
    for (int s = 0; s < FLAGS; s++) imageStore(moveImg, flagTexel(s, page, 0), slot[s]);
}
#endif
void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy); int o = moveOld(), page = frameCounter & 1;
#if FLAG_CLOTH == 1
    if (gl_GlobalInvocationID.xy == uvec2(0u)) dealFlags();
    imageStore(waveTouchImg, ivec2(idx.x, 512 + o), uvec4(0u));
#endif
#if WATER_SIM == 0
    imageStore(waveTouchImg, idx + ivec2(0, o * 256), uvec4(0u));                     // with the pool simulation on, that one wipes it
#endif
#if GRASS_BEND == 1
    ivec2 base = (ivec2(floor(cameraPosition.xz)) - 32) * 4, w = base + ((idx - base) & (BEND_N - 1)), was = (ivec2(floor(previousCameraPosition.xz)) - 32) * 4;
    vec4 s = imageLoad(moveImg, bendTexel(w, o, 0)), m = imageLoad(moveImg, bendTexel(w, o, 1));    // lean and its speed | what it leans towards, level
    if (frameCounter < 2 || any(lessThan(w, was)) || any(greaterThanEqual(w, was + BEND_N)) || any(isnan(s)) || any(isinf(s)) || any(isnan(m))) { s = vec4(0.0); m = vec4(0.0); }
    vec2 at = (vec2(w - ivec2(floor(cameraPosition.xz)) * 4) + 0.5) * 0.25 - fract(cameraPosition.xz);
    float dt = clamp(frameTime, 0.0, 0.05), press = 0.0, feet = 1e9; vec2 away = vec2(0.0);
    // Legs and bodies. What stands on a spot presses it down, and blades beside it lean away.
    if (max(abs(at.x), abs(at.y)) < 30.0) for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
        uint bits = touchBits(w + ivec2(i, j));
        if (bits == 0u) continue;
        float k = exp(-float(i * i + j * j) * 0.62);
        press += k; away -= vec2(i, j) * k; feet = min(feet, touchFloor() + 0.5 * float(findLSB(bits)));
    }
    vec3 own = -relativeEyePosition - vec3(0.0, 1.62, 0.0);                             // the player is here whether or not the game draws them
    float r = length(at - own.xz), mine = 1.0 - smoothstep(0.18, 0.62, r);
    if (mine > 0.0) { press += mine * 1.4; away += (at - own.xz) / max(r, 0.05) * mine * 1.5; feet = min(feet, own.y + cameraPosition.y); }
    press = min(press, 1.0);
    vec2 go = (cameraPosition.xz - previousCameraPosition.xz) / max(dt, 0.002);
    if (press > 0.05) {
        if (mine > 0.0) away += go * 0.10;                                               // they fall the way one walks
        if (dot(away, away) < 0.04) away = dot(m.xy, m.xy) > 0.04 ? m.xy : dot(s.xy, s.xy) > 0.001 ? s.xy : WIND_WAY + 0.4 * (hash12(mod(vec2(w), 512.0)) - 0.5);
        vec2 aim = normalize(away) * 1.30 * smoothstep(0.03, 0.55, press);
        if (dot(aim, aim) > 0.7 * dot(m.xy, m.xy) || abs(m.z - feet) > 1.0) { m.xy = mix(m.xy, aim, 1.0 - exp(-16.0 * dt)); m.z = feet; }
        if (m.z > 5000.0) m.z = feet;
    }
    vec4 gust = fxShove(vec3(at.x, 0.0, at.y) + vec3(0.0, fxShoveLevel(at), 0.0));
    if (gust.w > 0.02) {
        vec2 out2 = normalize(gust.xz + vec2(1e-4, 0.0));
        s.zw += out2 * gust.w * 17.0; m.xy = mix(m.xy, out2 * 1.30, smoothstep(0.10, 0.75, gust.w)); m.z = 9999.0;
    }
    if (dot(m.xy, m.xy) + dot(s, s) < 1e-6) { s = vec4(0.0); m = vec4(0.0); }
    else {
        for (int i = 0; i < 2; i++) { s.zw += (95.0 * (m.xy - s.xy) - 4.6 * s.zw) * dt * 0.5; s.xy += s.zw * dt * 0.5; }
        float l = length(s.xy); if (l > 1.45) { s.xy *= 1.45 / l; s.zw *= 0.4; }
        float flat2 = length(m.xy);                                                       // springs up a little at once, the rest takes its time
        m.xy *= exp(-dt * (1.0 + 3.0 * smoothstep(0.85, 1.25, flat2)) * (press > 0.05 ? 0.0 : 1.0) * (1.0 + 1.2 * (1.0 - smoothstep(0.0, 0.5, flat2))) / GRASS_RISE);
    }
    imageStore(moveImg, bendTexel(w, page, 0), s); imageStore(moveImg, bendTexel(w, page, 1), m);
#endif
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
