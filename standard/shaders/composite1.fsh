#version 330 compatibility
// Reflections on ice, water, glass and wet stone, followed by fog.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/shadow.glsl"
#include "/lib/flakes.glsl"
uniform sampler2D colortex0, colortex1, colortex2, colortex4, colortex7, depthtex0, depthtex1;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

vec3 skyMirror(vec3 d) { return textureLod(colortex7, skyUv(vec3(d.x, abs(d.y), d.z)), 0.0).rgb; }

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
    if (depth < 1.0 && depth > 0.56) {
        vec4 nd = texture(colortex2, uv);
        if (nd.z > 0.05) {
            vec4 data = texture(colortex1, uv);
            int mat = int(data.b * 255.0);
            vec3 n = octDecode(nd.xy), w = player + cameraPosition;
            if (mat == M_ICE && n.y > 0.5) {                                     // skate marks and frozen bubbles
                vec2 g = vec2(cloudy(w.xz * vec2(1.1, 9.0)), cloudy(w.zx * vec2(1.3, 8.0) + 50.0)) - 0.5;
                n = normalize(n + vec3(g.x, 0.0, g.y) * 0.030);
            }
            float facing = sat(-dot(dir, n));
            float f0 = mat == M_METAL ? 0.45 : mat == M_ICE ? 0.13 : mat == M_PUDDLE ? 0.075 : 0.025;
            float fres = f0 + (1.0 - f0) * pow(1.0 - facing, mat == M_ICE || mat == M_PUDDLE ? 3.6 : 5.0);
            fres *= nd.z;
            vec3 r = reflect(dir, n);
            if (r.y < 0.0 && n.y > 0.5) r.y = -r.y;
            float open = smoothstep(0.25, 0.95, data.y);
            vec3 refl = skyMirror(r) * (r.y > -0.1 ? 1.0 : 0.35) * open;
            float spec = pow(sat(dot(r, L)), 420.0) * step(0.5, data.y);
  #if REFLECTIONS > 1
            vec4 hit = trace(view + mat3(gbufferModelView) * n * 0.03, mat3(gbufferModelView) * r, dither);
            refl = mix(refl, hit.rgb, hit.a);
            spec *= 1.0 - hit.a;
  #endif
            vec3 tintF = mat == M_METAL ? sat(c / max(luma(c), 0.02)) * 0.8 + 0.2 : vec3(1.0);
            c = mix(c, refl * tintF, fres) + direct * spec * 5.0 * nd.z * (mat == M_GLASS ? 0.5 : 1.0);
        }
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
