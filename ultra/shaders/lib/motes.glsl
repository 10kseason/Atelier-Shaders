// Sparse world-space motes. A cell owns one drifting point, visible only in front of scene depth.
vec3 motes(vec3 dir, float dist, float sunY, vec3 direct, vec3 ambient) {
    vec3 result = vec3(0.0);
#if AIR_MOTES > 0
    float air = (1.0 - rainStrength) * smoothstep(0.58, 0.96, float(eyeBrightnessSmooth.y) / 240.0);
    float room = (1.0 - rainStrength) * (1.0 - smoothstep(0.58, 0.96, float(eyeBrightnessSmooth.y) / 240.0)) * smoothstep(0.02, 0.15, sunY);   // under a roof: dust that shows where the sun falls in
    if (max(air, room) < 0.01 || isEyeInWater != 0 || underGlass(cameraPosition)) return result;
    float night = nightAmount(sunY), t = frameTimeCounter;
    for (int i = 0; i < (room > air ? 14 : 3 + AIR_MOTES * 2); ++i) {
        float radius = room > air ? 0.9 * pow(1.19, float(i)) : 1.65 * pow(1.47, float(i)), cell = (room > air ? 0.15 : 0.33) * radius;
        if (dist < radius - cell) break;
        vec3 base = mod(cameraPosition / cell, 256.0);
        vec3 id = floor(base + dir * radius / cell);
        vec3 randoms = hash33(mod(id, 256.0) + 37.0 * float(i));
        if (randoms.y > (room > air ? 0.85 : 0.32)) continue;
        float phase = randoms.x * 6.283 + t * (0.6 + randoms.z) * (room > air ? 0.35 : 1.0);
        vec3 drift = vec3(cos(phase), sin(phase * 0.73), sin(phase)) * 0.115;
        vec3 point = (id - base + 0.26 + 0.48 * fract(randoms * 23.1) + drift) * cell;
        float along = dot(point, dir);
        if (along < 0.25 || along > dist) continue;
        float off = length(point - dir * along) / (0.006 + 0.001 * along);
        if (off > 6.0) continue;
        float fade = 1.0 - smoothstep(0.20, 0.50, abs(along - radius) / cell);
        float pulse = sq(0.5 + 0.5 * sin(phase * 1.8));
        vec3 firefly = vec3(1.25, 1.0, 0.24) * pulse * (2.4 * exp(-off * off) + 0.2 * exp(-0.15 * off * off));
        vec3 pollen = (direct * 0.38 + ambient * 0.42) * vec3(1.0, 0.89, 0.53) * exp(-off * off);
        if (room > air) {
            vec3 at = dir * along;
            result += direct * vec3(1.0, 0.92, 0.72) * exp(-off * off * 1.2) * 1.5 * fade * room * shadowTap(shadowClip(at) - vec3(0.0, 0.0, 0.0002)) * (1.0 - shadowEdge(at));
            continue;
        }
        result += mix(pollen, firefly, night) * fade * air;
    }
#endif
    return result;
}
