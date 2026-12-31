// Six shrinking copies of the picture packed into one buffer.
#if LUNA_SR > 0 && LUNA_FX > 0
// The native RGBA16 relief target is free after composite2. Store bloom
// with a square-root curve for dark precision. The highlight knee bounds
// even a pure blue tap to 1/(0.037 * 0.0722) < 384 in linear space.
vec3 packBloom(vec3 c) { return sqrt(clamp(c / 384.0, 0.0, 1.0)); }
vec3 unpackBloom(vec3 v) { return v * v * 384.0; }
#endif
vec4 tileRect(int i) {
    float s = exp2(-float(i + 1));
    return vec4(i == 0 ? vec2(0.0) : vec2(0.52, 1.02 - 2.04 * s + 0.0), vec2(s));
}
