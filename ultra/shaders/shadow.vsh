#version 430 compatibility
// Besides the shadow map this pass records every nearby block into the grid.
#include "/lib/common.glsl"
#define VOXEL_WRITER
#include "/lib/voxel.glsl"
in vec4 at_midBlock;
in vec2 mc_Entity;
in vec2 mc_midTexCoord;
uniform mat4 shadowModelViewInverse;
uniform int renderStage;
uniform sampler2D gtexture;
layout(r32ui) uniform uimage3D voxelImg;
#if DETAIL_MODE > 0
layout(r32ui) uniform uimage3D shapeImg;
// Accumulate octants from inward-biased face vertices. Additional axis masks
// distinguish narrow posts from a cube touching all eight octants.
void recordShape(ivec3 cell) {
    ivec3 target = cell - VOX / 2 + ivec3(64, 32, 64);
    if (any(lessThan(target, ivec3(0))) || any(greaterThanEqual(target, ivec3(128,64,128)))) return;
    vec3 normal = mat3(shadowModelViewInverse) * (gl_NormalMatrix * gl_Normal);
    vec3 p = clamp(0.5 - at_midBlock.xyz / 64.0 - normal * 0.018, 0.0, 0.999);
    // A side face ending at a mid-plane cannot tell which half is filled.
    // Let the inward-biased cap vote there to avoid filling the void above a slab.
    if (any(lessThan(abs(p - vec3(0.5)),vec3(0.001)))) return;
    ivec3 halfCell = ivec3(p * 2.0);
    int bit = halfCell.x + 2 * halfCell.y + 4 * halfCell.z;
    uint mask = 1u << bit;
    mask |= 1u << (8 + int(p.x * 8.0));
    mask |= 1u << (16 + int(p.y * 8.0));
    mask |= 1u << (24 + int(p.z * 8.0));
    imageAtomicOr(shapeImg, target, mask);
}
#endif
out vec2 uv;
out vec4 tint;
flat out int kind;
#include "/lib/sway.glsl"
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    tint = gl_Color;
    int id = int(mc_Entity.x + 0.5);
    kind = 0;
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
    vec3 player = (shadowModelViewInverse * view).xyz;
    bool terrain = renderStage == MC_RENDER_STAGE_TERRAIN_SOLID || renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT
                || renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED || renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT;
    if (terrain) {
        if (id == 10001) kind = 1;
        else if (renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT) kind = 2;
        ivec3 cell = ivec3(floor(toGrid(player + at_midBlock.xyz / 64.0)));
        if (kind == 1 && all(greaterThanEqual(cell, ivec3(0))) && all(lessThan(cell, VOX))) imageAtomicMax(voxelImg, cell, 0x83000000u); // water, never solid
        if (kind != 1 && all(greaterThanEqual(cell, ivec3(0))) && all(lessThan(cell, VOX))) {
            uint level = uint(clamp(at_midBlock.w, 0.0, 15.0) + 0.5);
            uint k = 0u;
            if (level > 0u) k = id >= 10021 && id <= 10027 ? uint(id - 10020) : 0u;
            else if (kind == 2 || id == 10007) k = 1u;
            else if (id == 10005) k = 2u;
#if DETAIL_MODE > 0
            if (level == 0u && (id == 10008 || id == 10011)) k = 4u;
            if (level == 0u && id == 10002) k = 5u;
            if (id != 10006 && id != 10005 && id != 10009) recordShape(cell);
#endif
            vec2 h = abs(uv - mc_midTexCoord) * 0.5;                                // four spots, so high resolution packs average well too
            vec3 c = textureLod(gtexture, mc_midTexCoord + h, 4.0).rgb + textureLod(gtexture, mc_midTexCoord - h, 4.0).rgb
                   + textureLod(gtexture, mc_midTexCoord + vec2(h.x, -h.y), 4.0).rgb + textureLod(gtexture, mc_midTexCoord + vec2(-h.x, h.y), 4.0).rgb;
            c = sat(c * 0.25 * tint.rgb);
            uvec3 q = uvec3(c * 255.0 + 0.5);
            uint v = (level << 27) | (k << 24) | (q.r << 16) | (q.g << 8) | q.b;
            // Reserve unlit kind 6 as a lava tag. Keep colour and the partial-block flag for rays.
            if (id == BLOCK_LAVA) v = VOX_LAVA | (v & 0x00ffffffu);
            // A full cube only ever has corner vertices. Anything else marks the block as partial, and the mark wins.
            if (any(lessThan(abs(at_midBlock.xyz), vec3(31.0)))) v |= 0x80000000u;
            imageAtomicMax(voxelImg, cell, v);
        }
    }
#ifdef SWAY
    if (id == 10005 || id == 10006 || id == 10009) {
        float sky = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).y * 33.05 / 32.0 - 1.05 / 32.0);
        view = shadowModelView * vec4(player + sway(player, id, at_midBlock.xyz, sky), 1.0);
    }
#endif
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy /= length(gl_Position.xy) * 0.88 + 0.12;
    gl_Position.z *= 0.25;
}
