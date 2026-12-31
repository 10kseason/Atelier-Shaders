#version 430 compatibility
// Traces reflections and keeps a running average on rough surfaces, where single rays are noisy.
#include "/lib/common.glsl"
#if LUNA_SR > 0
#include "/lib/lunasr.glsl"
#endif
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
uniform sampler2D colortex0, colortex1, colortex2, colortex6, colortex7, colortex12, colortex14, depthtex0, depthtex1;
#include "/lib/bounce.glsl"
#if PATH_TRACE == 1
#include "/lib/path.glsl"
#endif
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
#if LUNA_SR > 0 && LUNA_FX > 0 && FX_SMOKE > 0
// After the opaque resolve, target 5 is free and matches the reflection
// raster. Keep the expensive volumetric fog on a separate, smaller grid.
#include "/lib/light.glsl"
#define FX_MARCH
#include "/lib/fx.glsl"
#include "/lib/fx_light.glsl"
#include "/lib/fx_noise.glsl"
#include "/lib/fx_smoke.glsl"
#include "/lib/fx_ice.glsl"
/* RENDERTARGETS: 14,5 */
layout(location = 1) out vec4 outSmoke;
#else
/* RENDERTARGETS: 14 */
#endif
layout(location = 0) out vec4 outMirror;

vec4 skyMirror(vec3 d) {
    vec2 st = skyUv(vec3(d.x, abs(d.y), d.z));
#if SKY_MIRROR == 1
    return textureLod(colortex6, st, 0.0);
#else
    return vec4(textureLod(colortex7, st, 0.0).rgb, 1.0);
#endif
}

bool roughKind(int m) { return m != M_WATER && m != M_GLASS && m != M_ONSEN && m != M_ICE && m != M_ENTITY; }

