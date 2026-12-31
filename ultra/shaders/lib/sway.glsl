#include "/lib/wind.glsl"
uniform vec3 relativeEyePosition;
#include "/lib/move.glsl"
#define BLOCK_FLAG 10030
#define BLOCK_TALL 10036
#define BLOCK_TALLER 10037
vec3 sway(vec3 player, int id, vec3 mid, float sky) {
#ifdef SWAY
    vec3 w = player + cameraPosition;
    float t = frameTimeCounter, open = smoothstep(0.1, 0.9, sky), blow = windGust(w.xz) * open, gust = (0.30 + 0.70 * blow) * (0.55 + 0.9 * rainStrength) * open;
    vec3 way = vec3(WIND_WAY.x, 0.0, WIND_WAY.y);
    if (id == 10005) {
        vec3 p = vec3(sin(t * 1.3 + w.z * 1.1 + w.y * 0.6), sin(t * 1.7 + w.x * 0.9), cos(t * 1.1 + w.x * 1.2 + w.y * 0.5));
#if LEAF_SPRING == 1
        return p * 0.012 * gust + boughAt(player);
#endif
        return p * 0.017 * gust + way * 0.016 * blow * (0.6 + 0.4 * sin(t * 2.6 + w.x * 1.7 + w.y));
    }
#if GRASS_BEND == 1
    if (id == 10006 || id == BLOCK_TALL || id == BLOCK_TALLER) {
        float h = sat(0.5 - mid.y / 64.0), up = id == 10006 ? 1.0 : 0.5, high = h + (id == BLOCK_TALLER ? 1.0 : 0.0);
        if (high < 0.01) return vec3(0.0);
        vec2 lean = vec2(sin(t * 1.9 + w.x + w.z * 0.7), cos(t * 1.6 + w.z * 1.1)) * 0.050 * gust
                  + way.xz * (0.115 + 0.05 * rainStrength) * blow * (0.72 + 0.28 * sin(t * 5.3 - w.x * 1.3 - w.z * 0.6));
        vec2 down = bendAt(player, floor(w.y - h + 0.02 + 0.5) - (id == BLOCK_TALLER ? 1.0 : 0.0));
        lean = lean * (1.0 - 0.8 * sat(length(down))) * up + down;                  // what lies flat no longer catches the wind
        float l = length(lean), a = min(l, 1.36);
        if (a < 1e-4) return vec3(0.0);
        return vec3(lean.x / l * sin(a), cos(a) - 1.0, lean.y / l * sin(a)) * high;
    }
#endif
    if (id == 10006) {
        float top = mid.y < 0.0 ? 1.0 : 0.0;
        vec3 p = vec3(sin(t * 1.9 + w.x + w.z * 0.7), 0.0, cos(t * 1.6 + w.z * 1.1)) * 0.050 * gust;
        p += way * (0.115 + 0.05 * rainStrength) * blow * (0.72 + 0.28 * sin(t * 5.3 - w.x * 1.3 - w.z * 0.6));       // lies over as the gust passes, and shivers
        vec3 foot = player + relativeEyePosition + vec3(0.0, 1.62, 0.0);          // seen from the feet of the player
        float near = length(foot.xz);
        p += vec3(foot.x, 0.0, foot.z) / max(near, 0.12) * 0.34 * smoothstep(1.15, 0.25, near) * smoothstep(1.5, 0.9, abs(foot.y - 0.4));   // and parts where someone walks
        p.y -= dot(p.xz, p.xz) * 0.9;
        return p * top;
    }
    if (id == 10009) {
        float drop = sat(0.5 + mid.y / 64.0);                                  // hangs from the top of its block
        vec3 b = floor(w + mid / 64.0);
        float s = sin(t * 1.4 + b.x * 0.9 + b.z * 0.7);
        return vec3(s, 0.0, cos(t * 1.15 + b.x * 0.6 + b.z)) * 0.022 * drop * (0.4 + gust);
    }
#endif
    return vec3(0.0);
}
