#version 430 compatibility
#include "/lib/settings.glsl"
uniform sampler2D gtexture;
in vec2 uv;
in vec4 tint;
flat in int kind;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 c;
void main() {
    if (kind == 1) discard;                     // the sun reaches the bottom of the pool
    c = texture(gtexture, uv) * tint;
    if (c.a < 0.1) discard;
}
