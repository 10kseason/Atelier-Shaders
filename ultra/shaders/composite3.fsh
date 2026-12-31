#version 430 compatibility
// Temporal antialiasing. History is limited to the colours around each pixel.
#include "/lib/common.glsl"
uniform sampler2D colortex0, colortex3, depthtex0;
#if LUNA_SR > 0
uniform sampler2D colortex1;
#endif
#if FX_ON
#include "/lib/fx.glsl"
#include "/lib/fx_noise.glsl"
#include "/lib/fx_smoke.glsl"
#include "/lib/fx_sparks.glsl"
#include "/lib/fx_shapes.glsl"
#endif
in vec2 uv;
/* RENDERTARGETS: 0,3 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outHistory;
vec3 squash(vec3 c) { return c / (1.0 + luma(c)); }
vec3 unsquash(vec3 c) { return c / max(1.0 - luma(c), 0.002); }
void main() {
    vec3 now = texture(colortex0, uv).rgb;
#ifdef TAA
    ivec2 px = ivec2(gl_FragCoord.xy), top = ivec2(viewWidth, viewHeight) - 1;
    vec3 c = squash(now), m1 = vec3(0.0), m2 = vec3(0.0), lo = vec3(9.0), hi = vec3(0.0);
    float depth = 1.0, loose = 0.0; vec2 at = uv;
#if STILL_AA == 1
    vec2 slope = vec2(0.0);
#endif
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        ivec2 q = clamp(px + ivec2(x, y), ivec2(0), top);
        vec4 raw = texelFetch(colortex0, q, 0);
        vec3 s = squash(raw.rgb);
#if STILL_AA == 1
        if (x == 0 || y == 0) slope += vec2(x, y) * luma(s);
#endif
        loose = max(loose, 1.0 - raw.a);
        m1 += s; m2 += s * s; lo = min(lo, s); hi = max(hi, s);
        float d = texelFetch(depthtex0, q, 0).r;
        if (d < depth) { depth = d; at = (vec2(q) + 0.5) / vec2(viewWidth, viewHeight); }
    }
    m1 /= 9.0; vec3 dev = sqrt(max(m2 / 9.0 - m1 * m1, 0.0));
#if STILL_AA == 1
    // With centered samples, soften only stair steps spanning both axes.
    // Reuse the TAA neighborhood and leave straight edges and loose FX alone.
    float still = 1.0 - cameraMotion();
    float corner = min(abs(slope.x), abs(slope.y)) / max(0.05, luma(hi - lo));
    if (loose < 0.5) c = mix(c, m1, 0.45 * smoothstep(0.3, 0.9, corner) * still);
#endif
    vec2 prev = uv;
#if DETAIL_MODE > 0 || LUNA_SR > 0
    float expected = 0.0;
    bool valid = frameCounter>1 && length(cameraPosition-previousCameraPosition)<3.0;
#endif
    if (depth > 0.56) {
        vec4 v = gbufferProjectionInverse * vec4(at * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
        vec3 p = viewToPlayer(v.xyz / v.w);
        if (depth < 1.0) p += cameraPosition - previousCameraPosition;
        vec4 b = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(p, 1.0));
#if DETAIL_MODE > 0 || LUNA_SR > 0
        valid = valid && b.w>0.0001;
        expected = length(p);
        if (valid) prev = uv + (b.xy / b.w * 0.5 + 0.5) - at;
#else
        prev = uv + (b.xy / b.w * 0.5 + 0.5) - at;
#endif
    }
    vec4 past = texture(colortex3, prev);
#if FX_ON
    // The history's sign tells where a loose piece was. Once it has moved on, nothing of it may stay behind.
    float seen = texelFetch(colortex3, clamp(ivec2(prev * vec2(viewWidth, viewHeight)), ivec2(0), top), 0).a;
    bool gone = seen < 0.0 && loose < 0.5;
    if (loose > 0.5) past.a = abs(seen);
#endif
    vec3 h = squash(max(past.rgb, 0.0));
    h = clamp(h, max(lo, m1 - dev * 1.35), min(hi, m1 + dev * 1.35));
    float keep = 0.90;
#if FX_ON
    if (gone) past.a = 0.0;
#endif
    if (prev.x < 0.0 || prev.y < 0.0 || prev.x > 1.0 || prev.y > 1.0 || past.a < 0.5) keep = 0.0;
    vec2 speed = abs(prev - uv) * vec2(viewWidth, viewHeight);
    keep *= 1.0 - 0.25 * smoothstep(0.5, 12.0, length(speed));
#if DETAIL_MODE > 0 || LUNA_SR > 0
    // History alpha stores positive distance plus one. Reject disocclusions and teleports.
    if (!valid || any(isnan(past)) || any(isinf(past)) || (depth>0.56 && depth<1.0 &&
        abs(past.a-1.0-expected)>0.12+0.035*expected)) keep=0.0;
    float change = length(squash(max(past.rgb,0.0))-c);
    keep *= 1.0-0.76*smoothstep(0.07,0.32,change);
#if LUNA_SR > 0
    // A camera transform cannot describe wind, animated entities or waves.
    // Reduce history on those pixels and reject a former surface behind sky.
    int mat = decodeMaterial(texelFetch(colortex1, px, 0).b);
    bool mobile = mat == M_LEAVES || mat == M_PLANT || mat == M_HANGING ||
                  mat == M_ENTITY || mat == M_WATER || mat == M_ONSEN || mat == M_GEAR;
    if (mobile || depth <= 0.56 || loose > 0.5)
        keep *= mix(0.55, 0.10, smoothstep(0.015, 0.12, change));
    if (depth >= 1.0 && past.a < 59000.0) keep = 0.0;
#endif
    if (keep<=0.0 || isnan(keep)) { keep=0.0; h=c; }
#endif
#if STILL_AA == 1
    // Flush displaced edge samples when motion stops, retaining matching history for noise reduction.
    float mismatch = smoothstep(0.025, 0.16, abs(luma(h - c)));
    keep *= 1.0 - 0.65 * still * mismatch;
#endif
    now = unsquash(mix(c, h, keep));
    if (any(isnan(now)) || any(isinf(now))) now = vec3(0.0);
#endif
    outColor = vec4(now, 1.0);
#if (DETAIL_MODE > 0 || LUNA_SR > 0) && defined TAA
    float distanceNow = depth<1.0 ? min(60000.0,length(viewToPlayer(screenToView(at,depth)))) : 60000.0;
    outHistory = vec4(now,1.0+distanceNow);
#else
    outHistory = vec4(now, 1.0);
#endif
#if FX_ON && defined TAA
    if (texelFetch(colortex0, ivec2(gl_FragCoord.xy), 0).a < 0.5) outHistory.a = -outHistory.a;
#endif
#if FX_ON
    float here = texture(depthtex0, uv).r;                                         // not kept in the history
    vec3 there = viewToPlayer(screenToView(uv, here)), facing = normalize(cross(dFdx(there), dFdy(there)) + 1e-9);
    if (here > 0.56 && fxLive() != 0u) {
        float far2 = length(there);
        outColor.rgb = fxShapes(outColor.rgb, there / far2, here < 1.0 ? far2 : 1e5, dot(facing, there) > 0.0 ? -facing : facing, ditherIGN(gl_FragCoord.xy));
        outColor.rgb += fxSparkLight(ivec2(gl_FragCoord.xy), here < 1.0 ? far2 : 1e5);
    }
#endif
}
