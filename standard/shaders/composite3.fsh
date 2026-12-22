#version 330 compatibility
#include "/lib/common.glsl"
#include "/lib/tiles.glsl"
const bool colortex0MipmapEnabled = true;
uniform sampler2D colortex0;
in vec2 uv;
/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outBloom;
void main() {
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        vec4 r = tileRect(i);
        vec2 t = (uv - r.xy) / r.zw;
        float px = 2.0 * exp2(float(i)) / viewWidth;
        if (t.x < -4.0 * px || t.y < -4.0 * px * aspectRatio || t.x > 1.0 + 4.0 * px || t.y > 1.0 + 4.0 * px * aspectRatio) continue;
        const float w[5] = float[5](0.227, 0.194, 0.122, 0.054, 0.016);
        for (int k = -4; k <= 4; k++) {
            vec3 c = textureLod(colortex0, clamp(t + vec2(float(k) * px, 0.0), vec2(0.001), vec2(0.999)), float(i + 1)).rgb;
            sum += c * w[abs(k)] / (1.0 + 0.10 * luma(c));
        }
    }
    outBloom = vec4(sum, 1.0);
}
