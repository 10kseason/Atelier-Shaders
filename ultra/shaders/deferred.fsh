#version 430 compatibility
// Ray traced sky and bounce light at half size, added to what earlier frames found.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
uniform sampler2D colortex1, colortex2, colortex7, colortex9, colortex10, depthtex0;
#include "/lib/bounce.glsl"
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
    ivec2 px = min(ivec2(gl_FragCoord.xy) * 2 + ivec2(frameCounter & 1, (frameCounter >> 1) & 1), ivec2(viewWidth, viewHeight) - 1);
    vec2 at = (vec2(px) + 0.5) / vec2(viewWidth, viewHeight);
    float depth = texelFetch(depthtex0, px, 0).r;
    outLight = vec4(0.0); outMeta = vec4(1e5, 0.5, 0.5, 0.0);
    if (depth >= 1.0) return;
    vec3 player = viewToPlayer(screenToView(at, depth));
    vec4 nd = texelFetch(colortex2, px, 0);
    vec2 lm = texelFetch(colortex1, px, 0).rg;
    vec3 n = octDecode(nd.xy), g0 = toGrid(player);
    float dist = length(player), open = lm.y * lm.y, boost = mix(1.18, 1.75, nightAmount(sun.y));
    vec3 flatSky = ambient * open * (0.25 + 0.75 * lm.y) * (0.66 + 0.34 * n.y) + direct * open * 0.05;
    float edge = gridEdge(g0);
    vec3 sum = vec3(0.0);
    if (edge > 0.0) {
        // Leaves the surface along the normal so the first step never hits its own block.
        vec3 o = g0 + n * (0.012 + dist * 0.0006);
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
        sum = mix(flatSky, sum, edge);
    } else sum = flatSky;

    // Look up the same spot in the last frame.
    vec3 before = player + cameraPosition - previousCameraPosition;
    vec4 pv = gbufferPreviousModelView * vec4(before, 1.0), pc = gbufferPreviousProjection * pv;
    vec2 pu = pc.xy / pc.w * 0.5 + 0.5;
    float expect = length(before), len = 0.0;
    vec3 past = vec3(0.0);
    if (depth > 0.56 && pc.w > 0.0 && pu == clamp(pu, 0.0, 1.0)) {
        vec2 res = floor(vec2(viewWidth, viewHeight) * 0.5), f = pu * res - 0.5;
        ivec2 b = ivec2(floor(f)); f = fract(f);
        float ws = 0.0;
        for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) {
            ivec2 q = clamp(b + ivec2(x, y), ivec2(0), ivec2(res) - 1);
            vec4 m = texelFetch(colortex10, q, 0);
            float w = (x == 0 ? 1.0 - f.x : f.x) * (y == 0 ? 1.0 - f.y : f.y);
            w *= step(abs(m.x - expect), 0.12 + expect * 0.035) * step(0.85, dot(octDecode(m.yz), n));
            vec4 v = texelFetch(colortex9, q, 0);
            if (any(isnan(v)) || any(isinf(v)) || any(isnan(m)) || any(isinf(m))) continue;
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
