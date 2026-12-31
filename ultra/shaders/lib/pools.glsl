// A world-anchored ring. Adjacent frames have disjoint pages, including
// at negative coordinates. RGB = water, bed elevation, ripple. A = valid.
const ivec3 POOL_HALF = ivec3(32, 12, 32);
ivec3 poolAddress(ivec3 world, int page) {
    int row = ((world.y % 24) + 24) % 24;
    return ivec3(world.x & 63, row + 24 * page, world.z & 63);
}
bool poolInside(ivec3 world, vec3 eye) {
    ivec3 q = world - ivec3(floor(eye));
    return all(greaterThanEqual(q,-POOL_HALF)) && all(lessThan(q,POOL_HALF));
}
#ifdef POOL_WRITER
layout(rgba16f) uniform image3D rainPoolImg;
vec4 previousPool(ivec3 world) {
    if (frameCounter < 2 || !poolInside(world,previousCameraPosition)) return vec4(0.0);
    vec4 v = imageLoad(rainPoolImg,poolAddress(world,1-(frameCounter & 1)));
    if (v.a != 1.0 || any(isnan(v)) || any(isinf(v))) return vec4(0.0);
    return v;
}
#else
uniform sampler3D rainPoolTex;
vec3 poolAt(vec3 player) {
    vec3 p = player + fract(cameraPosition) - vec3(0.0,0.025,0.0);
    ivec3 cell = ivec3(floor(p)) + ivec3(floor(cameraPosition));
    if (!poolInside(cell,cameraPosition)) return vec3(0.0);
    vec4 v = texelFetch(rainPoolTex,poolAddress(cell,frameCounter & 1),0);
    vec3 rim = vec3(POOL_HALF) - abs(p);
    return vec3(v.r,v.b,v.a * smoothstep(0.0,3.0,min(rim.x,min(rim.y,rim.z))));
}
#endif
