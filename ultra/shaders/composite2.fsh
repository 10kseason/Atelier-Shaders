#version 430 compatibility
// Smooths rough reflections, lays them on the picture and adds fog.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
#include "/lib/flakes.glsl"
uniform sampler2D colortex0, colortex1, colortex2, colortex4, colortex7, colortex12, colortex13, colortex14, depthtex0;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

vec3 cleanMirror(ivec2 px, float rough, vec3 bn, float dist, float dither) {
    vec4 c = texelFetch(colortex14, px, 0);
    if (rough <= 0.08) return max(c.rgb, 0.0);
    float reach = min(viewHeight * 0.020 * smoothstep(0.05, 0.6, rough) * (0.4 + 3.0 / (1.0 + dist * 0.35)), 22.0), ws = 1.0;
    vec3 sum = c.rgb / (1.0 + luma(c.rgb));
    ivec2 top = ivec2(viewWidth, viewHeight) - 1;
    for (int i = 0; i < 20; i++) {
        float a = (float(i) + dither) * 2.39996323, q = sqrt((float(i) + 0.6) / 20.0) * reach;
        ivec2 s = clamp(px + ivec2(round(vec2(cos(a), sin(a)) * q)), ivec2(0), top);
        vec4 v = texelFetch(colortex14, s, 0);
        if (v.a <= 0.0) continue;
        vec4 k = texelFetch(colortex12, s, 0);
        float w = pow(sat(dot(bn, octDecode(k.xy))), 10.0) * exp(-abs(v.a - dist) * 6.0 / (0.3 + dist * 0.06)) * exp(-abs(k.z - rough) * 9.0);
        sum += v.rgb / (1.0 + luma(v.rgb)) * w; ws += w;                           // bright specks count less
    }
    sum /= ws;
    return sum / max(1.0 - luma(sum), 0.05);
}
void main() {
    vec3 c = texture(colortex0, uv).rgb;
    float depth = texture(depthtex0, uv).r;
#ifdef WINDOW_FX
    if (wetness > 0.02 && depth < 1.0 && int(texture(colortex1, uv).b * 255.0) == M_GLASS) {      // drops bend the view behind the pane
        vec3 g = octDecode(texture(colortex2, uv).xy), a = abs(g), face = a.x > a.y && a.x > a.z ? vec3(sign(g.x), 0.0, 0.0) : a.z > a.y ? vec3(0.0, 0.0, sign(g.z)) : g;
        vec2 bend = (mat3(gbufferModelView) * (g - face * dot(g, face))).xy;
        if (dot(bend, bend) > 0.0006) {
            vec2 at = uv - bend * vec2(1.0, aspectRatio) * 0.16 / (1.0 + 0.35 * length(screenToView(uv, depth)));
            if (at == clamp(at, 0.0, 1.0) && texture(depthtex0, at).r >= depth - 0.002) c = texture(colortex0, at).rgb;
        }
    }
#endif
    vec3 view = screenToView(uv, depth), player = viewToPlayer(view);
    float dist = length(player);
    vec3 dir = normalize(viewDirToPlayer(view));
    float dither = ditherIGN(gl_FragCoord.xy);
#if REFLECTIONS > 0
    vec4 nd = texture(colortex2, uv);
    if (depth < 1.0 && depth > 0.56 && nd.z > 0.05) {
        ivec2 px = ivec2(gl_FragCoord.xy);
        vec4 rel = texelFetch(colortex12, px, 0);
        int mat = int(texture(colortex1, uv).b * 255.0);
        bool solid = mat != M_WATER && mat != M_GLASS && mat != M_ONSEN && mat != M_ICE && mat != M_PUDDLE && mat != M_ENTITY;
        float surf = unpackSurface(rel.w).x, rough = solid ? rel.z : 0.0;
        vec3 n = solid ? octDecode(rel.xy) : octDecode(nd.xy);
        vec3 refl = cleanMirror(px, rough, n, dist, dither);
        float facing = sat(-dot(dir, n));
        float f0 = solid && surf > 0.0 ? min(surf, 0.9) : mat == M_ICE ? 0.13 : mat == M_PUDDLE ? 0.075 : 0.025;
        float fres = f0 + (1.0 - f0) * sq(1.0 - rough) * pow(1.0 - facing, mat == M_ICE || mat == M_PUDDLE ? 3.6 : 5.0);
        vec3 alb = texelFetch(colortex13, px, 0).rgb; alb *= alb;
        if (solid && surf > 0.95) c += refl * mix(metalTint(alb), vec3(1.0), pow(1.0 - facing, 5.0) * (1.0 - rough)) * nd.z;
        else c = mix(c, refl * (mat == M_METAL ? alb / max(luma(alb), 0.05) * 0.8 + 0.2 : vec3(1.0)), fres * nd.z);
    }
#endif
    if (isEyeInWater == 1) {
        vec3 deep = (ambient * 0.35 + direct * 0.10) * vec3(0.10, 0.55, 0.62) * (0.2 + 0.8 * float(eyeBrightnessSmooth.y) / 240.0);
        c = mix(deep, c * vec3(0.55, 0.90, 0.95), exp(-dist * 0.075));
    } else if (isEyeInWater == 2) c = mix(vec3(1.3, 0.28, 0.03), c, exp(-dist * 1.4));
    else if (isEyeInWater == 3) c = mix(vec3(0.75, 0.86, 0.98) * (0.1 + luma(ambient)), c, exp(-dist * 1.2));
    else {
        vec3 hazeDir = normalize(vec3(dir.x, max(dir.y, 0.0) + 0.03, dir.z));
        vec3 haze = realSky() ? textureLod(colortex7, skyUv(hazeDir), 0.0).rgb : toLinear(fogColor) * 0.8 + 0.002;
        if (depth < 1.0) {
            float air = realSky() ? 0.00075 + 0.0060 * rainStrength : 0.006;
            float f = 1.0 - exp(-dist * air);
            float border = smoothstep(0.72, 0.98, length(player.xz) / far);
            c = mix(c, haze, max(f, border));
        }
        vec4 mist = texture(colortex4, uv);
        c = c * mist.a + mist.rgb;
        if (realSky()) c = flakes(c, dir, depth < 1.0 ? dist : 1e5, L, direct, ambient, texelFetch(colortex7, ivec2(0), 0).a * rainStrength);
    }
    c *= 1.0 - 0.96 * smoothstep(1.0, 5.0, dist) * max(blindness, darknessFactor);
    outColor = vec4(max(c, 0.0), 1.0);
}
