#include "/lib/wind.glsl"
uniform vec3 relativeEyePosition;
vec3 sway(vec3 player, int id, vec3 mid, float sky) {
#ifdef SWAY
    vec3 w = player + cameraPosition;
    float t = frameTimeCounter, open = smoothstep(0.1, 0.9, sky), blow = windGust(w.xz) * open, gust = (0.30 + 0.70 * blow) * (0.55 + 0.9 * rainStrength) * open;
    vec3 way = vec3(WIND_WAY.x, 0.0, WIND_WAY.y);
    if (id == 10005) {
        vec3 p = vec3(sin(t * 1.3 + w.z * 1.1 + w.y * 0.6), sin(t * 1.7 + w.x * 0.9), cos(t * 1.1 + w.x * 1.2 + w.y * 0.5));
        return p * 0.017 * gust + way * 0.016 * blow * (0.6 + 0.4 * sin(t * 2.6 + w.x * 1.7 + w.y));
    }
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
