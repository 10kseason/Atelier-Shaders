// What hangs in the air, seen along the ray: spray, vapour, and snow, rain or sand driven by a storm.
// Stops at the scene, so it lies in front of walls.
uniform sampler3D fxAirTex;
vec3 fxAirLight(vec3 p, float open, float phase, vec3 direct, vec3 ambient) {
    vec3 clip = shadowClip(p) - vec3(0.0, 0.0, 0.0002), cell = toGrid(p);
    float sh = mix(shadowTap(clip), 1.0, shadowEdge(p));
    vec3 light = direct * sh * phase * 0.62 + ambient * mix(0.18, 0.95, open);
    if (gridEdge(cell) > 0.0) light += lampCurve(lampFetch(cell)) * 0.55 * gridEdge(cell);
    return light;
}
// The whirlwind is thinner than a step of the march, so it gets a short march of its own.
vec4 fxDevilSeen(vec3 dir, float dist, float dither, float phase, vec3 direct, vec3 ambient) {
    float power = fxDevilPower();
    if (power <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 at = fxDevilAt();
    float a = dot(dir.xz, dir.xz), b = dot(dir.xz, at.xz), k = b * b - a * (dot(at.xz, at.xz) - 1.7 * 1.7);
    if (k <= 0.0 || a < 1e-4) return vec4(0.0, 0.0, 0.0, 1.0);
    float t0 = max((b - sqrt(k)) / a, 0.1), t1 = min((b + sqrt(k)) / a, dist), trans = 1.0, t2 = frameTimeCounter;
    if (t1 <= t0) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 sum = vec3(0.0), dust = mix(fxLinear(fxGetU(FX_DEVIL + 7)), vec3(0.46, 0.38, 0.27), 0.45), light = fxAirLight(at + vec3(0.0, 1.2, 0.0), 1.0, phase, direct, ambient);
    const int N = 9;
    float dt = (t1 - t0) / float(N);
    for (int i = 0; i < N; i++) {
        vec3 q = dir * (t0 + (float(i) + dither) * dt) - at;
        float h = q.y / 5.5;
        if (h < 0.0 || h > 1.0) continue;
        q.xz -= vec2(sin(q.y * 0.8 + t2 * 1.3), cos(q.y * 0.7 + t2 * 1.1)) * 0.16 * q.y * 0.6;                    // the column sways
        float r = length(q.xz), core = 0.16 + 0.95 * h * h + 0.35 * h, turn = atan(q.z, q.x);
        float band = 0.5 + 0.5 * sin(turn * 2.0 + t2 * 9.0 - q.y * 2.6) * sin(turn + t2 * 5.0 - q.y * 1.3 + 1.0);
        float d = exp(-sq((r - core) / (0.10 + 0.20 * h))) * (0.35 + 1.1 * band) + 0.6 * exp(-sq(r / (core + 0.1))) * 0.35;
        d += 1.4 * exp(-sq((r - 0.5) / 0.45) - q.y * 4.5);                        // the skirt where it touches the ground
        d *= power * (1.0 - smoothstep(0.55, 1.0, h)) * 3.2;
        float gone = 1.0 - exp(-d * dt);
        sum += light * dust * (0.75 + 0.95 * band) * gone * trans; trans *= 1.0 - gone;
    }
    return vec4(sum, trans);
}
// Rain that a squall drives past: four veils, one behind the other, each of slanted streaks.
const float SQUALL = FX_SQUALL == 2 ? 0.55 : 0.24;                                 // rain must show against dark things and never whiten the view
vec4 fxVeils(vec3 dir, float dist, float rain, vec3 ambient, vec3 direct) {
    vec4 all = vec4(0.0, 0.0, 0.0, 1.0);
    float level = max(length(dir.xz), 0.15), t2 = frameTimeCounter;
    for (int i = 0; i < 4; i++) {
        float r = 5.0 * pow(1.75, float(i)), t = r / level;
        if (t > dist) break;
        vec3 p = dir * t, g = p + fract(cameraPosition) + vec3(24.0, 16.0, 24.0), rim = min(g, vec3(48.0, 32.0, 48.0) - g);
        float open = 1.0, side = atan(dir.z, dir.x) * r, y = p.y + cameraPosition.y + t2 * (13.0 + 1.5 * float(i));
        if (min(rim.x, min(rim.y, rim.z)) > 0.6) { g.z += 48.0 * float(frameCounter & 1); open = textureLod(fxAirTex, g / vec3(48.0, 32.0, 96.0), 0.0).g; }
        float veil = smoothstep(0.38, 0.72, cloudy(vec2(side * 0.10 - t2 * 0.55 + float(i) * 13.7, p.y * 0.05 + t2 * 0.35 + float(i) * 5.0)));
        float thin = 13.0 / pow(1.45, float(i)), s = (side + p.y * 0.32) * thin;
        float streak = smoothstep(0.58, 0.86, cloudy(vec2(s, y * 0.16))) * 0.75 + smoothstep(0.62, 0.9, cloudy(vec2(s * 2.1 + 40.0, y * 0.23))) * 0.55;
        float a = sat(rain * SQUALL * open * veil * (streak * 0.62 + 0.03) * smoothstep(1.0, 0.75, abs(dir.y)));
        all.rgb += (ambient * 0.82 + direct * 0.08) * vec3(0.93, 0.97, 1.02) * a * all.a; all.a *= 1.0 - a;
    }
    return all;
}
vec4 fxAir(vec3 dir, float dist, float dither, vec3 L, vec3 direct, vec3 ambient) {
    float snow = fxGet(FX_STORM), rain = fxGet(FX_RAINY), sand = fxGet(FX_SANDY);
    bool spray = uint(frameCounter) - fxGetU(FX_AIRY) < 4u;
    if (FX_BLIZZARD == 0 || !(snow > 0.02 && snow <= 1.0)) snow = 0.0;
    if (FX_SQUALL == 0 || !(rain > 0.02 && rain <= 1.0)) rain = 0.0;
    if (FX_SAND == 0 || !(sand > 0.02 && sand <= 1.0)) sand = 0.0;
    float mu = dot(dir, L), phase = 0.5 + 1.3 * pow(sat(0.5 + 0.5 * mu), 6.0) + 1.6 * pow(sat(mu), 30.0), storm = max(snow, max(rain, sand));
    vec4 devil = fxDevilSeen(dir, dist, dither, phase, direct, ambient);
    if (!spray && storm <= 0.0) return devil;
    const int N = 16;
    float reach = min(dist, storm > 0.0 ? 46.0 : 30.0), trans = 1.0, last = 0.0, t2 = frameTimeCounter;
    vec3 sum = vec3(0.0), bow = vec3(0.0), tint = sand > 0.0 ? vec3(0.92, 0.60, 0.28) : rain > 0.0 ? vec3(0.66, 0.71, 0.77) : vec3(0.86, 0.92, 0.98);
    if (spray && L.y > 0.0) { vec3 band = (vec3(-mu) - vec3(0.7431, 0.7547, 0.7660)) * 70.0; bow = exp(-band * band) * RAINBOW_I * 0.72; }     // the sun behind you: a bow in the spray
    for (int i = 0; i < N && trans > 0.02; i++) {
        float end = reach * pow(float(i + 1) / float(N), 1.35), t = mix(last, end, dither), dt = end - last;
        last = end;
        vec3 p = dir * t, g = p + fract(cameraPosition) + vec3(24.0, 16.0, 24.0), w = p + mod(cameraPosition, 256.0);
        vec3 rim = min(g, vec3(48.0, 32.0, 48.0) - g);
        float in2 = smoothstep(0.5, 4.0, min(rim.x, min(rim.y, rim.z))), open = 1.0, low = 0.0, d = 0.0, wet = 0.0;
        if (in2 > 0.0) {
            g.z = clamp(g.z, 0.5, 47.5) + 48.0 * float(frameCounter & 1);
            vec3 v = textureLod(fxAirTex, g / vec3(48.0, 32.0, 96.0), 0.0).rgb;
            open = mix(1.0, v.g, in2); low = sq(v.b) * in2;
#if TEX_SMOKE == 1
            if (spray) {                                                          // lobes low down, threads where it lifts off and thins
                vec3 s = vec3(w.x - t2 * 0.5, w.y - t2 * 0.42, w.z - t2 * 0.25);
                vec4 roll = packPuff(s * 0.17), torn = packPuff(s * 0.47 + 0.2);
                wet = v.r * in2 * 0.42 * (0.12 + 2.3 * smoothstep(0.30, 0.78, roll.r * 0.5 + mix(torn.g, torn.r, sat(v.r * 1.5)) * 0.5));
            }
#else
            if (spray) wet = v.r * in2 * 0.42 * (0.35 + 1.3 * fxNoise(vec3(w.x * 0.9 - t2 * 0.5, w.y * 0.8 - t2 * 0.35, w.z * 0.9 - t2 * 0.25)));
#endif
        }
        if (storm > 0.0) {                                                         // sheets torn along the wind, and streamers running over the ground
            vec3 q = vec3(dot(w.xz, WIND_WAY) - t2 * (rain > 0.0 ? 7.0 : 11.0), w.y + 0.5 * sin(w.x * 0.2 + t2 * 0.7), dot(w.xz, vec2(-WIND_WAY.y, WIND_WAY.x)));
            float near = smoothstep(0.3, 3.0, t);
            if (rain > 0.0) {                                                      // curtains of rain: tall, slanted, passing one behind the other
                q.x += q.y * 0.55; q.y = w.y + t2 * 13.0;
                float curtain = cloudy(q.xz * 0.16 + q.y * 0.01);
                d += rain * SQUALL * open * (0.004 + 0.10 * sq(smoothstep(0.40, 0.72, curtain))) * smoothstep(1.0, 7.0, t);
                d += rain * SQUALL * open * low * 0.075 * near;                                      // spatter
            } else {
#if TEX_SMOKE == 1
                float sheet = 0.5 + 1.45 * (packPuff(q * vec3(0.012, 0.062, 0.042)).g * 0.66 + packPuff(q * vec3(0.034, 0.13, 0.10) + 0.3).r * 0.34 - 0.5);
#else
                float sheet = fxNoise(q * vec3(0.11, 0.42, 0.30)) * 0.62 + fxNoise(q * vec3(0.33, 1.3, 0.9) + 9.0) * 0.38;
#endif
                d += storm * open * (sand > 0.0 ? 0.022 + 0.24 * sq(smoothstep(0.36, 0.74, sheet)) : 0.010 + 0.20 * smoothstep(0.44, 0.78, sheet)) * near;
                if (low > 0.01) d += storm * open * low * 0.75 * smoothstep(0.50, 0.74, cloudy(vec2(q.x * 0.35, q.z * 1.6 + 0.8 * sin(q.x * 0.3)))) * near;
            }
        }
        if (d + wet < 0.0005) continue;
        vec3 light = fxAirLight(p, open, phase, direct, ambient);
        float gone = 1.0 - exp(-(d + wet) * dt), part = wet / (d + wet);
        sum += (light * mix(tint, vec3(0.86, 0.92, 0.98), part) + direct * bow * part * step(0.02, light.r)) * gone * trans; trans *= 1.0 - gone;
    }
    if (rain > 0.0) { vec4 veils = fxVeils(dir, dist, rain, ambient, direct); sum = veils.rgb + sum * veils.a; trans *= veils.a; }
    if (sand + rain > 0.0 && dist > reach) {                                      // the storm goes on beyond the march
        float gone = 1.0 - exp(-(sand * 0.035 + rain * SQUALL * 0.010) * min(dist - reach, 120.0));
        sum += (direct * 0.22 * phase + ambient * 0.80) * tint * gone * trans; trans *= 1.0 - gone;
    }
    return vec4(sum + devil.rgb * mix(trans, 1.0, 0.5), trans * devil.a);
}
// How hot the air between the eye and the scene is. Hot air bends the view.
float fxHeatAlong(vec3 dir, float dist) {
    if (FX_HAZE == 0 || uint(frameCounter) - fxGetU(FX_HOT) >= 4u) return 0.0;
    float sum = 0.0, reach = min(dist, 22.0);
    for (int i = 0; i < 14; i++) {
        vec3 g = dir * reach * (float(i) + 0.5) / 14.0 + fract(cameraPosition) + vec3(24.0, 16.0, 24.0), rim = min(g, vec3(48.0, 32.0, 48.0) - g);
        if (min(rim.x, min(rim.y, rim.z)) < 0.6) break;
        g.z += 48.0 * float(frameCounter & 1);
        sum += textureLod(fxAirTex, g / vec3(48.0, 32.0, 96.0), 0.0).a;
    }
    return sat(sum * reach / 14.0 * 0.7);
}
