#ifdef SHADOWS
const bool shadowHardwareFiltering = true;
uniform sampler2D shadowtex0, shadowtex1, shadowcolor0;
uniform sampler2DShadow shadowtex1HW;
#endif
float shadowWarp(vec2 p) { return length(p) * 0.88 + 0.12; }
vec3 shadowClip(vec3 player) {
    vec3 v = (shadowModelView * vec4(player, 1.0)).xyz;
    return (shadowProjection * vec4(v, 1.0)).xyz;
}
vec3 shadowUv(vec3 clip) { clip.xy /= shadowWarp(clip.xy); clip.z *= 0.25; return clip * 0.5 + 0.5; }
float shadowTap(vec3 clip) {
#ifdef SHADOWS
    return texture(shadowtex1HW, shadowUv(clip));
#else
    return 1.0;
#endif
}
float shadowEdge(vec3 player) { return smoothstep(shadowDistance * 0.80, shadowDistance * 0.97, length(player.xz)); }
// Light that crossed coloured glass on its way.
vec3 shadowTint(vec3 clip) {
#ifdef SHADOWS
    vec3 s = shadowUv(clip);
    // Only glass tints. A solid block in front must not lend its colour to the soft edge of its shadow.
    if (textureLod(shadowtex0, s.xy, 0.0).r + 0.00005 < s.z && textureLod(shadowtex1, s.xy, 0.0).r + 0.00005 >= s.z) {
        vec4 c = textureLod(shadowcolor0, s.xy, 0.0);
        vec3 g = toLinear(c.rgb);
#if DETAIL_MODE > 0
        float chroma = max(g.r,max(g.g,g.b)) - min(g.r,min(g.g,g.b));
        vec3 dye = g / max(0.08,max(g.r,max(g.g,g.b)));
        // Use the projected pane edges to concentrate transmitted colour.
        vec2 texel = vec2(1.5/float(shadowMapResolution), 0.0);
        vec3 sides = textureLod(shadowcolor0, s.xy+texel, 0.0).rgb + textureLod(shadowcolor0, s.xy-texel, 0.0).rgb
                   + textureLod(shadowcolor0, s.xy+texel.yx, 0.0).rgb + textureLod(shadowcolor0, s.xy-texel.yx, 0.0).rgb;
        float focus = sat(length(c.rgb-0.25*sides)*2.0)*0.55*smoothstep(0.04,0.24,chroma);
        return mix(vec3(0.94), dye * (1.0+focus), sat(c.a*1.65 + 0.45*chroma));
#else
        return mix(vec3(0.94), g / max(max(g.r, max(g.g, g.b)), 0.05), sat(c.a * 1.5));
#endif
    }
#endif
    return vec3(1.0);
}
// The edge softens with the distance between the caster and the ground.
vec3 shadowSoft(vec3 player, vec3 n, float ndl, float skyLm, float dither) {
    float fallback = smoothstep(0.86, 0.97, skyLm);
#ifdef SHADOWS
    float edge = shadowEdge(player);
    if (edge >= 1.0) return vec3(fallback);
    vec3 base = shadowClip(player);
    float texel = 2.0 * shadowDistance / float(shadowMapResolution) * shadowWarp(base.xy);
    player += n * texel * (1.3 + 2.4 * (1.0 - ndl));
    vec3 c = shadowClip(player);
    c.z -= 0.00010;
    float toWorld = 1.0 / abs(shadowProjection[2][2]), unit = 1.0 / shadowDistance;
    float block = 0.0, count = 0.0;
    float zr = c.z * 0.25 * 0.5 + 0.5;
    for (int i = 0; i < 8; i++) {
        float a = (float(i) + dither) * 2.39996323, q = sqrt((float(i) + 0.5) / 8.0) * (0.10 + 0.75 * SUN_SIZE);
        float z = textureLod(shadowtex1, shadowUv(c + vec3(vec2(cos(a), sin(a)) * q * unit, 0.0)).xy, 0.0).r;
        if (z < zr - 0.00003) { block += z; count += 1.0; }
    }
    float r = 0.03 + texel * 0.9;
    if (count > 0.0) r += clamp((zr - block / count) * 8.0 * toWorld * 0.032 * SUN_SIZE, 0.0, 0.9);
    r *= unit;
    float s = 0.0;
    for (int i = 0; i < SHADOW_SAMPLES; i++) {
        float a = (float(i) + dither) * 2.39996323, q = sqrt((float(i) + dither) / float(SHADOW_SAMPLES));
        s += shadowTap(c + vec3(vec2(cos(a), sin(a)) * q * r, 0.0));
    }
    s /= float(SHADOW_SAMPLES);
    vec3 col = s > 0.0 ? shadowTint(c + vec3(vec2(cos(dither * 6.28), sin(dither * 6.28)) * r * dither, 0.0)) * s : vec3(0.0);
    return mix(col, vec3(fallback), edge);
#else
    return vec3(fallback);
#endif
}
