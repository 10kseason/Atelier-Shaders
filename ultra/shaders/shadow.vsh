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
#if DETAIL_MODE > 0 || FX_SPARKS > 0 || FX_SMOKE > 0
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
    // The rim of a side face sits exactly on an eighth, which would count one step too tall. The cap votes there too.
    vec3 eighth = p * 8.0;
    bvec3 rim = lessThan(abs(eighth - clamp(round(eighth), 1.0, 7.0)), vec3(0.02));
    ivec3 bin = ivec3(eighth);
    if (!rim.x) mask |= 1u << (8 + bin.x);
    if (!rim.y) mask |= 1u << (16 + bin.y);
    if (!rim.z) mask |= 1u << (24 + bin.z);
    imageAtomicOr(shapeImg, target, mask);
}
#endif
#if WATER_SIM == 1 || GRASS_BEND == 1 || LEAF_SPRING == 1 || FLAG_CLOTH == 1
layout(r32ui) uniform uimage2D waveTouchImg;                                     // quarter blocks that something moving fills, in half block steps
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
            else if (id == 10006) k = 3u;                                            // plants: seeds and insects come from them
#if GRASS_BEND == 1
            if (level == 0u && (id == BLOCK_TALL || id == BLOCK_TALLER)) k = 3u;
#endif
#if DETAIL_MODE > 0
            if (level == 0u && (id == 10008 || id == 10011)) k = 4u;
            if (level == 0u && id == 10002) k = 5u;
#endif
#if DETAIL_MODE > 0 || FX_SPARKS > 0 || FX_SMOKE > 0
            if (id != 10006 && id != 10005 && id != 10009 && id != BLOCK_FLAG && !(GRASS_BEND == 1 && (id == BLOCK_TALL || id == BLOCK_TALLER))) recordShape(cell);
#endif
            vec2 h = abs(uv - mc_midTexCoord) * 0.5;                                // four spots, so high resolution packs average well too
            vec2 wide = h * 4.0 * vec2(textureSize(gtexture, 0));                    // a quarter of the sprite per texel: neighbours in the atlas stay out
            float lod = clamp(log2(max(max(wide.x, wide.y), 1.0)) - 2.0, 0.0, 4.0);
            vec3 c = textureLod(gtexture, mc_midTexCoord + h, lod).rgb + textureLod(gtexture, mc_midTexCoord - h, lod).rgb
                   + textureLod(gtexture, mc_midTexCoord + vec2(h.x, -h.y), lod).rgb + textureLod(gtexture, mc_midTexCoord + vec2(-h.x, h.y), lod).rgb;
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
#if WATER_SIM == 1 || GRASS_BEND == 1 || LEAF_SPRING == 1 || FLAG_CLOTH == 1
    if (!terrain && max(abs(player.x), abs(player.z)) < 30.0) {                    // players, mobs, boats and dropped things stir the water
        int high = int(floor((player.y + fract(cameraPosition.y) + 12.0) * 2.0));
        ivec2 q = ivec2(floor(cameraPosition.xz)) * 4 + ivec2(floor((player.xz + fract(cameraPosition.xz)) * 4.0));
        if (high >= 0 && high < 32) imageAtomicOr(waveTouchImg, (q & 255) + ivec2(0, (frameCounter & 1) * 256), 1u << high);
    }
#endif
    if (id == BLOCK_FLAG) {
        vec3 n = mat3(shadowModelViewInverse) * normalize(gl_NormalMatrix * gl_Normal), at = player;
        if (flagMove(at, at_midBlock.xyz, n)) view = shadowModelView * vec4(at, 1.0);
#if FLAG_CLOTH == 1
        if (terrain && max(abs(player.x), abs(player.z)) < 48.0) {                 // tells the simulation that a flag stands here. The hash changes, so two flags never hide each other for long
            uint key = uint(flagKey(ivec3(floor(player + at_midBlock.xyz / 64.0 + cameraPosition)))), h = (key * 2654435761u + uint(frameCounter / 2 & 63) * 40503u * (key | 1u)) >> 24;
            imageAtomicMax(waveTouchImg, ivec2(int(h), 512 + (frameCounter & 1)), key);
        }
#endif
    }
#ifdef SWAY
#if GRASS_BEND == 1
    if (id == BLOCK_TALL || id == BLOCK_TALLER) id = -id;
#endif
    if (id < 0 || id == 10005 || id == 10006 || id == 10009) {
        float sky = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).y * 33.05 / 32.0 - 1.05 / 32.0);
        view = shadowModelView * vec4(player + sway(player, abs(id), at_midBlock.xyz, sky), 1.0);
    }
#endif
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy /= length(gl_Position.xy) * 0.88 + 0.12;
    gl_Position.z *= 0.25;
}
