// One half step of the wave equation. Banks and other water levels send waves back.
layout(rgba16f) uniform image2D waveImg;
vec4 waveOld(ivec2 idx, int half_) { return imageLoad(waveImg, (idx & (WAVE_N - 1)) + ivec2(0, half_ * WAVE_N)); }
void waveStep(ivec2 idx, int from, inout vec4 s, float dt, float push) {
    float level = waveLevel(s.a), deep = fract(s.a), lap = 0.0, lv = 0.0, foam = 0.0, bank = 0.0;
    const ivec2 way[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
    for (int i = 0; i < 4; i++) {
        vec4 n = waveOld(idx + way[i], from);
        if (waveLevel(n.a) != level || isnan(n.r) || isnan(n.g)) { bank = 1.0; continue; }
        lap += n.r - s.r; lv += n.g - s.g; foam += n.b - s.b;
    }
    float c2 = 3.6 + 6.0 * deep;                                                    // deeper water carries waves faster
    s.g += (c2 * 64.0 * lap - 4.0 * s.r + push) * dt + 0.055 * lv;
    s.g *= exp(-0.42 * dt);
    s.r = clamp(s.r + s.g * dt, -0.16, 0.16);
    s.b = clamp((s.b + 0.13 * foam) * exp(-0.45 * dt) + (smoothstep(0.55, 1.6, abs(s.g)) * 2.5 + bank * smoothstep(0.05, 0.35, abs(s.g)) * 1.6) * dt, 0.0, 1.0);
}
