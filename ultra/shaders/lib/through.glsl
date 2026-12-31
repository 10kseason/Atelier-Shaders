// Light that comes out on the other side: leaves, petals, cloth and the skin of snow. The resource pack says how much (LabPBR, blue of _s from 65 on).
// Needs shadow.glsl. Returns what to add to the light on a surface, before its own colour is multiplied in.
float throughDepth(vec3 player, float dither) {                                    // blocks of matter between here and the sun
#ifdef SHADOWS
    vec3 c = shadowClip(player); float toWorld = 1.0 / abs(shadowProjection[2][2]), unit = 1.0 / shadowDistance, sum = 0.0;
    float here = c.z * 0.25 * 0.5 + 0.5;
    for (int i = 0; i < 6; i++) {
        float a = (float(i) + dither) * 2.39996323, q = sqrt((float(i) + 0.5) / 6.0) * 0.11;
        float z = textureLod(shadowtex1, shadowUv(c + vec3(vec2(cos(a), sin(a)) * q * unit, 0.0)).xy, 0.0).r;
        sum += max(here - z, 0.0) * 8.0 * toWorld;
    }
    return sum / 6.0;
#else
    return 0.3;
#endif
}
vec3 throughLight(int mat, float amount, vec3 player, vec3 dir, vec3 L, vec3 n, vec3 rn, vec3 albedo, float veil, float sky, float ao, float dither) {
    float ahead = sat(dot(dir, L)), back = sat(-dot(rn, L));
    float edge = shadowEdge(player), deep = edge < 1.0 ? throughDepth(player, dither) : 0.0;
    float lit = mix(1.0, smoothstep(0.86, 0.97, sky), edge) * veil;                       // beyond the shadow map the sky light stands in
    if (mat == M_SNOW) {                                                                // blue goes furthest into snow
        vec3 left = exp(-max(deep - 0.02, 0.0) * vec3(9.0, 5.2, 3.4) / (0.35 + 0.65 * amount));
        return left * lit * amount * (0.10 + 0.24 * sat(0.5 - 0.5 * dot(n, L)) + 0.85 * pow(ahead, 5.0));
    }
    vec3 dye = albedo / max(max(albedo.r, max(albedo.g, albedo.b)), 0.02);
    if (mat == M_LEAVES || mat == M_PLANT) {
        // A leaf passes yellow and green. Each further leaf on the way takes its share, so a crown glows at the rim and stays dark inside.
        vec3 tint = mix(vec3(1.0), dye, 0.35) * vec3(1.14, 1.05, 0.62);
        float left = exp(-max(deep - 0.05, 0.0) * 1.5 / (0.4 + 0.6 * amount));
        return tint * left * lit * amount * (0.5 + 0.5 * ao) * (0.20 + 0.34 * back + 1.75 * pow(ahead, 7.0) + 0.55 * ahead * ahead);
    }
    // Cloth and anything else thin: only what stands clear of other shadows on the sunny side.
    float left = exp(-max(deep - 0.10, 0.0) * 9.0);
    return mix(vec3(1.0), dye, 0.45) * left * lit * amount * (0.85 * back + 0.9 * back * pow(ahead, 4.0));
}
