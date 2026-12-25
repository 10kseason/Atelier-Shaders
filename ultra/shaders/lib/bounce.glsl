// What a ray sees when it lands on a block: sun, sky and lamps on that block's colour.
vec3 landed(Hit h, vec3 g, vec3 L, vec3 direct, vec3 ambient, float skyOpen) {
    vec3 at = g - fract(cameraPosition) - vec3(VOX / 2) + h.n * 0.04;
    vec3 a = voxColor(h.v);
    float ndl = dot(h.n, L), sun = 0.0;
    if (ndl > 0.0 && luma(direct) > 0.001) sun = shadowTap(shadowClip(at) - vec3(0.0, 0.0, 0.0002));
#if DETAIL_MODE > 0
    vec3 glass = sun > 0.0 ? shadowTint(shadowClip(at) - vec3(0.0, 0.0, 0.0002)) : vec3(1.0);
#endif
    if (sun > 0.0) sun *= cloudShade(at + cameraPosition, L, 0.5, 1);
    vec3 c = direct * max(ndl, 0.0) * sun;
#if DETAIL_MODE > 0
    c *= glass;
#endif
    c += lampCurve(lampFetch(g + h.n * 0.55));
    c += ambient * skyOpen * (0.34 + 0.20 * h.n.y);
    vec3 glow = voxLevel(h.v) > 0u ? lampHue(voxKind(h.v)) * 1.2 * LAMP_I : vec3(0.0);
    return a * c + glow * a;
}
vec3 skySeen(vec3 d) {
    vec3 s = textureLod(colortex7, skyUv(vec3(d.x, max(d.y, 0.0), d.z)), 0.0).rgb;
    return d.y >= 0.0 ? s : s * 0.30;
}
