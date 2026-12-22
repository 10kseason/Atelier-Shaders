// Edge-stopping blur. Four passes with growing gaps remove what is left of the noise.
#include "/lib/common.glsl"
uniform sampler2D colortex9, colortex10, colortex11;
in vec2 uv;
/* RENDERTARGETS: 11 */
layout(location = 0) out vec4 outLight;
#if GAP == 1
#define SRC colortex9
#else
#define SRC colortex11
#endif
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy), top = ivec2(floor(vec2(viewWidth, viewHeight) * 0.5)) - 1;
    vec4 c = texelFetch(SRC, p, 0), m = texelFetch(colortex10, p, 0);
    outLight = c;
    if (m.x > 9e4) return;
    vec3 n = octDecode(m.yz), sum = c.rgb * 0.25;
    float ws = 0.25, l0 = luma(c.rgb), len = c.a;
    float loose = mix(12.0, 1.1, sat(len / 24.0));                                // young pixels borrow more
    float reach = float(GAP) * (m.x * 0.010 + 0.05);
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        if (x == 0 && y == 0) continue;
        ivec2 q = p + ivec2(x, y) * GAP;
        if (q != clamp(q, ivec2(0), top)) continue;
        vec4 s = texelFetch(SRC, q, 0), k = texelFetch(colortex10, q, 0);
        float w = (x == 0 || y == 0) ? 0.125 : 0.0625;
        w *= pow(sat(dot(n, octDecode(k.yz))), 24.0);
        w *= exp(-abs(k.x - m.x) / reach);
        w *= exp(-abs(luma(s.rgb) - l0) / ((0.02 + l0) * loose));
        sum += s.rgb * w; ws += w;
    }
    outLight = vec4(sum / ws, len);
}
