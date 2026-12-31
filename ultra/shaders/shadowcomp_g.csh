#version 430 compatibility
// Pool simulation, first half step: where water stands, and everything that stirs it.
#include "/lib/common.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#if WATER_SIM == 1
const ivec3 workGroups = ivec3(64, 64, 1);
#include "/lib/voxel.glsl"
#define WAVE_WRITER
#include "/lib/waves.glsl"
#include "/lib/wave_step.glsl"
uniform usampler2D waveTouch;
// Colour buffers are not bound in shadow passes, so the biome says whether it rains here.
uniform int biome_precipitation;
#if FX_ON
#include "/lib/fx.glsl"
#if ENV_RESPONSE > 0
#include "/lib/shove.glsl"
#endif
#endif
shared uint waterTop, roofTop;
// Which half blocks something moving filled around the waterline.
float dipped(ivec2 quarter, int half_, float camera, float surface) {
    uint bits = texelFetch(waveTouch, (quarter & 255) + ivec2(0, half_ * 256), 0).r;
    if (bits == 0u) return 0.0;
    float low = floor(camera) - 12.0; int a = int(floor((surface - 1.45 - low) * 2.0)), b = int(floor((surface + 0.15 - low) * 2.0));
    if (b < 0 || a > 31) return 0.0;
    a = max(a, 0); b = min(b, 31);
    return (bits >> a & (0xFFFFFFFFu >> (31 - (b - a)))) != 0u ? 1.0 : 0.0;
}
void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy), base = waveBase(cameraPosition), w = base + ((idx - base) & (WAVE_N - 1));
    // The 64 cells of a block share the search for its water, from a little above the eye downwards.
    if (gl_LocalInvocationIndex == 0u) { waterTop = 0u; roofTop = 0u; }
    memoryBarrierShared(); barrier();
    ivec2 column = (w >> 3) - ivec2(floor(cameraPosition.xz)) + VOX.xz / 2;
    int y = VOXEL_Y / 2 + 10 - int(gl_LocalInvocationIndex);
    if (y >= 0) {
        uint v = texelFetch(voxelTex, ivec3(column.x, y, column.y), 0).r;
        if (voxWater(v)) { if (!voxWater(texelFetch(voxelTex, ivec3(column.x, y + 1, column.y), 0).r)) atomicMax(waterTop, uint(y + 1)); }
        else if (v != 0u && !voxPartial(v)) atomicMax(roofTop, uint(y + 1));
    }
    memoryBarrierShared(); barrier();
    if (waterTop == 0u) { imageStore(waveImg, idx + ivec2(0, WAVE_N), vec4(0.0)); return; }
    int top = int(waterTop) - 1, deep = 0;
    for (int i = 1; i <= 3 && top - i >= 0; i++) { if (!voxWater(texelFetch(voxelTex, ivec3(column.x, top - i, column.y), 0).r)) break; deep++; }
    float ground = float(top - VOXEL_Y / 2) + floor(cameraPosition.y), code = ground + 65.0 + 0.25 * float(deep), surface = ground + 0.89;
    vec4 s = waveOld(idx, 0);
    ivec2 was = waveBase(previousCameraPosition);
    bool fresh = frameCounter < 2 || any(lessThan(w, was)) || any(greaterThanEqual(w, was + WAVE_N));
    if (fresh || waveLevel(s.a) != waveLevel(code) || any(isnan(s)) || any(isinf(s))) s = vec4(0.0);
    s.a = code;

    float dt = clamp(frameTime, 0.0, 0.05), t = frameTimeCounter;
    vec2 p = mod(vec2(w) * 0.125, 4096.0);
    // Gusts lean on the surface and travel with the wind.
    vec2 g = p - vec2(1.9, 0.8) * t;
    float push = ((cloudy(g * 0.34) - 0.5) * 0.30 + (cloudy(g * 1.05 + 9.0) - 0.5) * 1.2) * waveWind();
    if (rainStrength > 0.05 && roofTop < waterTop && realSky()) {                    // drops, each two cells wide
        float wet = biome_precipitation == 1 ? rainStrength : 0.0;
        if (hash13(vec3(mod(vec2(w >> 1), 1024.0), float(frameCounter % 1024))) < wet * dt * 0.16) s.r -= 0.055 * WAVE_I;
    }
    // Bodies push the water away where they enter and let it fall back where they leave.
    float now = 0.0, then = 0.0; int turn = frameCounter & 1;
    vec2 fine = vec2(w & 1) * 0.5 - 0.25;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        vec2 off = vec2(i, j) - fine; float k = exp(-dot(off, off) * 2.6) * 0.95; ivec2 q = (w >> 1) + ivec2(i, j);
        now += k * dipped(q, turn, cameraPosition.y, surface); then += k * dipped(q, 1 - turn, previousCameraPosition.y, surface);
    }
    float moved = frameCounter < 3 || fresh ? 0.0 : clamp(min(now, 1.0) - min(then, 1.0), -1.0, 1.0);
    s.r -= 0.15 * moved * WAVE_I; s.b += 0.75 * abs(moved);
    // A fall beside this block churns the water under it.
    vec2 f = (vec2(w & 7) + 0.5) / 8.0; float churn = 0.0;
    const ivec2 way[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
    for (int i = 0; i < 4; i++) if (voxWater(texelFetch(voxelTex, ivec3(column.x + way[i].x, top + 1, column.y + way[i].y), 0).r)) {
        float d = way[i].x != 0 ? (way[i].x > 0 ? 1.0 - f.x : f.x) : (way[i].y > 0 ? 1.0 - f.y : f.y); churn = max(churn, exp(-d * d * 3.2));
    }
    if (churn > 0.0) { push += churn * (hash13(vec3(mod(vec2(w >> 1), 1024.0), float(frameCounter % 1024) + 0.5)) - 0.5) * 62.0; s.b += churn * dt * 1.6; }
#if FX_ON && FX_RINGS > 0
    if (t - fxGet(FX_RING_LAST) < 0.1) for (int i = 0; i < 32; i++) {               // leaves, rubble and drips the effects dropped in
        float age = t - fxGet(FX_RING + i * 2 + 1);
        if (!(age >= 0.0 && age < max(frameTime, 0.001))) continue;
        uint q = fxGetU(FX_RING + i * 2);
        vec2 d = mod(vec2(w) * 0.125 - vec2(q & 16383u, (q >> 14) & 16383u) / 64.0 + 128.0, 256.0) - 128.0;
        s.r -= 0.09 * float(q >> 28) / 15.0 * exp(-dot(d, d) * 34.0) * WAVE_I;
    }
#endif
#if FX_ON && ENV_RESPONSE > 0
    if ((fxLive() & 255u) != 0u && WAVE_I > 0.0) {
        vec2 rel = (vec2(w - ivec2(floor(cameraPosition.xz)) * 8) + 0.5) * 0.125 - fract(cameraPosition.xz);
        vec4 front = fxShove(vec3(rel.x, surface - cameraPosition.y, rel.y));
        // One velocity impulse, not a continuous source. The existing solver
        // carries the displaced crest and foam across connected water cells.
        float kick = min(front.w, 1.5) * frontStrength() * WAVE_I;
        s.g = clamp(s.g - kick * 0.82, -3.2, 3.2);
        s.b += kick * 0.26;
    }
#endif
    waveStep(idx, 0, s, dt * 0.5, push);
    vec2 rim = abs(vec2(w - base) - 255.5); s.rg *= 1.0 - 0.2 * smoothstep(236.0, 255.0, max(rim.x, rim.y));      // nothing bounces off the edge of the grid
    imageStore(waveImg, idx + ivec2(0, WAVE_N), s);
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
