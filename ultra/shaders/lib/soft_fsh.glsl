#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
#include "/lib/moments.glsl"
uniform sampler2D gtexture, depthtex1;
#ifdef WATER
uniform sampler2D colortex7;
#include "/lib/local.glsl"
#include "/lib/ice.glsl"
#if FX_ON
#include "/lib/fx.glsl"
#include "/lib/fx_rings.glsl"
#endif
#if FX_SMOKE > 0 && FX_SHADOW > 0
#include "/lib/fx_noise.glsl"
#include "/lib/fx_smoke.glsl"
#endif
#endif
uniform float alphaTestRef;
uniform vec4 entityColor;
#if defined WEATHER && !defined MC_OS_MAC
layout(rgba16f) uniform writeonly image2D colorimg8;
#if FX_ON
layout(r32ui) uniform writeonly uimage2D fxStateImg;
#endif
#endif
in vec2 uv, lm;
in vec4 tint;
in vec3 normal, player;
flat in int mat, kind;
flat in vec3 L, direct, ambient;
flat in float sunH;
/* RENDERTARGETS: 0,1,2 */
layout(location = 0) out vec4 outColor;
#if defined WATER
layout(location = 1) out vec4 outData;
layout(location = 2) out vec4 outNormal;
#endif

#if defined WATER && WATER_SIM == 1
#include "/lib/waves.glsl"
uniform sampler2D foamTex;
#endif
float ripple(vec2 p) {
#if TEX_WATER == 1
    return packWaves(p, 1.0).z;
#endif
    float t = frameTimeCounter;
    return cloudy(p * 0.9 + vec2(t * 0.45, t * 0.22)) * 0.55 + cloudy(p * 1.9 - vec2(t * 0.30, -t * 0.52)) * 0.30
         + cloudy(p * 4.3 + vec2(-t * 0.8, t * 0.6)) * 0.15;
}
void main() {
    vec3 n = normalize(gl_FrontFacing ? normal : -normal), view = normalize(player);
    float dither = ditherIGN(gl_FragCoord.xy);
    vec4 c = texture(gtexture, uv) * tint;
    vec3 w = player + cameraPosition;
#ifdef WATER
    int m = mat; float shine = 0.0;
    vec3 albedo = toLinear(c.rgb);
    vec3 wn = n;
#if WATER_SIM == 1
    float foamy = 0.0;
    vec4 wave = vec4(0.0);                                                        // height, slope and foam of the simulated surface
#endif
    if (mat == M_WATER) {
        float back = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
        float thick = length(screenToView(gl_FragCoord.xy / vec2(viewWidth, viewHeight), back)) - length(player);
        thick = max(thick, 0.0);
        bool spring = inOnsen(w);
        if (n.y > 0.5) {
#if TEX_WATER == 1
            float metres = length(player);                                       // small waves go first where a pixel covers several of them
            vec2 g = packWaves(w.xz, 1.0 - smoothstep(10.0, 60.0, metres * (1.0 + 0.10 / max(-view.y, 0.03)))).xy * (1.0 - 0.6 * smoothstep(40.0, 160.0, metres));
#else
            float e = 0.12, h = ripple(w.xz);
            vec2 g = vec2(ripple(w.xz + vec2(e, 0.0)) - h, ripple(w.xz + vec2(0.0, e)) - h) / e;
#endif
            wn = normalize(vec3(-g.x, 1.0 / (spring ? 0.09 : 0.14), -g.y));
  #if WATER_SIM == 1
            wave = waveAt(player, floor(w.y - 0.02) + 65.0);
            wn = normalize(wn / wn.y - vec3(wave.y, 0.0, wave.z) * 2.6);
  #endif
  #ifdef RAIN_RINGS
            if (rainStrength > 0.05 && lm.y > 0.88 && length(player) < 40.0) {
                vec2 q = rainRings(w.xz) * rainStrength * localWeather() * (1.0 - texelFetch(colortex7, ivec2(0), 0).a) * (1.0 - smoothstep(20.0, 40.0, length(player)));
                wn = normalize(wn + vec3(q.x, 0.0, q.y) * 0.16);
            }
  #endif
  #if FX_ON && FX_RINGS > 0
            if (length(player) < 30.0) { vec2 q = fxRings(player); wn = normalize(wn + vec3(q.x, 0.0, q.y) * 0.95 * (1.0 - smoothstep(18.0, 30.0, length(player)))); }
  #endif
        }
        if (spring) {
            m = M_ONSEN;
            float curl = cloudy(w.xz * 0.8 + frameTimeCounter * 0.12 + 2.0 * cloudy(w.xz * 0.5 - frameTimeCounter * 0.05));
            albedo = mix(vec3(0.11, 0.37, 0.40), vec3(0.29, 0.56, 0.57), curl);
            c.a = 1.0 - exp(-thick * 2.6) * 0.75;
        } else {
            albedo = mix(vec3(0.05, 0.20, 0.24), albedo * vec3(0.35, 0.55, 0.60), 0.35);
            c.a = 1.0 - exp(-thick * 0.55) * 0.82;
        }
        float rim = (1.0 - smoothstep(0.05, 0.34, thick)) * smoothstep(0.35, 0.6, ripple(w.xz * 1.7));
#if DETAIL_MODE > 0 && WATER_SIM == 0
        if (!spring && n.y>0.5 && thick<0.85) {
            float surf = ripple(w.xz*2.4+frameTimeCounter*0.09);
            float shoreline = 1.0-smoothstep(0.08,0.52+0.22*surf,thick);
            float froth = smoothstep(0.35,0.68,cloudy(w.xz*12.0+surf*2.0));
            rim = max(rim,shoreline*froth*smoothstep(0.29,0.57,surf));
        }
#endif
        if (!spring && abs(n.y) < 0.35 && isEyeInWater == 0) {                       // falling water: torn strands running down
            float s = abs(n.x) > abs(n.z) ? w.z : w.x, fall = frameTimeCounter * 4.2;
            float strand = cloudy(vec2(s * 5.0, w.y * 0.55 + fall * 0.55)) * 0.6 + cloudy(vec2(s * 13.0 + 7.0, w.y * 1.3 + fall * 1.3)) * 0.4;
            rim = max(rim, smoothstep(0.46, 0.74, strand) * 0.95);
            wn = normalize(n + vec3(n.z, 0.0, -n.x) * (strand - 0.5) * 0.9);
        }
  #if WATER_SIM == 1
        if (!spring) albedo = mix(albedo, vec3(0.10, 0.40, 0.42), sat(wave.x * 7.0) * 0.45);      // thin crests let more light through
if (n.y > 0.5 && !spring) {
            // Foam as drawn: thin nets where little is left, thick ones where it is fresh, and always a lip along the bank.
            float metres = length(player), lip = (1.0 - smoothstep(0.04, 0.42 + 0.9 * abs(wave.x) * 4.0, thick)) * 0.62, much = sat(max(wave.a, lip));
            if (much > 0.02) {
                vec2 at = mod(w.xz, 4096.0) + wave.yz * 0.22;
                at += 0.55 * (vec2(cloudy(at * 0.31), cloudy(at * 0.31 + 57.0)) - 0.5);   // bent a little, so the picture does not line up with itself
                vec2 net = texture(foamTex, at / 3.1).rg;                             // the drawn foam, and the order in which it fills the water
                float k = 0.80 * much, lace = smoothstep(0.92 - k, 1.08 - k, net.y) * (0.45 + 0.55 * net.x);
                foamy = mix(lace, 0.30 * much, smoothstep(18.0, 44.0, metres)) * smoothstep(0.0, 0.2, much); foamy = sat(foamy * 1.35);
            }
        }
  #endif
        albedo = mix(albedo, vec3(0.80, 0.90, 0.95), rim * 0.55);
        c.a = max(c.a, rim * 0.6);
#if WATER_SIM == 1
        albedo = mix(albedo, vec3(0.86, 0.93, 0.96), foamy); c.a = max(c.a, foamy * 0.88);
#endif
        shine = 0.95;
#if WATER_SIM == 1
        shine *= 1.0 - 0.75 * foamy;
#endif
        if (isEyeInWater == 1) { c.a = 0.35; shine = 0.3; }
    } else if (mat == M_ICE) {
        c.a = max(c.a, 0.78); shine = 0.84;
        if (ICE_CLEAR > 0.0) {                                                   // the deeper the view goes, the cloudier it gets
            float back = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
            float thick = max(length(screenToView(gl_FragCoord.xy / vec2(viewWidth, viewHeight), back)) - length(player), 0.0);
            // Blue glass rather than a white slab: the body only tints, while frost, cracks and bubbles are what catches the light.
            vec2 s = abs(n.y) > 0.5 ? w.xz : abs(n.x) > 0.5 ? w.zy : w.xy;
            vec3 r = refract(view, n, 1.0 / 1.31);
            r /= max(-dot(r, n), 0.35);
            vec2 slide = abs(n.y) > 0.5 ? r.xz : abs(n.x) > 0.5 ? r.zy : r.xy;
            float metres = length(player), near = 1.0 - smoothstep(28.0, 60.0, metres), wide = 0.010 + metres * 0.0016;
            vec2 f = s + (vec2(cloudy(s * 0.9 + 5.0), cloudy(s * 0.9 + 47.0)) - 0.5) * 2.6;        // bent, so no straight edges show
            float powder = cloudy(f * 0.21 + 3.0) * 0.50 + cloudy(f * 0.83 + 21.0) * 0.27 + cloudy(f * 3.7 + 11.0) * 0.15 + cloudy(s * 13.0) * 0.08;
            float frost = smoothstep(0.52, 0.80, powder) * (n.y > 0.5 ? 1.0 : 0.4);
            float white = 0.0;
            for (int i = 0; i < 7; i++) {                                         // close layers, so a crack reads as one sheet going down
                float d = 0.01 + 0.045 * float(i);
                if (d > thick + 0.05) break;
                vec2 p = mod(s, 4096.0) + slide * d;
                float here = smoothstep(0.40, 0.62, cloudy(p * 0.31 + 9.0));
                white += (1.0 - smoothstep(0.0, wide * (0.8 + 5.0 * d), crackEdge(p * 0.55))) * here * (i == 0 ? 0.50 : 0.17 * exp(-d * 2.0));
                if (i % 3 != 1) continue;
                vec2 q = p * 8.0 + float(i) * 37.7, cell = floor(q), at = fract(q) - 0.5;
                float size = hash12(cell + 3.0);
                if (size > 0.94) white += (1.0 - smoothstep(0.4, 1.0, length(at) / (0.06 + (size - 0.94) * 4.0))) * 0.22;
            }
            white = sat(white * near);
            float body = 0.12 + 0.34 * (1.0 - exp(-thick * 0.30)) + 0.10 * luma(albedo);
            float bright = 1.0 - (1.0 - 0.42 * frost) * (1.0 - 0.75 * white), all = 1.0 - (1.0 - body) * (1.0 - bright);
            vec3 clear = mix(vec3(0.07, 0.24, 0.31) * (0.6 + 0.8 * luma(albedo)), vec3(0.74, 0.85, 0.92), bright / max(all, 0.01));
            albedo = mix(albedo, clear, ICE_CLEAR);
            c.a = mix(c.a, all, ICE_CLEAR);
        }
    } else {
        shine = 0.90;
        albedo = mix(albedo, vec3(luma(albedo)), 0.1);
        float cover = 0.0;
  #ifdef WINDOW_FX
        float outdoors = smoothstep(0.25, 0.55, lm.y) * wetness * localWeather();
        if (outdoors > 0.01 && abs(n.y) < 0.3) {
            float snowing = texelFetch(colortex7, ivec2(0), 0).a;
            vec3 side = abs(n.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
            vec2 s = vec2(dot(w, side), w.y);
            if (snowing < 0.95 && length(player) < 26.0) {
                vec3 o = paneDrops(s) * outdoors * (1.0 - snowing) * (1.0 - smoothstep(16.0, 26.0, length(player)));
                wn = normalize(n + (side * o.x + vec3(0.0, o.y, 0.0)) * 0.55);
                float rim = smoothstep(0.25, 0.9, o.y) * o.z + 0.6 * smoothstep(0.5, 1.0, -o.y) * o.z;
                albedo = mix(albedo, vec3(0.85, 0.92, 1.0), sat(o.z) * (1.0 - c.a));
                cover = 0.09 * o.z + 0.46 * rim;
            }
            float ice = paneFrost(s, outdoors * snowing) * snowing;
            albedo = mix(albedo, vec3(0.72, 0.83, 0.94), ice);
            cover = max(cover, ice * 0.62);
            shine *= 1.0 - 0.75 * ice;
        }
  #endif
        c.a = max(c.a, cover);
        if (c.a < 0.004) discard;
    }
    vec3 sh = shadowSoft(player, n, max(dot(n, L), 0.0), lm.y, dither);
    sh *= cloudShade(w, L, dither, 4);
#if FX_SMOKE > 0 && FX_SHADOW > 0
    sh *= fxCover(player, L).x;
#endif
    vec3 lit = albedo * shadeSimple(n, player, lm, sh, 1.0, m == M_ONSEN ? M_SNOW : M_PLAIN, view, L, direct, ambient, sunH);
#if WATER_SIM == 1
    if (mat == M_WATER) lit *= clamp(1.0 - dot(wave.yz, L.xz) * 2.6, 0.50, 1.8);     // slopes facing the light glow, the far sides darken
#endif
    if (m == M_ONSEN) lit = lit * 0.62 + albedo * lampAt(player, n, lm.x) * 0.10;
    outColor = vec4(lit, c.a);
    outData = vec4(lm, encodeMaterial(m), 0.0);
    outNormal = vec4(octEncode(wn), shine, 1.0);
#else
    c.rgb = mix(c.rgb, entityColor.rgb, entityColor.a);
  #ifdef WEATHER
    if (c.a < 0.02) discard;
    bool snow = kind == 2;
    #ifndef MC_OS_MAC
    if (ivec2(gl_FragCoord.xy) % 4 == ivec2(0)) imageStore(colorimg8, ivec2(0), vec4(snow ? 1.0 : 0.0, float(frameCounter % 1024), 0.0, 0.0));
    #if FX_ON
    if (snow && ivec2(gl_FragCoord.xy) % 4 == ivec2(0)) imageStore(fxStateImg, ivec2(642, 0), uvec4(uint(frameCounter)));      // FX_SNOWY, read by the effects next frame
    #endif
    #endif
    vec3 light = ambient * lm.y * 1.15 + direct * 0.5 * lm.y + lampAt(player, vec3(0.0), lm.x) * 0.75;
  #if SNOWFALL > 0
    if (snow) c.a *= smoothstep(2.0, 6.5, length(player));                       // the pass after this draws finer flakes up close
  #endif
    outColor = snow ? vec4(vec3(0.95, 0.98, 1.0) * light * 1.12, c.a * 0.85)
                    : vec4(vec3(0.62, 0.74, 0.90) * light, c.a * 0.42);
  #else
    if (c.a < max(alphaTestRef * 0.5, 0.004)) discard;
    vec3 albedo = toLinear(c.rgb);
    if (wetness > 0.1 && albedo.b > albedo.r * 1.7 && albedo.b > albedo.g * 1.15) { albedo = vec3(0.45, 0.55, 0.68); c.a *= 0.45; }   // splashes are clear water, not ink
    bool bright = lm.x > 0.985 && lm.y > 0.985;                                 // the mod draws sparks and glints full bright
    vec3 light;
    if (bright) light = vec3(2.6 + 1.4 * nightAmount(sunH));
    else {
        float sh = mix(1.0, shadowTap(shadowClip(player + vec3(0.0, 0.06, 0.0)) - vec3(0.0, 0.0, 0.0002)), 1.0 - shadowEdge(player));
        sh *= cloudShade(w, L, 0.5, 1);
        float glow = pow(sat(dot(view, L)), 5.0);
        light = ambient * lm.y * lm.y + direct * sh * lm.y * (0.32 + 0.9 * glow) + lampAt(player, vec3(0.0), lm.x) * 0.42 + 0.008;
    }
    outColor = vec4(albedo * light, c.a);
  #endif
#endif
}
