#version 430 compatibility
// Effects 3 of 6: turns the puffs into a 64-cell cube per effect.
// Red is density, green is sunlight that gets through, blue is open sky, alpha is heat.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#include "/lib/palette.glsl"
#define FX_COLLIDE
#include "/lib/fx.glsl"
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
const ivec3 workGroups = ivec3(16, 16, 128);
layout(rgba16f) uniform writeonly image3D fxSmokeImg;
#include "/lib/fx_noise.glsl"
struct Puff { vec3 c; float r; vec3 lo; vec3 hi; float fade; float heat; vec3 drift; float soft; };
#if FX_SMOKE > 0
shared Puff puffs[FX_PUFFS];
shared int count;
#endif
// Optical depth from p out of a puff along d. The falloff (1 - s*s)^2 has an exact integral.
float through(vec3 p, vec3 d, Puff k) {
    vec3 m = k.c - p;
    float along = dot(m, d), b2 = dot(m, m) - along * along, r2 = k.r * k.r;
    if (b2 >= r2 || along < -k.r) return 0.0;
    float A = 1.0 - b2 / r2, top = sqrt(A), s = clamp(-along / k.r, -top, top);
    float hi = top * (A * A - 2.0 * A * top * top / 3.0 + sq(top * top) / 5.0);
    float lo = s * (A * A - 2.0 * A * s * s / 3.0 + sq(s * s) / 5.0);
    return (hi - lo) * k.r;
}
void main() {
#if FX_SMOKE > 0
    int e = int(gl_WorkGroupID.z) / 16;
    int a = fxEmitter(e);
    if (!fxAlive(e) || fxGet(a + FE_HALF) <= 0.0) return;
    int kind = fxKind(e);
    float age = fxGet(a + FE_AGE);
    vec3 centre = fxGet3(a + FE_CENTRE);
    float side = fxGet(a + FE_HALF);
    uint serial = fxGetU(a + FE_SERIAL);
    if (gl_LocalInvocationIndex == 0u) {
        count = 0;
        for (int i = 0; i < FX_PUFFS; i++) {
            int s = fxPuff(e, i);
            FxPuffPlan plan = fxPuffPlan(e, i, serial);
            float old = age - plan.delay;
            if (old < 0.0 || old > plan.life || fxGetU(s + 7) != serial + 1u) continue;
            Puff k;
            k.c = fxGet3(s); k.r = fxGet(s + 6);
            k.lo = fxGet3(s + 8); k.hi = fxGet3(s + 11);
            float grown = k.r / plan.size;
            k.fade = smoothstep(0.0, 0.08, old) * (1.0 - smoothstep(plan.life * 0.35, plan.life, old)) * 1.9 / (0.35 + grown * grown);
            vec3 span = clamp((k.lo + k.hi) / (2.0 * k.r), vec3(0.3), vec3(1.0));
            k.fade *= min(1.0 / (span.x * span.y * span.z), 2.2);                 // squeezed by walls, so thicker
            k.fade *= plan.thick;
            if (kind == FK_WHIRL) { float climb = fxGet(s + 3); k.fade *= smoothstep(0.0, 0.06, climb) * (1.0 - smoothstep(0.72, 1.0, climb)); }
            k.heat = plan.heat * exp(-old * plan.cool);
            k.soft = mix(0.16, 0.62, smoothstep(0.4, 6.0, old));
            k.drift = vec3(float(i) * 3.7, float(i) * 1.9, float(i) * 5.3) - k.c * 0.72;
            puffs[count++] = k;
        }
    }
    memoryBarrierShared(); barrier();
    ivec3 cell = ivec3(gl_GlobalInvocationID), local = ivec3(cell.xy, cell.z & 63);
    vec3 p = centre + ((vec3(local) + 0.5) / float(FX_GRID) * 2.0 - 1.0) * side;
    vec3 L = lightDirection();
    float density = 0.0, heat = 0.0, sun = 0.0, sky = 0.0, cellSize = 2.0 * side / float(FX_GRID);
    vec3 origin = fxOrigin(e);
    if (kind == FK_WHIRL) {                                                        // one turning funnel instead of round puffs
        float size = sqrt(fxGet(a + FE_POWER)), h = p.y / size, t = age, last = fxGet(a + FE_LAST);
        vec2 q = p.xz / size - 0.20 * h * vec2(sin(t * 0.9 + h * 0.35), cos(t * 0.7 + h * 0.4));
        float r = length(q), rim = 0.16 + 0.10 * h + 0.045 * h * h, turn = t * 5.2 - h * 1.9 + 1.5 * log(r + 0.15);
        vec2 w = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * q / (0.35 + 0.55 * rim);
#if TEX_SMOKE == 1
        float n = packPuff(vec3(w.x * 1.5, h * 0.55 - t * 0.5, w.y * 1.5) / 5.0).g * 0.60 + packPuff(vec3(w.x * 3.0, h * 1.4 - t * 1.1, w.y * 3.0) / 6.0).r * 0.40;
#else
        float n = fxNoise(vec3(w.x * 1.5, h * 0.55 - t * 0.5, w.y * 1.5)) * 0.65 + fxNoise(vec3(w.x * 4.2, h * 1.4 - t * 1.1, w.y * 4.2) + 7.0) * 0.35;
#endif
        float shell = exp(-sq((r - rim) / (0.10 + 0.07 * h))) + 0.12 * step(r, rim);
        float skirt = exp(-sq((r - 0.75) / 0.55) - max(h, 0.0) * 4.5) * 0.7;
        density = (shell * smoothstep(0.0, 0.25, h) * (1.0 - smoothstep(3.6, 5.2, h)) + skirt) * smoothstep(0.36, 0.62, n) * step(-0.05, h) * 5.0;
        density *= smoothstep(0.0, 1.0, t - 0.35 * h) * (1.0 - smoothstep(last - 0.6, last + 0.5, t));
        sky = 0.25 * smoothstep(5.0, 0.0, h) + density * 0.04;
        for (int i = 0; i < count; i += 4) sun += through(p, L, puffs[i]) * puffs[i].fade * 0.5;
        imageStore(fxSmokeImg, cell, vec4(density, exp(-(sun + density * 0.05) * FX_THICK * 0.62), exp(-sky * FX_THICK * 0.34), 0.0));
        return;
    }
    for (int i = 0; i < count; i++) {
        Puff k = puffs[i];
        sun += through(p, L, k) * k.fade;
        sky += through(p, vec3(0.0, 1.0, 0.0), k) * k.fade;
        vec3 d = p - k.c;
        float q = dot(d, d) / (k.r * k.r);
        if (q >= 1.0) continue;
        // Cut just behind the surface it touches. The picture's depth hides the cut itself.
        vec3 inside = step(-d, k.lo + cellSize + 0.12) * step(d, k.hi + cellSize + 0.12);
        if (inside.x * inside.y * inside.z <= 0.0) continue;
        // Folded noise pushes the puff's surface in and out: round lobes with sharp creases between them.
#if TEX_SMOKE == 1
        float n = 0.31 + 1.25 * (packPuff((p * 1.15 + k.drift) / 4.0).a * 0.60 + packPuff((p * 2.7 + k.drift * 1.7) / 6.0).r * 0.40 - 0.5);
#else
        float n = abs(fxNoise(p * 1.15 + k.drift) * 2.0 - 1.0) * 0.62 + abs(fxNoise(p * 2.7 + k.drift * 1.7) * 2.0 - 1.0) * 0.38;
#endif
        float shape = 1.0 - smoothstep(1.0 - k.soft, 1.0, sqrt(q) + 0.62 * (0.42 - n));
        if (shape <= 0.0) continue;
        // Smoke does not reach round corners or through walls. Only puffs that touch something need the look.
        if (kind != FK_WHIRL && any(lessThan(min(k.lo, k.hi), vec3(k.r * 0.98)))) {
            float far2 = length(d), skin = cellSize * 1.6 + 0.12;
            if (far2 > skin && fxTrace(origin + k.c, d / far2, far2 - skin, FX_AIR).hit) continue;
        }
        density += shape * k.fade;
        heat += shape * k.fade * k.heat;
    }
    imageStore(fxSmokeImg, cell, vec4(density, exp(-sun * FX_THICK * 0.62), exp(-sky * FX_THICK * 0.34), heat / max(density, 1e-4)));
#endif
}
