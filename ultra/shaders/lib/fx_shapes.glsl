// Magic circle, shield and black hole. Drawn after temporal antialiasing with edges of their own, so thin lines stay sharp.
float fxLine(float d, float w, float px) {                                       // thinner than a pixel means dimmer, not broken
    float wide = max(w, px * 0.6);
    return sat((wide - abs(d)) / max(px, 1e-5) + 0.5) * w / wide;
}
float fxPiece(vec2 p, vec2 a, vec2 b) { vec2 q = p - a, d = b - a; return length(q - d * sat(dot(q, d) / max(dot(d, d), 1e-5))); }
// A letter of no alphabet: a stem and three strokes between points of a small lattice.
float fxGlyph(vec2 p, float seed) {
    float d = 9.0;
    float stem = floor(hash12(vec2(seed, 1.0)) * 3.0) - 1.0;
    d = fxPiece(p, vec2(stem * 0.5, -0.85), vec2(stem * 0.5, 0.85));
    for (int i = 0; i < 3; i++) {
        vec3 r = hash33(vec3(seed, float(i), 7.0)), s = hash33(vec3(seed, float(i), 19.0));
        vec2 a = (floor(r.xy * 3.0) - 1.0) * vec2(0.5, 0.85), b = (floor(s.xy * 3.0) - 1.0) * vec2(0.5, 0.85);
        if (dot(a - b, a - b) < 0.01) b.y = -a.y + 0.4;
        d = min(d, fxPiece(p, a, b));
    }
    return d;
}
float fxGon(vec2 q, float sides, float turn) {                                   // distance along the nearest side's normal
    float step2 = 2.0 * PI / sides, a = atan(q.y, q.x) + turn;
    return length(q) * cos(mod(a, step2) - step2 * 0.5);
}
float fxRunes(float r, float ang, float band, float half2, float count, float seed, float px) {
    if (abs(r - band) > half2) return 0.0;
    float u = ang / (2.0 * PI) * count, c = floor(u), wide = PI * band / count;
    vec2 p = vec2((fract(u) * 2.0 - 1.0) * wide, r - band) / (half2 * 0.78);
#if TEX_MARKS == 1
    return fxLine(packRune(p, mod(c, count) + seed), 0.085, px / (half2 * 0.78));
#endif
    return fxLine(fxGlyph(p * vec2(1.0, 1.0), mod(c, count) + seed), 0.085, px / (half2 * 0.78));
}
// Brightness of the drawing at q, where 1 is the outer ring. draw runs from 0 to 1 while it is being written.
float fxCirclePattern(vec2 q, float t, float draw, float px, float seed) {
    float r = length(q), ang = atan(q.y, q.x) + PI;
    if (r > 1.06) return 0.0;
    #define REVEAL(from, spin) smoothstep(0.0, 0.05, sat((draw - (from)) / 0.45) * 1.06 - fract((ang + (spin)) / (2.0 * PI)))
    float s = 0.0;
    s += (fxLine(r - 1.0, 0.011, px) + 0.8 * fxLine(r - 0.955, 0.005, px)) * REVEAL(0.0, 0.0);
    float ticks = abs(fract(ang / (2.0 * PI) * 72.0 + t * 0.10) - 0.5) / 72.0 * 2.0 * PI * r;
    s += 0.6 * fxLine(ticks, 0.0035, px) * step(abs(r - 0.978), 0.018) * REVEAL(0.05, 0.0);
    s += 1.1 * fxRunes(r, mod(ang + t * 0.16, 2.0 * PI), 0.878, 0.058, 30.0, seed, px) * REVEAL(0.12, 1.0);
    s += (fxLine(r - 0.80, 0.008, px) + 0.6 * fxLine(r - 0.775, 0.004, px)) * REVEAL(0.15, 2.0);
    float spin = -t * 0.22, inner = REVEAL(0.28, 3.0);
    if (r < 0.80) {
        s += (fxLine(fxGon(q, 3.0, spin) - 0.3875, 0.009, px) + fxLine(fxGon(q, 3.0, spin + PI) - 0.3875, 0.009, px)) * inner;
        s += 0.35 * (fxLine(fxGon(q, 3.0, spin) - 0.352, 0.0035, px) + fxLine(fxGon(q, 3.0, spin + PI) - 0.352, 0.0035, px)) * inner;
        float step6 = PI / 3.0, near6 = floor((ang - PI + spin + step6 * 0.5) / step6) * step6 - spin;      // a small ring on each point of the star
        vec2 star = q - 0.775 * vec2(cos(near6), sin(near6));
        float d = length(star);
        s *= smoothstep(0.076, 0.082, d) * 0.999 + 0.001;
        s += (fxLine(d - 0.080, 0.007, px) + fxLine(d - 0.030, 0.012, px)) * inner;
    }
    float core = REVEAL(0.45, 4.0);
    s += (fxLine(r - 0.365, 0.007, px) + 0.7 * fxLine(r - 0.235, 0.005, px)) * core;
    s += fxRunes(r, mod(ang - t * 0.35, 2.0 * PI), 0.300, 0.044, 14.0, seed + 40.0, px) * core;
    if (r < 0.235) {
        s += 0.8 * fxLine(fxGon(q, 4.0, t * 0.5) - 0.164, 0.007, px) * core + 0.8 * fxLine(fxGon(q, 4.0, t * 0.5 + PI * 0.25) - 0.164, 0.007, px) * core;
        s += fxLine(r - 0.07, 0.007, px) * core;
    }
    return s;
    #undef REVEAL
}
vec3 fxCircle(int e, vec3 dir, float dist, vec3 surface, vec3 facing, float pixel) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST), R = fxCircleSize(fxGet(a + FE_POWER));
    vec3 n = fxGet3(a + FE_NORMAL), origin = fxOrigin(e), tint = fxTintOf(e), mid = origin + n * R * 0.35;
    float b = dot(mid, dir);
    if (dot(mid, mid) - b * b > sq(R * 1.35) || b < -R * 1.4) return vec3(0.0);
    mat3 f = fxFrame(n);
    vec3 o = -origin * f, d = dir * f, s = (surface - origin) * f, sum = vec3(0.0);
    float seed = float(fxGetU(a + FE_SERIAL) & 255u), draw = sat(age / 1.5), closing = smoothstep(last - 0.55, last, age);
    float on = 1.0 - step(last, age), scale = mix(1.0, 0.10, closing * closing), power = (0.75 + 0.12 * sin(age * 2.6)) * (1.0 + 3.0 * closing) * on;
    vec3 white = mix(tint, vec3(1.0), 0.40);
    // On the ground, laid over whatever is there.
    float r = length(s.xz) / (R * scale);
    if (dist < 1e4 && abs(s.y) < 1.1 && r < 1.4 && dot(facing, n) > 0.35) {
        float px = dist * pixel / max(abs(dot(dir, facing)), 0.08) * 0.8 / (R * scale), low = 1.0 - smoothstep(0.5, 1.1, abs(s.y));
        float ink = fxCirclePattern(s.xz / (R * scale), age, draw, min(px, 0.08), seed);
        float wave = fract(age * 0.42), ring = exp(-sq((r - wave * 1.05) * 9.0)) * (1.0 - wave) * smoothstep(0.7, 1.0, draw);
        sum += (white * ink * (3.0 + 6.0 * ring) + tint * (0.16 * exp(-r * 1.3) + 0.55 * exp(-abs(r - 1.0) * 14.0) + 0.35 * ring) * draw) * low * power;
    }
    // Two smaller rings that hang above it.
    if (abs(d.y) > 1e-3) for (int k = 0; k < 2; k++) {
        float open = smoothstep(0.0, 1.0, (age - 1.1 - 0.35 * float(k)) / 0.7), high = R * (0.36 + 0.27 * float(k)) * mix(0.3, 1.0, open) * (1.0 - 0.8 * closing) + 0.04 * sin(age * 1.7 + float(k)), wide = R * (0.62 - 0.22 * float(k)) * scale * open;
        float t = (high - o.y) / d.y;
        if (open <= 0.0 || t < 0.05 || t > dist) continue;
        vec2 q = (o + d * t).xz / wide;
        float rr = length(q), ang = atan(q.y, q.x) + PI, px = min(t * pixel / max(abs(d.y), 0.06) * 0.8 / wide, 0.12), way = k == 0 ? 0.5 : -0.8;
        if (rr > 1.1) continue;
        float ink = fxLine(rr - 1.0, 0.014, px) + 0.7 * fxLine(rr - 0.80, 0.009, px) + 1.1 * fxRunes(rr, mod(ang + age * way, 2.0 * PI), 0.90, 0.075, 18.0 - 4.0 * float(k), seed + 90.0 + 30.0 * float(k), px);
        if (k == 1 && rr < 0.8) ink += 0.8 * fxLine(fxGon(q, 3.0, age * 0.7) - 0.40, 0.012, px) + 0.8 * fxLine(fxGon(q, 3.0, age * 0.7 + PI) - 0.40, 0.012, px);
        sum += (white * ink * 2.6 + tint * 0.10 * exp(-abs(rr - 1.0) * 10.0)) * open * power;
    }
    // A curtain of light along the outer ring.
    float A = dot(d.xz, d.xz), B = dot(o.xz, d.xz), wall = R * 0.98 * scale, C = dot(o.xz, o.xz) - wall * wall, D = B * B - A * C;
    if (A > 1e-6 && D > 0.0) for (int k = 0; k < 2; k++) {
        float t = (-B + (k == 0 ? -1.0 : 1.0) * sqrt(D)) / A;
        vec3 p = o + d * t;
        if (t < 0.05 || t > dist || p.y < 0.0 || p.y > 2.2) continue;
        float ang = atan(p.z, p.x), beam = pow(cloudy(vec2(ang * 9.0 + age * 0.3, age * 0.35)), 2.0) * 1.7 + 0.25 * cloudy(vec2(ang * 40.0, age * 1.3));
        float edge = min(sqrt(D) / wall * 1.5, 1.0);                              // no bright seam where the eye grazes it
        sum += tint * beam * exp(-p.y * (2.1 - 1.1 * closing)) * 0.95 * edge * smoothstep(0.35, 1.0, draw) * power;
    }
    // It closes with a needle of light.
    float spike = smoothstep(last - 0.10, last, age) * exp(-max(age - last, 0.0) * 5.5);
    if (spike > 0.003) {
        float k = dot(o, d), dy = d.y, den = 1.0 - dy * dy, high = clamp((o.y - dy * k) / max(den, 1e-3), 0.0, 9.0);   // nearest point of the needle
        float t = clamp(dot(vec3(0.0, high, 0.0) - o, d), 0.0, dist);
        vec3 gap = o + d * t - vec3(0.0, high, 0.0);
        sum += (white * 0.030 / (dot(gap, gap) + 0.0016) + tint * 0.05 / (dot(gap, gap) + 0.03)) * spike * exp(-high * 0.28);
    }
    return sum;
}

