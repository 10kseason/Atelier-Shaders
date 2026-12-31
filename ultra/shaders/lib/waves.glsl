// Water that sloshes: a height field on a grid of eighth blocks, 64 blocks wide, kept in place in the world while the camera moves.
// Two halves of one image take turns. r height, g speed, b foam, a which surface: block height plus 65, and a quarter per block of depth.
const int WAVE_N = 512;
ivec2 waveBase(vec3 camera) { return (ivec2(floor(camera.xz)) - 32) * 8; }           // lowest cell of the window, on a block corner
float waveLevel(float a) { return floor(a); }
float waveWind() { return (1.0 + 1.6 * rainStrength) * WAVE_I; }
// Long swell for open water beyond the grid, and a little under it. x height, yz slope.
vec3 waveSwell(vec2 p) {
    float t = frameTimeCounter; vec3 s = vec3(0.0);
    const vec4 k[4] = vec4[4](vec4(0.62, 0.31, 1.9, 0.0150), vec4(-0.55, 1.05, 2.6, 0.0105), vec4(1.75, -0.62, 3.5, 0.0060), vec4(0.9, 2.5, 4.4, 0.0038));
    for (int i = 0; i < 4; i++) {
        float a = dot(p, k[i].xy) - t * k[i].z; s += k[i].w * vec3(sin(a), k[i].xy * cos(a));
    }
    return s * waveWind();
}
#ifndef WAVE_WRITER
uniform sampler2D waveTex;
vec4 waveCell(ivec2 w) { return texelFetch(waveTex, w & (WAVE_N - 1), 0); }
float waveInside(vec2 player) { float m = max(abs(player.x), abs(player.y)); return 1.0 - smoothstep(25.0, 30.0, m); }
// Smooth height, slope and foam at a place on the surface with this level.
vec4 waveAt(vec3 player, float level) {
    vec3 open = waveSwell(mod(player.xz + cameraPosition.xz, 4096.0));
    float in1 = waveInside(player.xz);
    if (in1 <= 0.0) return vec4(open, 0.0);
    vec2 p = (player.xz + fract(cameraPosition.xz)) * 8.0 - 0.5, f = fract(p); ivec2 c = ivec2(floor(cameraPosition.xz)) * 8 + ivec2(floor(p));
    vec2 q = f - 0.5; ivec2 mid = c + ivec2(step(0.5, f)); q = f - step(vec2(0.5), f);         // offset from the nearest cell, -0.5 to 0.5
    vec4 own = waveCell(mid);
    float h0 = waveLevel(own.a) == level ? own.r : 0.0, h = 0.0, foam = 0.0; vec2 g = vec2(0.0);
    vec3 wx = vec3(0.5 * sq(0.5 - q.x), 0.75 - q.x * q.x, 0.5 * sq(0.5 + q.x)), wy = vec3(0.5 * sq(0.5 - q.y), 0.75 - q.y * q.y, 0.5 * sq(0.5 + q.y));
    vec3 dx = vec3(q.x - 0.5, -2.0 * q.x, q.x + 0.5), dy = vec3(q.y - 0.5, -2.0 * q.y, q.y + 0.5);
    for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) {
        vec4 s = x == 1 && y == 1 ? own : waveCell(mid + ivec2(x - 1, y - 1));
        bool same = waveLevel(s.a) == level;
        float v = same ? s.r : h0, w = wx[x] * wy[y];
        h += v * w; foam += same ? s.b * w : 0.0;
        g += v * vec2(dx[x] * wy[y], wx[x] * dy[y]);
    }
    return vec4(mix(open, vec3(h, g * 8.0) + 0.35 * open, in1), foam * in1);
}
// Height at a block corner, the same for every face that meets there.
float waveCorner(vec3 player, float level) {
    float open = waveSwell(mod(player.xz + cameraPosition.xz, 4096.0)).x, in1 = waveInside(player.xz), h = 0.0, n = 0.0;
    if (in1 > 0.0) {
        ivec2 c = ivec2(floor(cameraPosition.xz)) * 8 + ivec2(round((player.xz + fract(cameraPosition.xz)) * 8.0));
        for (int i = 0; i < 4; i++) { vec4 s = waveCell(c - ivec2(i & 1, i >> 1)); if (waveLevel(s.a) == level) { h += s.r; n += 1.0; } }
        if (n > 0.0) h /= n;
    }
    return clamp(mix(open, h + 0.35 * open, in1), -0.10, 0.09);
}
#endif