vec4 trace(vec3 view, vec3 r, float dither) {
    float stepLen = 0.18 + 0.012 * length(view), t = stepLen * (0.4 + dither);
    for (int i = 0; i < 22; i++) {
        vec3 p = view + r * t;
        if (p.z > -near) break;
        vec4 c = gbufferProjection * vec4(p, 1.0);
        vec2 s = c.xy / c.w * 0.5 + 0.5;
        if (s.x < 0.0 || s.x > 1.0 || s.y < 0.0 || s.y > 1.0) break;
        float z = screenToView(s, textureLod(depthtex1, s, 0.0).r).z;
        float gap = z - p.z;
        if (gap > 0.0 && gap < stepLen * 1.6 + 0.35) {
            float lo = t - stepLen, hi = t;
            for (int k = 0; k < 5; k++) {
                float mid = 0.5 * (lo + hi);
                vec3 q = view + r * mid;
                vec4 cq = gbufferProjection * vec4(q, 1.0);
                s = cq.xy / cq.w * 0.5 + 0.5;
                if (screenToView(s, textureLod(depthtex1, s, 0.0).r).z > q.z) hi = mid; else lo = mid;
            }
            vec2 e = smoothstep(vec2(0.0), vec2(0.10), s) * smoothstep(vec2(0.0), vec2(0.10), 1.0 - s);
            return vec4(min(textureLod(colortex0, s, 0.0).rgb, vec3(12.0)), e.x * e.y);
        }
        stepLen *= 1.22;
        t += stepLen;
    }
    return vec4(0.0);
}
void main() {
#if LUNA_SR > 0 && LUNA_FX > 0 && FX_SMOKE > 0
    // Smoke also covers sky and matte blocks. Use the unsnapped pixel centre
    // matching resolveSmoke, before any reflection-specific early exit.
    outSmoke = vec4(0.0, 0.0, 0.0, 1.0);
    if (isEyeInWater == 0 && fxLive() != 0u) {
        float z = textureLod(depthtex0, uv, 0.0).r;
        vec3 p = viewToPlayer(screenToView(uv, z));
        float d = length(p);
        vec3 ray = p / max(d, 1e-4);
        outSmoke = fxSmoke(ray, fxIceHit(ray, z < 1.0 ? d : 1e5).t,
                           ditherIGN(gl_FragCoord.xy + 17.0), sun, L, direct, ambient);
    }
#endif
    outMirror = vec4(0.0, 0.0, 0.0, -1.0);
#if REFLECTIONS > 0
#if LUNA_SR > 0
    ivec2 px = lunaPixel(uv);
    vec2 uv = lunaUV(px);
#else
    ivec2 px = ivec2(gl_FragCoord.xy);
#endif
    float depth = texture(depthtex0, uv).r;
    vec4 nd = texture(colortex2, uv);
    if (depth >= 1.0 || depth <= 0.56 || nd.z <= 0.05) return;
    vec3 view = screenToView(uv, depth), player = viewToPlayer(view);
    vec3 dir = normalize(viewDirToPlayer(view));
    float dist = length(player), dither = ditherIGN(gl_FragCoord.xy);
    vec4 data = texelFetch(colortex1, px, 0), rel = texelFetch(colortex12, px, 0);
    int mat = decodeMaterial(data.b);
    vec3 n = octDecode(nd.xy), gn = n, w = player + cameraPosition;
    float rough = 0.0;
    if (mat == M_ICE && n.y > 0.5) {                                             // skate marks and frozen bubbles
        vec2 g = vec2(cloudy(w.xz * vec2(1.1, 9.0)), cloudy(w.zx * vec2(1.3, 8.0) + 50.0)) - 0.5;
        n = normalize(n + vec3(g.x, 0.0, g.y) * 0.030);
    }
    if (roughKind(mat)) {
        rough = rel.z;
        n = octDecode(rel.xy);
    }
    if (rough > 0.08) {
        vec3 bn = n, rnd = hash33(vec3(gl_FragCoord.xy, float(frameCounter % 256)));
        float a = sq(rough) * smoothstep(0.08, 0.15, rough), x = min(rnd.x, 0.90), phi = 6.2831853 * rnd.y;
        float ct = sqrt((1.0 - x) / (1.0 + (a * a - 1.0) * x)), st = sqrt(max(1.0 - ct * ct, 0.0));
        vec3 up = abs(bn.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), tx = normalize(cross(up, bn)), ty = cross(bn, tx);
        n = normalize(bn * ct + (tx * cos(phi) + ty * sin(phi)) * st);
        if (dot(reflect(dir, n), gn) < 0.02) n = gn;
    }
    vec3 r = reflect(dir, n);
    if (r.y < 0.0 && gn.y > 0.5) r.y = -r.y;
    float open = smoothstep(0.25, 0.95, data.y);
    vec4 sky = skyMirror(r);
    vec3 refl = sky.rgb * (r.y > -0.1 ? 1.0 : 0.35) * open;
#if DETAIL_MODE > 0
    if (isEyeInWater==1 && (mat==M_WATER || mat==M_ONSEN) && r.y<0.0) {
        // A returning underwater ray should fade into deep water if it misses the scene.
        refl = (ambient + 0.18*direct) * vec3(0.035,0.18,0.23) * (0.25+0.75*open);
        sky.a = 0.0;
    }
#endif
    float spec = sky.a * pow(sat(dot(r, L)), 420.0) * step(0.5, data.y);
  #ifdef RT_REFLECT
    vec3 grid = toGrid(player);
    if (gridEdge(grid) > 0.0) {                                                  // blocks the camera cannot see
        vec3 o = grid + gn * 0.03;
        Hit h = walk(o, r, 96, 0.9);
        if (h.solid) {
#if PATH_TRACE == 1
            vec3 seen;
            if (rough > 0.08 && voxLevel(h.v) == 0u) {                              // blurred anyway, so the noise of a path can settle
                pathStart(px, 23);
                vec3 q = o + r * h.t + h.n * 0.02, way; float far2;
                Lamps known = lampsNear(q, 2);
                seen = sunLight(q, h.n, L, direct) + lampLight(q, h.n, known, 4, way, far2)
                     + pathFrom(q, h.n, known, pathRandom().xy, L, direct, ambient, sq(data.y), mix(1.18, 1.75, nightAmount(sun.y)), 2, 48);
                seen *= voxColor(h.v) * h.tint;
            } else seen = landed(h, o + r * h.t, L, direct, ambient, open) * h.tint;
#else
            vec3 seen = landed(h, o + r * h.t, L, direct, ambient, open) * h.tint;
#endif
#if DETAIL_MODE > 0
            if (voxLevel(h.v) == 0u && (voxKind(h.v) == 4u || voxKind(h.v) == 5u)) {
                vec3 start = o + r * h.t + h.n * 0.025, again = reflect(r, h.n);
                Hit nextHit = walk(start, again, 40, dither);
                vec3 echo = nextHit.solid ? landed(nextHit, start + again * nextHit.t, L, direct, ambient, open)
                                         : skyMirror(again).rgb * open * smoothstep(-0.12, 0.08, again.y);
                float amount = voxKind(h.v) == 4u ? 0.54 : 0.12;
                seen = mix(seen, echo * h.tint * nextHit.tint, amount + (1.0 - amount) * pow(1.0 - sat(-dot(r,h.n)), 5.0));
            }
#endif
            refl = mix(refl, mix(seen, refl, 1.0 - exp(-h.t * 0.006)), gridEdge(grid));
            spec = 0.0;
        } else refl *= h.tint;
    }
  #endif
  #if REFLECTIONS > 1
    vec4 hit = trace(view + mat3(gbufferModelView) * gn * 0.03, mat3(gbufferModelView) * r, dither);
    refl = mix(refl, hit.rgb, hit.a);
    spec *= 1.0 - hit.a;
  #endif
    if (!roughKind(mat)) refl += direct * spec * 5.0 * (mat == M_GLASS ? 6.0 : 14.0);
    refl = min(refl, vec3(mix(40.0, 7.0, smoothstep(0.08, 0.19, rough))));
    if (rough > 0.08) {
        vec3 before = player + cameraPosition - previousCameraPosition;
        vec4 pc = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(before, 1.0));
        vec2 pu = pc.xy / pc.w * 0.5 + 0.5;
        if (pc.w > 0.0 && all(greaterThanEqual(pu, vec2(0.0))) && all(lessThan(pu, vec2(1.0)))) {
#if LUNA_SR > 0
            ivec2 dim = textureSize(colortex14, 0);
            vec4 past = texelFetch(colortex14, min(ivec2(pu * vec2(dim)), dim - 1), 0);
            if (frameCounter < 2 || length(cameraPosition - previousCameraPosition) > 3.0) past.a = -1.0;
#else
            vec4 past = texelFetch(colortex14, ivec2(pu * vec2(viewWidth, viewHeight)), 0);
#endif
            float expect = length(before);
            if (past.a > 0.0 && abs(past.a - expect) < 0.10 + expect * 0.03 && !any(isnan(past)) && !any(isinf(past))) {
                float keep = smoothstep(0.08, 0.18, rough) * mix(0.70, 0.94, sat(rough * 2.2));
#if DETAIL_MODE > 0
                float speed = length((pu-uv)*vec2(viewWidth,viewHeight));
                float delta = abs(luma(refl)-luma(past.rgb))/(0.16+luma(refl)+luma(past.rgb));
                keep *= 1.0-0.74*smoothstep(0.28,0.85,delta)*smoothstep(0.4,9.0,speed);
                if (length(cameraPosition-previousCameraPosition)>3.0) keep=0.0;
#endif
                refl = mix(refl, past.rgb, keep);
            }
        }
    }
    if (any(isnan(refl)) || any(isinf(refl))) refl = vec3(0.0);
    outMirror = vec4(refl, dist);
#endif
}
