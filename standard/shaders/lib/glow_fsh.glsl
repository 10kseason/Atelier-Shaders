#include "/lib/common.glsl"
uniform sampler2D gtexture;
in vec2 uv; in vec4 tint;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
    vec4 c = texture(gtexture, uv) * tint;
    if (c.a < 0.01) discard;
    outColor = vec4(toLinear(c.rgb) * GLOW, c.a);
}
