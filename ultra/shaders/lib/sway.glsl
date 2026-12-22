vec3 sway(vec3 player, int id, vec3 mid, float sky) {
#ifdef SWAY
    vec3 w = player + cameraPosition;
    float t = frameTimeCounter, gust = (0.6 + 0.4 * sin(t * 0.37 + w.x * 0.05)) * (0.55 + 0.9 * rainStrength) * smoothstep(0.1, 0.9, sky);
    if (id == 10005) {
        vec3 p = vec3(sin(t * 1.3 + w.z * 1.1 + w.y * 0.6), sin(t * 1.7 + w.x * 0.9), cos(t * 1.1 + w.x * 1.2 + w.y * 0.5));
        return p * 0.013 * gust;
    }
    if (id == 10006) {
        float top = mid.y < 0.0 ? 1.0 : 0.0;
        return vec3(sin(t * 1.9 + w.x + w.z * 0.7), 0.0, cos(t * 1.6 + w.z * 1.1)) * 0.055 * gust * top;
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
