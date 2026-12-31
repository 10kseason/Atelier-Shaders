#version 430 compatibility
#include "/lib/common.glsl"
#if CLOUDS == 4
#include "/lib/palette.glsl"
#include "/lib/screen_vsh.glsl"
#else
out vec2 uv;
void main() { gl_Position = ftransform(); uv = gl_MultiTexCoord0.xy; }
#endif
