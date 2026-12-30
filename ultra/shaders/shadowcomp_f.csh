#version 430 compatibility
// Effects 6 of 6: what hangs in the air, one cell per block. Red is mist, green how open the sky is,
// blue 1 just above open ground, alpha how hot the air is. It also notes where nature can let something loose.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#include "/lib/palette.glsl"
#define FX_WRITER
#define FX_COLLIDE
#include "/lib/fx.glsl"
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
const ivec3 workGroups = ivec3(12, 8, 12);
layout(rgba16f) uniform image3D fxAirImg;
uniform int biome_precipitation;
const ivec3 AIR = ivec3(48, 32, 48);
vec2 before(ivec3 c, int page) {
    if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, AIR))) return vec2(0.0);
    return imageLoad(fxAirImg, c + ivec3(0, 0, page * AIR.z)).rg;
}
bool full(uint b) { return b != 0u && !voxPartial(b); }
bool fiery(uint b) { return voxLava(b) || voxPartial(b) && voxLevel(b) > 6u && voxKind(b) == 1u; }
void main() {
#if FX_ON
    ivec3 c = ivec3(gl_GlobalInvocationID), v = c - AIR / 2 + VOX / 2, was = c + ivec3(floor(cameraPosition)) - ivec3(floor(previousCameraPosition));
    const ivec3 way[6] = ivec3[6](ivec3(1, 0, 0), ivec3(-1, 0, 0), ivec3(0, 0, 1), ivec3(0, 0, -1), ivec3(0, 1, 0), ivec3(0, -1, 0));
    int now = frameCounter & 1, old = 1 - now;
    vec2 here = before(was, old);
    if (!(here.x >= 0.0 && here.x < 50.0) || !(here.y >= 0.0 && here.y <= 1.0)) here = vec2(0.0);
    uint b = fxBlock(v), over = fxBlock(v + way[4]), under = fxBlock(v + way[5]);
    float mist = 0.0, dt = fxStep(), ground = 0.0, heat = 0.0;
    vec3 place = floor(mod(vec3(v - VOX / 2) + floor(cameraPosition), 4096.0));
    // Notes what can come loose where, for the pass that moves the pieces.
    int sort = -1;
    if (full(b) || b != 0u && voxPartial(b) && !voxWater(b) && !voxLava(b) && voxLevel(b) == 0u && voxKind(b) != 3u) {
        if (!voxPartial(b) && voxLevel(b) == 0u && voxKind(b) == 2u && !voxLava(b)) { if (under == 0u) sort = FN_LEAF; }
        else if (voxLava(b)) { if (FX_EMBERS > 0 && over == 0u) sort = FN_LAVA; }
        else if (FX_DRIPS > 0 && under == 0u && voxLevel(b) == 0u) {
            // Rain runs off the outer edge of a roof. Deep underground every ceiling may drip.
            if (cameraPosition.y < 56.0 && eyeBrightnessSmooth.y < 40) sort = realSky() ? FN_EAVE : -1;
            else if (wetness > 0.05) for (int i = 0; i < 4 && sort < 0; i++) if (fxBlock(v + way[i]) == 0u && fxBlock(v + way[i] + way[5]) == 0u && before(was + way[i], old).y > 0.5) sort = FN_EAVE;
        }
    } else if (voxWater(b)) {
        if (over == 0u && voxWater(fxBlock(v + way[0])) && voxWater(fxBlock(v + way[1])) && voxWater(fxBlock(v + way[2])) && voxWater(fxBlock(v + way[3]))) sort = FN_POOL;
    } else if (b != 0u && voxLevel(b) == 0u && voxKind(b) == 3u && over == 0u) sort = FN_PLANT;
    if (b == 0u || voxPartial(b) && !voxWater(b)) {
        float sum = 0.0, count = 0.0, source = 0.0;
        for (int i = 0; i < 6; i++) {
            uint n = i == 4 ? over : i == 5 ? under : fxBlock(v + way[i]);
            if (!full(n)) { sum += max(before(was + way[i], old).x, 0.0); count += 1.0; }
#if FX_SPRAY > 0
            if (i < 4 && voxWater(n)) {                                            // beside falling water; the foot is where it stops falling
                int high = 0, low = 0;
                for (int j = 1; j < 9 && voxWater(fxBlock(v + way[i] + ivec3(0, j, 0))) && fxBlock(v + ivec3(0, j, 0)) == 0u; j++) high++;
                for (int j = 1; j < 3 && voxWater(fxBlock(v + way[i] - ivec3(0, j, 0))) && fxBlock(v - ivec3(0, j, 0)) == 0u; j++) low++;
                if (high + low >= 2) { source += low == 0 ? min(float(high) * 0.8, 5.0) : 0.10; if (low == 0) sort = FN_FALL; }
            }
#endif
        }
        if (here.y > 0.5 && (full(under) || voxWater(under))) ground = 1.0;
#if FX_VAPOUR > 0
        if (here.y > 0.5 && realSky()) {
            float patch3 = smoothstep(0.42, 0.66, cloudy(place.xz * 0.21) * 0.65 + cloudy(place.xz * 0.6 + frameTimeCounter * 0.03) * 0.35);
            // Still water steams at daybreak, and wet ground when the sun comes out after rain.
            float dawn = (smoothstep(0.93, 0.985, sunAngle) + 1.0 - smoothstep(0.045, 0.10, sunAngle)) * (1.0 - rainStrength);
            if (voxWater(under)) source += 0.17 * dawn * (0.25 + patch3);
            if (full(under) && biome_precipitation == 1) source += 0.16 * patch3 * smoothstep(0.10, 0.6, wetness - rainStrength) * smoothstep(0.05, 0.35, sunDirection().y);
        }
#endif
        for (int j = 1; j < 5; j++) {                                              // hot air rises over lava and fire
            uint n = j == 1 ? under : fxBlock(v - ivec3(0, j, 0));
            if (fiery(n)) { heat = 1.0 - float(j - 1) * 0.24; break; }
            if (n != 0u) break;
        }
        // Spreads to its neighbours, drifts with the wind, thins out. Heavier than air, so it leans down.
        vec3 wind = fxWind(frameTimeCounter) * 1.4;
        float up = max(before(was - ivec3(wind.x > 0.0 ? 1 : -1, 0, 0), old).x, 0.0), above = max(before(was + ivec3(0, 1, 0), old).x, 0.0);
        mist = here.x + ((count > 0.0 ? sum / count : 0.0) - here.x) * min(1.5 * dt, 0.6) + (up - here.x) * min(abs(wind.x) * dt, 0.5) * 0.6 + (above - here.x) * min(0.5 * dt, 0.5);
        mist = max(mist * exp(-0.85 * dt) + source * dt * 1.5, 0.0);
        if (mist < 0.0015) mist = 0.0;
    }
    if (sort >= 0) {
        imageAtomicAdd(fxStateImg, fxCell(FX_COUNT + sort * 2 + now), 1u);
        uvec3 w = uvec3(mod(vec3(v - VOX / 2) + floor(mod(cameraPosition, 256.0)) + 256.0, 256.0));
        imageAtomicMax(fxStateImg, fxCell(FX_PLACE + now * 512 + sort * 64 + int(fxPcg(uvec4(w, uint(frameCounter))).x >> 26u)), fxShuffle(w.x | w.y << 8 | w.z << 16, uint(frameCounter)) | 1u << 24);
    }
    float open = here.y;
    if (((c.x + c.y * 3 + c.z * 5) & 7) == (frameCounter & 7) || length(cameraPosition - previousCameraPosition) > 0.9) {
        vec3 at = vec3(v) + 0.5 - vec3(VOX / 2) - fract(cameraPosition);
        bool air = b == 0u || voxPartial(b) && voxKind(b) == 3u && voxLevel(b) == 0u && !voxWater(b);
        open = air && !fxTrace(at, vec3(0.02, 1.0, 0.01), 26.0, FX_DRY).hit ? 1.0 : (air ? 0.0 : open);
    }
    imageStore(fxAirImg, c + ivec3(0, 0, now * AIR.z), vec4(mist, open, ground, heat));
    if (mist > 0.004) imageStore(fxStateImg, fxCell(FX_AIRY), uvec4(uint(frameCounter)));
    if (heat > 0.0) imageStore(fxStateImg, fxCell(FX_HOT), uvec4(uint(frameCounter)));
#endif
}
