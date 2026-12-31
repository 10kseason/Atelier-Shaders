// Exact hits against the block grid. Full blocks come from the grid itself. Slabs, stairs, snow layers, fences and
// furniture come from the shape image: a box in eighths of a block, and which of its eight corners are filled.
#if DETAIL_MODE == 0
uniform usampler3D shapeTex;
#include "/lib/subcell.glsl"
#endif
uint fxShape(ivec3 c) {
    ivec3 s = c - VOX / 2 + ivec3(64, 32, 64);
    if (any(lessThan(s, ivec3(0))) || any(greaterThanEqual(s, ivec3(128, 64, 128)))) return 0u;
    return texelFetch(shapeTex, s, 0).r;
}
uint fxBlock(ivec3 c) {
    if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, VOX))) return 0u;
    return texelFetch(voxelTex, c, 0).r;
}
bool fxWet(vec3 player) { return voxWater(fxBlock(ivec3(floor(toGrid(player))))); }
bool fxSolid(vec3 player) {
    vec3 g = toGrid(player);
    ivec3 c = ivec3(floor(g));
    uint v = fxBlock(c);
    if (v == 0u || voxWater(v)) return false;
    if (!voxPartial(v)) return true;
    uint mask = fxShape(c);
    if ((mask & 255u) == 0u) return false;
    vec3 f = g - vec3(c);
    uvec3 axes = uvec3(mask >> 8, mask >> 16, mask >> 24) & 255u;
    if (any(lessThan(f, vec3(findLSB(axes)) * 0.125)) || any(greaterThan(f, vec3(findMSB(axes) + 1) * 0.125))) return false;
    ivec3 h = ivec3(f * 2.0);
    return (mask & (1u << (h.x + 2 * h.y + 4 * h.z))) != 0u;
}
// Follows a straight line to the first surface. t is the distance, n the way the surface faces.
// A start inside something solid gives t = 0 and no direction.
struct FxHit { bool hit; float t; vec3 n; };
#define FX_DRY 0         // passes through water
#define FX_WATER 1       // stops at water too
#define FX_AIR 2         // for smoke: flows round posts, rails and other slim things
bool fxSlim(uint mask) {
    uvec3 axes = uvec3(mask >> 8, mask >> 16, mask >> 24) & 255u;
    ivec3 wide = ivec3(greaterThanEqual(findMSB(axes) - findLSB(axes), ivec3(5)));
    return wide.x + wide.y + wide.z < 2;
}
FxHit fxTrace(vec3 from, vec3 d, float reach, int kind) {
    FxHit h = FxHit(false, reach, vec3(0.0));
    d = mix(d, vec3(1e-5), lessThan(abs(d), vec3(1e-5)));
    vec3 g = toGrid(from), inv = 1.0 / abs(d), n = vec3(0.0);
    ivec3 c = ivec3(floor(g)), s = ivec3(sign(d));
    vec3 side = (vec3(c) + max(sign(d), 0.0) - g) * sign(d) * inv;
    float t = 0.0;
    for (int i = 0; i < 64; i++) {
        uint v = fxBlock(c);
        if (v != 0u && (kind == FX_WATER || !voxWater(v)) && !(kind == FX_AIR && voxPartial(v) && !voxWater(v) && fxSlim(fxShape(c)))) {
            float at = t;
            vec3 face = n;
            bool hit = !voxPartial(v) || voxWater(v) || intersectShape(fxShape(c), g - vec3(c), d, at, face);
            if (hit && at <= reach) { h.hit = true; h.t = at; h.n = at <= 0.0 ? vec3(0.0) : face; return h; }
        }
        vec3 m = side.x <= side.y && side.x <= side.z ? vec3(1.0, 0.0, 0.0) : (side.y <= side.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        t = dot(side, m);
        if (t > reach) return h;
        side += m * inv; c += ivec3(m) * s; n = -m * vec3(s);
    }
    return h;
}
// The shortest straight way out of a block that has just appeared around a point. Never down: buried blocks have no
// visible face, so the grid does not know them and they look empty.
bool fxFree(vec3 origin, inout vec3 p) {
    const vec3 ways[5] = vec3[5](vec3(0, 1, 0), vec3(1, 0, 0), vec3(-1, 0, 0), vec3(0, 0, 1), vec3(0, 0, -1));
    for (float r = 0.05; r < 1.1; r += 0.1) for (int i = 0; i < 5; i++)
        if (!fxSolid(origin + p + ways[i] * r)) { p += ways[i] * r; return true; }
    return false;
}
const float FX_SKIN = 0.008;                                                      // resting points float this far off a surface
