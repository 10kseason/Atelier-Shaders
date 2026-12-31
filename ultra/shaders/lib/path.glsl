// Path tracing through the block grid. Lamps are aimed at one by one, the sun and sky come from wherever a path ends.
// Needs voxel, shadow, sky and bounce. Light is measured in the same units as the grid light it replaces.
uniform usampler3D lampList;
uvec4 pathSeed;
void pathStart(ivec2 px, int salt) { pathSeed = uvec4(uvec2(px), uint(frameCounter), uint(salt)); }
vec4 pathRandom() {
    uvec4 v = pathSeed; pathSeed.w += 0x9E3779B9u;
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.w; v.y += v.z * v.x; v.z += v.x * v.y; v.w += v.y * v.z;
    v ^= v >> 16u;
    v.x += v.y * v.w; v.y += v.z * v.x; v.z += v.x * v.y; v.w += v.y * v.z;
    return vec4(v >> 8u) / 16777216.0;
}
vec3 pathAround(vec3 n, vec2 r) {                                                  // cosine weighted
    float a = r.x * 2.0 * PI, z = 1.0 - 2.0 * r.y, s = sqrt(max(1.0 - z * z, 0.0));
    return normalize(n * 1.0005 + vec3(cos(a) * s, sin(a) * s, z));
}
// The lamp list: every 16-block cube holds a count and up to 63 lamps.
const ivec3 LAMP_CUBES = VOX / 16;
ivec3 lampSlot(ivec3 cube, int i) { return ivec3(cube.x * 8 + (i & 7), cube.y, cube.z * 8 + (i >> 3)); }
struct Lamp { vec3 at; vec3 power; float size; ivec3 cell; };
vec3 lampPower(uint level, uint kind, bool lava) {
    vec3 hue = lampHue(kind);
    hue = mix(vec3(luma(hue)) * 1.25, hue, min(LAMP_WARMTH, 1.0) * 0.6 + 0.4);
    return hue * pow(LAMP_FALL, 15.0 - float(level)) * (lava ? 3.0 : 12.0) * LAMP_I;
}
Lamp lampOf(uint e, ivec3 cube) {
    Lamp l;
    l.cell = cube * 16 + ivec3(e & 15u, (e >> 4) & 15u, (e >> 8) & 15u);
    l.at = vec3(l.cell) + 0.5;
    l.power = lampPower((e >> 12) & 15u, (e >> 16) & 7u, (e & 0x100000u) != 0u);
    l.size = (e & 0x80000u) != 0u ? 0.16 : 0.48;
    return l;
}
// Cubes around a point: 3 across for what the camera sees, 2 across for where a path lands.
struct Lamps { ivec3 base; int across; int total; int count[27]; };
Lamps lampsNear(vec3 g, int across) {
    Lamps s; s.across = across; s.total = 0;
    s.base = ivec3(floor(g / 16.0 - (across == 3 ? 1.0 : 0.5)));
    for (int i = 0; i < across * across * across; i++) {
        ivec3 c = s.base + ivec3(i % across, (i / across) % across, i / (across * across));
        int k = 0;
        if (all(greaterThanEqual(c, ivec3(0))) && all(lessThan(c, LAMP_CUBES))) k = int(texelFetch(lampList, lampSlot(c, 0), 0).r);
        s.count[i] = k; s.total += k;
    }
    return s;
}
bool lampKnown(Lamps s, ivec3 cell) {
    ivec3 c = cell / 16 - s.base;
    return all(greaterThanEqual(c, ivec3(0))) && all(lessThan(c, ivec3(s.across)));
}
vec3 lampReach(Lamp l, vec3 g, vec3 n) {
    vec3 way = l.at - g; float d2 = dot(way, way);
    return l.power * max(dot(n, way), 0.0) / (sqrt(d2) * (d2 + 0.30));
}
// Weighs a few lamps against each other, keeps one, and looks whether its light gets here.
vec3 lampLight(vec3 g, vec3 n, Lamps s, int tries, out vec3 toward, out float far2) {
    toward = vec3(0.0); far2 = 0.0;
    if (s.total == 0) return vec3(0.0);
    Lamp best; float sum = 0.0, mine = 0.0; vec3 light = vec3(0.0);
    int many = min(tries, s.total);
    for (int t = 0; t < many; t++) {
        vec4 r = pathRandom();
        // Few lamps: take each in turn. Many: draw.
        int k = s.total <= tries ? t : min(int(r.x * float(s.total)), s.total - 1), i = 0;
        for (; i < 26 && k >= s.count[i]; i++) k -= s.count[i];
        ivec3 cube = s.base + ivec3(i % s.across, (i / s.across) % s.across, i / (s.across * s.across));
        uint e = texelFetch(lampList, lampSlot(cube, 1 + (s.count[i] <= 63 ? k : int(r.y * 62.99))), 0).r;
        if (e == 0u) continue;
        Lamp l = lampOf(e, cube);
        vec3 c = lampReach(l, g, n); float w = luma(c) * float(s.total) / float(many);
        sum += w;
        if (w > 0.0 && r.z * sum < w) { best = l; mine = luma(c); light = c; }
    }
    if (mine <= 0.0) return vec3(0.0);
    vec4 r = pathRandom();
    vec3 way = best.at + (r.xyz - 0.5) * 1.6 * best.size - g; float d = length(way); way /= d;
    toward = way; far2 = d;
    if (dot(way, n) <= 0.0) return vec3(0.0);
    vec3 cells = abs(floor(best.at) - floor(g));
    Hit h = walk(g, way, min(int(cells.x + cells.y + cells.z) + 2, 64), r.w);
    if (h.solid && h.t < d && ivec3(floor(g + way * h.t - h.n * 0.001)) != best.cell) return vec3(0.0);
    return light * h.tint * (sum / mine);
}
vec3 sunLight(vec3 g, vec3 n, vec3 L, vec3 direct) {
    float ndl = dot(n, L);
    if (ndl <= 0.0 || luma(direct) <= 0.001) return vec3(0.0);
    vec3 at = g - fract(cameraPosition) - vec3(VOX / 2) + n * 0.04, clip = shadowClip(at) - vec3(0.0, 0.0, 0.0002);
    float sun = shadowTap(clip);
    if (sun <= 0.0) return vec3(0.0);
    return direct * ndl * sun * cloudShade(at + cameraPosition, L, 0.5, 1) * shadowTint(clip);
}
// Follows one path from a surface. What the first surface gets straight from lamps is left to the caller.
vec3 pathFrom(vec3 g, vec3 n, Lamps known, vec2 first, vec3 L, vec3 direct, vec3 dark, float open, float boost, int bounces, int reach) {
    vec3 sum = vec3(0.0), carry = vec3(1.0);
    for (int b = 0; b < bounces; b++) {
        vec4 r = pathRandom();
        vec3 d = pathAround(n, b == 0 ? first : r.xy);
        Hit h = walk(g, d, b == 0 ? reach : reach / 2, r.z);
        carry *= h.tint;
        if (!h.solid) {
            // The grid ends somewhere, so the game's own sky light says whether a lost ray can have seen the sky.
            sum += carry * (realSky() ? skySeen(d) * boost * (h.open ? smoothstep(0.02, 0.35, sqrt(open)) : open) : dark);
            break;
        }
        vec3 at = g + d * h.t; ivec3 cell = ivec3(floor(at - h.n * 0.001));
        if (voxLevel(h.v) > 0u) {                                                   // ran into a lamp nobody aimed at
            if (!lampKnown(known, cell)) sum += carry * lampPower(voxLevel(h.v), voxKind(h.v), voxLava(h.v)) * (voxPartial(h.v) ? 6.0 : 2.5);          // brightness of its face, from the same power
            break;
        }
        carry *= voxColor(h.v);
        g = at + h.n * 0.02; n = h.n;
        sum += carry * sunLight(g, n, L, direct);
        known = lampsNear(g, 2);
        vec3 w; float f;
        sum += carry * lampLight(g, n, known, 4, w, f);
        if (b > 0) {                                                                // dim paths may end early, the rest make up for them
            float stay = clamp(max(carry.r, max(carry.g, carry.b)) * 1.4, 0.15, 1.0);
            if (r.w > stay) break;
            carry /= stay;
        }
    }
    return sum;
}
