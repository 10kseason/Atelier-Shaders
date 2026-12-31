#version 430 compatibility
// Cloth. Each work group is one flag and each invocation one knot of its net, held together by threads that hardly stretch.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#define MOVE_WRITER
#include "/lib/fx.glsl"
#include "/lib/move.glsl"
#include "/lib/shove.glsl"
layout(local_size_x = 17, local_size_y = 11, local_size_z = 1) in;
#if FLAG_CLOTH == 1
const ivec3 workGroups = ivec3(24, 1, 1);
#include "/lib/touch.glsl"
layout(rgba32f) uniform image2D moveImg;
shared vec3 P[187], X[187], V[187];
const vec2 GAP = vec2(FLAG_LONG, FLAG_TALL) / vec2(16.0, 10.0);
int at(ivec2 k) { return k.x + k.y * 17; }
bool inside(ivec2 k) { return k.x >= 0 && k.y >= 0 && k.x < 17 && k.y < 11; }
// Half of what it takes to bring a thread back to its length. The other knot does the other half, a knot sewn to the pole does nothing.
vec3 thread(ivec2 k, ivec2 to, float rest, float stiff) {
    vec3 d = P[at(to)] - P[at(k)]; float l = max(length(d), 1e-5);
    return d * (1.0 - rest / l) * stiff * (to.x == 0 ? 1.0 : 0.5);
}
bool wall(vec3 g) { ivec3 c = ivec3(floor(g)); if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, VOX))) return false; uint v = texelFetch(voxelTex, c, 0).r; return v != 0u && !voxPartial(v) && !voxWater(v) && voxKind(v) != 2u; }
void main() {
    int slot = int(gl_WorkGroupID.x), o = moveOld(), page = frameCounter & 1, me = int(gl_LocalInvocationIndex); ivec2 k = ivec2(gl_LocalInvocationID.xy);
    vec4 head = imageLoad(moveImg, flagTexel(slot, page, 0));
    if (!(head.x > 0.0)) return;
    // The block it stands in, from the key and what is near the camera.
    ivec3 cam = ivec3(floor(cameraPosition)); int key = int(head.x) - 1;
    ivec3 low = ivec3(key & 127, key >> 14 & 255, key >> 7 & 127), b = cam + ((low - cam + ivec3(64, 128, 64)) & ivec3(127, 255, 127)) - ivec3(64, 128, 64);
    vec3 foot = vec3(b - cam) + vec3(0.5, 0.0, 0.5) - fract(cameraPosition);
    vec4 old = imageLoad(moveImg, flagTexel(slot, o, 0));
    vec3 x = imageLoad(moveImg, knotTexel(slot, o, k, 0)).xyz, v = imageLoad(moveImg, knotTexel(slot, o, k, 1)).xyz;
    vec2 uv = vec2(k) / vec2(KNOTS - 1); vec3 pin = vec3(0.0, FLAG_FOOT + uv.y * FLAG_TALL, 0.0);
    bool bad = any(isnan(x)) || any(isnan(v)) || any(isinf(x)) || length(x - pin) > 2.5;
    if (gl_LocalInvocationIndex == 0u) V[0] = vec3(0.0);
    memoryBarrierShared(); barrier();
    if (bad) V[0] = vec3(1.0);
    memoryBarrierShared(); barrier();
    bool fresh = old.x != head.x || old.z < 0.5 || V[0].x > 0.5;
    if (fresh) { x = flagPose(uv, vec3(b), frameTimeCounter); v = vec3(0.0); }
    memoryBarrierShared(); barrier();

    float dt = clamp(frameTime, 0.0, 0.05); int steps = clamp(int(ceil(dt * 480.0)), 6, 16); float h = dt / float(steps);
    vec3 place = foot + x; vec2 world = vec2(b.xz) + 0.5 + x.xz;
    // The wind here: gusts that travel with it, eddies the pole sheds, and a slow turn from side to side.
    float t = frameTimeCounter, blow = windGust(world), U = (3.1 + 5.0 * blow + 3.5 * rainStrength) * FLAG_WIND;
    float seed = hash12(mod(vec2(b.xz), 512.0)) * 100.0, along = dot(mod(world, 4096.0), WIND_WAY), across = dot(x.xz, vec2(-WIND_WAY.y, WIND_WAY.x));
    float e1 = cloudy(vec2(along * 1.5 - t * U * 1.05, x.y * 0.9 + seed)) - 0.5, e2 = cloudy(vec2(along * 3.4 - t * U * 2.5 + 31.0, x.y * 1.7 + seed)) - 0.5, slow = cloudy(vec2(t * 0.31, seed)) - 0.5;
    vec3 wind = vec3(WIND_WAY.x, 0.0, WIND_WAY.y) * U * (1.0 + 0.5 * e2) + vec3(-WIND_WAY.y, 0.0, WIND_WAY.x) * U * (1.15 * e1 + 0.7 * e2 + 0.55 * slow) + vec3(0.0, U * (0.32 * e2 + 0.14 * e1 + 0.03), 0.0);
    vec4 gust = fxShove(place); v += gust.xyz * 9.0;
    vec3 bump = vec3(0.0);                                                             // people and animals push it aside
    if (max(abs(foot.x), abs(foot.z)) < 26.0) {
        vec2 q = (place.xz + fract(cameraPosition.xz)) * 4.0; ivec2 c = ivec2(floor(cameraPosition.xz)) * 4 + ivec2(floor(q)); uint span = touchSpan(place.y + cameraPosition.y - 0.7, place.y + cameraPosition.y + 0.5);
        for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) if ((touchBits(c + ivec2(i, j)) & span) != 0u) { vec2 d = fract(q) - 0.5 - vec2(i, j); bump.xz += d / (0.15 + dot(d, d)) * exp(-dot(d, d) * 1.2); }
    }
    vec3 wet = vec3(0.0, -9.8 - 4.0 * rainStrength, 0.0);

    X[me] = x; V[me] = v; P[me] = x;
    memoryBarrierShared(); barrier();
    const ivec2 near4[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
    for (int n = 0; n < steps; n++) {
        // Air drags hard on the face of the cloth and hardly along it.
        ivec2 e = KNOTS - 1;
        vec3 du = P[at(ivec2(min(k.x + 1, e.x), k.y))] - P[at(ivec2(max(k.x - 1, 0), k.y))], dv = P[at(ivec2(k.x, min(k.y + 1, e.y)))] - P[at(ivec2(k.x, max(k.y - 1, 0)))];
        vec3 nor = normalize(cross(du, dv) + vec3(1e-7)), rel = wind - v; float face = dot(rel, nor), speed = length(rel);
        v += nor * face * (1.0 - exp(-4.6 * abs(face) * h)) + (rel - nor * face) * (1.0 - exp(-0.10 * speed * h)) + (wet + bump * 16.0) * h;
        float fast = length(v); if (fast > 14.0) v *= 14.0 / fast;
        vec3 from = P[me], p = k.x == 0 ? pin : from + v * h;
        memoryBarrierShared(); barrier();
        P[me] = p; X[me] = from;
        memoryBarrierShared(); barrier();
        // Threads along and across, first the even pairs and then the odd ones.
        for (int pass2 = 0; pass2 < 8; pass2++) {
            int axis = pass2 & 1, odd = pass2 >> 1 & 1; ivec2 one = axis == 0 ? ivec2(1, 0) : ivec2(0, 1);
            int i = axis == 0 ? k.x : k.y; ivec2 mate = ((i + odd) & 1) == 0 ? k + one : k - one;
            vec3 step2 = k.x > 0 && inside(mate) ? thread(k, mate, axis == 0 ? GAP.x : GAP.y, 1.0) : vec3(0.0);
            memoryBarrierShared(); barrier();
            P[me] += step2;
            memoryBarrierShared(); barrier();
        }
        // The weave resists being pulled askew and folded sharply.
        vec3 sum = vec3(0.0);
        if (k.x > 0) for (int i = 0; i < 4; i++) {
            ivec2 d = ivec2((i & 1) * 2 - 1, (i >> 1) * 2 - 1);
            if (inside(k + d)) sum += thread(k, k + d, length(GAP), 0.16);
            ivec2 f = near4[i] * 2;
            if (inside(k + f)) sum += thread(k, k + f, 2.0 * (f.x != 0 ? GAP.x : GAP.y), 0.055);
        }
        p = P[me] + sum;
        if (k.x > 0) {
            vec3 off = p - pin; float reach = length(off), most = GAP.x * float(k.x) * 1.015 + 0.002; if (reach > most) p = pin + off * most / reach;   // never further from the pole than it is long
            float thick = 0.078, r = length(p.xz); if (r < thick && k.x > 1) p.xz *= thick / max(r, 1e-4);                                      // slides round the pole
            vec3 g = toGrid(foot + p);
            if (wall(g)) {                                                                    // stays out of walls: undo the step that led in
                vec3 g0 = toGrid(foot + X[me]);
                if (!wall(vec3(g0.x, g.y, g.z))) { p.x = X[me].x; v.zy *= 0.9; } else if (!wall(vec3(g.x, g.y, g0.z))) { p.z = X[me].z; v.xy *= 0.9; } else if (!wall(vec3(g.x, g0.y, g.z))) { p.y = X[me].y; v.xz *= 0.8; } else p = X[me];
            }
        }
        v = h > 0.0 ? (p - X[me]) / h : v;
        V[me] = v;
        memoryBarrierShared(); barrier();
        P[me] = p;
        memoryBarrierShared(); barrier();
        vec3 mean = vec3(0.0); float m = 0.0;                                             // threads rub: neighbours share a little speed
        for (int i = 0; i < 4; i++) if (inside(k + near4[i])) { mean += V[at(k + near4[i])]; m += 1.0; }
        v = k.x == 0 ? vec3(0.0) : mix(v, mean / m, 0.05);
        memoryBarrierShared(); barrier();
    }
    imageStore(moveImg, knotTexel(slot, page, k, 0), vec4(P[me], 1.0)); imageStore(moveImg, knotTexel(slot, page, k, 1), vec4(v, 0.0));
    if (me == 0) imageStore(moveImg, flagTexel(slot, page, 0), vec4(head.xy, 1.0, 0.0));
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
