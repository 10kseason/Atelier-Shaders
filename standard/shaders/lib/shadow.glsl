#ifdef SHADOWS
const bool shadowHardwareFiltering = true;
uniform sampler2DShadow shadowtex1;
#endif
float shadowWarp(vec2 p) { return length(p) * 0.88 + 0.12; }

vec3 shadowClip(vec3 player) {
    vec3 v = (shadowModelView * vec4(player, 1.0)).xyz;
    return (shadowProjection * vec4(v, 1.0)).xyz;
}
float shadowTap(vec3 clip) {
#ifdef SHADOWS
    clip.xy /= shadowWarp(clip.xy);
    clip.z *= 0.25;
    return texture(shadowtex1, clip * 0.5 + 0.5);
#else
    return 1.0;
#endif
}
float shadowEdge(vec3 player) {
    return smoothstep(shadowDistance * 0.80, shadowDistance * 0.97, length(player.xz));
}
float shadowSoft(vec3 player, vec3 n, float ndl, float skyLm, float dither) {
    float fallback = smoothstep(0.86, 0.97, skyLm);
#ifdef SHADOWS
    float edge = shadowEdge(player);
    if (edge >= 1.0) return fallback;
    float d = length(player);
    vec3 base = shadowClip(player);
    float texel = 2.0 * shadowDistance / float(shadowMapResolution) * shadowWarp(base.xy);
    player += n * texel * (1.4 + 2.6 * (1.0 - ndl));
    vec3 c = shadowClip(player);
    c.z -= 0.00012;
    float r = (0.075 + texel * 1.1) / shadowDistance;
    float s = 0.0;
    for (int i = 0; i < SHADOW_SAMPLES; i++) {
        float a = (float(i) + dither) * 2.39996323, q = sqrt((float(i) + dither) / float(SHADOW_SAMPLES));
        s += shadowTap(c + vec3(vec2(cos(a), sin(a)) * q * r, 0.0));
    }
    return mix(s / float(SHADOW_SAMPLES), fallback, edge);
#else
    return fallback;
#endif
}
