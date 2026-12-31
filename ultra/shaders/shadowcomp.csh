#version 430 compatibility
// Coloured lamp light walks one block further every frame and stops at walls.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
#if VOXEL_XZ == 128
const ivec3 workGroups = ivec3(16, 12, 16);
#elif VOXEL_XZ == 192
const ivec3 workGroups = ivec3(24, 12, 24);
#else
const ivec3 workGroups = ivec3(32, 12, 32);
#endif
layout(rgba16f) uniform writeonly image3D lampImgA;
layout(rgba16f) uniform writeonly image3D lampImgB;
#if PATH_TRACE == 1
layout(r32ui) uniform uimage3D lampListImg;                                      // see lib/path.glsl
#endif
bool even = (frameCounter & 1) == 0;
vec4 before(ivec3 p) {
    if (frameCounter < 1 || any(lessThan(p, ivec3(0))) || any(greaterThanEqual(p, VOX))) return vec4(0.0);
    return even ? texelFetch(lampTexB, p, 0) : texelFetch(lampTexA, p, 0);
}
void main() {
    ivec3 p = ivec3(gl_GlobalInvocationID);
    uint v = texelFetch(voxelTex, p, 0).r, level = voxLevel(v);
    bool full = v != 0u && !voxPartial(v);
    vec3 c = vec3(0.0);
    float lava = 0.0;
    uint kind = voxKind(v);
#if PATH_TRACE == 1
    if (level > 0u) {
        ivec3 cube = p / 16, in16 = p & 15;
        uint i = imageAtomicAdd(lampListImg, ivec3(cube.x * 8, cube.y, cube.z * 8), 1u);
        if (i >= 63u) i = uint(hash13(vec3(p) + float(frameCounter % 64)) * float(i + 1u));           // full: later ones take over at random
        if (i < 63u) imageStore(lampListImg, ivec3(cube.x * 8 + int((i + 1u) & 7u), cube.y, cube.z * 8 + int((i + 1u) >> 3)),
            uvec4(uint(in16.x | in16.y << 4 | in16.z << 8) | level << 12 | kind << 16 | (voxPartial(v) ? 0x80000u : 0u) | (voxLava(v) ? 0x100000u : 0u) | 0x200000u));
    }
#endif
    if (!full || level > 0u || kind == 1u || kind == 2u) {
        ivec3 q = p + ivec3(floor(cameraPosition)) - ivec3(floor(previousCameraPosition));
        vec4 a = vec4(0.0);
        vec3 b = vec3(0.0);
        for (int i = 0; i < 3; i++) {
            ivec3 e = ivec3(i == 0, i == 1, i == 2), f = ivec3(i == 1, i == 2, i == 0);
            a = max(a, max(before(q + e), before(q - e)));
            b = max(b, max(max(before(q + e + f).rgb, before(q - e - f).rgb), max(before(q + e - f).rgb, before(q - e + f).rgb)));
        }
        // Lava moves only through face neighbours. Diagonal shortcuts can jump sealed corners.
        lava = a.a * LAMP_FALL;
        c = max(a.rgb * LAMP_FALL, b * 0.7293);                                     // 0.8 to the power of the square root of two
        if (full && level == 0u) {
            if (kind == 1u) { vec3 g = voxColor(v); c *= mix(vec3(0.95), g / max(max(g.r, max(g.g, g.b)), 0.05), 0.8); }
            else c *= 0.72;
            lava *= kind == 1u ? 0.88 : 0.72;
        }
        if (voxLava(v)) {
            lava = 1.0;
            if (full) c = vec3(0.0);
        } else if (level > 0u) c = max(c * (full ? 0.0 : 1.0), lampHue(kind) * pow(LAMP_FALL, 15.0 - float(level)));
#ifdef HELD_LIGHT
        int held = max(heldBlockLightValue, heldBlockLightValue2);
        if (held > 0 && p == VOX / 2) c = max(c, lampHue(0u) * pow(LAMP_FALL, 15.5 - float(held)));
#endif
        lava *= step(0.012, lava);
        c *= step(0.012, max(c.r, max(c.g, c.b)));
    }
    if (even) imageStore(lampImgA, p, vec4(c, lava)); else imageStore(lampImgB, p, vec4(c, lava));
}
