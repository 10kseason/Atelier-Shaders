#include "/lib/common.glsl"
out vec2 uv; out vec4 tint;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy; tint = gl_Color;
    gl_Position = ftransform(); gl_Position.xy += jitterOffset() * gl_Position.w;
}
