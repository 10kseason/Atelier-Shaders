#include "/lib/common.glsl"
#include "/lib/moments.glsl"
uniform sampler2D gtexture;
uniform sampler2D colortex7;
uniform float alphaTestRef;
uniform vec4 entityColor;
uniform int blockEntityId, entityId;
in vec2 uv, lm;
in vec4 tint;
in vec3 normal, player;
flat in int mat;
flat in float glow;
/* RENDERTARGETS: 0,1,2 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outData;
layout(location = 2) out vec4 outNormal;
void main() {
#ifdef UNTEXTURED
    vec4 c = tint; float ao = 1.0;
#else
    vec4 c = texture(gtexture, uv);
    float ao = 1.0;
  #ifdef TERRAIN
    c.rgb *= tint.rgb; ao = tint.a;
  #else
    c *= tint;
    c.rgb = mix(c.rgb, entityColor.rgb, entityColor.a);
  #endif
    if (c.a < max(alphaTestRef, 0.02)) discard;
#endif
    vec3 albedo = toLinear(c.rgb);
    vec3 n = normalize(gl_FrontFacing ? normal : -normal);
    if (mat == M_PLANT) n = vec3(0.0, 1.0, 0.0);
    int m = mat;
    float shine = 0.0, emit = 0.0;
#ifdef TERRAIN
    float peak = max(c.r, max(c.g, c.b)), low = min(c.r, min(c.g, c.b));
    if (mat == M_SNOW + 1) m = low > 0.72 ? M_SNOW : M_PLAIN;                   // the seasonal meadow turns to snow in winter
    if (glow > 0.0) {
        float warm = smoothstep(0.52, 0.86, peak) * smoothstep(0.30, 0.55, luma(c.rgb));
        emit = warm * (0.35 + 0.65 * glow);
    }
    vec3 w = player + cameraPosition;
    float open = m == M_INDOOR || underGlass(w) ? 0.0 : smoothstep(0.90, 0.97, lm.y);
    float snowing = texelFetch(colortex7, ivec2(0), 0).a;
    if (m == M_ICE) {
        // Clear lake ice: paler than the block texture, with wind-blown frost.
        float frost = cloudy(w.xz * 0.23) * 0.6 + cloudy(w.xz * vec2(1.3, 0.8) + 21.0) * 0.4;
        float powder = smoothstep(0.56, 0.74, frost) * step(0.9, n.y);
        albedo = mix(albedo, vec3(0.20, 0.42, 0.53) * (0.50 + 0.75 * luma(albedo)), 0.66);
        albedo = mix(albedo, vec3(0.70, 0.80, 0.88), powder * 0.36);
        shine = 0.95 - 0.55 * powder;
    }
    if (m == M_METAL) shine = 0.55;
    if (m == M_POLISHED) shine = 0.22;
  #ifdef PUDDLES
    if (wetness * (1.0 - snowing) > 0.01 && n.y > 0.9 && m != M_SNOW && m != M_PLANT && m != M_LEAVES) {
        float pool = cloudy(w.xz * 0.33) * 0.65 + cloudy(w.xz * 1.1 + 40.0) * 0.35;
        float wet = wetness * (1.0 - snowing) * open;
        float puddle = smoothstep(0.50, 0.62, pool) * wet;
        albedo *= 1.0 - 0.42 * wet * (0.5 + 0.5 * puddle);
        shine = max(shine, 0.34 * wet + 0.62 * puddle);
        if (puddle > 0.55 && m != M_ICE) m = M_PUDDLE;
    }
  #endif
  #ifdef SNOW_DUST
    if (wetness * snowing > 0.01 && n.y > 0.9 && m != M_SNOW && m != M_ICE && m != M_PLANT && glow == 0.0) {
        vec2 g = floor(w.xz * 16.0) / 16.0;                                      // stays on the block pixel grid
        float drift = cloudy(g * 0.7) * 0.55 + cloudy(g * 3.1 + 17.0) * 0.30 + hash12(g * 16.0) * 0.15;
        float dust = smoothstep(0.62, 0.40, drift) * wetness * snowing * open * 0.82;
        albedo = mix(albedo, vec3(0.80, 0.86, 0.95), dust);
        if (dust > 0.5) m = M_SNOW;
    }
  #endif
#endif
    outColor = vec4(albedo, 1.0);
    outData = vec4(lm, (float(m) + 0.5) / 255.0, emit);
#if defined TERRAIN && defined RAIN_RINGS
    if (m == M_PUDDLE && rainStrength > 0.05 && length(player) < 36.0) {
        vec2 g = rainRings(w.xz) * rainStrength * (1.0 - smoothstep(18.0, 36.0, length(player)));
        n = normalize(n + vec3(g.x, 0.0, g.y) * 0.17);
    }
#endif
    outNormal = vec4(octEncode(n), shine, ao);
}