// Nearly even points on a sphere. Their cells are mostly six-sided and have no poles.
const float FX_GOLD = 1.6180339887;
vec3 fxSpherePoint(float i, float n) {
    float a = 2.0 * PI * fract(i * (FX_GOLD - 1.0)), z = 1.0 - (2.0 * i + 1.0) / n;
    return vec3(cos(a) * sqrt(max(1.0 - z * z, 0.0)), z, sin(a) * sqrt(max(1.0 - z * z, 0.0)));
}
// x: distance to the nearest edge as an angle, y: which cell, zw unused.
vec2 fxCells(vec3 p, float n) {
    float cosT = p.y, phi = atan(p.z, p.x);
    float k = max(2.0, floor(log(n * PI * sqrt(5.0) * max(1.0 - cosT * cosT, 1e-4)) / log(FX_GOLD * FX_GOLD)));
    float Fk = pow(FX_GOLD, k) / sqrt(5.0);
    vec2 F = vec2(round(Fk), round(Fk * FX_GOLD)), ka = 2.0 * F / n;
    vec2 kb = 2.0 * PI * (fract((F + 1.0) * FX_GOLD) - (FX_GOLD - 1.0));
    mat2 inv = mat2(ka.y, -ka.x, kb.y, -kb.x) / (ka.y * kb.x - ka.x * kb.y);
    vec2 c = floor(inv * vec2(phi, cosT - (1.0 - 1.0 / n)));
    vec3 p1 = vec3(0.0), p2 = vec3(0.0);
    float d1 = 9.0, d2 = 9.0, id = 0.0, edge = 9.0;
    vec3 near[16];
    int count = 0;
    for (int y = -1; y <= 2; y++) for (int x = -1; x <= 2; x++) {
        float z = dot(-ka, vec2(x, y) + c) + (1.0 - 1.0 / n);
        z = clamp(z, -1.0, 1.0) * 2.0 - z;
        float i = clamp(floor(n * 0.5 - z * n * 0.5), 0.0, n - 1.0);
        vec3 s = fxSpherePoint(i, n);
        float d = dot(p - s, p - s);
        near[count++] = s;
        if (d < d1) { d1 = d; p1 = s; id = i; }
    }
    for (int j = 0; j < 16; j++) {
        vec3 way = near[j] - p1;
        float l2 = dot(way, way);
        if (l2 < 1e-6) continue;
        edge = min(edge, dot((near[j] + p1) * 0.5 - p, way) / sqrt(l2));
    }
    return vec2(edge, id);
}
vec3 fxShield(int e, vec3 dir, float dist, float pixel) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST), R = fxShieldSize(fxGet(a + FE_POWER));
    vec3 o = fxOrigin(e), tint = fxTintOf(e), white = mix(tint, vec3(1.0), 0.6), sum = vec3(0.0);
    float b = dot(o, dir), D = b * b - dot(o, o) + R * R;
    if (D <= 0.0) return sum;
    float root = sqrt(D), outline = sat(D / (2.0 * R * max(b, 0.1) * pixel));     // a soft last pixel
    vec4 hit[4];
    for (int i = 0; i < 4; i++) hit[i] = vec4(fxGet3(a + FE_HITS + i * 4), age - fxGet(a + FE_HITS + i * 4 + 3));
    for (int side = 0; side < 2; side++) {
        float t = b + (side == 0 ? -root : root);
        if (t < 0.03 || t > dist + 0.4) continue;
        vec3 p = (dir * t - o) / R;
        float facing = abs(dot(p, dir)), rim = pow(1.0 - facing, 2.6);
        vec2 cell = fxCells(p, 210.0);
        float px = t * pixel / R / max(facing, 0.12), luck = hash12(vec2(cell.y, 3.0));
        // Written from the ground up, cell by cell, and taken apart the same way.
        float up = age * 1.9 - (p.y + 1.0) * 0.85 - luck * 0.35, off = (age - last + 0.55) * 2.6 - luck * 1.1;
        float built = smoothstep(0.0, 0.25, up), gone = smoothstep(0.0, 0.25, off), on = built * (1.0 - gone);
        float spark = exp(-abs(up - 0.12) * 7.0) * step(0.0, up) + 1.3 * exp(-abs(off - 0.1) * 9.0) * step(0.0, off + 0.05) * (1.0 - gone);
        float line = fxLine(cell.x, 0.0055, px), glow = exp(-cell.x * 26.0);
        float flow = 0.55 + 0.45 * sin(p.y * 7.0 - age * 2.2 + 2.0 * cloudy(p.xz * 3.0 + age * 0.3));
        float wave = 0.0, burst = 0.0;
        for (int i = 0; i < 4; i++) {
            if (hit[i].w < 0.0 || hit[i].w > 1.6) continue;
            float ang = acos(clamp(dot(hit[i].xyz, p), -1.0, 1.0)), fade = exp(-hit[i].w * 3.0);
            wave += exp(-sq((ang - hit[i].w * 2.7) * 6.5)) * fade * exp(-ang * 0.5);
            burst += exp(-ang * ang * 26.0) * exp(-hit[i].w * 7.0);
        }
        float back = side == 0 ? 1.0 : 0.42, body = smoothstep(0.40, 0.0, t - dist);   // fades out where it enters a wall
        body *= step(t, dist) + (1.0 - step(t, dist)) * 0.0;
        vec3 c = tint * (0.018 + 0.80 * rim + 0.10 * glow * flow + luck * luck * 0.030);
        c += white * line * (0.30 * flow + 1.9 * rim);
        c += (white * line * 9.0 + tint * (0.7 + 1.2 * step(0.5, fract(luck * 7.0 + 0.5)))) * wave + white * burst * 7.0;
        c = c * on + white * spark * (0.25 + line * 6.0 + 0.4 * glow);
        sum += c * back * body * outline;
        float seam = abs(t - dist);                                                // a bright seam where it stands on something
        if (t < dist + 0.4) sum += white * (exp(-seam * 26.0) * 0.9 + exp(-seam * 6.0) * 0.10) * on * back * (0.8 + 0.4 * flow);
    }
    return sum;
}

