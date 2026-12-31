// The gust of an explosion: a front that runs outwards. Needs fx.glsl.
const int FX_GUSTY = 1 << FK_BLAST | 1 << FK_FIREBALL | 1 << FK_LIGHTNING | 1 << FK_METEOR | 1 << FK_SHATTER | 1 << FK_SHOCK | 1 << FK_SPLASH | 1 << FK_ERUPTION;
// Flat things ask at the height of the nearest blast, since their own height is not known.
float fxShoveLevel(vec2 at) {
    float best = 1e9, y = 0.0;
    if ((fxLive() & 255u) == 0u) return y;
    for (int e = 0; e < FX_SLOTS; e++) if (fxAlive(e)) { vec3 o = fxOrigin(e); float d = dot(o.xz - at, o.xz - at); if (d < best) { best = d; y = o.y; } }
    return y;
}
// xyz the way it pushes, w how hard, 0 to 1 and a little more, in the one frame in which the front passes this place.
vec4 fxFront(vec3 player, int exclude) {
    vec4 sum = vec4(0.0);
    if ((fxLive() & 255u) == 0u) return sum;
    for (int e = 0; e < FX_SLOTS; e++) {
        if (e == exclude || !fxAlive(e)) continue;
        int a = fxEmitter(e), kind = int(fxGetU(a + FE_KIND));
        if (!IS(kind, FX_GUSTY)) continue;
        float age = fxGet(a + FE_AGE) - (IS(kind, FX_THROWN) ? fxGet(a + FE_FLIGHT) : 0.0);
        if (age < 0.0 || age > 1.0) continue;
        vec3 way = player - fxOrigin(e); float far2 = length(way), when = far2 / 34.0;
        if (when >= age || when < age - fxStep()) continue;
        float size = sqrt(max(fxGet(a + FE_POWER), 0.0001)) * (kind == FK_METEOR || kind == FK_SHOCK ? 1.35 : kind == FK_LIGHTNING || kind == FK_SPLASH || kind == FK_ERUPTION ? 0.65 : 1.0);
        float k = 1.25 * exp(-sq(far2 / (5.2 * size)));
        sum += vec4(way / max(far2, 0.3) * k, k);
    }
    return sum;
}
vec4 fxShove(vec3 player) { return fxFront(player, -1); }
float frontStrength() { return ENV_RESPONSE == 2 ? 1.45 : 1.0; }
