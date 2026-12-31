// Ice crystals: real six-sided solids, met exactly by the ray through each pixel.
struct FxIce { bool hit; float t; float thick; vec3 n; vec3 back; vec3 inside; float id; int slot; };
const vec2 FX_SIX[6] = vec2[6](vec2(1.0, 0.0), vec2(0.5, 0.8660254), vec2(-0.5, 0.8660254), vec2(-1.0, 0.0), vec2(-0.5, -0.8660254), vec2(0.5, -0.8660254));
bool fxClip(vec3 o, vec3 d, vec3 n, float w, inout float t0, inout float t1, inout vec3 n0, inout vec3 n1) {
    float s = dot(d, n), k = w - dot(o, n);
    if (abs(s) < 1e-6) return k >= 0.0;
    float t = k / s;
    if (s < 0.0) { if (t > t0) { t0 = t; n0 = n; } } else if (t < t1) { t1 = t; n1 = n; }
    return t0 < t1;
}
FxIce fxIceHit(vec3 dir, float dist) {
    FxIce best = FxIce(false, dist, 0.0, vec3(0.0), vec3(0.0), vec3(0.0), 0.0, 0);
    uint live = fxLive();
    if (live != 0u) for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e);
        if (int(fxGetU(a + FE_KIND)) != FK_ICE) continue;
        float age = fxGet(a + FE_AGE), power = fxGet(a + FE_POWER), size = sqrt(power);
        if (age > fxGet(a + FE_LAST)) continue;
        mat3 f = fxFrame(fxGet3(a + FE_NORMAL));
        vec3 o = -fxOrigin(e) * f, d = dir * f, m = vec3(0.0, 1.3, 0.0) * size - o;      // vector * matrix turns into the surface's frame
        float b = dot(m, d), c2 = dot(m, m) - b * b;
        if (c2 > sq(3.2 * size) || b + 3.2 * size < 0.0) continue;
        uint serial = fxGetU(a + FE_SERIAL);
        for (int i = 0; i < FX_CRYSTALS; i++) {
            FxCrystal c = fxCrystal(i, serial, age, power);
            if (c.tall < 0.02) continue;
            vec3 mid = c.foot + c.axis * c.tall * 0.5 - o, away = mid - d * dot(mid, d);
            if (dot(away, away) > sq(c.tall * 0.62 + c.wide * 1.4)) continue;
            vec3 x = normalize(cross(c.axis, vec3(cos(c.turn), 0.0, sin(c.turn)))), z = cross(x, c.axis);
            mat3 g = mat3(x, c.axis, z);
            vec3 q = (o - c.foot) * g, s = d * g, n0 = vec3(0.0), n1 = vec3(0.0);
            float t0 = 0.02, t1 = best.t, was = t1;
            bool ok = true;
            for (int k = 0; k < 6 && ok; k++) {
                float odd = 0.84 + 0.30 * fract(float(i * 7 + k) * 0.618);
                ok = fxClip(q, s, vec3(FX_SIX[k].x, 0.0, FX_SIX[k].y), c.wide * odd, t0, t1, n0, n1);
                vec3 slope = vec3(FX_SIX[k].x * 0.90, 0.4359, FX_SIX[k].y * 0.90);
                if (ok) ok = fxClip(q, s, slope, 0.4359 * c.tall * (0.90 + 0.14 * fract(float(i * 3 + k) * 0.755)), t0, t1, n0, n1);
            }
            if (ok) ok = fxClip(q, s, vec3(0.0, -1.0, 0.0), 0.25, t0, t1, n0, n1);
            if (!ok || t0 <= 0.021 || t0 >= was) continue;
            best.hit = true; best.t = t0; best.thick = t1 - t0; best.slot = e; best.id = float(i);
            best.n = f * (g * n0); best.back = t1 < was ? f * (g * n1) : vec3(0.0); best.inside = q + s * (t0 + t1) * 0.5;
        }
    }
    return best;
}
#ifdef FX_ICE_SHADE
vec2 fxSkyUv(vec3 d) { return vec2((dot(d.xz, d.xz) < 1e-12 ? 0.0 : atan(d.z, d.x)) / (2.0 * PI) + 0.5, sqrt(sat(d.y)) * 0.98 + 0.01); }
vec3 fxAround(vec3 d, vec3 ambient, float open) {                                 // what a facet sees: sky above, dim ground below
    vec3 sky = textureLod(colortex7, fxSkyUv(vec3(d.x, abs(d.y), d.z)), 0.0).rgb;
    return mix(ambient * 0.22, mix(ambient * 0.3, sky, open), smoothstep(-0.12, 0.10, d.y));
}
vec3 fxIceShade(FxIce h, vec3 dir, vec3 scene) {
    int a = fxEmitter(h.slot);
    vec3 p = dir * h.t, tint = fxTintOf(h.slot);
    float open = smoothstep(0.0, 0.6, float(eyeBrightnessSmooth.y) / 240.0), age = fxGet(a + FE_AGE);
    vec3 clip = shadowClip(p + h.n * 0.04) - vec3(0.0, 0.0, 0.0003);
    float sun1 = mix(shadowTap(clip), 1.0, shadowEdge(p));
    float facing = sat(-dot(dir, h.n)), mirror = 0.05 + 0.95 * pow(1.0 - facing, 5.0);
    // Through the crystal: bent in, bent out, coloured by how much ice lies between.
    vec3 bent = refract(dir, h.n, 0.76), out2 = dot(h.back, h.back) > 0.5 ? refract(bent, -h.back, 1.31) : bent;
    bool trapped = dot(out2, out2) < 0.01;
    if (trapped) out2 = reflect(bent, -h.back);
    vec4 at = gbufferProjection * (gbufferModelView * vec4(p + bent * h.thick + out2 * 1.4, 1.0));
    vec2 st = at.xy / max(at.w, 1e-3) * 0.5 + 0.5;
    vec3 seen = at.w > 0.05 && st == clamp(st, 0.0, 1.0) && !trapped ? textureLod(colortex0, st, 0.0).rgb : fxAround(out2, ambient, open);
    vec3 clear = exp(-h.thick * mix(vec3(2.6), vec3(0.25), pow(tint / max(tint.r, max(tint.g, tint.b)), vec3(0.5))) * 1.5);
    // Milky near the foot and along healed cracks.
    float crack = pow(sat(1.0 - abs(fxNoise(h.inside * vec3(5.0, 2.2, 5.0) + h.id * 9.0) - 0.5) * 9.0), 2.0) + 0.5 * pow(sat(1.0 - abs(fxNoise(h.inside * 9.0 + h.id * 5.0) - 0.5) * 8.0), 3.0);
    float milk = sat(0.13 + 0.52 * exp(-max(h.inside.y, 0.0) * 2.6) + 0.34 * crack) * (1.0 - exp(-h.thick * 7.0));
    vec3 light = ambient * mix(0.35, 0.95, open) * (0.75 + 0.25 * h.n.y) + direct * sun1 * (0.34 + 0.42 * sat(dot(h.n, L)) + 0.5 * pow(sat(dot(dir, L)), 6.0));
    FxLamps k = fxLamps();
    for (int i = 0; i < k.count; i++) { vec3 way = k.at[i] - p; light += k.colour[i] * fxFar(dot(way, way)) * 0.75; }
    if (gridEdge(toGrid(p)) > 0.0) light += lampCurve(lampFetch(toGrid(p + h.n * 0.3))) * 0.7;
    vec3 c = mix(seen * clear, light * mix(vec3(0.80, 0.90, 0.96), tint, 0.22), milk);
    c = mix(c, fxAround(reflect(dir, h.n), ambient, open), mirror);
    // Facets behind flash as the eye moves.
    if (dot(h.back, h.back) > 0.5) c += clear * (direct * sun1 * pow(sat(dot(reflect(bent, h.back), L)), 24.0) * 1.6 + ambient * 0.10 * sq(sat(h.back.y)));
    c += direct * sun1 * pow(sat(dot(reflect(dir, h.n), L)), 220.0) * 14.0;
    c += tint * (0.05 + 0.10 * milk) * mix(1.0, 0.35, dayAmount(sun.y)) * (1.0 + 7.0 * exp(-age * 5.0));
    return c;
}
#endif
