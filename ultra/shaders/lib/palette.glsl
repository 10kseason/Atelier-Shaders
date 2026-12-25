// Colour script of the day. Everything derives from the sun height, so all passes agree.
vec3 sunDirection() { return normalize(viewDirToPlayer(sunPosition)); }
vec3 lightDirection() { return normalize(viewDirToPlayer(shadowLightPosition)); }

float dayAmount(float h) { return smoothstep(-0.10, 0.25, h); }
float nightAmount(float h) { return !realSky() ? 0.0 : 1.0 - smoothstep(-0.20, 0.02, h); }
float duskAmount(float h) { return !realSky() ? 0.0 : exp(-sq((h - 0.075) / 0.155)); }

float auroraAmount(float h) { return AURORA_I * smoothstep(0.08, 0.24, -h) * (1.0 - rainStrength); }
vec3 auroraTint() {
    float t = frameTimeCounter * 0.03;
    return mix(vec3(0.16, 0.95, 0.62), vec3(0.42, 0.45, 1.0), 0.32 + 0.22 * sin(t) );
}

vec3 directColor(float h) {
    if (!realSky()) return vec3(0.0);
    vec3 sun = mix(vec3(1.0, 0.40, 0.16) * 2.7, vec3(1.0, 0.88, 0.72) * 3.45, smoothstep(0.03, 0.42, h));
    sun *= smoothstep(-0.005, 0.07, h);
    vec3 moon = vec3(0.36, 0.52, 0.95) * 0.17 * NIGHT_I * smoothstep(0.0, 0.12, -h);
    return (sun + moon) * (1.0 - 0.93 * rainStrength);
}
vec3 ambientColor(float h) {
    if (!realSky()) return toLinear(fogColor) * 1.2 + vec3(0.30, 0.235, 0.31);
    vec3 c = vec3(0.40, 0.58, 1.0) * 0.84 * dayAmount(h);
    c = mix(c, vec3(0.72, 0.54, 0.66) * 0.60, duskAmount(h) * 0.72);
    c = mix(c, vec3(0.12, 0.18, 0.40) * 0.20 * NIGHT_I, nightAmount(h));
    c += auroraTint() * auroraAmount(h) * 0.026 * NIGHT_I;
#if DETAIL_MODE > 0
    c += auroraTint() * auroraAmount(h) * NIGHT_I * (0.019 + 0.012 * sin(frameTimeCounter * 0.17));
#endif
    vec3 grey = vec3(0.60, 0.68, 0.84) * (0.06 * NIGHT_I + 0.72 * dayAmount(h));
    return mix(c, grey, rainStrength * 0.85);
}

#if DETAIL_MODE > 0
#include "/lib/atmosphere.glsl"
#endif
vec3 skyGradient(vec3 d, vec3 sun) {
    if (!realSky()) return toLinear(fogColor) * 0.8 + 0.002;
    float h = sun.y, up = max(d.y, 0.0);
    float toSun = dot(d, sun), low = exp(-up * 4.6);
    float side = 0.5 + 0.5 * dot(normalize(d.xz + 1e-5), normalize(sun.xz + 1e-5));

    vec3 day = mix(vec3(0.085, 0.235, 0.66), vec3(0.50, 0.72, 0.98), low);
    vec3 duskLow = mix(vec3(0.64, 0.38, 0.47), vec3(1.60, 0.66, 0.25), side * side);
    vec3 dusk = mix(vec3(0.085, 0.115, 0.36), mix(vec3(0.44, 0.28, 0.44), duskLow, exp(-up * 3.6)), exp(-up * 2.1));
    // A cool upper sky above a narrow peach band facing the setting sun.
    float blush = SUNSET_I * exp(-sq((h - 0.035) / 0.115));
    dusk *= mix(vec3(1.0), vec3(0.80, 0.87, 1.18), 0.55 * blush * smoothstep(0.08, 0.65, up));
    dusk += vec3(0.42, 0.115, 0.075) * blush * sq(side) * exp(-sq((up - 0.105) * 6.0));
    vec3 night = mix(vec3(0.0032, 0.0066, 0.022), vec3(0.012, 0.027, 0.070), low) * NIGHT_I;

    vec3 c = day * dayAmount(h);
    c = mix(c, dusk, duskAmount(h) * 0.93);
    c = mix(c, night, nightAmount(h));
    float glow = pow(sat(toSun), 9.0) * 0.32 + pow(sat(toSun), 90.0) * 0.55;
    c += mix(vec3(1.0, 0.36, 0.14), vec3(1.0, 0.82, 0.62), smoothstep(0.05, 0.4, h)) * glow * smoothstep(-0.16, 0.08, h);
    vec3 moonGlow = vec3(0.10, 0.17, 0.34) * pow(sat(-toSun), 24.0) * nightAmount(h) * 0.5;
    c += moonGlow;
    vec3 storm = mix(vec3(0.40, 0.47, 0.60), vec3(0.56, 0.62, 0.72), low) * (0.030 * NIGHT_I + 0.80 * dayAmount(h));
    storm = mix(storm, storm * vec3(1.12, 0.93, 0.95), duskAmount(h));
#if DETAIL_MODE > 0
    if (d.y >= 0.0 && h > -0.11)
        c = mix(c, singleScatter(d, sun), 0.46 * smoothstep(-0.11, 0.075, h));
#endif
    return mix(c, storm, rainStrength * 0.93);
}

// Panorama buffer: x is the azimuth, y is the square root of the elevation.
vec2 skyUv(vec3 d) {
    float azimuth = dot(d.xz, d.xz) < 1e-12 ? 0.0 : atan(d.z, d.x);
    return vec2(azimuth / (2.0 * PI) + 0.5, sqrt(sat(d.y)) * 0.98 + 0.01);
}
vec3 skyFromUv(vec2 uv) {
    float a = (uv.x - 0.5) * 2.0 * PI, y = sq(sat((uv.y - 0.01) / 0.98));
    float r = sqrt(max(1.0 - y * y, 0.0));
    return vec3(cos(a) * r, y, sin(a) * r);
}
