#version 330 compatibility
#include "/lib/common.glsl"
in vec4 at_midBlock;
in vec2 mc_Entity;
uniform mat4 shadowModelViewInverse;
uniform int renderStage;
out vec2 uv;
#include "/lib/sway.glsl"
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
#ifdef SWAY
    int id = int(mc_Entity.x + 0.5);
    if (id == 10005 || id == 10006 || id == 10009) {
        vec3 player = (shadowModelViewInverse * view).xyz;
        float sky = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).y * 33.05 / 32.0 - 1.05 / 32.0);
        view = shadowModelView * vec4(player + sway(player, id, at_midBlock.xyz, sky), 1.0);
    }
#endif
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy /= length(gl_Position.xy) * 0.88 + 0.12;
    gl_Position.z *= 0.25;
}
