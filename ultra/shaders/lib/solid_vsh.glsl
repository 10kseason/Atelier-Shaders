#include "/lib/common.glsl"
out vec2 uv, lm;
out vec4 tint;
out vec3 normal, player;
flat out int mat;
flat out float glow;
#ifdef TERRAIN
in vec4 at_midBlock;
in vec2 mc_Entity;
in vec2 mc_midTexCoord;
out vec2 tileMid, tileHalf;
#include "/lib/sway.glsl"
#endif
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 33.05 / 32.0 - 1.05 / 32.0);
    if (!realSky()) lm.y = 1.0;
    tint = gl_Color;
    normal = viewDirToPlayer(normalize(gl_NormalMatrix * gl_Normal));
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
    player = viewToPlayer(view.xyz);
    mat = M_ENTITY; glow = 0.0;
#ifdef TERRAIN
    int id = int(mc_Entity.x + 0.5);
    mat = id >= 10001 && id <= 10011 ? id - 10000 : M_PLAIN;
    if (id == 10004) mat = M_SNOW + 1;
    glow = at_midBlock.w / 15.0;
#if GRASS_BEND == 1
    if (id == BLOCK_TALL || id == BLOCK_TALLER) mat = M_PLANT;
#endif
    if (id == BLOCK_LAVA) { mat = M_LAVA; glow = 1.0; }
    tileMid = mc_midTexCoord; tileHalf = abs(uv - mc_midTexCoord);
    if (id == BLOCK_FLAG) { if (flagMove(player, at_midBlock.xyz, normal)) mat = M_HANGING; }
    else player += sway(player, id, at_midBlock.xyz, lm.y);
    view.xyz = (gbufferModelView * vec4(player, 1.0)).xyz;
#endif
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy += jitterOffset() * gl_Position.w;
}
