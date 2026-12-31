#version 430 compatibility
#include "/lib/common.glsl"
#if LUNA_SR > 0 && LUNA_FX > 0
#include "/lib/tiles.glsl"
uniform sampler2D colortex12;
/* RENDERTARGETS: 12 */
#else
uniform sampler2D colortex5;
/* RENDERTARGETS: 5 */
#endif
in vec2 uv;
layout(location = 0) out vec4 outBloom;
void main() {
    const float w[5] = float[5](0.227, 0.194, 0.122, 0.054, 0.016);
    vec3 sum = vec3(0.0);
#if LUNA_SR > 0 && LUNA_FX > 0
    // Avoid the empty part of the atlas. Leave an eight-texel blur margin.
    if ((uv.x < 0.5 - 8.0 / viewWidth && uv.y > 0.5 + 8.0 / viewHeight) ||
        uv.x > 0.77 + 8.0 / viewWidth) {
        outBloom = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    for (int k = -4; k <= 4; k++)
        sum += unpackBloom(textureLod(colortex12, uv + vec2(0.0, float(k) / viewHeight), 0.0).rgb) * w[abs(k)];
    outBloom = vec4(packBloom(sum), 1.0);
#else
    for (int k = -4; k <= 4; k++) sum += texture(colortex5, uv + vec2(0.0, float(k) / viewHeight)).rgb * w[abs(k)];
    outBloom = vec4(sum, 1.0);
#endif
}
