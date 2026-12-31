// Rings where something met the water: a slope to tilt a flat surface with.
vec2 fxRings(vec3 player) {
    vec2 sum = vec2(0.0);
    float t = frameTimeCounter, since = t - fxGet(FX_RING_LAST);
    if (!(since >= 0.0 && since < 3.2)) return sum;
    vec2 here = player.xz + mod(cameraPosition.xz, 256.0);
    for (int i = 0; i < 32; i++) {
        float age = t - fxGet(FX_RING + i * 2 + 1);
        if (!(age >= 0.0 && age < 3.2)) continue;
        uint q = fxGetU(FX_RING + i * 2);
        vec2 way = mod(here - vec2(q & 16383u, (q >> 14) & 16383u) / 64.0 + 128.0, 256.0) - 128.0;
        float r = length(way), off = r - 0.05 - 0.62 * age;
        if (abs(off) > 0.42) continue;
        sum += way / max(r, 0.02) * sin(off * 19.0) * exp(-off * off * 22.0 - age * 0.95) * float(q >> 28) / 15.0 / (0.7 + r);
    }
    return sum;
}
