#version 330 compatibility
#include "/lib/common.glsl"
uniform sampler2D gtexture;
in vec2 uv; in vec4 tint;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
    vec4 c = texture(gtexture, uv) * tint;
    if (c.a < 0.1) discard;
    outColor = c;                               // the game doubles and multiplies this, so mid grey must stay mid grey
}
