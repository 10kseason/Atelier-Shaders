// Snap every G-buffer lookup for a shading sample to the same native pixel.
// Both passes derive the grid from the allocated texture, never a rounded scale.
vec2 lunaSize() { return vec2(viewWidth, viewHeight); }
vec2 lunaPhase() { return 0.5 * jitterOffset() * lunaSize(); }
ivec2 lunaPixel(vec2 st) {
    return clamp(ivec2(floor(st * lunaSize() + lunaPhase() + 0.001)),
                 ivec2(0), ivec2(lunaSize()) - 1);
}
vec2 lunaUV(ivec2 pixel) { return (vec2(pixel) + 0.5) / lunaSize(); }
vec2 lunaGrid(vec2 st, ivec2 size) {
    return (st - lunaPhase() / lunaSize()) * vec2(size) - 0.5;
}

// Use exactly representable, finite RGBA16F alpha values. Zero is sky.
// The sign separates hands, exponents 1..30 identify five surface families
// and six dominant faces, and the mantissa carries logarithmic view depth.
// The resolve can now reject a sample without rereading four G-buffer textures.
uint lunaGuide(vec3 n, int mat, float emit, float viewZ, bool hand) {
    vec3 a = abs(n);
    int axis = a.x > a.y && a.x > a.z ? 0 : (a.y > a.z ? 1 : 2);
    uint face = uint(2 * axis + (n[axis] < 0.0 ? 1 : 0));
    uint group = emit > 0.1 ? 4u :
                 mat == M_LEAVES || mat == M_PLANT || mat == M_HANGING ? 3u :
                 mat == M_ENTITY || mat == M_GEAR ? 2u :
                 mat == M_METAL || mat == M_ICE || mat == M_POLISHED ? 1u : 0u;
    uint distanceCode = uint(clamp(128.0 + log2(0.25 + abs(viewZ)) * 64.0, 0.0, 1023.0));
    return (hand ? 0x8000u : 0u) | ((1u + face + group * 6u) << 10u) | distanceCode;
}
// Separate the native texture from the lighting. Limit the amplification
// of highlights on nearly black surfaces and highly reflective materials.
vec3 lunaBase(vec3 albedo, int mat) {
    bool shiny = mat == M_METAL || mat == M_GEAR || mat == M_ICE || mat == M_POLISHED;
    return max(albedo, vec3(shiny ? 0.12 : 0.016));
}
