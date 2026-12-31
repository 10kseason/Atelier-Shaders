const float FX_THICK = 2.4;                                                       // extinction per block at full density
// Value noise in three dimensions from the shared noise picture, two fetches.
float fxNoise(vec3 p) {
#if TEX_SMOKE == 1
    return packPuff(p / 8.0).b;                                                  // the same thing in one fetch
#endif
    float z = floor(p.y), f = p.y - z;
    f = f * f * (3.0 - 2.0 * f);
    return mix(cloudy(p.xz + z * vec2(37.0, 17.0)), cloudy(p.xz + (z + 1.0) * vec2(37.0, 17.0)), f);
}
