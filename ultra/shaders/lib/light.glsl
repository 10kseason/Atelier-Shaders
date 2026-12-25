// One lighting model for solid blocks, translucent blocks and particles.
float flicker() {
#ifdef LAMP_FLICKER
    float t = frameTimeCounter;
    return 0.975 + 0.025 * sin(t * 7.1 + 1.7 * sin(t * 2.3)) * (0.6 + 0.4 * sin(t * 12.7));
#else
    return 1.0;
#endif
}
vec3 lampColor(float l) {
    // Amber near a lamp, ember red at the rim of its pool of light.
    float i = l * l * (0.16 + 0.84 * l * l) * 1.0 + 1.0 * pow(l, 9.0);
    vec3 warm = mix(vec3(1.0, 0.41, 0.15), vec3(1.0, 0.67, 0.37), sat(l * 1.15));
    warm = mix(vec3(1.0, 0.80, 0.62), warm, min(LAMP_WARMTH, 1.0));
    if (LAMP_WARMTH > 1.0) warm = mix(warm, vec3(1.0, 0.42, 0.13), LAMP_WARMTH - 1.0);
    return warm * i * 1.55 * LAMP_I * flicker();
}
float heldLight(vec3 player) {
#ifdef HELD_LIGHT
    float v = float(max(heldBlockLightValue, heldBlockLightValue2));
    return sat((v - 1.3 * length(player + vec3(0.0, 0.5, 0.0))) / 15.0);
#else
    return 0.0;
#endif
}
// The block light reaching this face is computed by the game, even where
// the shadow mesh omitted buried walls. Never invent more lava light here.
float lavaLimit(float lmx) {
    return lmx > 0.01 ? pow(LAMP_FALL, 15.0 * (1.0 - sat(lmx))) : 0.0;
}
vec3 lampAt(vec3 player, vec3 n, float lmx) {
    vec3 g = toGrid(player);
    float e = gridEdge(g);
    vec3 flat_ = lampColor(max(lmx, heldLight(player)));
    if (e <= 0.0) return flat_;
    return mix(flat_, lampCurve(surfaceLamp(g + n * 0.55, lavaLimit(lmx))) * flicker(), e);
}
// Direction the lamp light comes from, read from the slope of the light grid.
vec3 lampSlope(vec3 g, float lmx) {
    float cap = lavaLimit(lmx);
    const vec2 e = vec2(1.0, 0.0);
    vec3 k = vec3(0.4, 0.4, 0.2);
    vec3 s = vec3(dot(surfaceLamp(g + e.xyy, cap) - surfaceLamp(g - e.xyy, cap), k), dot(surfaceLamp(g + e.yxy, cap) - surfaceLamp(g - e.yxy, cap), k), dot(surfaceLamp(g + e.yyx, cap) - surfaceLamp(g - e.yyx, cap), k));
    float l = length(s);
    return l > 1e-4 ? s / l : vec3(0.0);
}
vec3 shadeSimple(vec3 n, vec3 player, vec2 lm, vec3 shadow, float ao, int mat, vec3 view, vec3 L, vec3 direct, vec3 ambient, float dayH) {
    float ndl = dot(n, L);
    float diffuse = sat(ndl);
    if (mat == M_SNOW) diffuse = sat((ndl + 0.22) / 1.22) * 0.94;             // light bleeds round the drift
    if (mat == M_LEAVES || mat == M_PLANT) {
        float through = TRANSLUCENCE * pow(sat(dot(view, L)), 4.0);
        diffuse = diffuse * 0.62 + 0.30 + through * 0.85;
    }
    float sky = sq(lm.y) * (0.25 + 0.75 * lm.y);
    float hemi = 0.66 + 0.34 * n.y + 0.06 * abs(n.x);
    float bounce = (0.5 - 0.5 * n.y) * 0.20 + 0.08;
    vec3 skyLight = ambient * sky * hemi;
    if (mat == M_SNOW) skyLight *= vec3(0.93, 0.97, 1.10) * 1.08;
    vec3 c = skyLight * ao;
    c += direct * sky * bounce * ao * 0.42;                                    // sunlit ground
    c += direct * diffuse * shadow;
    float wall = 0.82 + 0.18 * n.y;
    c += lampAt(player, n, lm.x) * ao * wall * mix(1.0, 0.45, dayAmount(dayH) * sky);
    c += vec3(0.010, 0.012, 0.018) * ao * (1.0 + 26.0 * nightVision);
    return c;
}
