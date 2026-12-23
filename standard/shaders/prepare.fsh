#version 330 compatibility
// Draws the sky once into a small panorama. Reflections and fog read it back.
#include "/lib/common.glsl"
#include "/lib/buffers.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
uniform sampler2D colortex7, colortex8;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 7 */
layout(location = 0) out vec4 outSky;
void main() {
    vec3 d = skyFromUv(uv);
    vec3 c = skyGradient(d, sun);
    float a = realSky() ? auroraAmount(sun.y) : 0.0;
    if (a > 0.0) c += aurora(d, hash12(gl_FragCoord.xy)) * a * 0.30;
    if (MILKY_WAY > 0.0 && realSky() && nightAmount(sun.y) > 0.0) c += milkyWay(d * celestial(sun)) * nightAmount(sun.y) * (1.0 - rainStrength) * smoothstep(0.0, 0.25, d.y) * 0.15 * MILKY_WAY;
    // Alpha remembers whether the last precipitation was snow. The weather pass reports it.
    float was = texelFetch(colortex7, ivec2(0), 0).a, now = texelFetch(colortex8, ivec2(0), 0).r;
    was = was >= 0.0 && was <= 1.0 ? was : 0.0;
    outSky = vec4(c, mix(was, sat(now), (1.0 - exp(-frameTime * 1.2)) * smoothstep(0.55, 0.9, rainStrength)));
}
