// Small weather and night moments shared by several passes.

// A shooting star. Each time slot rolls its own path; d is the direction being looked at.
vec3 meteor(vec3 d) {
#if METEORS > 0
    float slot = METEORS == 1 ? 26.0 : METEORS == 2 ? 10.0 : 2.4;
    float t = frameTimeCounter / slot, k = floor(t);
    vec3 r = hash33(vec3(k, 7.0, float(worldDay % 64))), r2 = hash33(vec3(k, 19.0, 3.0));
    float life = 0.7 + 0.9 * r2.x, age = (fract(t) * slot - r.x * (slot - life) * 0.9) / life;
    if (age < 0.0 || age > 1.0) return vec3(0.0);
    float az = r.y * 6.2831853, el = 0.32 + 0.60 * r.z, turn = az + 1.2 + 3.6 * r2.y;
    vec3 a = normalize(vec3(cos(az), el * 1.3, sin(az))), v = normalize(vec3(cos(turn), -0.35 - 0.3 * r2.z, sin(turn)));
    vec3 head = normalize(a + v * age * 0.62), tail = normalize(a + v * max(age - 0.30, 0.0) * 0.62);
    vec3 s = head - tail; float l = clamp(dot(d - tail, s) / max(dot(s, s), 1e-6), 0.0, 1.0);
    float off = length(d - tail - s * l), wide = 0.0006 + 0.0016 * l;
    float line = exp(-sq(off / wide)) * l * l + 0.12 * exp(-off / (wide * 5.0)) * l;
    vec3 c = mix(vec3(0.45, 0.72, 1.0), vec3(1.0, 0.95, 0.86), l);
    return c * line * sin(age * PI) * (2.2 + 3.2 * r2.z) * (1.0 - rainStrength);
#else
    return vec3(0.0);
#endif
}

// Rings of falling drops. Returns a slope to tilt a flat water normal with.
vec2 rainRings(vec2 p) {
    vec2 g = vec2(0.0);
    for (int i = 0; i < 3; i++) {
        vec2 q = p * (1.3 + 0.8 * float(i)) + float(i) * 17.3, c = floor(q);
        float h = hash12(c + float(i) * 31.0), t = frameTimeCounter * (0.85 + 0.3 * h) + h * 9.0, k = floor(t);
        t -= k;
        vec2 o = q - c - (0.32 + 0.36 * vec2(hash12(c + k * 3.1), hash12(c.yx + k * 5.7)));
        float r = length(o), w = r - t * 0.31;
        // The bright crown collapses quickly, leaving a slower travelling ring.
        float crown = (1.0 - smoothstep(0.025, 0.09, abs(r - 0.055))) * (1.0 - smoothstep(0.0, 0.14, t));
        float spray = 0.0;
        if (t < 0.24 && r < 0.22) {
            // Three tiny glints race outward and fade around the impact point.
            float angle = h * 6.283 + k * 2.4;
            vec2 axis = vec2(cos(angle), sin(angle));
            vec2 v = vec2(dot(o, axis), dot(o, vec2(-axis.y, axis.x)));
            float radius = 0.04 + 0.64 * t;
            float drop = min(length(v - vec2(radius, 0.0)), length(vec2(v.x, abs(v.y)) - vec2(-0.5, 0.866) * radius));
            spray = (1.0 - smoothstep(0.005, 0.032, drop)) * (1.0 - smoothstep(0.04, 0.24, t));
        }
        g += o / max(r, 1e-3) * (sin(w * 48.0) * (1.0 - smoothstep(0.0, 0.10, abs(w))) * sq(1.0 - t) + 1.35 * crown + 1.8 * spray);
    }
    return g;
}

// Drops on a window. xy tilts the glass, z is how much water sits there.
vec3 paneDrops(vec2 s) {
    vec3 o = vec3(0.0);
    vec2 q = s * 15.0, c = floor(q), f = q - c - 0.5;                              // beads that stay put and slowly change
    float h = hash12(c), t = frameTimeCounter * 0.07 + h * 7.0;
    vec2 e = f - 0.5 * (vec2(hash12(c + floor(t)), hash12(c.yx + floor(t) + 4.0)) - 0.5);
    float r = 0.10 + 0.20 * h, d = length(e), life = smoothstep(0.0, 0.15, fract(t)) * smoothstep(1.0, 0.7, fract(t));
    float m = smoothstep(r, r * 0.55, d) * step(0.45, h) * life;
    o += vec3(e / r * m, m);
    q = vec2(s.x * 5.5, s.y); c.x = floor(q.x); h = hash12(vec2(c.x, 91.0));       // runners with a thinning trail
    float speed = 0.22 + 0.5 * h, y = q.y * 0.5 + frameTimeCounter * speed * 0.5 + h * 13.0, k = floor(y);
    float live = step(0.40, hash12(vec2(c.x, k)));
    y = fract(y);
    float x = q.x - c.x - 0.5 - 0.22 * sin(s.y * 5.0 + h * 40.0) * 0.6;
    float drop = smoothstep(0.17, 0.05, length(vec2(x, (y - 0.12) * 5.5))), trail = smoothstep(0.07, 0.0, abs(x)) * smoothstep(0.12, 0.2, y) * smoothstep(0.85, 0.2, y);
    o += vec3(x * 6.0 * (drop + trail * 0.6), (y - 0.12) * 6.0 * drop, drop + trail * 0.45) * live;
    return o;
}
// Ice that grows in from the frame. s runs along the wall and up.
float paneFrost(vec2 s, float amount) {
    vec2 p = (floor(s * 32.0) + 0.5) / 32.0, f = fract(p), a = min(f, 1.0 - f);
    float corner = 1.0 / (1.0 / (a.x + 0.02) + 1.0 / (a.y * mix(0.6, 1.0, step(0.5, f.y)) + 0.02));   // deepest in the corners and along the sill
#if TEX_MARKS == 1
    // Feathers reach in from the frame, thick at the edge and glassy between their barbs.
    f = fract(s); a = min(f, 1.0 - f);
    corner = 1.0 / (1.0 / (a.x + 0.02) + 1.0 / (a.y * mix(0.6, 1.0, step(0.5, f.y)) + 0.02));
    float g = packFern(s * 0.62 + 0.13), deep = (0.13 + 0.10 * cloudy(floor(s) * 3.7 + 5.0)) * amount, in2 = corner * 0.8 - 0.012;
    return max(smoothstep(deep, deep * 0.35, in2 + 0.12 * (1.0 - g)) * (0.25 + 1.35 * g), smoothstep(deep * 0.75, 0.0, in2) * (0.30 + 0.60 * g)) * smoothstep(0.02, 0.35, amount);
#endif
    float fern = abs(cloudy(p * 13.0) - 0.5) * 0.10 + abs(cloudy(p * 29.0 + 9.0) - 0.5) * 0.07;
    float reach = (0.07 + 0.07 * cloudy(floor(s) * 3.7 + 5.0)) * amount;
    return smoothstep(reach, reach * 0.25, corner * 0.8 + fern - 0.012) * smoothstep(0.02, 0.35, amount);
}
