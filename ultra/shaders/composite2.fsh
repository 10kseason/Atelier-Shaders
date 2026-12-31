#version 430 compatibility
// Smooths rough reflections, lays them on the picture and adds fog.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
#include "/lib/flakes.glsl"
#include "/lib/motes.glsl"
uniform sampler2D colortex0, colortex1, colortex2, colortex4, colortex7, colortex12, colortex13, colortex14, colortex15, depthtex0, depthtex1;
#include "/lib/local.glsl"
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

#if LUNA_SR > 0
#include "/lib/lunasr.glsl"
// Upsample the reflection and filter roughness in a single gather. Alpha
// identifies the reflecting surface, not the distance to its reflection.
float mirrorCoverage;
vec3 cleanMirror(ivec2 px, float rough, vec3 bn, float dist, float dither) {
    ivec2 size = textureSize(colortex14, 0);
    vec2 grid = lunaGrid(lunaUV(px), size), f = fract(grid);
    float reach = min(float(size.y) * 0.020 * smoothstep(0.05, 0.6, rough)
                      * (0.4 + 3.0 / (1.0 + dist * 0.35)), 22.0);
    int mat = decodeMaterial(texelFetch(colortex1, px, 0).b);
    int taps = reach < 0.75 ? 4 : (reach < 3.0 ? 8 : 14);
    vec3 sum = vec3(0.0);
    float ws = 0.0;
    for (int i = 0; i < taps; ++i) {
        ivec2 offset = ivec2(i & 1, (i >> 1) & 1);
        ivec2 q = ivec2(floor(grid)) + offset;
        vec2 b = mix(1.0 - f, f, vec2(offset));
        float w = b.x * b.y + 0.002;
        if (i >= 4) {
            float angle = (float(i) + dither) * 2.39996323;
            float r = sqrt((float(i) - 3.5) / float(taps - 4)) * reach;
            q = ivec2(floor(grid + 0.5 + vec2(cos(angle), sin(angle)) * r));
            w = 0.40;
        }
        q = clamp(q, ivec2(0), size - 1);
        vec4 v = texelFetch(colortex14, q, 0);
        if (v.a <= 0.0) continue;
        ivec2 s = lunaPixel((vec2(q) + 0.5) / vec2(size));
        if (decodeMaterial(texelFetch(colortex1, s, 0).b) != mat) continue;
        w *= 1.0 - smoothstep(0.02, 0.08, abs(v.a - dist) / (0.5 + dist));
        if (rough > 0.08) {
            vec4 rel = texelFetch(colortex12, s, 0);
            w *= pow(sat(dot(bn, octDecode(rel.xy))), 10.0) * exp(-abs(rel.z - rough) * 9.0);
            w /= 1.0 + luma(v.rgb);
        } else {
            w *= smoothstep(0.65, 0.96, dot(bn, octDecode(texelFetch(colortex2, s, 0).xy)));
        }
        sum += v.rgb * w; ws += w;
    }
    mirrorCoverage = smoothstep(0.0001, 0.01, ws);
    return max(sum / max(ws, 1e-6), 0.0);
}
#else
vec3 cleanMirror(ivec2 px, float rough, vec3 bn, float dist, float dither) {
    vec4 c = texelFetch(colortex14, px, 0);
    if (rough <= 0.08) return max(c.rgb, 0.0);
    float reach = min(viewHeight * 0.020 * smoothstep(0.05, 0.6, rough) * (0.4 + 3.0 / (1.0 + dist * 0.35)), 22.0), ws = 1.0;
    if (reach < 0.5) return max(c.rgb, 0.0);
    int taps = reach < 2.0 ? 6 : (reach < 5.0 ? 12 : 20);
    vec3 sum = c.rgb / (1.0 + luma(c.rgb));
    ivec2 top = ivec2(viewWidth, viewHeight) - 1;
    for (int i = 0; i < taps; i++) {
        float a = (float(i) + dither) * 2.39996323, q = sqrt((float(i) + 0.6) / float(taps)) * reach;
        ivec2 s = clamp(px + ivec2(round(vec2(cos(a), sin(a)) * q)), ivec2(0), top);
        vec4 v = texelFetch(colortex14, s, 0);
        if (v.a <= 0.0) continue;
        vec4 k = texelFetch(colortex12, s, 0);
        float w = pow(sat(dot(bn, octDecode(k.xy))), 10.0) * exp(-abs(v.a - dist) * 6.0 / (0.3 + dist * 0.06)) * exp(-abs(k.z - rough) * 9.0);
        sum += v.rgb / (1.0 + luma(v.rgb)) * w; ws += w;                           // bright specks count less
    }
    sum /= ws;
    return mix(c.rgb, sum / max(1.0 - luma(sum), 0.025), smoothstep(0.5, 1.4, reach));
}
#endif
// Match depth to the actual texel centres of the independent fog and smoke grids.
#if LUNA_SR > 0 && LUNA_FX > 0
uniform sampler2D colortex5;
#define MIST_TEX colortex15
#define SMOKE_TEX colortex5
#else
#define MIST_TEX colortex4
#define SMOKE_TEX colortex15
#endif
vec4 resolveMist(vec2 st, float z) {
#if EDGE_MIST == 1
    ivec2 size = textureSize(MIST_TEX, 0);
    vec2 pixel = st * vec2(size) - 0.5, f = fract(pixel);
    float ref = min(150.0, abs(screenToView(st, z).z)), weights = 0.0;
    vec4 sum = vec4(0.0);
    for (int j = 0; j < 4; ++j) {
        ivec2 offset = ivec2(j & 1, j >> 1);
        ivec2 q = clamp(ivec2(floor(pixel)) + offset, ivec2(0), size - 1);
        vec2 sampleUV = (vec2(q) + 0.5) / vec2(size);
        float other = min(150.0, abs(screenToView(sampleUV, textureLod(depthtex0, sampleUV, 0.0).r).z));
        vec2 bilinear = mix(1.0 - f, f, vec2(offset));
        float weight = bilinear.x * bilinear.y / (1.0 + sq((other - ref) / (0.24 + 0.055 * ref)));
        sum += texelFetch(MIST_TEX, q, 0) * weight;
        weights += weight;
    }
    // A thin rail may have no matching tap. Do not paste distant fog over it.
    return mix(vec4(0.0, 0.0, 0.0, 1.0), sum / max(weights, 1e-7), smoothstep(0.0001, 0.009, weights));
#else
    return textureLod(MIST_TEX, st, 0.0);
#endif
}
#if FX_ON
#include "/lib/fx.glsl"
#include "/lib/fx_noise.glsl"
#include "/lib/fx_light.glsl"
#define FX_ICE_SHADE
#include "/lib/fx_ice.glsl"
#include "/lib/fx_air.glsl"
uniform usampler2D fxMatter;
#define FX_PIECE_SHADE
#include "/lib/fx_pieces.glsl"
#endif
#if FX_SMOKE > 0
// Half-size smoke, weighted towards samples at this pixel's depth so edges in front of it stay clean.
vec4 resolveSmoke(vec2 st, float z) {
    ivec2 size = textureSize(SMOKE_TEX, 0);
    vec2 pixel = st * vec2(size) - 0.5;
    float ref = min(150.0, abs(screenToView(st, z).z)), weights = 0.0;
    vec4 sum = vec4(0.0);
    for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x) {                  // nine taps hide the march's dither pattern
        ivec2 q = clamp(ivec2(floor(pixel + 0.5)) + ivec2(x, y), ivec2(0), size - 1);
        vec2 at = (vec2(q) + 0.5) / vec2(size), away = abs(pixel - vec2(q));
        float other = min(150.0, abs(screenToView(at, textureLod(depthtex0, at, 0.0).r).z));
        float weight = (max(1.5 - away.x, 0.0) * max(1.5 - away.y, 0.0) + 0.002) / (1.0 + sq((other - ref) / (0.24 + 0.055 * ref)));
        sum += texelFetch(SMOKE_TEX, q, 0) * weight; weights += weight;
    }
    return sum / max(weights, 1e-7);
}
#endif
#if DETAIL_MODE > 0
#include "/lib/water_optics.glsl"
#endif
#if PRISM_LIGHT > 0
#include "/lib/dispersion.glsl"
#endif
void main() {
    vec3 c = texture(colortex0, uv).rgb;
    float kept = 1.0;                                                              // 0 where a loose piece is drawn, so antialiasing can drop its trail
    float depth = texture(depthtex0, uv).r;
#ifdef WINDOW_FX
    if (wetness > 0.02 && depth < 1.0 && decodeMaterial(texelFetch(colortex1, ivec2(gl_FragCoord.xy), 0).b) == M_GLASS) {      // drops bend the view behind the pane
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
#if FX_ON && FX_HAZE > 0
    if (depth > 0.56 && isEyeInWater == 0) {                                       // the view shivers through hot air
        float hot = fxHeatAlong(dir, dist), t = frameTimeCounter;
        if (fxDesert() && rainStrength < 0.3 && dist < 400.0) hot += 0.30 * smoothstep(18.0, 60.0, dist) * smoothstep(0.10, 0.0, abs(dir.y)) * smoothstep(0.15, 0.5, sun.y);
        if (hot > 0.01) {
            vec2 at = vec2(atan(dir.z, dir.x), dir.y) * vec2(42.0, 30.0) - vec2(0.0, t * 2.1);
            vec2 bend = vec2(cloudy(at + 3.0) + 0.5 * cloudy(at * 2.3 - t * 0.6), cloudy(at * 0.8 + 57.0) + 0.5 * cloudy(at * 1.9 + 31.0 + t * 0.5)) - 0.75;
            vec2 st = uv + bend * vec2(0.55, 1.0) * 0.0105 * hot;
            if (st == clamp(st, 0.0, 1.0) && length(screenToView(st, texture(depthtex0, st).r)) > dist * 0.8) c = texture(colortex0, st).rgb;
        }
    }
#endif
    float dither = ditherIGN(gl_FragCoord.xy);
    if (WATER_BEND > 0.0 && isEyeInWater == 0 && depth < 1.0 && depth > 0.56) {
        int medium = decodeMaterial(texelFetch(colortex1, ivec2(gl_FragCoord.xy), 0).b);
#if DETAIL_MODE > 0
        if (medium == M_WATER || medium == M_ONSEN || medium==M_ICE) {
#else
        if (medium == M_WATER || medium == M_ONSEN) {
#endif
            vec3 wave = octDecode(texture(colortex2, uv).xy);
            float back = texture(depthtex1, uv).r;
            float path = clamp(length(screenToView(uv, back)) - length(view), 0.0, 12.0);
#if DETAIL_MODE > 0
            if (dot(dir,wave)<0.0) c = throughSurface(c,view,dir,wave,medium,path);
#else
            if (wave.y > 0.5 && path > 0.01) {
                // Use the wave perturbation only. Reject foreground objects and neighbouring banks.
                vec3 delta = refract(dir, wave, 0.75) - refract(dir, vec3(0.0, 1.0, 0.0), 0.75);
                vec3 displaced = view + mat3(gbufferModelView) * delta * min(path, 2.0) * WATER_BEND;
                vec4 clip = gbufferProjection * vec4(displaced, 1.0);
                vec2 st = 0.5 + 0.5 * (clip.xy / max(clip.w, 0.001) + jitterOffset());
                if (all(greaterThan(st, vec2(0.001))) && all(lessThan(st, vec2(0.999))) &&
                    decodeMaterial(texelFetch(colortex1, ivec2(st * vec2(viewWidth, viewHeight)), 0).b) == medium && textureLod(depthtex1, st, 0.0).r > depth) {
                    float edge = smoothstep(0.0, 0.05, min(min(st.x, st.y), min(1.0 - st.x, 1.0 - st.y)));
                    c = mix(c, textureLod(colortex0, st, 0.0).rgb, edge * exp(-path * 0.20));
                }
            }
#endif
            if (medium == M_WATER) c *= exp(-vec3(0.145, 0.041, 0.018) * min(path, 5.0) * WATER_BEND);
        }
    }
#if PRISM_LIGHT > 0
    if (depth > 0.56 && depth < 1.0 && isEyeInWater==0) {
        int pane=decodeMaterial(texelFetch(colortex1,ivec2(gl_FragCoord.xy),0).b);
        if (pane==M_GLASS || pane==M_ICE)
            c=prismView(c,uv,depth,dir,octDecode(texelFetch(colortex2,ivec2(gl_FragCoord.xy),0).xy),pane);
    }
#endif
#if REFLECTIONS > 0
    vec4 nd = texture(colortex2, uv);
    if (depth < 1.0 && depth > 0.56 && nd.z > 0.05) {
        ivec2 px = ivec2(gl_FragCoord.xy);
        vec4 rel = texelFetch(colortex12, px, 0);
        int mat = decodeMaterial(texelFetch(colortex1, ivec2(gl_FragCoord.xy), 0).b);
        bool solid = mat != M_WATER && mat != M_GLASS && mat != M_ONSEN && mat != M_ICE && mat != M_ENTITY;
        float surf = unpackSurface(rel.w).x, rough = solid ? rel.z : 0.0;
        vec3 n = solid ? octDecode(rel.xy) : octDecode(nd.xy);
        vec3 refl = cleanMirror(px, rough, n, dist, dither);
        float facing = sat(-dot(dir, n));
        float f0 = solid && surf > 0.0 ? min(surf, 0.9) : mat == M_ICE ? 0.13 : 0.025;
        float fres = f0 + (1.0 - f0) * sq(1.0 - rough) * pow(1.0 - facing, mat == M_ICE ? 3.6 : 5.0);
#if DETAIL_MODE > 0
        if (isEyeInWater==1 && (mat==M_WATER || mat==M_ONSEN)) {
            // Water to air: total internal reflection below the critical cosine.
            float tir = 1.0-smoothstep(0.647,0.674,facing);
            fres = mix(fres,1.0,tir);
            nd.z = mix(nd.z,0.99,tir);
        }
#endif
#if LUNA_SR > 0
        nd.z *= mirrorCoverage;
#endif
        vec3 alb = texelFetch(colortex13, px, 0).rgb; alb *= alb;
        if (solid && surf > 0.95) c += refl * mix(metalTint(alb), vec3(1.0), pow(1.0 - facing, 5.0) * (1.0 - rough)) * nd.z;
        else c = mix(c, refl * (mat == M_METAL ? alb / max(luma(alb), 0.05) * 0.8 + 0.2 : vec3(1.0)), fres * nd.z);
    }
#endif
    if (isEyeInWater == 1) {
        vec3 deep = (ambient * 0.35 + direct * 0.10) * vec3(0.10, 0.55, 0.62) * (0.2 + 0.8 * float(eyeBrightnessSmooth.y) / 240.0);
        c = mix(deep, c * vec3(0.55, 0.90, 0.95), exp(-dist * 0.075));
#if DETAIL_MODE > 0
        c += waterParticles(dir,dist,deep*1.8 + vec3(0.02,0.03,0.036));
#endif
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
#if DETAIL_MODE > 0 && CLOUDS > 0
        // Beyond the local 150-block march use an analytic intersection with
        // the same inversion, including downward views from very high peaks.
        if (realSky() && cameraPosition.y>119.0 && dir.y < -0.015) {
            float t = (111.0-cameraPosition.y)/dir.y;
            if (t>118.0 && (depth>=1.0 || t<dist+10.0)) {
                vec2 at = (cameraPosition.xz + dir.xz*t)*0.016 + vec2(frameTimeCounter*0.016,0.0);
                float billow = cloudy(at)*0.70 + cloudy(at*3.4)*0.30;
                float veil = smoothstep(0.21,0.63,billow) * smoothstep(118.0,150.0,t)
                           * smoothstep(119.0,150.0,cameraPosition.y) * (1.0-smoothstep(550.0,1200.0,t));
                if (depth<1.0) veil *= smoothstep(-8.0,9.0,dist-t);
                c = mix(c,(ambient*0.78 + direct*0.18)*(0.54+0.88*billow),sat(veil*MIST_I*0.83));
            }
        }
#endif
        vec4 mist = resolveMist(uv, depth);
        c = c * mist.a + mist.rgb;
        // The depth-tested material is authoritative. Do this at full resolution so
        // a coarse mist tap cannot spread light across a wall or a narrow opening.
        if (realSky() && LAMP_MIST > 0.0 && depth < 1.0 && depth > 0.56 &&
            decodeMaterial(texelFetch(colortex1, ivec2(gl_FragCoord.xy), 0).b) == M_LAVA) {
            float glow = (1.0 - exp(-0.25 * dist)) * mist.a * LAMP_MIST * LAMP_I;
            c += lampHue(1u) * 0.052 * glow;
        }
        if (realSky()) c += motes(dir, dist, sun.y, direct, ambient);
        if (realSky()) c = flakes(c, dir, depth < 1.0 ? dist : 1e5, L, direct, ambient, texelFetch(colortex7, ivec2(0), 0).a * rainStrength * localWeather());
    }
#if FX_ON
    if (depth > 0.56) {
        vec3 player = viewToPlayer(screenToView(uv, depth));
        float far2 = length(player);
        FxIce ice = fxIceHit(player / far2, depth < 1.0 ? far2 : 1e5);
        if (ice.hit) c = fxIceShade(ice, player / far2, c);
        float t;
        vec4 piece = fxPieceSeen(player / far2, min(ice.t, depth < 1.0 ? far2 : 1e5), ivec2(gl_FragCoord.xy), t);
        c = mix(c, piece.rgb, piece.a);
        if (piece.a > 0.25) kept = 0.0;
    }
#endif
#if FX_SMOKE > 0
#if LUNA_SR > 0 && LUNA_FX > 0
    if (depth > 0.56 && isEyeInWater == 0 && fxLive() != 0u) {
        vec4 smoke = resolveSmoke(uv, depth);
        c = c * smoke.a + smoke.rgb;
    }
#else
    if (depth > 0.56) { vec4 smoke = resolveSmoke(uv, depth); c = c * smoke.a + smoke.rgb; }
#endif
#endif
    c *= 1.0 - 0.96 * smoothstep(1.0, 5.0, dist) * max(blindness, darknessFactor);
    outColor = vec4(max(c, 0.0), kept);
}
