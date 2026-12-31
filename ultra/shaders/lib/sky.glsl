#if DETAIL_MODE > 0
uniform float thunderStrength;
uniform vec4 lightningBoltPosition;
#endif
// Aurora, square clouds, stars and the square sun and moon.
vec3 aurora(vec3 d, float dither) {
    if (d.y < 0.02) return vec3(0.0);
    const int N = 18;
    vec3 sum = vec3(0.0);
    float t = frameTimeCounter * 0.018;
    float fade = smoothstep(0.02, 0.22, d.y) * (1.0 - 0.35 * smoothstep(0.6, 1.0, d.y));
    for (int i = 0; i < N; i++) {
        float k = (float(i) + dither) / float(N);
        float h = 1.0 + k * 0.62;
        vec2 p = d.xz / (d.y + 0.18) * h * 1.35;
        p += 0.55 * (vec2(cloudy(p * 0.9 + t), cloudy(p * 0.9 - t + 37.0)) - 0.5);
        float band = cloudy(p * vec2(0.55, 1.25) + vec2(t * 0.7, -t * 0.4) + 11.0);
        float ribbon = pow(sat(1.0 - abs(band - 0.5) * 5.2), 2.6);
        ribbon *= 0.22 + 1.05 * sq(cloudy(p * vec2(9.0, 3.0) + t * 5.0));
        ribbon *= smoothstep(0.28, 0.66, cloudy(p * 0.32 + 71.0 - t * 0.5));
        float body = smoothstep(0.0, 0.10, k) * exp(-k * 2.2);
        vec3 c = mix(vec3(0.10, 1.0, 0.52), vec3(0.16, 0.52, 1.0), smoothstep(0.05, 0.42, k));
        c = mix(c, vec3(0.78, 0.26, 0.92), smoothstep(0.32, 0.80, k));
        sum += c * ribbon * body;
    }
    return sum * fade * (5.4 / float(N));
}

const float CLOUD_Y = 218.0, CLOUD_H = 7.0, CLOUD_CELL = 14.0;
float cloudCell(vec2 c) {
    float n = textureLod(noisetex, (c * 0.115 + 0.5) / 256.0 * 2.0, 0.0).g * 0.62
            + textureLod(noisetex, (c * 0.31 + 90.5) / 256.0 * 2.0, 0.0).b * 0.38;
    return n - mix(mix(0.60, 0.655, nightAmount(sunDirection().y)), 0.40, rainStrength);
}
// Walk the cells crossed inside a thin slab. rgb is lit colour, a is coverage, dist is the entry distance.
vec4 clouds(vec3 d, vec3 sun, vec3 direct, vec3 ambient, out float dist) {
    dist = 1e6;
    if (abs(d.y) < 1e-5) return vec4(0.0);
    float side = cameraPosition.y < CLOUD_Y ? 1.0 : -1.0;
    if (cameraPosition.y > CLOUD_Y && cameraPosition.y < CLOUD_Y + CLOUD_H) side = 0.0;
    if (d.y * side <= 0.012 && side != 0.0) return vec4(0.0);
    float t0 = (CLOUD_Y - cameraPosition.y) / d.y, t1 = (CLOUD_Y + CLOUD_H - cameraPosition.y) / d.y;
    float tIn = max(min(t0, t1), 0.0), tOut = min(max(t0, t1), tIn + 420.0);
    if (tIn > 2600.0) return vec4(0.0);

    vec2 drift = vec2(frameTimeCounter * 0.55 + float(worldDay % 64) * 311.0, 40.0);
    vec2 o = cameraPosition.xz + drift, cell, sgn = vec2(d.x >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0);
    vec2 inv = 1.0 / max(abs(d.xz), vec2(1e-5));
    vec2 p = o + d.xz * (tIn + 0.001);
    cell = floor(p / CLOUD_CELL);
    vec2 next = tIn + ((cell + max(sgn, 0.0)) * CLOUD_CELL - p) * sgn * inv;
    vec2 stepT = CLOUD_CELL * inv;

    float t = tIn, trans = 1.0;
    vec3 sum = vec3(0.0);
    float forward = pow(sat(dot(d, sun)), 6.0);
    float face = 0.0;
    for (int i = 0; i < CLOUDS * 13 + 2 && t < tOut && trans > 0.04; i++) {
        float e = min(min(next.x, next.y), tOut);
        float n = cloudCell(cell);
        if (n > 0.0) {
            if (dist > 1e5) dist = t;
            float y = sat((cameraPosition.y + d.y * (0.5 * (t + e)) - CLOUD_Y) / CLOUD_H);
            float open = step(cloudCell(cell + sign(sun.xz) * vec2(1.0, 0.0)), 0.0);
            float lit = 0.34 + 0.40 * y + 0.26 * open + 0.10 * face;
            float a = 1.0 - exp(-(e - t) * 0.17 * smoothstep(0.0, 0.05, n));
            vec3 c = ambient * (0.50 + 0.36 * y) + direct * lit * (0.26 + 0.55 * forward);
            sum += c * a * trans;
            trans *= 1.0 - a;
        }
        t = e;
        if (next.x < next.y) { cell.x += sgn.x; next.x += stepT.x; face = sgn.x * sun.x < 0.0 ? 1.0 : 0.0; }
        else { cell.y += sgn.y; next.y += stepT.y; face = sgn.y * sun.z < 0.0 ? 1.0 : 0.0; }
    }
    float fade = 1.0 - smoothstep(900.0, 2500.0, tIn);
    return vec4(sum, 1.0 - trans) * fade;
}

