// The light effects give off, gathered once per pixel, and the marks they leave on the ground.
struct FxLamps { int count; vec3 at[FX_SLOTS]; vec3 colour[FX_SLOTS]; };
FxLamps fxLamps() {
    FxLamps k;
    k.count = 0;
    uint live = fxLive();
    if (live != 0u) for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e);
        vec3 c = fxGet3(a + FE_LIGHT);
        if (max(c.r, max(c.g, c.b)) < 0.01) continue;
        k.at[k.count] = fxOrigin(e) + fxGet3(a + FE_LIGHT_AT); k.colour[k.count++] = c;
    }
    return k;
}
const float FX_REACH = 15.0;
float fxFar(float far2) { return sq(sat(1.0 - sq(far2 / (FX_REACH * FX_REACH)))) / (0.7 + far2); }
#ifdef FX_COLLIDE
// Light on a surface, with a shadow found by following the block grid towards the effect.
vec3 fxGlow(vec3 player, vec3 n, float dither) {
    vec3 sum = vec3(0.0);
    FxLamps k = fxLamps();
    for (int i = 0; i < k.count; i++) {
        vec3 way = k.at[i] + (hash33(vec3(dither * 61.0, float(i), 5.0)) - 0.5) * 0.45 - player;     // a soft edge; antialiasing smooths the grain
        float far2 = dot(way, way), r = sqrt(far2), turn = dot(way, n) / max(r, 1e-3);
        vec3 c = k.colour[i] * fxFar(far2) * sat(turn * 0.9 + 0.1);
        if (max(c.r, max(c.g, c.b)) < 0.002) continue;
        if (fxTrace(player + n * 0.05, way / r, max(r - 0.3, 0.0), FX_AIR).hit) c *= 0.05;
        sum += c;
    }
    return sum;
}
// Soot and embers under fire, frost under ice. Changes the colour of the ground and returns what glows by itself.
vec3 fxMarks(vec3 player, vec3 n, inout vec3 albedo) {
    uint live = fxLive();
    vec3 hot = vec3(0.0);
    if (live != 0u) for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e), kind = int(fxGetU(a + FE_KIND));
        if (!IS(kind, FX_MARKED)) continue;
        vec3 up = fxGet3(a + FE_NORMAL), p = player - fxOrigin(e) - (kind == FK_BEAM ? fxGet3(a + FE_TIP) : vec3(0.0));
        float size = sqrt(fxGet(a + FE_POWER)), high = dot(p, up);
        if (abs(high) > 1.3 || dot(n, up) < -0.1) continue;
        vec3 flat3 = (p - up * high) / size;
        float r = length(flat3), age = fxGet(a + FE_AGE) - fxGet(a + FE_FLIGHT), last = fxGet(a + FE_LAST);
        if (r > 4.0 || age < 0.0) continue;
        vec3 w = p / size + float(e) * 7.0;
        float rough = fxNoise(w * 2.6) * 0.6 + fxNoise(w * 7.0) * 0.4;
        if (kind == FK_ICE) {
#if TEX_MARKS == 1
            mat3 f = fxFrame(up);                                                // feathers of frost, with whole crystals strewn between them
            vec2 u = vec2(dot(flat3, f[0]), dot(flat3, f[2])) + float(e) * 3.7;
            float far2 = smoothstep(6.0, 18.0, length(player)), fern = mix(packFern(u * 0.40), 0.45, far2), star = packStrewn(u * 1.9) * (1.0 - far2);
            float edge = 3.0 * (1.0 - exp(-age * 5.0)) * (0.50 + 0.40 * rough + 0.42 * fern);
            float w2 = smoothstep(0.0, 0.55, edge - r) * (1.0 - smoothstep(last + 0.6, last + 3.0, age)) * (1.0 - 0.5 * sat(abs(high)));
            albedo = mix(albedo, mix(vec3(0.42, 0.60, 0.74), vec3(0.86, 0.94, 1.0), fern), w2 * (0.30 + 0.66 * fern));
            albedo = mix(albedo, vec3(0.93, 0.98, 1.0), sat(star * 1.2) * w2);
#else
            float ang = atan(dot(flat3, fxFrame(up)[2]), dot(flat3, fxFrame(up)[0]));
            float fern = abs(fract(ang * 13.0 / (2.0 * PI) + 0.25 * rough + 0.12 * sin(r * 9.0)) - 0.5) * 2.0;
            float edge = 3.0 * (1.0 - exp(-age * 5.0)) * (0.55 + 0.45 * rough + 0.25 * fern);
            float w2 = smoothstep(0.0, 0.7, edge - r) * (1.0 - smoothstep(last + 0.6, last + 3.0, age)) * (1.0 - 0.5 * sat(abs(high)));
            albedo = mix(albedo, vec3(0.66, 0.80, 0.90) * (0.75 + 0.35 * rough), w2 * (0.55 + 0.40 * fern));
#endif
        } else if (kind == FK_SPLASH) {                                            // wet ground is darker, and dries from the rim
            float wet = smoothstep(2.6, 0.6, r + (rough - 0.5) * 2.4 + max(age - 1.5, 0.0) * 0.8) * smoothstep(0.1, 0.5, age);
            albedo *= mix(vec3(1.0), vec3(0.42, 0.45, 0.50), wet);
        } else if (kind == FK_ERUPTION) {                                          // the ground cracks open from the middle
            float open = 3.4 * (1.0 - exp(-age * 2.4)), web = min(abs(fxNoise(w * 1.7 + 3.0) - 0.5), 1.3 * abs(fxNoise(w * 3.6 + 9.0) - 0.5));
            float in2 = smoothstep(open, open * 0.35, r) * (1.0 - smoothstep(last + 1.0, last + 6.0, age));
            float crack = smoothstep(0.040 + 0.05 * exp(-r), 0.008, web * (0.6 + 0.35 * r)) * in2;
            hot += vec3(1.0, 0.30, 0.05) * (crack * 9.0 + in2 * 0.5 * exp(-web * 22.0)) * (0.75 + 0.25 * sin(frameTimeCounter * 3.0 + r * 4.0)) * (1.0 - 0.8 * smoothstep(last, last + 4.0, age));
            albedo *= 1.0 - 0.75 * in2 * smoothstep(3.0, 0.5, r);
        } else if (kind == FK_SLASH) {                                             // a cut that glows and cools
#if LUNA_SR > 0 && LUNA_FX > 0
            // A strike at the thrower's position has no projected direction.
            // Keep the other light sources, but omit the undefined cut.
            vec3 from = fxGet3(a + FE_FROM);
            if (dot(from, from) < 1e-10) continue;
#endif
            vec3 way = normalize(fxGet3(a + FE_FROM)), side = fxSlashSide(a, way);
            side = normalize(side - up * dot(side, up) + 1e-4);
            float along = dot(flat3, side), over = length(flat3 - side * along) + 0.05 * (rough - 0.5), cut = smoothstep(1.5, 0.5, abs(along)) * exp(-age * 1.5);
            hot += fxTintOf(e) * (smoothstep(0.05, 0.015, over) * 12.0 + exp(-over * 16.0) * 1.2) * cut;
            albedo *= 1.0 - 0.8 * smoothstep(0.09, 0.03, over) * smoothstep(1.6, 0.6, abs(along)) * (1.0 - smoothstep(1.0, 1.6, age));
        } else {
            float wide = kind == FK_LIGHTNING ? 0.9 : kind == FK_METEOR ? 3.3 : kind == FK_BEAM ? 0.55 : 1.7, gone = kind == FK_LIGHTNING ? 4.0 : kind == FK_BLAST ? 13.0 : kind == FK_METEOR ? 10.5 : kind == FK_BEAM ? 99.0 : 5.3;
            if (kind == FK_BEAM) { if (age < 0.3) continue; age = max(age - last, 0.0) * 1.5; gone = 3.6; }
#if TEX_MARKS == 1
            mat3 f = fxFrame(up);
            float turn = float(fxGetU(a + FE_SERIAL) & 255u) * 2.4;
            vec2 u = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * vec2(dot(flat3, f[0]), dot(flat3, f[2])) / (wide * 1.40);
            float burnt = max(abs(u.x), abs(u.y)) < 1.0 ? textureLod(packMarks, u * 0.5 + 0.5, 0.0).b : 0.0;
            float black = sat(burnt * 1.15) * (kind == FK_BEAM ? 1.0 : smoothstep(0.0, 0.06, age)) * (1.0 - smoothstep(gone - 1.8, gone, age));
#else
            float black = smoothstep(wide, wide * 0.15, r + (rough - 0.45) * 1.7) * (kind == FK_BEAM ? 1.0 : smoothstep(0.0, 0.06, age)) * (1.0 - smoothstep(gone - 1.8, gone, age));
#endif
            float vein = pow(sat(1.0 - abs(fxNoise(w * 4.3 + 3.0) - 0.5) * 7.0), 3.0);
            hot += fxTintOf(e) * black * vein * (kind == FK_METEOR ? 9.0 * exp(-age * 0.45) * max(1.0 - 0.25 * r, 0.0) : 5.0 * exp(-age * 0.9) * max(1.0 - 0.45 * r, 0.0));
            albedo *= 1.0 - 0.86 * black;
        }
    }
    return hot;
}
#endif