// A black hole. Rays are bent step by step the way gravity bends light, so the disc shows above and below the shadow by itself.
vec3 fxHole(int e, vec3 dir, float dist, vec3 scene, float dither) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST), power = fxGet(a + FE_POWER);
    vec3 n = fxGet3(a + FE_NORMAL), centre = fxOrigin(e) + fxVoidAt(n, power), tint = fxTintOf(e);
    float grown = smoothstep(0.0, 1.3, age) * (1.0 - smoothstep(last - 0.30, last, age));
    float after = age - last, b = dot(centre, dir);
    if (after > 0.0) {                                                             // it lets go: a ring of light runs outwards
        vec3 near2 = dir * clamp(b, 0.0, dist) - centre;
        float r = length(near2), at = 7.5 * sqrt(power) * (1.0 - exp(-after * 3.2));
        return scene + mix(tint, vec3(1.0), 0.5) * (exp(-sq((r - at) * 4.0)) * 2.4 * exp(-after * 4.0) + exp(-r * 3.0) * 16.0 * exp(-after * 11.0));
    }
    float R = fxVoidSize(power) * grown, far2 = fxVoidSize(power) * 8.5;
    float D = b * b - dot(centre, centre) + far2 * far2;
    if (R < 0.01 || D <= 0.0) return scene;
    float t = max(b - sqrt(D), 0.0);
    if (t > dist || b + sqrt(D) < 0.0) return scene;
    vec3 p = dir * t - centre, v = dir, axis = normalize(n + fxFrame(n)[0] * 0.30 + fxFrame(n)[2] * 0.12), sum = vec3(0.0);
    float trans = 1.0, spin = dot(cross(p, v), cross(p, v)), gone = 0.0;
    vec3 u = normalize(cross(axis, vec3(0.31, 0.2, 0.93))), w = cross(axis, u);
    bool eaten = false, blocked = false;
    for (int i = 0; i < 72; i++) {
        float r = length(p);
        if (r < R) { eaten = true; break; }
        if (r > far2 * 1.02 && dot(p, v) > 0.0) break;
        float go = clamp((r - R * 0.6) * 0.17, 0.018, 0.4) * (i == 0 ? 0.5 + 0.5 * dither : 1.0);
        float hold = sq(sat(1.0 - sq(r / far2)));                                  // no bend at the rim, so the picture joins up
        v = normalize(v - p * (1.5 * R * spin / (r * r * r * r * r)) * hold * go);
        vec3 q = p + v * go;
        gone += go;
        float h0 = dot(p, axis), h1 = dot(q, axis);
        if (h0 * h1 < 0.0) {                                                       // through the disc
            vec3 c = mix(p, q, h0 / (h0 - h1));
            float rr = length(c) / R, inner = 2.1, outer = 6.4;
            if (rr > inner && rr < outer) {
                float ang = atan(dot(c, w), dot(c, u)), rate = 9.0 / (rr * sqrt(rr));
                float k = (rr - inner) / (outer - inner), turn = ang + age * rate + 14.0 / rr;
                float thread = cloudy(vec2(rr * 5.5, turn * 1.6 + 40.0)) * 0.45 + cloudy(vec2(rr * 15.0 + 9.0, turn * 3.0 + 20.0)) * 0.35 + cloudy(vec2(rr * 31.0, turn * 5.0)) * 0.20;
                vec3 along = normalize(cross(axis, c));
                float beam = pow(1.0 - 0.62 * dot(along, v) / sqrt(rr * 0.5), 3.0);   // the side that comes nearer is brighter
                float dens = smoothstep(0.0, 0.10, k) * pow(1.0 - k, 1.4) * smoothstep(0.22, 0.75, thread);
                vec3 glow = mix(tint * 0.8, mix(tint, vec3(1.0, 0.94, 0.86), 0.72), sq(1.0 - k)) * (0.8 + 9.0 * pow(1.0 - k, 3.0)) * beam;
                sum += glow * dens * trans * 1.5; trans *= 1.0 - 0.72 * dens;
            }
        }
        if (t + gone > dist && dist < 1e4) { blocked = true; break; }
        sum += tint * 0.012 * go / R * exp(-sq((r / R - 1.5) * 5.0)) * trans;
        p = q;
    }
    if (eaten) return sum;
    vec3 back = scene;
    if (!blocked) {
        vec4 at = gbufferProjection * (gbufferModelView * vec4(centre + p + v * (dist < 1e4 ? clamp(dist - t - gone, 0.2, 60.0) : 60.0), 1.0));
        vec2 st = at.xy / max(at.w, 1e-3) * 0.5 + 0.5, here = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
        if (at.w > 0.05) { st = abs(st); st = 1.0 - abs(1.0 - st); }                 // past the screen's edge, mirror it
        if (length(st - here) > 0.0015) back = textureLod(colortex0, at.w > 0.05 ? clamp(st, 0.0, 1.0) : here, 0.0).rgb;
    }
    return sum + back * trans;
}

