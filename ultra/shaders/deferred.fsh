#version 430 compatibility
// Trace on the light grid and reproject earlier frames.
#include "/lib/common.glsl"
#if LUNA_SR > 0
#include "/lib/lunasr.glsl"
#endif
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
uniform sampler2D colortex1, colortex2, colortex7, colortex9, colortex10, depthtex0;
#include "/lib/bounce.glsl"
#if PATH_TRACE == 1
#include "/lib/path.glsl"
uniform sampler2D colortex11;
layout(rgba32f) uniform image2D ptStillImg;
// Table legs, fences and mobs are finer than the grid, so the last bit of the way is checked on the picture.
float nearShade(vec3 player, vec3 n, vec3 way, float reach, float dither) {
    vec3 o = mat3(gbufferModelView) * (player - gbufferModelViewInverse[3].xyz + n * (0.02 + 0.0015 * length(player))), r = mat3(gbufferModelView) * way;
    for (int i = 0; i < 9; i++) {
        float t = reach * pow((float(i) + dither) / 9.0, 1.4) + 0.02;
        vec3 p = o + r * t;
        if (p.z > -0.06) break;
        vec4 c = gbufferProjection * vec4(p, 1.0);
        vec2 s = c.xy / c.w * 0.5 + 0.5;
        if (s != clamp(s, 0.0, 1.0)) break;
        float gap = screenToView(s, textureLod(depthtex0, s, 0.0).r).z - p.z;
        if (gap > 0.02 && gap < 0.45 + 0.02 * length(o)) return 0.15;
    }
    return 1.0;
}
#endif
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 9,10 */
layout(location = 0) out vec4 outLight;
layout(location = 1) out vec4 outMeta;

