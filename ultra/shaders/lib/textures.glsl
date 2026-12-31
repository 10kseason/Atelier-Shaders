// The pack's own pictures, drawn by textures/make.py. Coordinates are wrapped here too, so they repeat whatever the filter settings say.
#if TEX_WATER == 1
uniform sampler3D packWater;                                                      // slope, height and gathered light of a pond that loops
// Two copies, turned and scaled so their repeats never line up. xy is the slope, z the height around one half.
vec3 packWaves(vec2 p, float fine) {
    vec2 q = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
    vec3 a = textureLod(packWater, fract(vec3(p / 5.0, frameTimeCounter / 6.0)), 0.0).xyz - 0.5;
    vec3 b = (textureLod(packWater, fract(vec3(q / 2.9 + 0.37, frameTimeCounter / 4.5)), 0.0).xyz - 0.5) * fine;
    return vec3((a.xy * 0.8 + vec2(b.x * 0.8 + b.y * 0.6, b.y * 0.8 - b.x * 0.6) * 0.6) * 3.4, 0.5 + a.z * 0.9 + b.z * 0.8);
}
// Light that waves gather on the bottom, 0 between the threads. Red and blue land a little apart, more so in deep water.
vec3 packCaustic(vec2 p, vec2 way, float deep) {
    vec2 q = vec2(p.x * 0.8 + p.y * 0.6, p.y * 0.8 - p.x * 0.6), part = way * (0.008 + 0.006 * min(deep, 4.0));
    float t = fract(frameTimeCounter / 8.0), b = textureLod(packWater, vec3(fract(q / 3.3 + 0.21), fract(frameTimeCounter / 10.0)), 0.0).a;
    vec3 a = vec3(textureLod(packWater, vec3(fract((p - part) / 4.0), t), 0.0).a, textureLod(packWater, vec3(fract(p / 4.0), t), 0.0).a, textureLod(packWater, vec3(fract((p + part) / 4.0), t), 0.0).a);
    a = a * (0.45 + 1.5 * b);                                                     // the second copy lights some threads and dims others
    return max(a * a * 8.0 - 0.40, 0.0) * 0.70;
}
#endif
#if TEX_SMOKE == 1
uniform sampler3D packSmoke;                                                      // lobes, torn wisps, plain noise, large lobes
vec4 packPuff(vec3 p) { return textureLod(packSmoke, fract(p), 0.0); }
#endif
#if TEX_MARKS == 1
uniform sampler2D packMarks;                                                      // runes, frost ferns, a scorch mark, snow crystals
float packFern(vec2 p) { return textureLod(packMarks, fract(p), 0.0).g; }
// One of 64 letters: distance from p to the middle of its strokes. A letter is 1.7 tall.
float packRune(vec2 p, float seed) {
    if (abs(p.x) > 1.19 || abs(p.y) > 1.19) return 9.0;
    float k = floor(hash12(vec2(seed, 3.0)) * 64.0);
    vec2 cell = clamp(vec2(p.x, -p.y) / 2.4 + 0.5, 0.004, 0.996);
    return max((0.5 - textureLod(packMarks, (vec2(mod(k, 8.0), floor(k / 8.0)) + cell) / 8.0, 0.0).r) * 0.8 + 0.085, 0.0);
}
// One of 16 snow crystals, p from -1 to 1.
float packCrystal(vec2 p, float seed) {
    if (max(abs(p.x), abs(p.y)) > 0.99) return 0.0;
    float k = floor(fract(seed) * 16.0);
    return textureLod(packMarks, (vec2(mod(k, 4.0), floor(k / 4.0)) + p * 0.5 + 0.5) / 4.0, 0.0).a;
}
// Crystals of several sizes strewn over a surface.
float packStrewn(vec2 p) {
    vec2 c = floor(p); vec3 h = hash33(vec3(c, 11.0)); float a = h.z * 40.0, s = 0.24 + 0.24 * fract(h.z * 91.0);
    vec2 q = p - c - 0.5 - (h.xy - 0.5) * (1.0 - 2.0 * s);
    return packCrystal(mat2(cos(a), -sin(a), sin(a), cos(a)) * q / s, h.x * 7.0) * step(0.35, h.y);
}
#endif