// A strike also lights the air along its path.
vec3 fxBolt(int e, vec3 dir, float dist) {
    int a = fxEmitter(e);
    float f = fxFlash(fxGet(a + FE_AGE)) * fxGet(a + FE_POWER);
    if (f < 0.004) return vec3(0.0);
    vec3 o = fxOrigin(e), way = fxGet3(a + FE_FROM), was = o + way;
    float seed = float(fxGetU(a + FE_SERIAL) & 255u) * 1.37, near2 = 1e6;
    for (int i = 1; i <= 16; i++) {                                                // nearest approach to the channel, piece by piece
        vec3 now = o + kinks(way, vec3(0.0), float(i) / 16.0, seed, 0.115), line = now - was;
        float len = max(length(line), 1e-3), k = dot(line, dir) / len, s = clamp((k * dot(was, dir) - dot(was, line) / len) / max(1.0 - k * k, 1e-3), 0.0, len);
        vec3 at = was + line / len * s, gap = dir * clamp(dot(at, dir), 0.0, dist) - at;
        near2 = min(near2, dot(gap, gap)); was = now;
    }
    return fxTintOf(e) * f * (0.034 / (0.03 + near2) + 0.10 * exp(-sqrt(near2) * 0.9) + 0.7 * exp(-length(dir * min(max(dot(o, dir), 0.0), dist) - o) * 1.6));
}
// How a ray passes a line: distance along the ray, distance along the line, and the gap with its sign.
vec3 fxPass(vec3 a, vec3 b, vec3 dir, float dist) {
    vec3 line = b - a;
    float len = max(length(line), 1e-3);
    line /= len;
    float k = dot(line, dir), s = clamp((k * dot(a, dir) - dot(a, line)) / max(1.0 - k * k, 1e-3), 0.0, len);
    vec3 at = a + line * s;
    float t = clamp(dot(at, dir), 0.0, dist);
    vec3 gap = dir * t - at;
    return vec3(t, s, length(gap) * (dot(gap, cross(line, dir)) < 0.0 ? -1.0 : 1.0));
}
vec3 fxSpot(vec3 at, vec3 dir, float dist, float wide) {                         // round glow: near, wide, and how much of it stands free
    float t = clamp(dot(at, dir), 0.0, dist);
    vec3 gap = dir * t - at;
    float far2 = dot(gap, gap);
    return vec3(sq(wide) / (far2 + sq(wide)), exp(-sqrt(far2) / (wide * 4.0)), t);
}
// A beam: a white core, two strands wound round it and pulses that run along it.
vec3 fxBeam(int e, vec3 dir, float dist, float pixel) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST), size = sqrt(fxGet(a + FE_POWER)), t0 = frameTimeCounter;
    vec3 o = fxOrigin(e), from = o + fxGet3(a + FE_FROM), tip = o + fxGet3(a + FE_TIP), tint = fxTintOf(e), white = mix(tint, vec3(1.0), 0.72), sum = vec3(0.0);
    float on = smoothstep(0.24, 0.30, age) * (1.0 - smoothstep(last, last + 0.22, age)), charge = smoothstep(0.0, 0.24, age) * (1.0 - smoothstep(last, last + 0.12, age));
    vec3 hand = fxSpot(from, dir, dist, 0.055 * size * charge * (1.0 + 0.8 * exp(-sq((age - 0.27) * 14.0))));
    sum += (white * sq(hand.x) * 4.0 + tint * hand.y * 0.35) * charge * mix(0.25, 1.0, smoothstep(0.6, 3.0, length(from)));
    if (on > 0.003) {
        float reach = length(tip - from);
        vec3 k = fxPass(from, tip, dir, dist);
        float flow = 0.72 + 0.56 * cloudy(vec2(k.y * 1.4 - t0 * 26.0, 3.0)), px = max(k.x * pixel, 1e-4), gap = abs(k.z);
        float w = 0.058 * size * on * (0.85 + 0.35 * flow) * mix(0.35, 1.0, smoothstep(0.0, 1.2, k.y)), near2 = smoothstep(0.25, 2.2, k.x);
        float side = sqrt(max(1.0 - sq(dot(dir, (tip - from) / max(reach, 1e-3))), 0.0));
        sum += white * fxLine(gap, w, px) * 9.0 * (0.55 + 0.45 * flow) * mix(0.4, 1.0, near2);
        float wide2 = max(w, k.x * 0.010);                                         // the halo keeps to a share of the view, or it would flood the screen by the hand
        sum += tint * (sq(w) * 4.5 / (gap * gap + sq(w) * 2.2) * exp(-gap * 2.2 / max(k.x * 0.25, 0.12)) + 0.30 * exp(-gap / max(0.05 * k.x, wide2))) * flow * mix(0.10, 1.0, near2);
        for (int i = 0; i < 2; i++) {
            float turn = k.y * 5.2 - t0 * 13.0 + float(i) * PI, wind = 0.15 * size * (1.0 + 0.2 * sin(k.y * 1.7 - t0 * 5.0)) * smoothstep(0.0, 1.0, k.y) * smoothstep(0.0, 0.5, reach - k.y);
            sum += mix(tint, white, 0.35) * fxLine(k.z - sin(turn) * wind, 0.013 * size, px) * (1.9 + 1.4 * cos(turn)) * on * smoothstep(0.25, 0.6, side) * near2;
        }
        vec3 end = fxSpot(tip, dir, dist, 0.11 * size * (0.85 + 0.3 * flow));
        sum += (white * sq(end.x) * 10.0 + tint * (end.x * 1.4 + end.y * 0.9)) * on;
    }
    return sum;
}
// A doorway: an oval cut into the air with somewhere else behind it.
vec3 fxPortal(int e, vec3 dir, float dist, vec3 scene) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), open = fxPortalOpen(age, fxGet(a + FE_LAST)), power = fxGet(a + FE_POWER);
    if (open <= 0.002) return scene;
    vec2 size = fxPortalSize(power) * vec2(open, 0.25 + 0.75 * open);
    mat3 f = fxPortalFrame(a);
    vec3 centre = fxOrigin(e) + vec3(0.0, fxPortalSize(power).y + 0.12, 0.0), o = -centre * f, d = dir * f, tint = fxTintOf(e), white = mix(tint, vec3(1.0), 0.65);
    if (abs(d.z) < 1e-3) return scene;
    float t = -o.z / d.z;
    vec2 q = (o + d * t).xy;
    if (t < 0.05 || t > dist || abs(q.x) > size.x * 1.9 || abs(q.y) > size.y * 1.6) return scene;
    vec2 u = q / size;
    float r = length(u), ang = atan(u.y, u.x), rate = age * 0.9;
    float lick = cloudy(vec2(ang * 3.5 + rate * 2.6, r * 3.0 - rate * 1.6)) * 0.6 + cloudy(vec2(ang * 9.0 - rate * 3.4 + 7.0, r * 6.0 - rate * 3.0)) * 0.4;     // the rim burns like a flame blown round
    float out2 = (r - 1.0) * min(size.x, size.y), edge = out2 - 0.02;
    vec3 c = scene;
    float inside = smoothstep(0.02, -0.02, out2);
    if (inside > 0.0) {                                                            // three depths of cloud and a field of stars, each further away
        vec3 sum = tint * 0.012, v = d / abs(d.z);
        float trans = 1.0;
        for (int k = 0; k < 4; k++) {
            float deep = 0.35 + 0.75 * float(k);
            vec2 p = (q + v.xy * deep) / (1.0 + 0.55 * deep);
            float rr = length(p) + 0.05, aa = atan(p.y, p.x) + 2.2 / (rr + 0.35) - age * (0.85 - 0.14 * float(k));
            vec2 s = vec2(cos(aa), sin(aa)) * rr;
            float n = cloudy(s * (2.2 + float(k)) + float(k) * 17.0) * 0.6 + cloudy(s * (5.5 + 2.0 * float(k)) + 40.0) * 0.4;
            float d2 = sq(smoothstep(0.42, 0.80, n));
            vec3 hue = mix(tint, k % 2 == 0 ? tint.brg : tint * 0.6 + 0.12, 0.35 + 0.1 * float(k));
            sum += hue * hue * d2 * trans * (0.80 - 0.12 * float(k)) * (0.30 + 1.5 * exp(-rr * 2.2));
            trans *= 1.0 - 0.45 * d2;
            vec2 cell = floor(s * 9.0 + float(k) * 31.0), at = fract(s * 9.0) - 0.5;
            vec3 luck = hash33(vec3(cell, float(k)));
            if (luck.x > 0.86) sum += mix(white, vec3(1.0), 0.5) * smoothstep(0.10, 0.0, length(at - (luck.yz - 0.5) * 0.7)) * (0.6 + 0.4 * sin(age * 5.0 + luck.y * 30.0)) * 2.6 * trans;
        }
        sum += white * exp(-length(q) * 5.0) * 1.1;
        c = mix(c, sum, inside);
    }
    float flame = smoothstep(0.25, 0.75, lick);
    c += white * exp(-abs(edge) * 46.0) * 6.0 * open + tint * exp(-abs(edge) * 16.0) * (0.7 + 2.4 * flame) * open;
    if (out2 > 0.0) c += tint * flame * exp(-out2 * 7.5) * 1.7 * open;
    c += white * exp(-sq((age - 0.15) * 7.0)) * exp(-r * 2.0) * 5.0;
    return c;
}
// Curtains of light on a standing cylinder. band gives what is drawn at an angle and a height.
vec4 fxPost(vec3 o, vec3 d, float wide, int k) {                                 // hit, height, angle, softness at the edge
    float A = dot(d.xz, d.xz), B = dot(o.xz, d.xz), D = B * B - A * (dot(o.xz, o.xz) - wide * wide);
    if (A < 1e-6 || D <= 0.0) return vec4(-1.0);
    float t = (-B + (k == 0 ? -1.0 : 1.0) * sqrt(D)) / A;
    vec3 p = o + d * t;
    return vec4(t, p.y, atan(p.z, p.x), min(sqrt(D) / wide * 1.6, 1.0));
}
// Healing light: ribbons that climb round whoever stands in it, and rings on the ground.
vec3 fxHeal(int e, vec3 dir, float dist, vec3 surface, vec3 facing, float pixel) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST), size = sqrt(fxGet(a + FE_POWER)), on = smoothstep(0.0, 0.5, age) * (1.0 - smoothstep(last - 0.7, last, age));
    vec3 origin = fxOrigin(e), o = -origin, tint = fxTintOf(e), white = mix(tint, vec3(1.0, 1.0, 0.86), 0.6), sum = vec3(0.0);
    if (on <= 0.0) return sum;
    for (int j = 0; j < 2; j++) {
        float wide = (j == 0 ? 0.92 : 0.62) * size, way = j == 0 ? 1.0 : -1.0;
        for (int k = 0; k < 2; k++) {
            vec4 h = fxPost(o, dir, wide, k);
            if (h.x < 0.05 || h.x > dist || h.y < 0.0 || h.y > 2.6) continue;
            float u = fract((h.z * way / (2.0 * PI) + h.y * 0.42 / size - age * 0.55) * 1.0 + float(j) * 0.5) - 0.5;
            float slope = 2.0 * PI * wide, d = abs(u) * slope * 0.36, px = h.x * pixel, thick = 0.055 * (0.35 + 0.65 * sat(1.0 - h.y / 2.4));
            float climb = smoothstep(0.0, 0.25, h.y) * smoothstep(2.5, 1.2, h.y) * (0.6 + 0.4 * sin(h.y * 5.0 - age * 6.0));
            sum += (white * fxLine(d, thick, px) * 2.3 + tint * exp(-d * 9.0) * 0.55) * climb * mix(0.55, 1.0, h.w) * smoothstep(0.35, 1.2, h.x);
            float ray = pow(cloudy(vec2(h.z * 7.0, age * 0.7 + float(j) * 9.0)), 3.0);
            sum += tint * ray * exp(-h.y * 1.4) * 0.55 * h.w * smoothstep(0.35, 1.2, h.x);
        }
    }
    vec3 s = surface - origin;
    float r = length(s.xz) / size;
    if (dist < 1e4 && abs(s.y) < 1.1 && r < 2.6 && facing.y > 0.35) {
        float px = dist * pixel / max(abs(dot(dir, facing)), 0.08) * 0.8, ang = atan(s.z, s.x), low = 1.0 - smoothstep(0.4, 1.1, abs(s.y));
        float petal = 1.18 + 0.16 * cos(ang * 6.0 + age * 0.9), wave = fract(age * 0.55);
        float ink = fxLine(r - petal, 0.016, px) + 0.8 * fxLine(r - 0.92, 0.010, px) + 0.6 * fxLine(r - (1.18 - 0.16 * cos(ang * 6.0 + age * 0.9)), 0.010, px);
        sum += (white * ink * 2.0 + tint * (0.55 * exp(-r * 1.5) + 1.2 * exp(-sq((r - 2.3 * wave) * 7.0)) * sq(1.0 - wave))) * low;
    }
    return sum * on;
}
// A flying cut: a bright bow with the air torn behind it.
vec3 fxSlash(int e, vec3 dir, float dist, float pixel) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), flight = fxGet(a + FE_FLIGHT), after = age - flight, size = sqrt(fxGet(a + FE_POWER));
    if (after > 0.35) return vec3(0.0);
    vec3 from = fxGet3(a + FE_FROM), way = -normalize(from + vec3(1e-4)), side = fxSlashSide(a, -way), head = fxOrigin(e) + (after < 0.0 ? fxThrown(a, age) : vec3(0.0));
    vec3 tint = fxTintOf(e), white = mix(tint, vec3(1.0), 0.75), was = vec3(0.0), sum = vec3(0.0);
    float R = (1.25 + 0.5 * sat(age * 5.0) + max(after, 0.0) * 3.0) * size * smoothstep(0.0, 0.05, age + 0.02), left = after < 0.0 ? 1.0 : exp(-after * 13.0), close = smoothstep(0.3, 1.6, length(head));
    float best = 1e6, bestW = 0.0, bestT = 0.0;
    for (int i = 0; i <= 14; i++) {
        float u = float(i) / 7.0 - 1.0, ang = u * 1.22;
        vec3 now = head + side * sin(ang) * R + way * (cos(ang) - 0.88) * R * 0.95;
        if (i > 0) {
            vec3 k = fxPass(was, now, dir, dist);
            float w = 0.055 * size * (1.0 - sq(u)) + 0.004, d = abs(k.z) / w;
            if (d < best) { best = d; bestW = w; bestT = k.x; }
        }
        was = now;
    }
    float d = best * bestW, px = bestT * pixel;
    sum += white * fxLine(d, bestW * 0.8, px) * 8.0 + tint * (sq(bestW) * 3.0 / (d * d + sq(bestW)) + 0.35 * exp(-d * 5.0) * bestW / 0.055);
    vec3 n = cross(side, way);                                                     // the sheet it drags along
    float den = dot(dir, n), t = abs(den) > 1e-3 ? dot(head, n) / den : -1.0;
    if (t > 0.1 && t < dist) {
        vec3 p = dir * t - head;
        float x = dot(p, side) / R, y = dot(p, way) / R + 0.88 * 0.95, bow = sqrt(max(1.0 - x * x / 0.90, 0.0)) * 0.95, back = bow - y;
        if (abs(x) < 0.94 && back > 0.0 && back < 1.3) {
            float streak = cloudy(vec2(x * 16.0, back * 1.2 - age * 6.0)) * 0.6 + cloudy(vec2(x * 41.0 + 9.0, back * 2.0 - age * 11.0)) * 0.4;
            sum += tint * exp(-back * 3.4) * smoothstep(0.25, 0.8, streak) * (1.0 - sq(x / 0.94)) * 2.6 * min(abs(den) * 5.0, 1.0);
        }
    }
    sum *= left * mix(0.3, 1.0, close);
    if (after > 0.0) { vec3 k = fxSpot(fxOrigin(e), dir, dist, 0.12 * size); sum += (white * sq(k.x) * 14.0 + tint * k.y * 2.0) * exp(-after * 16.0); }
    return sum;
}
// The front of a blow: air squeezed so hard that it bends what is seen through it.
vec3 fxFront(vec3 centre, float R, float strong, vec3 dir, float dist, vec3 scene, vec3 hue) {
    float b = dot(centre, dir), D = b * b - dot(centre, centre) + R * R;
    if (strong < 0.004 || D <= 0.0 || R < 0.05) return scene;
    float root = sqrt(D), t = b - root;
    if (t < 0.05) t = b + root;                                                    // seen from inside
    if (t < 0.05 || t > dist) return scene;
    vec3 n = (dir * t - centre) / R;
    float rim = pow(1.0 - abs(dot(n, dir)), 3.0), band = rim * (1.0 - 0.75 * rim);
    vec2 push = (mat3(gbufferModelView) * n).xy * band * strong * 0.16, st = gl_FragCoord.xy / vec2(viewWidth, viewHeight) - push * vec2(1.0 / aspectRatio, 1.0);
#ifdef TAA
    #define FX_BEHIND colortex3                                                    // last frame, already smooth
#else
    #define FX_BEHIND colortex0
#endif
    vec3 c = mix(scene, textureLod(FX_BEHIND, clamp(st, 0.001, 0.999), 0.0).rgb, smoothstep(0.0, 0.003, length(push)));
    return c * (1.0 + 0.5 * rim * strong) + hue * strong * (0.34 * pow(rim, 3.0) + 0.012 * rim);
}
// Weightlessness: rings that sink into the middle and threads of light that rise from the rim.
vec3 fxLift(int e, vec3 dir, float dist, vec3 surface, vec3 facing, float pixel) {
    int a = fxEmitter(e);
    float age = fxGet(a + FE_AGE), last = fxGet(a + FE_LAST), size = sqrt(fxGet(a + FE_POWER)), wide = 2.9 * size;
    float on = smoothstep(0.0, 0.8, age) * (1.0 - smoothstep(last - 0.15, last + 0.10, age)), let2 = smoothstep(last, last + 0.05, age) * exp(-max(age - last, 0.0) * 5.0);
    vec3 n = fxGet3(a + FE_NORMAL), origin = fxOrigin(e), tint = fxTintOf(e), white = mix(tint, vec3(1.0), 0.45), sum = vec3(0.0);
    if (on + let2 <= 0.003) return sum;
    mat3 f = fxFrame(n);
    vec3 o = -origin * f, d = dir * f, s = (surface - origin) * f;
    float r = length(s.xz) / wide;
    if (dist < 1e4 && abs(s.y) < 1.1 && r < 1.5 && dot(facing, n) > 0.35) {
        float px = dist * pixel / max(abs(dot(dir, facing)), 0.08) * 0.8 / wide, ang = atan(s.z, s.x), low = 1.0 - smoothstep(0.4, 1.1, abs(s.y)), ink = 0.0;
        for (int k = 0; k < 3; k++) { float at = 1.0 - fract(age * 0.32 + float(k) / 3.0); ink += fxLine(r - at, 0.006, px) * sq(1.0 - abs(at * 2.0 - 1.0)) * 1.6; }
        ink += fxLine(r - 1.0, 0.008, px) * (0.55 + 0.45 * step(0.35, fract(ang / (2.0 * PI) * 24.0 + age * 0.4))) + 0.6 * fxLine(r - 1.05, 0.004, px);
        sum += (white * ink * 2.6 + tint * (0.16 * smoothstep(1.05, 0.3, r) + 0.30 * exp(-abs(r - 1.0) * 12.0))) * low * on;
        sum += white * low * let2 * exp(-sq((r - 1.4 * (1.0 - exp(-max(age - last, 0.0) * 6.0))) * 6.0)) * 3.0;
    }
    for (int j = 0; j < 2; j++) for (int k = 0; k < 2; k++) {
        vec4 h = fxPost(o, d, wide * (j == 0 ? 0.99 : 0.55), k);
        if (h.x < 0.05 || h.x > dist || h.y < 0.0 || h.y > 3.6) continue;
        float cell = floor(h.z * (j == 0 ? 26.0 : 15.0)), luck = hash12(vec2(cell, float(j) + 3.0)), u = fract(h.z * (j == 0 ? 26.0 : 15.0)) - 0.5;
        float rise = fract(luck * 7.0 + age * (0.25 + 0.3 * luck)), len = 0.35 + 0.5 * luck, tail = (rise * 4.2 - h.y) / len;
        float w = wide * (j == 0 ? 0.99 / 26.0 : 0.55 / 15.0);
        if (tail > 0.0 && tail < 1.0 && luck > 0.35) sum += white * fxLine(u * w, 0.008, h.x * pixel) * (1.0 - tail) * smoothstep(3.6, 2.0, h.y) * h.w * on * 2.4;
        if (j == 0) sum += tint * exp(-h.y * 2.4) * 0.30 * h.w * on;
    }
    return sum;
}
const int FX_DRAWN = 1 << FK_CIRCLE | 1 << FK_SHIELD | 1 << FK_LIGHTNING | 1 << FK_BEAM | 1 << FK_HEAL | 1 << FK_SLASH | 1 << FK_LEVITATE | 1 << FK_FIREWORK | 1 << FK_METEOR;
vec3 fxShapes(vec3 c, vec3 dir, float dist, vec3 facing, float dither) {
    uint live = fxLive();
    if (live == 0u) return c;
    float pixel = 2.0 / (gbufferProjection[1][1] * viewHeight);
    for (int turn = 0; turn < 2; turn++) for (int e = 0; e < FX_SLOTS; e++) {      // what bends or hides the picture goes first
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e), kind = fxKind(e);
        float age = fxGet(a + FE_AGE), power = fxGet(a + FE_POWER);
        if (turn == 0) {
            if (kind == FK_VOID) c = fxHole(e, dir, dist, c, dither);
            else if (kind == FK_PORTAL) c = fxPortal(e, dir, dist, c);
            else if (kind == FK_SHOCK) c = fxFront(fxOrigin(e), fxShockSize(age, power), exp(-age * 2.4), dir, dist, c, vec3(0.75, 0.88, 1.0));
            else if (kind == FK_METEOR && age > fxGet(a + FE_FLIGHT)) { age -= fxGet(a + FE_FLIGHT); c = fxFront(fxOrigin(e), fxShockSize(age, power * 1.6), exp(-age * 2.8), dir, dist, c, vec3(1.0, 0.55, 0.25)); }
            continue;
        }
        if (!IS(kind, FX_DRAWN)) continue;
        vec3 add = vec3(0.0), surface = dir * dist;
        if (kind == FK_CIRCLE) add = fxCircle(e, dir, dist, surface, facing, pixel);
        else if (kind == FK_SHIELD) add = fxShield(e, dir, dist, pixel);
        else if (kind == FK_LIGHTNING) add = fxBolt(e, dir, dist);
        else if (kind == FK_BEAM) add = fxBeam(e, dir, dist, pixel);
        else if (kind == FK_HEAL) add = fxHeal(e, dir, dist, surface, facing, pixel);
        else if (kind == FK_SLASH) add = fxSlash(e, dir, dist, pixel);
        else if (kind == FK_LEVITATE) add = fxLift(e, dir, dist, surface, facing, pixel);
        else {                                                                     // the flash of a firework or an impact
            float after = age - fxGet(a + FE_FLIGHT);
            if (after < 0.0 || after > 0.7) continue;
            bool sky = kind == FK_FIREWORK;
            vec3 k = fxSpot(fxOrigin(e) + (sky ? fxGet3(a + FE_TIP) : fxGet3(a + FE_NORMAL) * 0.6), dir, dist, (sky ? 0.30 : 0.55) * sqrt(power)), tint = fxTintOf(e);
            add = (mix(tint, vec3(1.0), 0.7) * sq(k.x) * 22.0 + tint * k.y * 3.0) * exp(-after * (sky ? 15.0 : 10.0));
        }
#if FX_SMOKE > 0
        if (add.r + add.g + add.b > 0.01 && kind != FK_BEAM) add *= fxVeil(dir * min(dist, length(fxOrigin(e))));
#endif
        c += add;
    }
    return c;
}
