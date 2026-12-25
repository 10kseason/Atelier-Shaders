// Ray coordinates are local to the current cell. Clip against its measured
// extent, then visit the occupied octants in increasing ray distance.
bool intersectShape(uint mask, vec3 ro, vec3 rd, inout float t, inout vec3 face) {
    if ((mask & 255u) == 0u) return false;
    uvec3 axes = uvec3(mask >> 8, mask >> 16, mask >> 24) & 255u;
    vec3 lo = vec3(findLSB(axes)) * 0.125, hi = vec3(findMSB(axes) + 1) * 0.125;
    vec3 a = (lo - ro) / rd, b = (hi - ro) / rd;
    vec3 entry = min(a,b), exitT = max(a,b);
    float enter = max(entry.x, max(entry.y, entry.z));
    float endT = min(exitT.x, min(exitT.y, exitT.z));
    float start = max(enter, t);
    if (start >= endT) return false;
    int axis = entry.x >= entry.y && entry.x >= entry.z ? 0 : (entry.y >= entry.z ? 1 : 2);
    vec3 mid = (vec3(0.5) - ro) / rd;
    for (int j=0; j<4; ++j) {
        ivec3 q = ivec3(greaterThanEqual(ro + rd * (start + 0.0001), vec3(0.5)));
        if ((mask & (1u << (q.x + 2*q.y + 4*q.z))) != 0u) {
            t = start;
            face = vec3(0.0);
            face[axis] = -sign(rd[axis]);
            return true;
        }
        vec3 next = mix(vec3(1e8), mid, greaterThan(mid, vec3(start + 0.0001)));
        axis = next.x <= next.y && next.x <= next.z ? 0 : (next.y <= next.z ? 1 : 2);
        start = next[axis];
        if (start >= endT) break;
    }
    return false;
}
bool shapeHit(ivec3 cell, vec3 o, vec3 d, inout float t, inout vec3 face) {
    ivec3 p = cell - VOX / 2 + ivec3(64,32,64);
    if (any(lessThan(p,ivec3(0))) || any(greaterThanEqual(p,ivec3(128,64,128)))) return false;
    return intersectShape(texelFetch(shapeTex,p,0).r, o - vec3(cell), d, t, face);
}
