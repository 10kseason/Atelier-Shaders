// Painted leaves for the ones that fall: sixteen on a sheet, twelve fresh and four dry, with smaller copies beside them.
// Left half colour and distance to the rim, right half slope and thinness.
uniform sampler2D leafTex;
vec4 leafTexel(int cell, vec2 at, int lv, float side) {
    float n = float(512 >> lv); vec2 from = lv == 0 ? vec2(0.0) : lv == 1 ? vec2(0.0, 512.0) : lv == 2 ? vec2(256.0, 512.0) : vec2(384.0, 512.0);
    vec2 p = (vec2(cell & 3, cell >> 2) + clamp(at, 0.02, 0.98)) * 0.25 * n;
    return textureLod(leafTex, (from + vec2(512.0 * side, 0.0) + p) / vec2(1024.0, 768.0), 0.0);
}
// q runs from -1 to 1, the stalk at -1. wide is how much of the leaf one pixel spans. Returns how much of the pixel the leaf covers.
float leafArt(vec2 q, int i, float wide, bool dry, out vec3 detail, out vec2 slope, out float thin) {
    int cell = dry ? 12 + i % 4 : i % 12; float turn = (i / 12 & 1) == 0 ? 1.0 : -1.0;
    vec2 at = vec2(0.5 + q.x * turn * 0.47, 0.5 - q.y * 0.47);
    float lod = clamp(log2(max(wide * 0.47 * 128.0, 1.0)), 0.0, 3.0); int lv = int(lod); float f = lod - float(lv);
    vec4 c = leafTexel(cell, at, lv, 0.0), d = leafTexel(cell, at, lv, 1.0);
    if (f > 0.01 && lv < 3) { c = mix(c, leafTexel(cell, at, lv + 1, 0.0), f); d = mix(d, leafTexel(cell, at, lv + 1, 1.0), f); }
    vec3 mean = dry ? vec3(0.150, 0.184, 0.031) : vec3(0.094, 0.164, 0.030), own = toLinear(c.rgb) / mean;
    detail = clamp(mix(vec3(luma(toLinear(c.rgb)) / luma(mean)), own, 0.30), 0.25, 2.4);          // the tree keeps its colour, the picture brings veins and spots
    slope = (d.rg * (255.0 / 127.0) - 1.0) * vec2(turn, -1.0); thin = d.b;
    return sat((c.a - 0.5) * (255.0 / 8.0) / max(wide * 0.47 * 128.0, 1.0) + 0.5);
}
