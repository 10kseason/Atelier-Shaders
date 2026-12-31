#include "/lib/common.glsl"
#include "/lib/palette.glsl"
out vec2 uv, lm;
out vec4 tint;
out vec3 normal, player;
flat out int mat, kind;
flat out vec3 L, direct, ambient;
flat out float sunH;
#if defined WATER || defined PARTICLE || defined WEATHER
in vec2 mc_Entity;
#endif
#ifdef PARTICLE
#include "/lib/fx_signal.glsl"
#endif
#if defined WATER && WATER_SIM == 1
#include "/lib/waves.glsl"
in vec4 at_midBlock;
#endif
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 33.05 / 32.0 - 1.05 / 32.0);
    if (!realSky()) lm.y = 1.0;
    tint = gl_Color;
    normal = viewDirToPlayer(normalize(gl_NormalMatrix * gl_Normal));
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
    player = viewToPlayer(view.xyz);
    kind = 0; mat = M_ENTITY;
#ifdef WATER
    int id = int(mc_Entity.x + 0.5);
    mat = id >= 10001 && id <= 10011 ? id - 10000 : M_GLASS;
#if WATER_SIM == 1
    float up = 0.5 - at_midBlock.y / 64.0;                                       // only a free surface moves, never water with water above
    if (mat == M_WATER && up > 0.30 && up < 0.95) {
        float lift = waveCorner(player, floor(player.y + cameraPosition.y - up + 0.5) + 65.0) * smoothstep(0.30, 0.60, up);
        player.y += lift; view.xyz += mat3(gbufferModelView) * vec3(0.0, lift, 0.0);
    }
#endif
#endif
#if defined PARTICLE || defined WEATHER
    kind = int(mc_Entity.x + 0.5);
#endif
    sunH = sunDirection().y; L = lightDirection();
    direct = directColor(sunH); ambient = ambientColor(sunH);
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy += jitterOffset() * gl_Position.w;
#ifdef PARTICLE
    if (fxSignal(gl_Color)) gl_Position = vec4(-2.0, -2.0, 2.0, 1.0);
#endif
}
