#version 330 compatibility
// Lights the solid world and paints the sky behind it.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#include "/lib/moments.glsl"
#include "/lib/shadow.glsl"
#include "/lib/light.glsl"
uniform sampler2D colortex0, colortex1, colortex2, colortex7, depthtex0;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

float contactShade(vec3 view, vec3 nView, float dither) {
#if AO_SAMPLES > 0
    float dist = -view.z, occ = 0.0;
    float r = 0.55 * (1.0 + dist * 0.02);
    vec2 scale = vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * 0.5 * r / max(dist, 0.3);
    scale = min(scale, vec2(0.12, 0.12 * aspectRatio));
    for (int i = 0; i < AO_SAMPLES; i++) {
        float q = (float(i) + dither) / float(AO_SAMPLES), a = (float(i) + dither) * 2.39996323;
        vec2 s = uv + vec2(cos(a), sin(a)) * scale * (0.12 + 0.88 * q);
        vec3 p = screenToView(s, texture(depthtex0, s).r) - view;
        float l2 = dot(p, p);
        occ += sat(dot(p, nView) / sqrt(l2 + 1e-4) - 0.10) * sat(1.0 - l2 / (r * r * 2.2));
    }
    return 1.0 - sat(occ / float(AO_SAMPLES) * 1.75) * (1.0 - smoothstep(50.0, 90.0, dist));
#else
    return 1.0;
#endif
}
float glitter(vec3 w, vec3 n, vec3 view, float dist) {
    // Fixed crystals on a two centimetre grid. Each one flashes from its own narrow angle.
    float scale = 22.0 / max(1.0, exp2(floor(log2(max(dist, 1.0) / 5.0))));
    vec3 cell = floor(w * scale + n * 0.02);
    vec3 r = hash33(cell);
    vec3 facet = normalize(n * 0.7 + (r - 0.5) * 1.5);
    float f = sat(dot(reflect(view, facet), L));
    vec3 g = abs(fract(w * scale + n * 0.02) - 0.5);
    float dotShape = step(max(g.x, max(g.y, g.z) * step(0.0, 1.0)), 0.5);
    return smoothstep(0.985, 0.999, f) * step(0.72, fract(r.x * 37.3)) * dotShape * (1.0 - smoothstep(26.0, 60.0, dist));
}
void main() {
    float depth = texture(depthtex0, uv).r;
    float dither = ditherIGN(gl_FragCoord.xy);
    vec3 view = screenToView(uv, depth);
    vec3 dir = normalize(viewDirToPlayer(view));
    if (depth >= 1.0) {
        vec3 c = dir.y > 0.0 ? textureLod(colortex7, skyUv(dir), 0.0).rgb : skyGradient(dir, sun);
        if (realSky()) {
            c += celestialBodies(dir, sun) + meteor(dir) * nightAmount(sun.y);
#if CLOUDS > 0
            float dist;
            vec4 cl = clouds(dir, sun, direct, ambient, dist);
            c = c * (1.0 - cl.a) + cl.rgb;
            c = mix(c, textureLod(colortex7, skyUv(normalize(vec3(dir.x, max(dir.y, 0.02), dir.z))), 0.0).rgb, cl.a * smoothstep(500.0, 2200.0, dist) * 0.6);
#endif
        }
        outColor = vec4(c, 1.0);
        return;
    }
    vec3 player = viewToPlayer(view);
    vec4 data = texture(colortex1, uv), nd = texture(colortex2, uv);
    vec3 albedo = texture(colortex0, uv).rgb, n = octDecode(nd.xy);
    int mat = int(data.b * 255.0);
    bool hand = depth < 0.56;

    float ao = mix(1.0, nd.w, 0.85);
    if (!hand) ao *= contactShade(view, mat3(gbufferModelView) * n, dither);
    float ndl = dot(n, L), sh = 1.0;
    if (ndl > -0.25 || mat == M_LEAVES || mat == M_PLANT) sh = shadowSoft(player, n, max(ndl, 0.0), data.y, dither);
    vec3 light = shade(n, player, data.xy, sh, ao, mat, dir, L, direct, ambient, sun.y);

    vec3 c = albedo * light * (1.0 - 0.88 * data.a);
    float dist = length(player);
    if (mat == M_SNOW && SNOW_GLITTER > 0.0) {
        float g = glitter(player + cameraPosition, n, dir, dist);
        float night = nightAmount(sun.y);
        c += g * SNOW_GLITTER * (direct * sh * (3.0 + 16.0 * night) + lampColor(data.x) * 0.9);
        float graze = pow(1.0 - sat(-dot(dir, n)), 4.0);
        c += (ambient * sq(data.y) * 0.22 + direct * sh * 0.05) * graze;
    }
    // Lamps, froglight and lit windows keep their own texture colour and only gain power.
    vec3 hot = albedo * sqrt(albedo) * mix(vec3(1.0, 0.72, 0.42), vec3(1.0), sat(1.4 - LAMP_WARMTH * 0.8));
    c += hot * data.a * (1.15 + 0.35 * (1.0 - dayAmount(sun.y))) * LAMP_I * flicker();
    outColor = vec4(c, 1.0);
}
