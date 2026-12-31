// Sampling and lighting of the smoke cubes.
uniform sampler3D fxSmokeTex;
vec4 fxCube(int e, vec3 q) {                                                      // q from 0 to 1 inside the cube
    q = clamp(q, vec3(0.5 / float(FX_GRID)), vec3(1.0 - 0.5 / float(FX_GRID)));
    return textureLod(fxSmokeTex, vec3(q.xy, (q.z + float(e)) / float(FX_SLOTS)), 0.0);
}
// Entry and exit distance of a ray through a blast's cube.
vec2 fxSpan(vec3 low, float size, vec3 d) {
    vec3 inv = 1.0 / mix(d, vec3(1e-5), lessThan(abs(d), vec3(1e-5))), a = low * inv, b = (low + size) * inv;
    vec3 n = min(a, b), f = max(a, b);
    return vec2(max(max(n.x, n.y), max(n.z, 0.0)), min(f.x, min(f.y, f.z)));
}
// How much of a point's light reaches the camera through all smoke.
float fxVeil(vec3 player) {
    uint live = fxLive();
    if (live == 0u) return 1.0;
    float tau = 0.0, dist = length(player);
    vec3 d = player / max(dist, 1e-4);
    for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e);
        float size = 2.0 * fxGet(a + FE_HALF);
        if (size <= 0.0) continue;
        vec3 low = fxOrigin(e) + fxGet3(a + FE_CENTRE) - 0.5 * size;
        vec2 span = fxSpan(low, size, d);
        span.y = min(span.y, dist);
        if (span.y <= span.x) continue;
        float dt = (span.y - span.x) / 10.0;
        for (int i = 0; i < 10; i++) tau += fxCube(e, (d * (span.x + (float(i) + 0.5) * dt) - low) / size).r * dt;
    }
    return exp(-tau * FX_THICK * 0.55);
}
// Shadow the smoke throws on a surface. x is what is left of the sun or moon, y what is left of the sky above.
// Each cell of the cube already knows how much light reaches it, so one look where the ray to the sun enters is enough.
vec2 fxCover(vec3 player, vec3 L) {
    uint live = fxLive();
    if (live == 0u) return vec2(1.0);
    vec2 left = vec2(1.0);
    for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e);
        float size = 2.0 * fxGet(a + FE_HALF);
        if (size <= 0.0) continue;
        vec3 low = fxOrigin(e) + fxGet3(a + FE_CENTRE) - 0.5 * size;
        vec3 up = vec3(0.0, 1.0, 0.0);
        vec2 s = fxSpan(low - player, size, L), u = fxSpan(low - player, size, up);
        if (s.y > s.x) left.x *= pow(fxCube(e, (player + L * s.x - low) / size).g, 1.6);
        if (u.y > u.x) left.y *= sq(fxCube(e, (player + up * u.x - low) / size).b);
    }
    return mix(vec2(0.10, 0.0), vec2(1.0), left);                                 // smoke passes some light on, so never black
}
#ifdef FX_MARCH
// A thrown fireball on its way: a white-hot head and a tail of flame torn off by the air.
vec4 fxComet(int e, vec3 dir, float dist, float dither) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), flight = fxGet(a + FE_FLIGHT);
    int kind = int(fxGetU(a + FE_KIND));
    if (kind != FK_FIREBALL && kind != FK_METEOR || age >= flight) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 head = fxOrigin(e) + fxThrown(a, age), back = normalize(fxGet3(a + FE_FROM));
    float size = (kind == FK_METEOR ? 1.05 : 0.34) * sqrt(fxGet(a + FE_POWER)) * smoothstep(0.0, 0.10, age), len = min(9.0 * size, 26.0 * age + 0.3);
    vec3 mid = head + back * len * 0.45;
    float R = len * 0.55 + size * 1.6, b = dot(mid, dir), c = dot(mid, mid) - R * R, k = b * b - c;
    if (k <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    k = sqrt(k);
    float t0 = max(b - k, 0.0), t1 = min(b + k, dist);
    if (t1 <= t0) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 sum = vec3(0.0), tint = fxTintOf(e);
    float trans = 1.0, dt = (t1 - t0) / 26.0;
    for (int i = 0; i < 26; i++) {
        vec3 p = dir * (t0 + (float(i) + dither) * dt) - head;
        float s = dot(p, back), r = length(p - back * s), q = sat(s / len);
#if TEX_SMOKE == 1
        float curl = packPuff((p * 2.6 / (size / 0.34) - back * age * 16.0) / 5.0).g * 0.62 + packPuff((p * 7.0 - back * age * 30.0) / 6.0).r * 0.38;
#else
        float curl = fxNoise(p * 3.4 / (size / 0.34) - back * age * 21.0) * 0.62 + fxNoise(p * 8.1 - back * age * 34.0 + 5.0) * 0.38;
#endif
        float shape = s < 0.0 ? length(p) / size : r / (size * mix(1.0, 0.30, q) * (1.0 + 0.5 * sin(q * PI)));
        float d = smoothstep(1.0, 0.35, shape + (curl - 0.42) * mix(0.8, 2.4, q)) * (1.0 - q * q);
        if (d <= 0.0) continue;
        float hot = d * (1.0 - 0.72 * q);
        vec3 glow = mix(tint * vec3(1.0, 0.55, 0.45), mix(tint, vec3(1.0, 0.86, 0.62), 0.62), hot * hot) * (3.0 + 46.0 * hot * hot * hot);
        float gone = 1.0 - exp(-d * dt / size * 2.3);
        sum += glow * gone * trans; trans *= 1.0 - gone;
    }
    return vec4(sum, trans);
}
vec3 fxFire(float h) { return mix(vec3(1.0, 0.13, 0.015), vec3(1.0, 0.60, 0.20), h) * h * h * h; }
// Marches every blast in front of the scene. Because it stops at the scene's depth, smoke fades into walls and floors by itself.
vec4 fxSmoke(vec3 dir, float dist, float dither, vec3 sun, vec3 L, vec3 direct, vec3 ambient) {
    vec3 sum = vec3(0.0);
    float trans = 1.0;
    int order[FX_SLOTS];
    float key[FX_SLOTS];
    int n = 0;
    uint live = fxLive();
    if (live == 0u) return vec4(0.0, 0.0, 0.0, 1.0);
    for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e);
        vec4 comet = fxComet(e, dir, dist, dither);
        sum += comet.rgb * trans; trans *= comet.a;
        if (fxGet(a + FE_HALF) <= 0.0) continue;
        float far2 = length(fxOrigin(e) + fxGet3(a + FE_CENTRE));
        int j = n++;
        for (; j > 0 && key[j - 1] > far2; j--) { key[j] = key[j - 1]; order[j] = order[j - 1]; }
        key[j] = far2; order[j] = e;
    }
    if (n == 0) return vec4(sum, trans);
    FxLamps lamps = fxLamps();
    float mu = dot(dir, L);
    float phase = 0.62 + 0.55 * pow(sat(0.5 + 0.5 * mu), 5.0) + 1.1 * pow(sat(mu), 18.0);
    for (int k = 0; k < n; k++) {
        int e = order[k], a = fxEmitter(e), kind = int(fxGetU(a + FE_KIND));
        uint hue = fxGetU(a + FE_HUE);
        vec3 tint = fxTint(kind, hue);
        uint rgb = fxGetU(a + FE_SKIN);
        vec3 skin = toLinear(vec3((rgb >> 16) & 255u, (rgb >> 8) & 255u, rgb & 255u) / 255.0);
        float size = 2.0 * fxGet(a + FE_HALF), age = fxGet(a + FE_AGE);
        vec3 centre = fxGet3(a + FE_CENTRE), origin = fxOrigin(e), low = origin + centre - 0.5 * size;
        vec2 span = fxSpan(low, size, dir);
        span.y = min(span.y, dist);
        if (span.y <= span.x) continue;
        float shade = 1.0;
        float cell = size / float(FX_GRID), dt = max((span.y - span.x) / float(FX_SMOKE), 0.02), t = span.x + dt * dither;
        vec3 lift = vec3(0.0, -0.62 * age, 0.0) - fxWind(0.0) * age * 0.6;
        for (int i = 0; i < FX_SMOKE && t < span.y && trans > 0.012; i++, t += dt) {
            vec3 p = dir * t, q = (p - low) / size;
            if (i % 4 == 0) shade = cloudShade(p + cameraPosition, L, dither, 2);    // a cloud's shadow slides across the smoke
            vec4 s = fxCube(e, q);
            if (s.r < 0.004) continue;
            // Fine curls on top of the cube. Thin parts wear away first, which gives a crisp edge.
            vec3 w = p - origin + lift;
#if TEX_SMOKE == 1
            // Round lobes push the surface out where the cloud is thick, torn threads are left where it thins.
            vec4 big = packPuff(w * 0.30), small = packPuff(w * 0.74 + 0.31);
            float whole = smoothstep(0.10, 1.00, s.r), lobe = big.r * 0.68 + small.r * 0.32, fine = mix(big.g * 0.68 + small.g * 0.32, lobe, 0.20 + 0.80 * whole);
            float d = s.r * smoothstep(0.0, 0.42, s.r * 1.35 + (fine - 0.60) * 2.3 + 0.10);
#else
            float fine = fxNoise(w * 3.1) * 0.60 + fxNoise(w * 7.3 + 11.0) * 0.40;
            float d = s.r * smoothstep(0.0, 0.55, s.r * 1.5 + fine - 0.52);
#endif
            if (d < 0.004) continue;
            // Three taps towards the sun find the lobes in front, the cube's own value covers the rest of the cloud.
            float ahead = fxCube(e, q + L * 0.14 / size).r * 0.20 + fxCube(e, q + L * 0.38 / size).r * 0.32 + fxCube(e, q + L * 0.85 / size).r * 0.60;
#if TEX_SMOKE == 1
            // The creases between lobes lie in shade, and so does the side of a lobe that faces away from the sun.
            vec3 on = w + L * 0.16;
            float next = packPuff(on * 0.30).r * 0.68 + small.r * 0.32, pit = smoothstep(0.22, 0.66, lobe), fold = exp(-ahead * 2.3) * (1.0 - 0.70 * sat((next - lobe) * 2.8 + 0.10)) * (0.45 + 0.65 * pit);
#else
            float bump = fxNoise((w + L * 0.13) * 3.1), fold = exp(-ahead * 2.3) * (1.0 - 0.45 * sat((bump - fine) * 2.2));
#endif
            vec3 clip = shadowClip(p) - vec3(0.0, 0.0, 0.0002);
            vec3 lit = mix(vec3(shadowTap(clip)) * shadowTint(clip), vec3(1.0), shadowEdge(p)) * shade;
#if TEX_SMOKE == 1
            float crease = 0.62 + 0.55 * pit;
#else
            const float crease = 1.0;
#endif
            float deep = pow(s.g, 0.55), soft = pow(s.g, 0.25) * exp(-ahead * 0.9);                             // second term stands in for light scattered many times
            vec3 light = direct * lit * (deep * phase * fold + 0.20 * soft);
            vec3 g = toGrid(p);
            float open = gridEdge(g) > 0.0 ? smoothstep(0.0, 0.5, float(eyeBrightnessSmooth.y) / 240.0) : 1.0;
            light += ambient * (0.18 + 0.62 * s.b) * (0.45 + 0.55 * fold) * crease * mix(0.25, 1.0, open);
            light += direct * lit * 0.05;
            if (gridEdge(g) > 0.0) light += lampCurve(lampFetch(g)) * 0.55 * gridEdge(g);
            for (int j = 0; j < lamps.count; j++) {                                // effects light each other's smoke
                vec3 way = lamps.at[j] - p;
                float far2 = dot(way, way);
                light += lamps.colour[j] * 0.40 * mix(0.25, 1.0, fold) * fxFar(far2);
            }
            vec3 soot = mix(vec3(0.30, 0.282, 0.268), vec3(0.115, 0.105, 0.098), sat(s.r * 0.6) * exp(-age * 0.12));
            if (kind == FK_ICE) soot = vec3(0.74, 0.84, 0.92);                     // frozen breath
            else if (kind == FK_WHIRL) soot = vec3(0.60, 0.63, 0.59) * (hue > 0u ? mix(vec3(1.0), tint, 0.4) : vec3(1.0));
            else if (kind == FK_LIGHTNING) soot = vec3(0.34, 0.34, 0.36);
            else if (kind == FK_SPLASH) soot = vec3(0.80, 0.88, 0.94);
            else if (kind == FK_FIREWORK) soot = vec3(0.42, 0.42, 0.45);
            else if (kind == FK_SHATTER || kind == FK_SHOCK) soot = mix(vec3(0.42, 0.40, 0.37), skin, 0.55);
            // Fire shows where the cloud is hot, and breaks up into veins between cooler soot.
            float burn = sat(s.a * 1.5 - 0.75 * fine * (1.0 - 0.6 * s.a));
            vec3 flame = fxFire(burn) * 42.0;
            if (hue > 0u) flame = mix(tint, vec3(1.0), 0.45 * burn * burn) * pow(burn, 4.0) * 30.0;
            vec3 colour = light * soot + flame;
            float gone = 1.0 - exp(-d * FX_THICK * dt);
            sum += colour * gone * trans;
            trans *= 1.0 - gone;
        }
    }
    return vec4(sum, trans);
}
#endif
