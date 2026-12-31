#version 430 compatibility
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#if LUNA_SR > 0
#define uv lunaCoord
#endif
#include "/lib/screen_vsh.glsl"
