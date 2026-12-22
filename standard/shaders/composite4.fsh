#version 330 compatibility
#include "/lib/common.glsl"
uniform sampler2D colortex5;
in vec2 uv;
/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outBloom;
void main() {
    const float w[5] = float[5](0.227, 0.194, 0.122, 0.054, 0.016);
    vec3 sum = vec3(0.0);
    for (int k = -4; k <= 4; k++) sum += texture(colortex5, uv + vec2(0.0, float(k) / viewHeight)).rgb * w[abs(k)];
    outBloom = vec4(sum, 1.0);
}
