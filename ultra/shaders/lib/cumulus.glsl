// Volumetric clouds: a layer of real density, marched and lit from the sun or moon. CLOUD_SHAPE 1 builds the same clouds from cubes.
uniform sampler3D cumulusTex;
const float CUMULUS_LOW = 206.0, CUMULUS_TALL = 104.0, CUMULUS_CUBE = 8.0;
#if DETAIL_MODE > 0
float cumulusTop() { return CUMULUS_LOW + CUMULUS_TALL * (1.0 + 0.45 * thunderStrength); }
#else
float cumulusTop() { return CUMULUS_LOW + CUMULUS_TALL; }
#endif
// The texture repeats over 63 texels and carries its own seam, so it needs no wrap mode.
vec4 cumulusNoise(vec3 p) { return textureLod(cumulusTex, (fract(p) * 63.0 + 0.5) / 64.0, 0.0); }
vec2 cumulusDrift() { return vec2(frameTimeCounter * 0.9 + float(worldDay % 64) * 311.0, 40.0 + frameTimeCounter * 0.12); }
// Where clouds stand, and how tall. 0 is open sky.
float cumulusMap(vec2 p) {
    float n = cloudy(p * 0.0062) * 0.60 + cloudy(p * 0.0157 + 37.0) * 0.28 + cloudy(p * 0.041 + 11.0) * 0.12;
    float fair = 0.50 - 0.13 * (CLOUD_COVER - 1.0);
    return smoothstep(mix(fair, 0.20, rainStrength), mix(fair + 0.25, 0.50, rainStrength), n);
}
float cumulusAt(vec3 p, float far2, bool fine) {                                    // p is a world place with the drift added
    float h = (p.y - CUMULUS_LOW) / (cumulusTop() - CUMULUS_LOW);
    if (h <= 0.0 || h >= 1.0) return 0.0;
    float m = cumulusMap(p.xz);
    if (m <= 0.0) return 0.0;
    float roof = 0.16 + 0.84 * m;                                                   // wide clouds tower, small ones stay flat
    float shape = sqrt(m) * smoothstep(0.0, 0.07, h) * (1.0 - smoothstep(roof * 0.35, roof, h));
    if (shape <= 0.0) return 0.0;
    vec4 n = cumulusNoise(vec3(p.x, p.y * 1.25, p.z) / 268.0);
    float d = shape * 1.30 - (1.0 - n.r) * 0.78;
    if (d <= 0.0) return 0.0;
    if (fine) {
        vec3 q = vec3(p.x + frameTimeCounter * 0.7, p.y, p.z); q += (n.gba - 0.5) * 14.0;      // stirred, so no two billows match
        vec4 k = cumulusNoise(q / 97.0);
        float crumb = far2 < 900.0 ? cumulusNoise(q / 34.0 + 0.37).g : 0.5;
        float bite = ((1.0 - k.g) * 0.62 + (1.0 - crumb) * 0.38) * 0.62 * (1.0 - 0.5 * smoothstep(700.0, 1900.0, far2));
        d -= bite * (1.0 - sat(d * 1.15));
    }
    return sat(d * 3.6) * (0.40 + 0.60 * sat(h * 3.0));
}
vec3 cumulusCube(vec3 p) { return (floor(p / CUMULUS_CUBE) + 0.5) * CUMULUS_CUBE; }
float cumulusBody(vec3 p, float far2, bool fine) {
#if CLOUD_SHAPE == 1
    return smoothstep(0.10, 0.45, cumulusAt(cumulusCube(p), far2, false));
#else
    return cumulusAt(p, far2, fine);
#endif
}
// How much cloud stands between a place and the light, in optical depth.
float cumulusDepth(vec3 p, vec3 l, int taps) {
    float tau = 0.0, t = 0.0, wide = 5.0;
    for (int i = 0; i < taps; i++) {
        tau += cumulusBody(p + l * (t + wide * 0.5), 0.0, i < 2) * wide;
        t += wide; wide *= 1.75;
    }
    return tau * 0.115;
}
float cumulusPhase(float mu, float g) { return 0.0796 * (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * mu, 1e-3), 1.5); }
// rgb is light already weighted by coverage, a is coverage. reach is how far the view goes before something solid.
vec4 cumulus(vec3 d, vec3 sun, vec3 direct, vec3 ambient, vec3 haze, float reach, float dither, int steps) {
    float dy = abs(d.y) < 1e-4 ? 1e-4 : d.y, top = cumulusTop();
    float t0 = (CUMULUS_LOW - cameraPosition.y) / dy, t1 = (top - cameraPosition.y) / dy;
    float tIn = max(min(t0, t1), 0.0), tOut = min(min(max(t0, t1), tIn + 1100.0), reach);
    if (tOut <= tIn || tIn > 3200.0) return vec4(0.0);
    vec3 l = sun.y > -0.05 ? sun : -sun; l.y = max(l.y, 0.10); l = normalize(l);
    float mu = dot(d, sun.y > -0.05 ? sun : -sun);
    // Light that scattered many times travels further and forgets where it came from, so three softer copies are added up.
    vec3 lobe = vec3(mix(cumulusPhase(mu, 0.78), cumulusPhase(mu, -0.18), 0.40), mix(cumulusPhase(mu, 0.42), cumulusPhase(mu, -0.10), 0.45), 0.0796) * 12.566;
    vec3 o = cameraPosition; o.xz += cumulusDrift();
    float trans = 1.0, away = 0.0, seen = 0.0;
    vec3 sum = vec3(0.0);
#if CLOUD_SHAPE == 1
    vec3 inv = CUMULUS_CUBE / max(abs(d), vec3(1e-5)), sgn = vec3(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0);
    vec3 at = o + d * (tIn + 0.01), cell = floor(at / CUMULUS_CUBE), next = tIn + ((cell + max(sgn, 0.0)) * CUMULUS_CUBE - at) * sgn / max(abs(d), vec3(1e-5));
    float t = tIn;
    for (int i = 0; i < steps * 2 && t < tOut && trans > 0.02; i++) {
        float e = min(min(next.x, min(next.y, next.z)), tOut), dt = e - t;
        vec3 p = o + d * (t + min(dt * 0.5, 1.5)), body = (cell + 0.5) * CUMULUS_CUBE;
        float rho = smoothstep(0.10, 0.45, cumulusAt(body, t, false)) * 1.6;
#else
    // Steps grow with distance and skip ahead where there is nothing.
    float span = tOut - tIn, base = max(span / float(steps), 3.0), t = tIn + base * dither, e = t;
    bool inside = false;
    for (int i = 0; i < steps + steps / 2 && t < tOut && trans > 0.02; i++) {
        float dt = inside ? base * 0.62 : base * 1.25;
        vec3 p = o + d * t;
        float rho = cumulusAt(p, t, true);
        e = t + dt;
        if (rho > 0.0 && !inside) { inside = true; t = max(t - base * 0.55, tIn); continue; }
        if (rho <= 0.0) inside = false;
#endif
        if (rho > 0.001) {
            float h = sat((p.y - CUMULUS_LOW) / (top - CUMULUS_LOW)), tau = cumulusDepth(p, l, 5);
            vec3 beam = exp(-tau * vec3(1.0, 0.36, 0.11)) * vec3(1.0, 0.50, 0.26);
            float powder = 1.0 - 0.55 * exp(-rho * 5.0) * (0.5 - 0.5 * mu);          // thin edges facing the light look darker
            vec3 c = direct * dot(beam, lobe) * 0.46 * powder;
            c += ambient * (0.26 + 0.60 * h) * mix(0.60, 1.0, exp(-tau * 0.5)) + direct * 0.035 * (1.0 - h);
#if DETAIL_MODE > 0
            c *= 1.0 - 0.45 * thunderStrength * (1.0 - h);
            if (lightningBoltPosition.w > 0.0) {
                vec2 off = d.xz * t - lightningBoltPosition.xz;
                c += vec3(0.64, 0.75, 1.0) * exp(-dot(off, off) / 6200.0) * (0.30 + 0.70 * exp(-tau * 0.22));
            }
#endif
            float a = 1.0 - exp(-rho * dt * 0.11);
            sum += c * a * trans; away += t * a * trans; seen += a * trans;
            trans *= 1.0 - a;
        }
        t = e;
#if CLOUD_SHAPE == 1
        if (next.x < next.y && next.x < next.z) { cell.x += sgn.x; next.x += inv.x; } else if (next.y < next.z) { cell.y += sgn.y; next.y += inv.y; } else { cell.z += sgn.z; next.z += inv.z; }
#endif
    }
    if (seen <= 0.0) return vec4(0.0);
    float a = 1.0 - trans; away /= seen;
    float toward = sat(dot(d, sun)), dusk = SUNSET_I * duskAmount(sun.y) * (1.0 - rainStrength);
    sum += vec3(1.0, 0.40, 0.16) * dusk * a * (0.05 + 0.30 * (1.0 - a) + 0.30 * pow(toward, 6.0) * (1.0 - 0.6 * a));
    // Far clouds sink into the haze, and the farthest fade away before the layer ends.
    sum = mix(sum, haze * a, 0.80 * smoothstep(350.0, 2600.0, away));
    return vec4(sum, a) * (1.0 - smoothstep(1700.0, 3200.0, tIn));
}
