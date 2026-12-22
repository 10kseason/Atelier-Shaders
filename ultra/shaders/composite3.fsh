#version 430 compatibility
// Camera lens for screenshots. Focus follows the middle of the picture.
#include "/lib/common.glsl"
uniform sampler2D colortex0, depthtex0;
uniform float centerDepthSmooth;
in vec2 uv;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
float metres(float d) { vec4 v = gbufferProjectionInverse * vec4(0.0, 0.0, d * 2.0 - 1.0, 1.0); return -v.z / v.w; }
float circle(float z, float focus) {
    float lens = float(DOF) * 0.0042;
    return clamp((z - focus) / max(z, 0.1) * lens * 6.0 / max(sqrt(focus), 0.8), -0.016, 0.016);
}
void main() {
    float depth = texture(depthtex0, uv).r;
    vec3 c = texture(colortex0, uv).rgb;
    outColor = vec4(c, 1.0);
    if (depth < 0.56) return;
    float focus = metres(centerDepthSmooth), z = metres(min(depth, 0.99999)), mine = abs(circle(z, focus));
    float turn = ditherIGN(gl_FragCoord.xy) * 6.2831853;
    vec3 sum = c; float ws = 1.0;
    for (int i = 0; i < 56; i++) {
        float a = float(i) * 2.39996323 + turn, q = sqrt((float(i) + 0.5) / 56.0);
        float r = q * 0.016;
        vec2 s = uv + vec2(cos(a), sin(a) * aspectRatio) * r;
        float d = textureLod(depthtex0, s, 0.0).r, zs = metres(min(d, 0.99999));
        float size = abs(circle(zs, focus));
        if (zs > z) size = min(size, mine);                                      // a sharp edge stays clean of what is behind it
        float w = smoothstep(r - 0.0012, r + 0.0004, size);
        vec3 v = min(textureLod(colortex0, s, 0.0).rgb, vec3(30.0));
        w *= 1.0 + 0.4 * luma(v);                                                // lamps turn into discs
        sum += v * w; ws += w;
    }
    outColor = vec4(sum / ws, 1.0);
}
