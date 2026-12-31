// Flakes near the camera. Each one is a point in the world that sinks and drifts with the wind.
vec3 flakes(vec3 c, vec3 dir, float dist, vec3 L, vec3 direct, vec3 ambient, float snowing) {
#if SNOWFALL > 0
    if (snowing < 0.02 || isEyeInWater != 0) return c;
    float t = frameTimeCounter, push = 0.6 + 0.6 * SNOW_GUST;
    float outside = smoothstep(0.80, 1.0, float(eyeBrightnessSmooth.y) / 240.0) * (underGlass(cameraPosition) ? 0.0 : 1.0);
    float ahead = pow(sat(dot(dir, L)), 6.0);
    const int N = SNOWFALL == 1 ? 5 : 8;
    for (int i = N - 1; i >= 0; i--) {
        float R = 1.15 * pow(1.52, float(i)), S = R * 0.30 + 0.12;
        if (R - S > dist) continue;
        vec3 drift = vec3(push * (0.75 * t - 0.80 * cos(t * 0.31)), -(1.05 + 0.06 * float(i % 3)) * t, -1.2 * push * cos(t * 0.23 + 1.0));
        vec3 base = fract(cameraPosition / (S * 256.0)) * 256.0 - fract(drift / (S * 256.0)) * 256.0;
        vec3 p = base + dir * R / S, k = floor(p), h = hash33(mod(k, 256.0) + float(i) * 13.0);
        if (h.x > 0.62) continue;
        vec3 q = (k + 0.28 + 0.44 * fract(h * 17.3) + 0.10 * sin(t * (1.0 + h.y) + h * 40.0) - base) * S;
        float along = dot(q, dir);
        if (along > dist || along < 0.25) continue;
        float off = length(q - dir * along), blur = smoothstep(3.2, 0.8, along);
        float size = (0.009 + 0.012 * h.z) * (1.0 + 1.6 * blur) + along * 0.0009;
        float a = smoothstep(size, size * mix(0.55, 0.1, blur), off) * smoothstep(1.0, 0.55, abs(along - R) / S) * mix(0.85, 0.34, blur) * snowing;
#if TEX_MARKS == 1
        if (a > 0.0 || off < size * 1.9) {                                       // in focus, a flake is a crystal that slowly turns
            float sharp = smoothstep(0.45, 0.15, blur) * smoothstep(5.5, 3.4, along);
            if (sharp > 0.0) {
                vec3 o = q - dir * along, x = normalize(cross(dir, vec3(0.0, 1.0, 0.001))), y = cross(x, dir);
                float turn = h.y * 6.28 + t * (h.z - 0.5) * 1.6;
                vec2 v = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * vec2(dot(o, x), dot(o, y)) / (size * 1.8);
                v.y /= 0.55 + 0.45 * abs(sin(t * (0.5 + h.x) + h.y * 9.0));        // and tumbles
                a = mix(a, packCrystal(v, h.y * 5.0) * 0.95 * smoothstep(1.0, 0.55, abs(along - R) / S) * snowing, sharp);
            }
        }
#endif
        if (a < 0.004) continue;
        float sh = shadowTap(shadowClip(q) - vec3(0.0, 0.0, 0.0002));
        a *= max(sh, outside * smoothstep(9.0, 4.0, along)) * (underGlass(q + cameraPosition) ? 0.0 : 1.0);
        c = mix(c, lampAt(q, vec3(0.0), 0.0) * 1.3 + ambient * 1.25 + direct * sh * (0.45 + 1.4 * ahead), a);
    }
#endif
    return c;
}
