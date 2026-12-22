#version 330 compatibility
#include "/lib/settings.glsl"
uniform sampler2D gtexture;
in vec2 uv;
layout(location = 0) out vec4 c;
void main() {
    c = texture(gtexture, uv);
    if (c.a < 0.1) discard;
}
