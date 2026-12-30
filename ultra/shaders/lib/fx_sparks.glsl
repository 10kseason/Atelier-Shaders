// Reads the streak image. Added after temporal antialiasing, which would otherwise smear or erase such thin, fast lines.
uniform usampler2D fxCanvas;
vec3 fxSparkTone(int slot, float h) {
    int a = fxEmitter(slot), kind = int(fxGetU(a + FE_KIND));
    uint hue = fxGetU(a + FE_HUE);
    if ((kind <= FK_FIREBALL || kind == FK_METEOR || kind == FK_ERUPTION) && hue == 0u) {
        vec3 c = mix(vec3(1.0, 0.10, 0.012), vec3(1.0, 0.42, 0.10), smoothstep(0.05, 0.55, h));
        return mix(c, vec3(1.0, 0.80, 0.50), smoothstep(0.55, 1.0, h));
    }
    vec3 tint = fxTint(kind, hue);
    if (kind == FK_FIREWORK && h > 0.9) tint = fxTint(kind, (hue == 0u ? 246u : hue) % 254u + 50u > 254u ? 45u : hue + 50u);   // the inner shell has a second colour
    return mix(tint * mix(0.6, 1.0, sat(h * 2.0)), mix(tint, vec3(1.0), 0.72), smoothstep(0.45, 1.0, h)) * (kind == FK_LIGHTNING ? 1.0 + 3.4 * smoothstep(0.93, 1.0, h) : 1.0);
}
vec3 fxSparkLight(ivec2 px, float sceneDist) {
    vec3 sum = vec3(0.0);
    ivec2 top = textureSize(fxCanvas, 0) - 1;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        uint v = texelFetch(fxCanvas, clamp(px + ivec2(x, y), ivec2(0), top), 0).r;
        if (v == 0u) continue;
        float dist = exp2(float(65535u - (v >> 16)) / 65535.0 * 9.0) - 1.0;
        if (dist > sceneDist + 0.04) continue;
        float bright = (exp2(float((v >> 5) & 255u) / 255.0 * 8.0) - 1.0) / 255.0, heat = float(v & 31u) / 31.0;
        float w = x == 0 && y == 0 ? 1.0 : (x == 0 || y == 0 ? 0.10 : 0.045);
        sum += fxSparkTone(int((v >> 13) & 7u), heat) * bright * w;
    }
    return sum * 34.0;
}
