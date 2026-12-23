#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
#include "/lib/moments.glsl"
uniform sampler2D gtexture, depthtex1;
#ifdef WATER
uniform sampler2D colortex7;
#endif
uniform float alphaTestRef;
uniform vec4 entityColor;
#if defined WEATHER && !defined MC_OS_MAC
layout(rgba16f) uniform writeonly image2D colorimg8;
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

float ripple(vec2 p) {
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
    if (mat == M_WATER) {
        float back = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
        float thick = length(screenToView(gl_FragCoord.xy / vec2(viewWidth, viewHeight), back)) - length(player);
        thick = max(thick, 0.0);
        bool spring = inOnsen(w);
        if (n.y > 0.5) {
            float e = 0.12, h = ripple(w.xz);
            vec2 g = vec2(ripple(w.xz + vec2(e, 0.0)) - h, ripple(w.xz + vec2(0.0, e)) - h) / e;
            wn = normalize(vec3(-g.x, 1.0 / (spring ? 0.09 : 0.14), -g.y));
  #ifdef RAIN_RINGS
            if (rainStrength > 0.05 && lm.y > 0.88 && length(player) < 40.0) {
                vec2 q = rainRings(w.xz) * rainStrength * (1.0 - texelFetch(colortex7, ivec2(0), 0).a) * (1.0 - smoothstep(20.0, 40.0, length(player)));
                wn = normalize(wn + vec3(q.x, 0.0, q.y) * 0.16);
            }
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
        float rim = smoothstep(0.34, 0.05, thick) * smoothstep(0.35, 0.6, ripple(w.xz * 1.7));
        albedo = mix(albedo, vec3(0.80, 0.90, 0.95), rim * 0.55);
        c.a = max(c.a, rim * 0.6);
        shine = 0.95;
        if (isEyeInWater == 1) { c.a = 0.35; shine = 0.3; }
    } else if (mat == M_ICE) {
        c.a = max(c.a, 0.78); shine = 0.84;
    } else {
        shine = 0.90;
        albedo = mix(albedo, vec3(luma(albedo)), 0.1);
        float cover = 0.0;
  #ifdef WINDOW_FX
        float outdoors = smoothstep(0.25, 0.55, lm.y) * wetness;
        if (outdoors > 0.01 && abs(n.y) < 0.3) {
            float snowing = texelFetch(colortex7, ivec2(0), 0).a;
            vec3 side = abs(n.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
            vec2 s = vec2(dot(w, side), w.y);
            if (snowing < 0.95 && length(player) < 26.0) {
                vec3 o = paneDrops(s) * outdoors * (1.0 - snowing) * smoothstep(26.0, 16.0, length(player));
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
    vec3 lit = albedo * shadeSimple(n, player, lm, sh, 1.0, m == M_ONSEN ? M_SNOW : M_PLAIN, view, L, direct, ambient, sunH);
    if (m == M_ONSEN) lit = lit * 0.62 + albedo * lampAt(player, n, lm.x) * 0.10;
    outColor = vec4(lit, c.a);
    outData = vec4(lm, (float(m) + 0.5) / 255.0, 0.0);
    outNormal = vec4(octEncode(wn), shine, 1.0);
#else
    c.rgb = mix(c.rgb, entityColor.rgb, entityColor.a);
  #ifdef WEATHER
    if (c.a < 0.02) discard;
    bool snow = kind == 2;
    #ifndef MC_OS_MAC
    if (ivec2(gl_FragCoord.xy) % 4 == ivec2(0)) imageStore(colorimg8, ivec2(0), vec4(snow ? 1.0 : 0.0));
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
        float glow = pow(sat(dot(view, L)), 5.0);
        light = ambient * lm.y * lm.y + direct * sh * lm.y * (0.32 + 0.9 * glow) + lampAt(player, vec3(0.0), lm.x) * 0.42 + 0.008;
    }
    outColor = vec4(albedo * light, c.a);
  #endif
#endif
}
