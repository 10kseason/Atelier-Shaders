#include "/lib/common.glsl"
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
/* RENDERTARGETS: 0,1,2,12 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outData;
layout(location = 2) out vec4 outNormal;
layout(location = 3) out vec4 outRelief;
#ifdef TERRAIN
in vec2 tileMid, tileHalf;
uniform ivec2 atlasSize;
float height(vec2 p) {
    vec2 e = 0.5 / vec2(atlasSize);
    vec4 t = textureLod(gtexture, clamp(p, tileMid - tileHalf + e, tileMid + tileHalf - e), 0.0);
    return mix(0.5, luma(t.rgb), t.a);
}
// Reads the block texture as a height field, so every painted pixel gets a real edge.
vec3 relief(vec3 n, float power, float dist) {
    vec3 px = dFdx(player), py = dFdy(player);
    vec2 ux = dFdx(uv), uy = dFdy(uv);
    float det = ux.x * uy.y - uy.x * ux.y;
    if (abs(det) < 1e-14 || atlasSize.x < 16) return n;
    vec3 t = normalize((px * uy.y - py * ux.y) * sign(det)), b = normalize((py * ux.x - px * uy.x) * sign(det));
    vec2 e = 0.65 / vec2(atlasSize);
    float x = height(uv - vec2(e.x, 0.0)) - height(uv + vec2(e.x, 0.0));
    float y = height(uv - vec2(0.0, e.y)) - height(uv + vec2(0.0, e.y));
    return normalize(n + (t * x + b * y) * power * (1.0 - smoothstep(14.0, 40.0, dist)));
}
#endif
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
    vec3 rn = n; float rough = 0.75;
#ifdef TERRAIN
    if (RELIEF > 0.0 && m != M_PLANT && m != M_WATER) {
        float power = m == M_ICE ? 0.12 : m == M_SNOW ? 0.9 : m == M_LEAVES ? 0.8 : m == M_METAL ? 0.7 : 1.5;
        rn = relief(n, power * RELIEF * (1.0 - 0.8 * emit), length(player));
        if (m == M_SNOW) {                                                       // soft wind ripples
            vec3 a = abs(n); vec2 s = a.y > 0.5 ? w.xz : a.x > 0.5 ? w.zy : w.xy;
            float h0 = cloudy(s * 2.3) + 0.5 * cloudy(s * 7.1), hx = cloudy(s * 2.3 + vec2(0.23, 0.0)) + 0.5 * cloudy(s * 7.1 + vec2(0.71, 0.0)), hy = cloudy(s * 2.3 + vec2(0.0, 0.23)) + 0.5 * cloudy(s * 7.1 + vec2(0.0, 0.71));
            vec3 g = a.y > 0.5 ? vec3(h0 - hx, 0.0, h0 - hy) : a.x > 0.5 ? vec3(0.0, h0 - hy, h0 - hx) : vec3(h0 - hx, h0 - hy, 0.0);
            rn = normalize(rn + g * 0.42 * RELIEF * (1.0 - smoothstep(20.0, 60.0, length(player))));
        }
        rough = m == M_INDOOR ? 0.95 : m == M_POLISHED ? 0.34 : m == M_METAL ? 0.28 : m == M_SNOW ? 0.95 : 0.70 - 0.25 * luma(c.rgb);
        rough = mix(rough, 0.22, sat(shine * 1.2) * float(m == M_PUDDLE || m == M_ICE));
    }
#endif
    outRelief = vec4(octEncode(rn), rough, 1.0);
    outColor = vec4(albedo, 1.0);
    outData = vec4(lm, (float(m) + 0.5) / 255.0, emit);
    outNormal = vec4(octEncode(n), shine, ao);
}