#if CLOUDS == 4
#include "/lib/cumulus.glsl"
#endif
// How much sun or moon light gets past the clouds to a point in the world.
float cloudShade(vec3 w, vec3 l, float dither, int taps) {
#if CLOUDS > 0 && defined CLOUD_SHADOWS
    float amount = (1.0 - rainStrength) * smoothstep(0.08, 0.24, l.y);
#if CLOUDS == 4
    if (amount <= 0.0 || w.y > cumulusTop() || !realSky()) return 1.0;
    float shade = 0.0;
    for (int i = 0; i < taps; i++) {                                                // a few heights inside the layer stand for all of it
        float high = CUMULUS_LOW + CUMULUS_TALL * (0.10 + 0.34 * (float(i) + (taps > 1 ? dither : 0.35)) / float(taps));
        vec3 p = w + l / l.y * max(high - w.y, 0.0); p.xz += cumulusDrift();
        shade += cumulusBody(p, 900.0, false);
    }
    return 1.0 - 0.80 * amount * (1.0 - exp(-3.0 * shade / float(taps)));
#endif
    if (amount <= 0.0 || w.y > CLOUD_Y - 5.0 || !realSky()) return 1.0;
    vec2 p = w.xz + l.xz / l.y * (CLOUD_Y + 5.0 - w.y) + vec2(frameTimeCounter * 0.55 + float(worldDay % 64) * 311.0, 40.0);
    float s = 0.0;
    for (int i = 0; i < taps; i++) {
        float a = (float(i) + dither) * 2.39996323, r = 6.5 * sqrt((float(i) + dither) / float(taps));
        s += smoothstep(0.0, 0.07, cloudCell(floor((p + vec2(cos(a), sin(a)) * r) / CLOUD_CELL)));
    }
    return 1.0 - 0.78 * amount * s / float(taps);
#else
    return 1.0;
#endif
}
#if CLOUDS == 3
// Thick clouds. Every cell is a column with its own floor and roof, in steps, like stacked blocks.
vec2 cloudColumn(vec2 c) {
    float n = cloudCell(c);
    if (n <= 0.0) return vec2(0.0);
#if DETAIL_MODE > 0
    float mass = smoothstep(0.0,0.17,n) * thunderStrength;
    return vec2(CLOUD_Y - 2.0 * floor(sat(n*7.0)*2.99) - 18.0*mass,
                CLOUD_Y + 4.0 + 4.0 * floor(sat(n*5.5)*6.99) + 36.0*mass);
#else
    return vec2(CLOUD_Y - 2.0 * floor(sat(n * 7.0) * 2.99), CLOUD_Y + 4.0 + 4.0 * floor(sat(n * 5.5) * 6.99));
#endif
}
vec4 thickClouds(vec3 d, vec3 sun, vec3 direct, vec3 ambient, out float dist) {
    dist = 1e6;
    float lo = CLOUD_Y - 4.0, hi = CLOUD_Y + 28.0, dy = abs(d.y) < 1e-4 ? 1e-4 : d.y;
#if DETAIL_MODE > 0
    lo -= 18.0*thunderStrength;
    hi += 36.0*thunderStrength;
#endif
    float t0 = (lo - cameraPosition.y) / dy, t1 = (hi - cameraPosition.y) / dy;
    float tIn = max(min(t0, t1), 0.0), tOut = min(max(t0, t1), tIn + 900.0);
    if (tOut <= tIn || tIn > 2600.0) return vec4(0.0);
    vec2 o = cameraPosition.xz + vec2(frameTimeCounter * 0.55 + float(worldDay % 64) * 311.0, 40.0);
    vec2 sgn = vec2(d.x >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0), inv = 1.0 / max(abs(d.xz), vec2(1e-5));
    vec2 p = o + d.xz * (tIn + 0.001), cell = floor(p / CLOUD_CELL), stepT = CLOUD_CELL * inv;
    vec2 next = tIn + ((cell + max(sgn, 0.0)) * CLOUD_CELL - p) * sgn * inv;
    vec3 l = sun.y > -0.05 ? sun : -sun; l.y = max(l.y, 0.12); l = normalize(l);
    float t = tIn, trans = 1.0, mu = sat(dot(d, sun.y > -0.05 ? sun : -sun)), silver = 0.55 * pow(mu, 5.0) + 1.6 * pow(mu, 40.0);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 52 && t < tOut && trans > 0.03; i++) {
        float e = min(min(next.x, next.y), tOut);
        vec2 col = cloudColumn(cell);
        if (col.y > 0.0) {
            float ya = (col.x - cameraPosition.y) / dy, yb = (col.y - cameraPosition.y) / dy;
            float ta = max(t, min(ya, yb)), tb = min(e, max(ya, yb));
            if (tb > ta) {
                if (dist > 1e5) dist = ta;
                float wide = tb - ta;
                vec3 q = vec3(o.x, cameraPosition.y, o.y) + d * (ta + min(wide * 0.5, 3.0));
                float body = 0.45 + 0.9 * cloudy(q.xz * 0.11 + q.y * 0.13), a = 1.0 - exp(-wide * 0.15 * body);
                float tau = 0.0;
                for (int j = 0; j < 4; j++) {                                    // how much cloud stands between here and the sun
                    vec3 s = q + l * (4.0 + 8.0 * float(j));
                    vec2 k = cloudColumn(floor(s.xz / CLOUD_CELL));
                    tau += k.y > 0.0 ? sat((k.y - s.y) * 0.5 + 0.5) * sat((s.y - k.x) * 0.5 + 0.5) : 0.0;
                }
                float beam = exp(-tau * 0.85), soft = exp(-tau * 0.22), y = sat((q.y - lo) / 26.0);
                vec3 c = ambient * (0.40 + 0.62 * y) + direct * (0.40 * beam + 0.17 * soft + silver * (0.25 * soft + 0.75 * beam) * exp(-wide * 0.05));
#if DETAIL_MODE > 0
                c *= 1.0 - 0.43 * thunderStrength * (1.0-sat(y));
                if (lightningBoltPosition.w > 0.0) {
                    vec2 off = d.xz * ta - lightningBoltPosition.xz;
                    c += vec3(0.64,0.75,1.0) * exp(-dot(off,off)/6200.0) * (0.30+0.70*soft);
                }
#endif
                sum += c * a * trans;
                trans *= 1.0 - a;
            }
        }
        t = e;
        if (next.x < next.y) { cell.x += sgn.x; next.x += stepT.x; } else { cell.y += sgn.y; next.y += stepT.y; }
    }
    float fade = 1.0 - smoothstep(900.0, 2500.0, tIn);
    return vec4(sum, 1.0 - trans) * fade;
}
#endif

