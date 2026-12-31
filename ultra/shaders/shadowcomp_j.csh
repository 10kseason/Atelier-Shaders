#version 430 compatibility
// Branches. Every leaf block hangs on springs between its neighbours, and logs and walls hold still, so the tips of a crown swing furthest.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#define MOVE_WRITER
#include "/lib/fx.glsl"
#include "/lib/move.glsl"
#include "/lib/shove.glsl"
layout(local_size_x = 8, local_size_y = 4, local_size_z = 8) in;
#if LEAF_SPRING == 1
const ivec3 workGroups = ivec3(8, 8, 8);
#include "/lib/touch.glsl"
layout(rgba32f) uniform image2D moveImg;
void main() {
    ivec3 idx = ivec3(gl_GlobalInvocationID), base = boughBase(), w = base + ((idx - base) & (BOUGH_N - 1));
    int o = moveOld(), page = frameCounter & 1;
    ivec3 cell = w - ivec3(floor(cameraPosition)) + VOX / 2;
    uint v = texelFetch(voxelTex, cell, 0).r;
    bool leaf = v != 0u && voxLevel(v) == 0u && voxKind(v) == 2u;
    ivec2 to = boughTexel(w, page, 0);
    if (!leaf) {
        bool holds = v != 0u && !voxWater(v) && voxKind(v) != 3u && !voxPartial(v);
        imageStore(moveImg, to, vec4(0.0, 0.0, 0.0, holds ? 1.0 : 0.0)); imageStore(moveImg, to + ivec2(1, 0), vec4(0.0));
        return;
    }
    vec4 d = imageLoad(moveImg, boughTexel(w, o, 0)), s = imageLoad(moveImg, boughTexel(w, o, 1));
    ivec3 was = ivec3(floor(previousCameraPosition)) - ivec3(32, 12, 32);
    bool fresh = frameCounter < 2 || any(lessThan(w, was)) || any(greaterThanEqual(w, was + BOUGH_N)) || s.w < 0.5 || any(isnan(d)) || any(isnan(s)) || any(isinf(s));
    if (fresh) { d = vec4(0.0); s = vec4(0.0); }
    float dt = clamp(frameTime, 0.0, 0.04), t = frameTimeCounter, open = 0.0;
    vec3 pull = vec3(0.0), drag = vec3(0.0);
    const ivec3 way[6] = ivec3[6](ivec3(1, 0, 0), ivec3(-1, 0, 0), ivec3(0, 1, 0), ivec3(0, -1, 0), ivec3(0, 0, 1), ivec3(0, 0, -1));
    for (int i = 0; i < 6; i++) {
        ivec3 q = w + way[i], c = q - base;
        if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, BOUGH_N))) continue;
        vec4 n = imageLoad(moveImg, boughTexel(q, o, 0)), nv = imageLoad(moveImg, boughTexel(q, o, 1));
        if (n.w < 0.5) { open += 1.0; continue; }
        if (nv.w < 0.5) { pull -= 1.6 * d.xyz; drag -= s.xyz; }                      // a log or a wall
        else { pull += n.xyz - d.xyz; drag += nv.xyz - s.xyz; }
    }
    vec3 p = vec3(w - ivec3(floor(cameraPosition))) + 0.5 - fract(cameraPosition);
    vec2 world = vec2(w.xz) + 0.5;
    float blow = windGust(world), power = (0.25 + 0.75 * sat(open * 0.5)) * LEAF_SWING * (1.0 + 0.8 * rainStrength);
    vec2 g = mod(world, 4096.0) * 0.21 - WIND_WAY * t * 1.1;
    float a = cloudy(g + vec2(0.0, float(w.y) * 0.31)) - 0.5, b = cloudy(g * 1.7 + vec2(41.0, float(w.y) * 0.23)) - 0.5;
    vec3 push = vec3(WIND_WAY.x, 0.0, WIND_WAY.y) * (0.25 + 2.9 * blow * (0.8 + 1.2 * a)) + vec3(-WIND_WAY.y, 0.0, WIND_WAY.x) * b * 2.6 * (0.25 + blow);
    push.y = (a * 4.6 + b * 2.4) * (0.22 + 0.9 * blow) - 0.7 * blow - 0.5 * rainStrength;
    vec3 speed = s.xyz + (push * 0.68 * power + 46.0 * pull - 17.0 * d.xyz + 1.3 * drag - 1.5 * s.xyz) * dt;
    // Someone who stands on a branch weighs it down, and landing on it or leaving makes it swing.
    if (max(abs(p.x), abs(p.z)) < 28.0) {
        uint span = touchSpan(float(w.y) + 0.55, float(w.y) + 1.6); float weight = 0.0;
        for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) if ((touchBits(w.xz * 4 + ivec2(i, j)) & span) != 0u) weight += 0.5;
        speed.y -= min(weight, 1.0) * 26.0 * dt;
    }
    vec4 gust = fxShove(p);
    speed += (gust.xyz + vec3(0.0, 0.25 * gust.w, 0.0)) * 4.6 * LEAF_SWING * (0.35 + 0.65 * sat(open * 0.5));
    float fast = length(speed); if (fast > 7.0) speed *= 7.0 / fast;
    vec3 at = d.xyz + speed * dt;
    float far2 = length(at); if (far2 > 0.46) { at *= 0.46 / far2; speed *= 0.6; }
    imageStore(moveImg, to, vec4(at, 1.0)); imageStore(moveImg, to + ivec2(1, 0), vec4(speed, 1.0));
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
