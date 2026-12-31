#version 430 compatibility
// Pool simulation, second half step. Also empties the page of touches the next frame writes on.
#include "/lib/common.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#if WATER_SIM == 1
const ivec3 workGroups = ivec3(64, 64, 1);
#define WAVE_WRITER
#include "/lib/waves.glsl"
#include "/lib/wave_step.glsl"
layout(r32ui) uniform writeonly uimage2D waveTouchImg;
void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy);
    vec4 s = waveOld(idx, 1);
    if (s.a >= 1.0) waveStep(idx, 1, s, clamp(frameTime, 0.0, 0.05) * 0.5, 0.0);
    imageStore(waveImg, idx, s);
    if (all(lessThan(idx, ivec2(256)))) imageStore(waveTouchImg, idx + ivec2(0, (1 - (frameCounter & 1)) * 256), uvec4(0u));
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
