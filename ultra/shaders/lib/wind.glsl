// One wind for everything: gusts roll across the land, so grass, branches, leaves and seeds all bow to the same one.
const vec2 WIND_WAY = vec2(0.916, 0.401);
float windGust(vec2 world) {                                                     // 0 between gusts, 1 in the middle of one
    vec2 q = mod(world, 4096.0) * 0.0625 - WIND_WAY * frameTimeCounter * 0.36;
    return smoothstep(0.30, 0.72, cloudy(q) * 0.72 + cloudy(q * 3.0 + 11.0) * 0.28 + 0.14 * rainStrength);
}
