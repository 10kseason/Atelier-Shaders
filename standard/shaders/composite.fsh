#version 330 compatibility
// Half size: valley mist and light shafts. rgb is added light, a is what still shows through.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/shadow.glsl"
uniform sampler2D depthtex0, colortex7;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 4 */
layout(location = 0) out vec4 outMist;
float mistDensity(vec3 w) {
    float low = exp(-max(w.y - 80.0, 0.0) * 0.105);
    float drift = 0.55 + 0.9 * cloudy(w.xz * 0.045 + frameTimeCounter * vec2(0.022, 0.010) + w.y * 0.05);
    float d = 0.0021 * low * drift;
    d *= 1.0 + 1.3 * duskAmount(sun.y) + 0.8 * nightAmount(sun.y) + 1.6 * rainStrength;
    d += 0.030 * shrineMist(w) * drift * drift;
    return d * MIST_I;
}
void main() {
    float depth = texture(depthtex0, uv).r;
    vec3 player = viewToPlayer(screenToView(uv, depth));
    float dist = length(player);
    vec3 dir = player / max(dist, 1e-4);
    outMist = vec4(0.0, 0.0, 0.0, 1.0);
    if (!realSky()) return;
    float reach = min(dist, 150.0);
#if LIGHTSHAFTS > 0
    const int N = LIGHTSHAFTS;
#else
    const int N = 4;
#endif
    float dither = ditherIGN(gl_FragCoord.xy), trans = 1.0, prev = 0.0;
    float mu = dot(dir, L);
    float phase = 0.20 + 1.5 * pow(sat(0.5 + 0.5 * mu), 8.0) + 2.0 * pow(sat(mu), 40.0);
    float indoors = smoothstep(0.0, 0.6, float(eyeBrightnessSmooth.y) / 240.0);
    vec3 sum = vec3(0.0), sky = mix(ambient, textureLod(colortex7, skyUv(normalize(vec3(dir.x, abs(dir.y) * 0.5 + 0.06, dir.z))), 0.0).rgb, 0.65);
    vec3 beam = direct * phase * SHAFT_I * (sun.y > 0.0 ? 1.0 : 1.5);
    for (int i = 0; i < N; i++) {
        float q = (float(i) + dither) / float(N), t = reach * q * q, dt = max(t - prev, 0.0);
        prev = t;
        vec3 p = dir * t;
        float d = mistDensity(p + cameraPosition);
#if LIGHTSHAFTS > 0
        float s = mix(shadowTap(shadowClip(p) - vec3(0.0, 0.0, 0.0002)), 1.0, shadowEdge(p));
#else
        float s = 0.6;
#endif
        float open = mix(s * 0.6 + 0.4 * indoors, 1.0, smoothstep(8.0, 40.0, t));
        float a = 1.0 - exp(-d * dt);
        vec3 lanterns = vec3(1.0, 0.56, 0.27) * 0.085 * shrineMist(p + cameraPosition) * (1.0 - dayAmount(sun.y)) * LAMP_I;
        sum += (beam * s + sky * open + lanterns) * a * trans;
        trans *= 1.0 - a;
    }
    outMist = vec4(sum, trans);
}
