#version 430 compatibility
// Half size: valley mist and light shafts. rgb is added light, a is what still shows through.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
uniform sampler2D depthtex0, colortex7;
#include "/lib/local.glsl"
#if FX_ON
#define FX_MARCH
#include "/lib/fx.glsl"
#include "/lib/fx_light.glsl"
#include "/lib/fx_noise.glsl"
#include "/lib/fx_air.glsl"
#if FX_SMOKE > 0 && (LUNA_SR == 0 || LUNA_FX == 0)
#include "/lib/fx_smoke.glsl"
#include "/lib/fx_ice.glsl"
#endif
#endif
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
#if LUNA_SR > 0 && LUNA_FX > 0
/* RENDERTARGETS: 15 */
layout(location = 0) out vec4 outMist;
#else
/* RENDERTARGETS: 4,15 */
layout(location = 0) out vec4 outMist;
layout(location = 1) out vec4 outSmoke;
#endif
// Estimate height above a surface locally. Ignore partial blocks and glass.
float floorHeight(vec3 g) {
    ivec3 p = ivec3(floor(g));
    for (int j = 1; j <= 4 && j <= p.y; ++j) {
        uint v = texelFetch(voxelTex, p - ivec3(0, j, 0), 0).r;
        if (voxWater(v) || (v != 0u && !voxPartial(v) && (voxKind(v) == 0u || voxLevel(v) > 0u)))
            return float(j - 1) + fract(g.y);
    }
    return 8.0;
}
float mistDensity(vec3 w, float h, float exposure) {
    float low = exp(-max(w.y - 80.0, 0.0) * 0.105);
#if GROUND_MIST == 1
    low += (1.0 - smoothstep(0.1, 3.8, h)) * exposure * (0.35 + 1.4 * duskAmount(sun.y));
#endif
#if TEX_SMOKE == 1
    // Banks of mist with clear gaps between them. The small lobes only near the eye, where the march can still find them.
    vec3 q = vec3(w.x, w.y * 2.2, w.z) * 0.0115 + frameTimeCounter * vec3(0.0056, -0.0012, 0.0026);
    float bank = packPuff(q).a, near = 1.0 - smoothstep(14.0, 44.0, length(w - cameraPosition));
    if (near > 0.0) bank += near * 0.55 * (packPuff(q * 4.7 + 0.4).r - 0.5);
    float drift = 0.45 + 1.20 * smoothstep(0.26, 0.80, bank);
#else
    float drift = 0.55 + 0.9 * cloudy(w.xz * 0.045 + frameTimeCounter * vec2(0.022, 0.010) + w.y * 0.05);
#endif
    float d = 0.0021 * low * drift;
    d *= 1.0 + 1.3 * duskAmount(sun.y) + 0.8 * nightAmount(sun.y) + 1.6 * rainStrength;
    d += 0.030 * shrineMist(w) * drift * drift;
    return d * MIST_I;
}
// Real steam over the hot spring: rolling, thicker near the water.
float steam(vec3 w) {
#ifdef VILLAGE_TOUCH
    vec2 q = abs(w.xz - vec2(89.0, 24.5)) - vec2(5.5, 3.6);
    float edge = 1.0 - smoothstep(-1.5, 2.6, max(q.x, q.y));
    float h = w.y - 80.9;
    if (edge <= 0.0 || h < 0.0 || h > 9.0) return 0.0;
    float t = frameTimeCounter;
#if TEX_SMOKE == 1
    vec3 s = vec3(w.x + t * 0.28, w.y * 0.8 - t * 0.55, w.z);
    vec4 roll = packPuff(s * 0.105), torn = packPuff(s * 0.31 + 0.2);
    float n = 0.45 + 2.1 * (roll.r * 0.55 + mix(torn.r, torn.g, sat(h * 0.35)) * 0.45 - 0.5);
#else
    vec2 s = w.xz + vec2(t * 0.28, 0.0) + 0.6 * vec2(cloudy(w.zy * 0.9 - t * 0.3), cloudy(w.xy * 0.9 - t * 0.35));
    float n = cloudy(s * 0.62 + vec2(0.0, -h * 0.5 + t * 0.42)) * 0.6 + cloudy(s * 1.7 + vec2(h * 0.9 - t * 0.8, 9.0)) * 0.4;
#endif
    return smoothstep(0.42 + h * 0.045, 0.86, n) * edge * exp(-h * 0.30) * 0.62;
#else
    return 0.0;
#endif
}
// Powder that the wind drags over the ground.
float gust(vec3 w, float snowing, float h) {
    if (snowing < 0.02 || SNOW_GUST <= 0.0 || h > 4.0) return 0.0;
    float t = frameTimeCounter;
    vec2 p = vec2(w.x * 0.16 - t * 0.85, w.z * 0.42 + 0.7 * sin(w.x * 0.07 - t * 0.4));
#if TEX_SMOKE == 1
    float n = 0.5 + 1.15 * (packPuff(vec3(p.x, h * 0.35, p.y) / 5.0).g * 0.55 + packPuff(vec3(p.x * 2.0 - t * 0.5, h * 0.8, p.y * 2.0) / 6.0).r * 0.45 - 0.5);
#else
    float n = cloudy(p) * 0.6 + cloudy(p * vec2(2.3, 2.1) - vec2(t * 0.5, h * 0.4)) * 0.4;
#endif
    float swell = 0.35 + 0.65 * smoothstep(0.35, 0.7, cloudy(vec2(t * 0.11 - w.x * 0.012, w.z * 0.012)));
    return smoothstep(0.46, 0.80, n) * exp(-h * 0.72) * (1.0 - smoothstep(2.0, 4.0, h)) * swell * snowing * SNOW_GUST * 0.050;
}
void main() {
    float depth = texture(depthtex0, uv).r;
    vec3 player = viewToPlayer(screenToView(uv, depth));
    float dist = length(player);
    vec3 dir = player / max(dist, 1e-4);
#if LUNA_SR > 0 && LUNA_FX > 0
    outMist = vec4(0.0, 0.0, 0.0, 1.0);
#else
    outMist = outSmoke = vec4(0.0, 0.0, 0.0, 1.0);
#if FX_SMOKE > 0
    if (isEyeInWater == 0) outSmoke = fxSmoke(dir, fxIceHit(dir, depth < 1.0 ? dist : 1e5).t, ditherIGN(gl_FragCoord.xy + 17.0), sun, L, direct, ambient);
#endif
#endif
    if (!realSky()) return;
    float reach = min(dist, 150.0);
    float snowing = texelFetch(colortex7, ivec2(0), 0).a * rainStrength * localWeather();
#if LIGHTSHAFTS > 0
    const int N = LIGHTSHAFTS;
#else
    const int N = 4;
#endif
    float dither = ditherIGN(gl_FragCoord.xy), trans = 1.0, prev = 0.0;
    float mu = dot(dir, L);
    float phase = 0.20 + 1.5 * pow(sat(0.5 + 0.5 * mu), 8.0) + 2.0 * pow(sat(mu), 40.0);
    float outdoorLight = smoothstep(0.0, 0.6, float(eyeBrightnessSmooth.y) / 240.0);
    vec3 sum = vec3(0.0), sky = mix(ambient, textureLod(colortex7, skyUv(normalize(vec3(dir.x, abs(dir.y) * 0.5 + 0.06, dir.z))), 0.0).rgb, 0.65);
    vec3 beam = direct * phase * SHAFT_I * (sun.y > 0.0 ? 1.0 : 1.5);
    sky *= mix(vec3(1.0), vec3(1.13, 0.94, 0.88), duskAmount(sun.y) * (1.0 - rainStrength));
    float shade = 1.0;
    for (int i = 0; i < N; i++) {
        // Jitter the sample, not the length of the interval it represents.
        float endT = reach * pow(float(i + 1) / float(N), 1.6);
        float t = mix(prev, endT, dither), dt = endT - prev;
        prev = endT;
        vec3 p = dir * t, g = toGrid(p), w = p + cameraPosition;
        float edge = gridEdge(g), h = 8.0;
        if (edge > 0.0 && outdoorLight > 0.02 && (GROUND_MIST == 1 || snowing > 0.02)) h = floorHeight(g);
        float wet = steam(w);
        float d = mistDensity(w, h, outdoorLight * edge) + gust(w, snowing * outdoorLight * edge, h) + wet;
#if DETAIL_MODE > 0 && CLOUDS > 0
        // A valley inversion below high viewpoints, limited by scene depth.
        if (cameraPosition.y > 119.0 && abs(w.y-112.0)<21.0) {
            vec2 air = w.xz * 0.016 + vec2(frameTimeCounter*0.016,0.0);
            float billow = cloudy(air)*0.70 + cloudy(air*3.4)*0.30;
            float altitude = w.y - 104.0 - 14.0 * billow;
            d += 0.16 * MIST_I * exp(-sq(altitude/5.8)) * smoothstep(119.0,150.0,cameraPosition.y)
               * smoothstep(0.21,0.63,billow) * (1.0-smoothstep(118.0,150.0,t));
        }
#endif
#if LIGHTSHAFTS > 0
        vec3 sc = shadowClip(p) - vec3(0.0, 0.0, 0.0002);
        vec3 s = mix(vec3(shadowTap(sc)) * shadowTint(sc), vec3(1.0), shadowEdge(p));
#else
        vec3 s = vec3(0.6);
#endif
        if (i % 2 == 0) shade = cloudShade(p + cameraPosition, L, 0.5, 1);
        s *= shade;
        float open = mix(s.g * 0.6 + 0.4 * outdoorLight, 1.0, smoothstep(8.0, 40.0, t));
        float a = 1.0 - exp(-d * dt);
        vec3 lanterns = vec3(0.0);
        // Only the RGB field is safe here. Lava haze is added after upsampling at visible pixels.
        if (edge > 0.0) lanterns = lampCurve(lampFetch(g)) * edge * (0.40 + 0.18 * wet + 0.10 * rainStrength) * LAMP_MIST * (1.0 + 2.2 * snowing);
        float thin = 1.0 - exp(-0.0011 * LAMP_MIST * dt * (0.4 + 0.6 * nightAmount(sun.y)));       // a trace of haze so lamps bloom in clear air
        sum += lanterns * thin * trans;
        sum += (beam * s + sky * open + lanterns) * a * trans;
        trans *= 1.0 - a;
    }
#if FX_ON
    if (isEyeInWater == 0) { vec4 air = fxAir(dir, dist, dither, L, direct, ambient); sum = air.rgb + sum * air.a; trans *= air.a; }
#endif
    outMist = vec4(sum, trans);
}