mat3 celestial(vec3 sun) {
    float r = radians(sunPathRotation);
    vec3 a = vec3(0.0, sin(r), cos(r)), b = vec3(0.0, -sin(r), cos(r));
    vec3 axis = abs(dot(a, sun)) < abs(dot(b, sun)) ? a : b;
    axis = normalize(axis - sun * dot(axis, sun));
    return mat3(cross(axis, sun), axis, sun);
}
// Milky Way in the turning sky's own coordinates.
const vec3 GALAXY = vec3(0.41, 0.74, 0.53);
float galaxyBand(vec3 q) { return exp(-sq(dot(q, normalize(GALAXY))) * 13.0); }
vec3 milkyWay(vec3 q) {
    vec3 m = normalize(GALAXY), a = normalize(cross(m, vec3(0.0, 0.0, 1.0))), b = cross(m, a);
    float across = dot(q, m), along = atan(dot(q, b), dot(q, a));
    vec2 p = vec2(along, across) * 7.0;
    p += 0.7 * (vec2(cloudy(p * 1.1), cloudy(p * 1.1 + 40.0)) - 0.5);
    float puff = cloudy(p * 1.6) * 0.45 + cloudy(p * 3.7 + 7.0) * 0.32 + cloudy(p * 8.5 + 3.0) * 0.23;
    float dark = cloudy(p * vec2(0.8, 1.7) + 21.0) * 0.5 + cloudy(p * vec2(2.1, 3.4) + 60.0) * 0.3 + cloudy(p * 7.0 + 11.0) * 0.2;
    float lane = smoothstep(0.46, 0.66, dark) * exp(-sq(across + 0.02) * 110.0);            // dust down the middle
    float bulge = exp(-sq(sin(along * 0.5 + 0.35)) * 5.0), core = exp(-sq(across) * mix(90.0, 38.0, bulge)) * (0.5 + 0.5 * bulge);
    vec3 c = mix(vec3(0.52, 0.66, 1.0), vec3(1.0, 0.88, 0.80), core * 0.7);
    return c * (galaxyBand(q) * 0.16 + core) * (0.25 + 0.95 * smoothstep(0.30, 0.70, puff)) * (1.0 - 0.80 * lane);
}
// Star dust that thickens towards the band.
vec3 starDust(vec3 q) {
    float band = exp(-sq(dot(q, normalize(GALAXY))) * 26.0);
    if (band < 0.03) return vec3(0.0);
    vec3 a = abs(q); float m = max(a.x, max(a.y, a.z));
    vec2 uv = m == a.x ? q.yz / q.x : m == a.y ? q.xz / q.y : q.xy / q.z, g = uv * 150.0, c = floor(g);
    vec3 r = hash33(vec3(c, (m == a.x ? 1.0 : m == a.y ? 2.0 : 3.0) * 23.0 + (dot(q, vec3(1.0)) > 0.0 ? 0.0 : 5.0)));
    if (r.x > 0.34 * band) return vec3(0.0);
    vec2 l = abs(fract(g) - 0.3 - 0.4 * r.yz);
    float px = max(fwidth(g.x) * 0.75, 1e-4), size = 0.11;
    return mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.86, 0.7), r.z) * (1.0 - smoothstep(size - px, size + px, max(l.x, l.y))) * min(1.0, size / px) * (0.10 + 0.45 * sq(sq(fract(r.y * 71.3))));
}
vec3 stars(vec3 q) {
    vec3 a = abs(q);
    float m = max(a.x, max(a.y, a.z));
    vec2 uv = m == a.x ? q.yz / q.x : m == a.y ? q.xz / q.y : q.xy / q.z;
    float f = m == a.x ? 1.0 : m == a.y ? 2.0 : 3.0;
    f += dot(q, vec3(1.0)) > 0.0 ? 0.0 : 5.0;
    vec2 g = uv * 58.0, c = floor(g);
    vec3 r = hash33(vec3(c, f * 17.0));
    if (r.x < 0.90 - 0.13 * galaxyBand(q) * min(MILKY_WAY, 1.0)) return vec3(0.0);
    vec2 l = abs(fract(g) - 0.25 - 0.5 * r.yz);
    float size = mix(0.045, 0.115, sq(sq(fract(r.x * 91.7))));
    float px = max(fwidth(g.x) * 0.75, 1e-4);
    float s = 1.0 - smoothstep(size - px, size + px, max(l.x, l.y));
    s *= min(1.0, size / max(px, 1e-4));
    float tw = 0.72 + 0.28 * sin(frameTimeCounter * (1.0 + 2.5 * r.y) + r.z * 40.0);
    vec3 tint = mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.84, 0.66), step(0.72, r.z));
    return tint * s * tw * (0.30 + 1.2 * sq(fract(r.x * 57.3)));
}
vec3 celestialBodies(vec3 d, vec3 sun) {
    vec3 c = vec3(0.0);
    mat3 m = celestial(sun);
    vec3 q = d * m; // coordinates along (tangent, axis, sun)
    float clear = 1.0 - rainStrength;
    float night = nightAmount(sun.y);
    if (night > 0.0) c += stars(q) * night * clear * STARS_I * smoothstep(0.0, 0.18, d.y) * 0.9;
    if (night > 0.0 && MILKY_WAY > 0.0) c += starDust(q) * night * clear * MILKY_WAY * smoothstep(0.05, 0.3, d.y);
    if (abs(q.z) < 0.001) return c;
    if (q.z > 0.0) {
        vec2 u = abs(q.xy / q.z);
        float e = max(u.x, u.y);
        float disc = 1.0 - smoothstep(0.050, 0.0525, e);
        vec3 col = mix(vec3(1.0, 0.42, 0.16) * 7.0, vec3(1.0, 0.88, 0.66) * 13.0, smoothstep(0.02, 0.35, sun.y));
        c += col * disc * clear * smoothstep(-0.10, 0.0, sun.y);
    } else {
        vec2 u = q.xy / q.z;
        if (max(abs(u.x), abs(u.y)) < 0.044) {
            vec2 g = floor((u / 0.044 * 0.5 + 0.5) * 8.0);       // eight pixels across, like the game moon
            float phase = float(moonPhase);
            float lit = phase < 0.5 ? 1.0 : phase < 4.5 ? step(phase * 2.0, g.x + 0.5) : step(g.x + 0.5, (phase - 4.0) * 2.0);
            if (abs(phase - 4.0) < 0.5) lit = 0.0;
            float mark = 0.80 + 0.20 * hash12(g + 3.0);
            c += vec3(0.70, 0.82, 1.0) * (1.5 * lit + 0.035) * mark * clear * smoothstep(0.02, 0.16, -sun.y);
        }
    }
    return c;
}