vec2 noisePair(int i) {
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec2 b = texelFetch(noisetex, (p + ivec2(37 * i, 91 * i)) & 255, 0).rg;
    return fract(b + float(frameCounter % 4096) * vec2(0.7548776662, 0.5698402910) + float(i) * vec2(0.618034, 0.381966));
}
vec3 around(vec3 n, vec2 r) {
    float a = r.x * 2.0 * PI, z = 1.0 - 2.0 * r.y, s = sqrt(max(1.0 - z * z, 0.0));
    return normalize(n * 1.0005 + vec3(cos(a) * s, sin(a) * s, z));
}
void main() {
#if LIGHT_SCALE == 2
    ivec2 turn = ivec2(frameCounter & 1, (frameCounter >> 1) & 1);
#elif LIGHT_SCALE == 3
    int which = (frameCounter * 4) % 9; ivec2 turn = ivec2(which % 3, which / 3);      // every pixel of the block once in nine frames, never twice side by side
#else
    int which = (frameCounter * 7) % 16; ivec2 turn = ivec2(which % 4, which / 4);
#endif
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
    // The whole 3x3 / 4x4 grid used to jump in lockstep while panning.
    // TAA already jitters moving geometry. Only cycle the subpixels for still accumulation.
    bool accumulateStill = viewStill() && frameCounter >= 2;
    if (!accumulateStill) turn = ivec2(LIGHT_SCALE / 2);
#endif
#if LUNA_SR > 0
    // The still sum belongs to the shading raster. Depth, material and normals
    // stay native. Never use a shading address for a native texture fetch.
    ivec2 px = ivec2(gl_FragCoord.xy) * LIGHT_SCALE + turn;
#if PATH_TRACE == 1
    ivec2 raster = imageSize(ptStillImg);
#else
    ivec2 raster = textureSize(colortex10, 0) * LIGHT_SCALE;
#endif
    ivec2 nativePixel = lunaPixel((vec2(px) + 0.5) / vec2(raster));
    vec2 at = lunaUV(nativePixel);
    float depth = texelFetch(depthtex0, nativePixel, 0).r;
#else
    ivec2 px = min(ivec2(gl_FragCoord.xy) * LIGHT_SCALE + turn, ivec2(viewWidth, viewHeight) - 1);
    vec2 at = (vec2(px) + 0.5) / vec2(viewWidth, viewHeight);
    float depth = texelFetch(depthtex0, px, 0).r;
#endif
    outLight = vec4(0.0); outMeta = vec4(1e5, 0.5, 0.5, 0.0);
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
    // Invalidate the whole tile on motion, even if the sampled pixel is sky.
    // Otherwise an old bright wall can be reused when the camera stops at a doorway.
    if (!accumulateStill) {
        ivec2 origin = ivec2(gl_FragCoord.xy) * LIGHT_SCALE;
        for (int k = 0; k < LIGHT_SCALE * LIGHT_SCALE; k++)
#if LUNA_SR > 0
        {
            ivec2 dst = origin + ivec2(k % LIGHT_SCALE, k / LIGHT_SCALE);
            if (all(lessThan(dst, raster))) imageStore(ptStillImg, dst, vec4(0.0));
        }
#else
            imageStore(ptStillImg, origin + ivec2(k % LIGHT_SCALE, k / LIGHT_SCALE), vec4(0.0));
#endif
    }
#endif
    if (depth >= 1.0) return;
    vec3 player = viewToPlayer(screenToView(at, depth));
#if LUNA_SR > 0
    vec4 nd = texelFetch(colortex2, nativePixel, 0);
    vec2 lm = texelFetch(colortex1, nativePixel, 0).rg;
#else
    vec4 nd = texelFetch(colortex2, px, 0);
    vec2 lm = texelFetch(colortex1, px, 0).rg;
#endif
    vec3 n = octDecode(nd.xy), g0 = toGrid(player);
    float dist = length(player), open = lm.y * lm.y, boost = mix(1.18, 1.75, nightAmount(sun.y));
    vec3 flatSky = ambient * open * (0.25 + 0.75 * lm.y) * (0.66 + 0.34 * n.y) + direct * open * 0.05;
    float edge = gridEdge(g0);
    vec3 sum = vec3(0.0);
    if (edge > 0.0) {
        // Leaves the surface along the normal so the first step never hits its own block.
        vec3 o = g0 + n * (0.012 + dist * 0.0006);
#if PATH_TRACE == 1
        pathStart(px, 11);
        Lamps known = lampsNear(o, 3);
        bool still = viewStill();
        int rays = still ? PT_RAYS * PT_STILL : PT_RAYS;
        float day = mix(1.0, 0.42, dayAmount(sun.y) * open), shimmer = flicker();
        for (int i = 0; i < rays; i++) {
            vec3 way; float far2;
            vec3 c = lampLight(o, n, known, 8, way, far2) * shimmer * day;
            if (luma(c) > 0.004 && dist < 40.0 && far2 > 0.7) c *= nearShade(player, n, way, min(far2 - 0.55, 1.9), pathRandom().x);
            c += pathFrom(o, n, known, noisePair(i), L, direct, ambient, open, boost, PT_BOUNCES, 96);
            sum += c * min(1.0, 14.0 / max(luma(c), 1e-3));
        }
        sum /= float(rays);
#ifdef HELD_LIGHT
        int held = max(heldBlockLightValue, heldBlockLightValue2);
        if (held > 0) {
            Lamp hand; hand.at = g0 - player + vec3(0.0, -0.35, 0.0); hand.power = lampPower(uint(held), 0u, false) * 0.55;
            sum += lampReach(hand, g0, n) * shimmer;
        }
#endif
#else
        for (int i = 0; i < GI_RAYS; i++) {
            vec2 r = noisePair(i);
            vec3 d = around(n, r);
            Hit h = walk(o, d, GI_STEPS, r.x + r.y);
            vec3 c;
            if (h.solid) {
                vec3 hit = o + d * h.t;
                c = landed(h, hit, L, direct, ambient, open);
#if EXTRA_BOUNCE == 1
                // One short cosine-weighted secondary path per pixel. History shares it across frames.
                if (i == 0 && voxLevel(h.v) == 0u && gridEdge(hit) > 0.0) {
                    vec2 seed = noisePair(GI_RAYS + 3);
                    vec3 origin = hit + h.n * 0.025, ray = around(h.n, seed);
                    Hit second = walk(origin, ray, 18, seed.y);
                    if (second.solid) {
                        vec3 incoming = landed(second, origin + ray * second.t, L, direct, ambient, open);
#if DETAIL_MODE > 0
                        if (voxLevel(second.v) == 0u && i == 0) {
                            vec3 pos = origin + ray * second.t + second.n * 0.025;
                            vec2 thirdSeed = noisePair(GI_RAYS + 7);
                            vec3 dir3 = around(second.n, thirdSeed);
                            Hit third = walk(pos, dir3, 14, thirdSeed.x);
                            if (third.solid) {
                                vec3 indirect = landed(third, pos + dir3 * third.t, L, direct, ambient, open);
                                incoming += voxColor(second.v) * third.tint * min(indirect, vec3(3.0)) * 0.45;
                            }
                        }
#endif
                        c += voxColor(h.v) * second.tint * min(incoming, vec3(3.0)) * (0.36 * float(GI_RAYS));
                    }
                }
#endif
            }
            else c = realSky() ? skySeen(d) * boost * (h.open ? smoothstep(0.02, 0.35, lm.y) : open) : ambient;
            c *= h.tint;
            sum += c / (1.0 + 0.12 * luma(c));
        }
        sum /= float(GI_RAYS);
#endif
        sum = mix(flatSky, sum, edge);
    } else sum = flatSky;
#if PATH_TRACE == 1
    // While the view stands still every pixel keeps its own sum. The alpha holds how many frames it has seen and how far away it was.
#if LUNA_SR > 0
    // Rounding here can differ by a pixel between a custom image and an attachment.
    accumulateStill = accumulateStill && all(lessThan(px, raster));
#endif
#if LIGHT_SCALE == 2 && LUNA_SR == 0
    ivec2 block = ivec2(gl_FragCoord.xy) * LIGHT_SCALE;
#endif
    float code = floor(clamp(log2(1.0 + dist) * 204.0, 0.0, 2047.0));
#if LIGHT_SCALE > 2 || LUNA_SR > 0
    if (edge > 0.0 && accumulateStill) {
#else
    if (edge > 0.0 && viewStill()) {
#endif
        vec4 was = imageLoad(ptStillImg, px);
        float seen = floor(was.a / 2048.0);
        if (!(seen >= 0.0 && seen <= 4000.0) || abs(was.a - seen * 2048.0 - code) > 2.5 || any(isnan(was.rgb))) seen = 0.0;
        // Light can change while nobody moves: a lamp is placed, the sun sets. The smoothed picture notices and the sum forgets faster.
        vec3 lately = texelFetch(colortex11, ivec2(gl_FragCoord.xy), 0).rgb;
        float off = abs(luma(lately) - luma(was.rgb)) / (0.02 + max(luma(lately), luma(was.rgb)));
        seen = min(seen, float(PT_HOLD) * pow(3.0 / float(PT_HOLD), smoothstep(0.22, 0.60, off))) + 1.0;
        vec3 mean = mix(was.rgb, any(isnan(sum)) || any(isinf(sum)) ? was.rgb : sum, 1.0 / seen);
        imageStore(ptStillImg, px, vec4(mean, seen * 2048.0 + code));
#if LIGHT_SCALE > 2 || LUNA_SR > 0
    } else if (accumulateStill) imageStore(ptStillImg, px, vec4(0.0));
#else
    } else for (int k = 0; k < LIGHT_SCALE * LIGHT_SCALE; k++) imageStore(ptStillImg, block + ivec2(k % LIGHT_SCALE, k / LIGHT_SCALE), vec4(0.0));
#endif
#endif

    // Look up the same spot in the last frame.
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
    vec3 before = player + (cameraPosition - previousCameraPosition);
#else
    vec3 before = player + cameraPosition - previousCameraPosition;
#endif
    vec4 pv = gbufferPreviousModelView * vec4(before, 1.0), pc = gbufferPreviousProjection * pv;
    vec2 pu = pc.xy / pc.w * 0.5 + 0.5;
    float expect = length(before), len = 0.0;
    vec3 past = vec3(0.0);
    if (depth > 0.56 && pc.w > 0.0 && pu == clamp(pu, 0.0, 1.0)) {
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
        // Use the actual tile pitch, including on windows not divisible by LIGHT_SCALE.
        vec2 res = vec2(textureSize(colortex10, 0));
        float centre = accumulateStill ? 0.5 * float(LIGHT_SCALE) : float(LIGHT_SCALE / 2) + 0.5;
#if LUNA_SR > 0
        vec2 f = (pu * vec2(raster) - centre) / float(LIGHT_SCALE);
#else
        vec2 f = (pu * vec2(viewWidth, viewHeight) - centre) / float(LIGHT_SCALE);
#endif
#elif LUNA_SR > 0
        vec2 res = vec2(textureSize(colortex10, 0)), f = pu * res - 0.5;
#else
        vec2 res = vec2(lightSize()), f = pu * res - 0.5;
#endif
        ivec2 b = ivec2(floor(f)); f = fract(f);
        float ws = 0.0;
        for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) {
            ivec2 q = clamp(b + ivec2(x, y), ivec2(0), ivec2(res) - 1);
            vec4 m = texelFetch(colortex10, q, 0);
            float w = (x == 0 ? 1.0 - f.x : f.x) * (y == 0 ? 1.0 - f.y : f.y);
            w *= step(abs(m.x - expect), 0.12 + expect * 0.035) * step(0.85, dot(octDecode(m.yz), n));
            vec4 v = texelFetch(colortex9, q, 0);
            if (any(isnan(v)) || any(isinf(v)) || any(isnan(m)) || any(isinf(m))) continue;
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
            if (frameCounter < 2 || m.w < 0.5 || v.a < 1.0 || v.a > float(GI_HISTORY) || w <= 0.0) continue;
            // Freshly revealed walls have very few paths. Borrow a little filtered
            // light only from history that passed both surface tests above.
            if (v.a < 12.0) {
                vec3 clean = texelFetch(colortex11, q, 0).rgb;
                if (!any(isnan(clean)) && !any(isinf(clean)))
                    v.rgb = mix(v.rgb, clean, 0.5 * (1.0 - v.a / 12.0));
            }
#endif
            past += v.rgb * w; len += v.a * w; ws += w;
        }
        if (ws > 0.02) { past /= ws; len /= ws; } else len = 0.0;
    }
    len = min(len + 1.0, float(GI_HISTORY));
    vec3 c = mix(past, sum, 1.0 / len);
    if (any(isnan(c)) || any(isinf(c))) c = vec3(0.0);
    outLight = vec4(c, len);
    outMeta = vec4(dist, octEncode(n), 1.0);
}
