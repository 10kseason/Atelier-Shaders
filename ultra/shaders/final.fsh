#version 430 compatibility
// Bloom, square lens flare, tone curve and finishing.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/tiles.glsl"
uniform sampler2D colortex0, colortex5, colortex8;
#if LUNA_SR > 0 && LUNA_FX > 0
uniform sampler2D colortex12;
#endif
#if DETAIL_MODE > 0
uniform sampler2D colortex1;
#endif
in vec2 uv;
flat in vec2 sunUv;
flat in float flare, sunH;
layout(location = 0) out vec4 outColor;

float block(vec2 p, vec2 c, float r, float soft) {
    vec2 d = abs((p - c) * vec2(aspectRatio, 1.0));
    return 1.0 - smoothstep(r - soft, r + soft, max(d.x, d.y));
}
vec3 bloomAt(vec2 t) {
    vec3 sum = vec3(0.0);
    const float w[6] = float[6](0.30, 0.24, 0.18, 0.13, 0.09, 0.06);
#if LUNA_SR > 0 && LUNA_FX > 0
    vec2 texel = 1.0 / vec2(textureSize(colortex12, 0));
#elif LUNA_SR > 0
    vec2 texel = 0.5 / vec2(textureSize(colortex5, 0));
#else
    vec2 texel = 1.0 / vec2(viewWidth, viewHeight);
#endif
    for (int i = 0; i < 6; i++) {
        vec4 r = tileRect(i);
        vec2 p = clamp(r.xy + t * r.zw, r.xy + texel, r.xy + r.zw - texel);
#if LUNA_SR > 0 && LUNA_FX > 0
        sum += unpackBloom(texture(colortex12, p).rgb) * w[i];
#else
        sum += texture(colortex5, p).rgb * w[i];
#endif
    }
    return sum;
}
vec3 tone(vec3 c) {
#if DETAIL_MODE > 0
    // A soft shoulder in log exposure with highlight gamut compression.
    // Keep midtone chroma until a channel approaches the display ceiling.
    float y = luma(c);
    if (y <= 1e-7) return vec3(0.0);
    float stops = log2(y/0.18);
    float mapped = 1.0/(1.0+exp2(1.93-stops*1.24));
    vec3 relative = c/y;
    float peak = max(relative.r,max(relative.g,relative.b));
    float chroma = min(1.0,(1.0-mapped)/max(0.0001,mapped*(peak-1.0)));
    return sat(mapped*mix(vec3(1.0),relative,chroma*(1.0-0.20*smoothstep(0.52,0.99,mapped))));
#else
    // Lamps drift towards cream as they clip, which keeps their hue instead of turning yellow.
    float peak = max(c.r, max(c.g, c.b));
    c = mix(c, vec3(peak), 0.045 + 0.20 * smoothstep(1.2, 9.0, peak));
    c *= 0.70;
    return sat((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14));
#endif
}
void main() {
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    vec3 c = texture(colortex0, uv).rgb;
#if defined AUTO_EXPOSURE && EYE_ADAPT > 0
    vec2 response = sat(texelFetch(colortex8,ivec2(1,0),0).ba);
    float refocus = max(response.x,0.52*response.y);
    if (refocus>0.015) {
        // Ease focus only during a large luminance transition. The HUD is drawn later.
        vec2 r=px*(1.0+1.7*refocus);
        vec3 nearby=textureLod(colortex0,uv+r,0.0).rgb + textureLod(colortex0,uv-r,0.0).rgb
                   +textureLod(colortex0,uv+vec2(r.x,-r.y),0.0).rgb + textureLod(colortex0,uv+vec2(-r.x,r.y),0.0).rgb;
        c=mix(c,0.25*nearby,0.16*refocus);
    }
#endif
#if LUNA_SR > 0
    if (LUNA_SR_SHARP > 0.0) {
#else
    if (SHARPEN > 0.0) {
#endif
        vec3 a = texture(colortex0, uv + vec2(px.x, 0.0)).rgb, b = texture(colortex0, uv - vec2(px.x, 0.0)).rgb;
        vec3 d = texture(colortex0, uv + vec2(0.0, px.y)).rgb, e = texture(colortex0, uv - vec2(0.0, px.y)).rgb;
        vec3 lo = min(c, min(min(a, b), min(d, e))), hi = max(c, max(max(a, b), max(d, e)));
#if LUNA_SR > 0
        // Back off near high-contrast silhouettes and in noisy deep shadows.
        float span = luma(hi - lo) / (0.035 + luma(hi));
        float strength = LUNA_SR_SHARP * (1.0 - 0.72 * smoothstep(0.35, 0.9, span))
                       * mix(0.4, 1.0, smoothstep(0.002, 0.035, luma(c)));
        c = clamp(c + (c - 0.25 * (a + b + d + e)) * strength, lo, hi);
#elif DETAIL_MODE > 0
        int mat = decodeMaterial(texelFetch(colortex1,ivec2(gl_FragCoord.xy),0).b);
        float detail = mat==M_SNOW ? 0.48 : mat==M_WATER || mat==M_ICE ? 0.68 : mat==M_PLAIN ? 1.16 : 0.92;
        c = clamp(c+(c-0.25*(a+b+d+e))*SHARPEN*detail,lo,hi);
#else
        c = clamp(c + (c - 0.25 * (a + b + d + e)) * SHARPEN, lo, hi);
#endif
    }
    float night = nightAmount(sunH);
    if (BLOOM_I > 0.0) {
        vec3 b = bloomAt(uv);
        float k = (0.080 + 0.055 * night + 0.05 * rainStrength) * BLOOM_I;
#if DETAIL_MODE > 0
        c += b * k * 0.81;
#else
        c = mix(c, b, min(k, 0.5)) + b * k * 0.35;
#endif
    }
    if (flare > 0.001) {
        vec2 axis = 0.5 - sunUv;
        vec3 f = vec3(0.0);
        f += vec3(1.0, 0.55, 0.25) * block(uv, sunUv + axis * 0.55, 0.030, 0.004) * 0.10;
        f += vec3(0.45, 0.75, 1.0) * block(uv, sunUv + axis * 1.25, 0.055, 0.005) * 0.07;
        f += vec3(1.0, 0.45, 0.55) * block(uv, sunUv + axis * 1.60, 0.022, 0.003) * 0.12;
        f += vec3(0.55, 1.0, 0.80) * block(uv, sunUv + axis * 2.05, 0.090, 0.008) * 0.045;
        float streak = exp(-abs(uv.y - sunUv.y) * 260.0) * exp(-abs(uv.x - sunUv.x) * 4.5);
        f += vec3(1.0, 0.62, 0.36) * streak * 0.16;
        c += f * flare * (1.0 + duskAmount(sunH));
    }
    float eye = float(eyeBrightnessSmooth.y) / 240.0;
    float gain = EXPOSURE * mix(1.0, 1.9, night) * mix(1.45, 1.0, smoothstep(0.1, 0.9, eye));
#ifdef AUTO_EXPOSURE
    // Pull part of the way towards middle grey, so night still feels like night.
    float seen = max(texelFetch(colortex8, ivec2(1, 0), 0).r, 0.002);
    gain = EXPOSURE * clamp(pow(0.23 / seen, 0.36), 0.50, 2.2) * mix(1.0, 0.92, night);
#endif
    c = tone(c * gain);
#if defined AUTO_EXPOSURE && EYE_ADAPT > 0
    float bright=smoothstep(0.22,0.94,luma(c));
    c=mix(c,vec3(1.0,0.985,0.95),0.085*response.x*bright);
    c=mix(c,vec3(luma(c))*vec3(0.91,0.99,1.12),0.17*response.y*(1.0-bright));
#endif
    float y = luma(c);
    c = mix(vec3(y), c, SATURATION);
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.16);
    c = mix(c * vec3(0.965, 0.985, 1.045), c * vec3(1.02, 1.0, 0.975), smoothstep(0.08, 0.65, y));
#ifdef VIGNETTE
    vec2 v = (uv - 0.5) * vec2(1.0, 0.92);
    c *= 1.0 - 0.42 * smoothstep(0.32, 0.86, length(v) * 1.18);
#endif
    c = toSrgb(c) + (hash12(gl_FragCoord.xy + float(frameCounter % 64)) - 0.5) / 255.0;
    outColor = vec4(c, 1.0);
}
