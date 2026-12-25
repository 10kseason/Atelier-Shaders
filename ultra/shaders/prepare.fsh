#version 430 compatibility
// Draws the sky once into a small panorama. Reflections and fog read it back.
#include "/lib/common.glsl"
#include "/lib/buffers.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
uniform sampler2D colortex7, colortex8;
uniform int biome_precipitation;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
#include "/lib/horizon.glsl"
/* RENDERTARGETS: 7,6 */
layout(location = 1) out vec4 outReflectionSky;
layout(location = 0) out vec4 outSky;
#if DETAIL_MODE > 0
// Use a spare alpha strip of the existing weather history. 12 records of relative
// position, heading, lifetime and stride side. No world data is saved.
float historyField(int i, int k) { return texelFetch(colortex7,ivec2(2+i*6+k,0),0).a; }
float nextTrack(int address) {
    int i = address / 6, k = address % 6;
    vec3 travel = cameraPosition - previousCameraPosition;
    if (frameCounter < 2 || !realSky() || isEyeInWater != 0 || length(travel) > 2.5) return 0.0;
    vec2 move = travel.xz - vec2(historyField(0,0), historyField(0,2));
    float life = historyField(0,4);
    bool fresh = !(life > 0.0 && life <= 1.0) || length(move) > 0.68;
    if (fresh && i == 0) {
        if (k == 1) return -1.62;
        if (k == 3) return length(move)>0.01 ? atan(move.y,move.x) : 0.0;
        if (k == 4) return 1.0;
        if (k == 5) return historyField(0,5)>0.0 ? -1.0 : 1.0;
        return 0.0;
    }
    int fromIndex = fresh ? i-1 : i;
    float old = historyField(fromIndex,k);
    if (isnan(old) || isinf(old)) return 0.0;
    if (k < 3) return clamp(old - travel[k], -32.0,32.0);
    if (k == 4) return max(0.0,old-frameTime*(0.022+0.061*rainStrength));
    return old;
}
#endif
void main() {
    vec3 d = skyFromUv(uv);
    vec3 c = skyGradient(d, sun);
    float a = realSky() ? auroraAmount(sun.y) : 0.0;
    if (a > 0.0) c += aurora(d, hash12(gl_FragCoord.xy)) * a * 0.30;
    if (MILKY_WAY > 0.0 && realSky() && nightAmount(sun.y) > 0.0) c += milkyWay(d * celestial(sun)) * nightAmount(sun.y) * (1.0 - rainStrength) * smoothstep(0.0, 0.25, d.y) * 0.15 * MILKY_WAY;
    // Alpha remembers whether the last precipitation was snow. The weather pass reports it.
    float was = texelFetch(colortex7, ivec2(0), 0).a, now = texelFetch(colortex8, ivec2(0), 0).r;
    was = was >= 0.0 && was <= 1.0 ? was : 0.0;
    float here = texelFetch(colortex7, ivec2(1, 0), 0).a;
    here = here >= 0.0 && here <= 1.0 ? here : 0.0;
    outReflectionSky = vec4(c, 1.0);
#if SKY_MIRROR == 1 && REFLECTIONS > 0
    if (realSky()) outReflectionSky = horizon(d, sun, direct, ambient, c, celestialBodies(d, sun), here * (1.0 - was));
#endif
#if DETAIL_MODE > 0
    ivec2 meta = ivec2(gl_FragCoord.xy);
    if (meta.y==0 && meta.x>=2 && meta.x<74) {
        outSky = vec4(c, nextTrack(meta.x-2));
        return;
    }
#endif
    // The pixel beside it remembers whether anything falls here. Seen drops count even where the biome claims to be dry,
    // and under a roof the last answer stays.
    if (ivec2(gl_FragCoord.xy) == ivec2(1, 0)) {
        int age = (frameCounter - int(texelFetch(colortex8, ivec2(0), 0).g + 0.5)) & 1023;
        bool falls = biome_precipitation != 0 || rainStrength > 0.05 && age < 4;
        float speed = falls ? 1.5 : eyeBrightnessSmooth.y > 200 ? 0.35 : 0.0;
        outSky = vec4(c, mix(here, falls ? 1.0 : 0.0, 1.0 - exp(-frameTime * speed)));
        return;
    }
    outSky = vec4(c, mix(was, sat(now), (1.0 - exp(-frameTime * 1.2)) * smoothstep(0.55, 0.9, rainStrength)));
}
