// What bends and swings remembers where it was: grass that got trodden on, branches on springs, and cloth.
// One image, two pages in turn. The shadow pass and the picture both read the page the last frame wrote, so shadows fit.
//   rows 0..511 branches, one block a cell, 64 x 32 x 64 around the camera | rows 512..767 grass, a quarter block a cell, 256 x 256
//   rows 768..791 cloth, a row for each flag: 8 texels about the flag, then place and speed of every knot
const int BEND_N = 256;
const ivec3 BOUGH_N = ivec3(64, 32, 64);
const int FLAGS = 24;
const ivec2 KNOTS = ivec2(17, 11);
const float FLAG_LONG = 1.46875, FLAG_TALL = 0.9375, FLAG_FOOT = 0.9375;           // the cloth, and how high its lower edge hangs above the block's floor
#define MOVE_ANY (GRASS_BEND == 1 || LEAF_SPRING == 1 || FLAG_CLOTH == 1)
int moveOld() { return 1 - (frameCounter & 1); }
ivec2 bendTexel(ivec2 w, int page, int part) { w &= BEND_N - 1; return ivec2(w.x * 2 + part + page * 512, 512 + w.y); }
ivec2 boughTexel(ivec3 w, int page, int part) { w &= BOUGH_N - 1; int i = (w.x + 64 * (w.y + 32 * w.z)) * 2 + part; return ivec2(i & 1023, (i >> 10) + page * 256); }
ivec2 flagTexel(int slot, int page, int i) { return ivec2(i + page * 512, 768 + slot); }
ivec2 knotTexel(int slot, int page, ivec2 k, int part) { return flagTexel(slot, page, 8 + (k.x + k.y * KNOTS.x) * 2 + part); }
ivec3 boughBase() { return ivec3(floor(cameraPosition)) - ivec3(32, 12, 32); }
// Which flag this is, as a number a float can hold: where its block stands, modulo 128 by 256 by 128.
float flagKey(ivec3 b) { return float((b.x & 127) | (b.z & 127) << 7 | (b.y & 255) << 14) + 1.0; }
// How a flag hangs when nothing simulates it. at is 0 to 1 along and up, the answer is relative to the foot of the pole.
vec3 flagPose(vec2 at, vec3 block, float t) {
    float blow = windGust(block.xz) * 0.75 + 0.25, seed = hash12(mod(block.xz, 512.0)) * 6.28, x = at.x, s = 1.0 - at.y;
    vec3 way = vec3(WIND_WAY.x, 0.0, WIND_WAY.y), side = vec3(-way.z, 0.0, way.x);
    float roll = x * 6.2 - t * (3.2 + 2.4 * blow) + seed + s * 0.9, wide = (0.05 + 0.10 * blow) * smoothstep(0.0, 0.55, x);
    float fall = (1.0 - blow) * 0.62;
    vec3 p = (way * cos(fall * x) * (1.0 - 0.10 * blow * x) + vec3(0.0, -sin(fall * x), 0.0)) * x * FLAG_LONG;
    return p + side * (wide * sin(roll) + 0.05 * x * sin(t * 1.1 + seed)) + vec3(0.0, FLAG_FOOT + at.y * FLAG_TALL + 0.03 * x * sin(roll + 1.3), 0.0);
}
#ifndef MOVE_WRITER
#if MOVE_ANY
uniform sampler2D moveTex;
#endif
#if GRASS_BEND == 1
// How far the blades lean here, as an angle and the way they lean. foot is the ground they stand on.
vec2 bendAt(vec3 player, float foot) {
    float in1 = 1.0 - smoothstep(26.0, 31.0, max(abs(player.x), abs(player.z)));
    if (in1 <= 0.0) return vec2(0.0);
    vec2 p = (player.xz + fract(cameraPosition.xz)) * 4.0 - 0.5, f = fract(p), sum = vec2(0.0);
    ivec2 c = ivec2(floor(cameraPosition.xz)) * 4 + ivec2(floor(p));
    for (int i = 0; i < 4; i++) {
        ivec2 o = ivec2(i & 1, i >> 1), q = c + o;
        vec4 a = texelFetch(moveTex, bendTexel(q, moveOld(), 0), 0);
        if (dot(a.xy, a.xy) < 1e-6) continue;
        float high = texelFetch(moveTex, bendTexel(q, moveOld(), 1), 0).z;              // what trod here stood on this level; a blast reaches all of them
        if (high < 5000.0 && abs(high - foot) > 1.05) continue;
        sum += a.xy * (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
    }
    return sum * in1;
}
#endif
#if LEAF_SPRING == 1
// How far the branch has swung at a corner of a leaf block. Every block that meets there gets the same answer.
vec3 boughAt(vec3 player) {
    vec3 g = player + fract(cameraPosition) - 0.5, d = vec3(0.0); float n = 0.0;
    vec3 edge = 1.0 - smoothstep(vec3(26.0, 11.0, 26.0), vec3(31.0, 15.0, 31.0), abs(g - vec3(0.0, 4.0, 0.0)));
    float in1 = edge.x * edge.y * edge.z;
    if (in1 <= 0.0) return d;
    ivec3 c = ivec3(floor(cameraPosition)) + ivec3(floor(g + 0.004)); vec3 f = clamp(g - floor(g + 0.004), 0.0, 1.0);
    for (int i = 0; i < 8; i++) {
        ivec3 o = ivec3(i & 1, i >> 1 & 1, i >> 2);
        vec4 s = texelFetch(moveTex, boughTexel(c + o, moveOld(), 0), 0);
        vec3 w = mix(1.0 - f, f, vec3(o)); float k = w.x * w.y * w.z * step(0.5, s.w);
        d += s.xyz * k; n += k;
    }
    return n > 0.0 ? d / n * in1 : vec3(0.0);
}
#endif
// Moves a vertex of the cloth to its knot. mid is at_midBlock, n the face's own normal. True when the vertex belongs to cloth.
bool flagMove(inout vec3 player, vec3 mid, inout vec3 n) {
    if (abs(n.y) > 0.1 || min(abs(n.x), abs(n.z)) < 0.15) return false;                  // the cloth is modelled at an angle, the pole is square
    vec3 local = -mid / 64.0; vec2 out2 = normalize(local.xz + vec2(1e-5, 0.0));
    vec2 at = sat(vec2((length(local.xz) - 0.03125) / FLAG_LONG, (local.y + 0.5 - FLAG_FOOT) / FLAG_TALL));
#ifdef SWAY
    vec3 foot = player - local - vec3(0.0, 0.5, 0.0), block = floor(foot + cameraPosition + vec3(0.0, 0.5, 0.0));
    float side = sign(n.x * -out2.y + n.z * out2.x);                                     // which of the two faces this is
    ivec2 k = ivec2(round(at * vec2(KNOTS - 1)));
    vec3 a, b, c, d, own; bool found = false;
#if FLAG_CLOTH == 1
    float key = flagKey(ivec3(block));
    if (max(abs(foot.x), abs(foot.z)) < 60.0) for (int s = 0; s < FLAGS; s++) {
        vec4 head = texelFetch(moveTex, flagTexel(s, moveOld(), 0), 0);
        if (head.x != key || head.z < 0.5) continue;
        int o = moveOld(); ivec2 e = KNOTS - 1;
        own = texelFetch(moveTex, knotTexel(s, o, k, 0), 0).xyz;
        a = texelFetch(moveTex, knotTexel(s, o, max(k - ivec2(1, 0), ivec2(0)), 0), 0).xyz; b = texelFetch(moveTex, knotTexel(s, o, min(k + ivec2(1, 0), e), 0), 0).xyz;
        c = texelFetch(moveTex, knotTexel(s, o, max(k - ivec2(0, 1), ivec2(0)), 0), 0).xyz; d = texelFetch(moveTex, knotTexel(s, o, min(k + ivec2(0, 1), e), 0), 0).xyz;
        found = true; break;
    }
#endif
    if (!found) {
        vec2 e = vec2(1.0) / vec2(KNOTS - 1); float t = frameTimeCounter;
        own = flagPose(at, block, t);
        a = flagPose(vec2(max(at.x - e.x, 0.0), at.y), block, t); b = flagPose(vec2(min(at.x + e.x, 1.0), at.y), block, t);
        c = flagPose(vec2(at.x, max(at.y - e.y, 0.0)), block, t); d = flagPose(vec2(at.x, min(at.y + e.y, 1.0)), block, t);
    }
    player = foot + own;
    n = normalize(cross(b - a, d - c) + vec3(0.0, 1e-6, 0.0)) * (side == 0.0 ? 1.0 : side);
#endif
    return true;
}
#endif
