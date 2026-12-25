#version 430 compatibility
// Temporal antialiasing. History is limited to the colours around each pixel.
#include "/lib/common.glsl"
uniform sampler2D colortex0, colortex3, depthtex0;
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
    float depth = 1.0; vec2 at = uv;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        ivec2 q = clamp(px + ivec2(x, y), ivec2(0), top);
        vec3 s = squash(texelFetch(colortex0, q, 0).rgb);
        m1 += s; m2 += s * s; lo = min(lo, s); hi = max(hi, s);
        float d = texelFetch(depthtex0, q, 0).r;
        if (d < depth) { depth = d; at = (vec2(q) + 0.5) / vec2(viewWidth, viewHeight); }
    }
    m1 /= 9.0; vec3 dev = sqrt(max(m2 / 9.0 - m1 * m1, 0.0));
    vec2 prev = uv;
#if DETAIL_MODE > 0
    float expected = 0.0;
    bool valid = frameCounter>1 && length(cameraPosition-previousCameraPosition)<3.0;
#endif
    if (depth > 0.56) {
        vec4 v = gbufferProjectionInverse * vec4(at * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
        vec3 p = viewToPlayer(v.xyz / v.w);
        if (depth < 1.0) p += cameraPosition - previousCameraPosition;
        vec4 b = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(p, 1.0));
#if DETAIL_MODE > 0
        valid = valid && b.w>0.0001;
        expected = length(p);
        if (valid) prev = uv + (b.xy / b.w * 0.5 + 0.5) - at;
#else
        prev = uv + (b.xy / b.w * 0.5 + 0.5) - at;
#endif
    }
    vec4 past = texture(colortex3, prev);
    vec3 h = squash(max(past.rgb, 0.0));
    h = clamp(h, max(lo, m1 - dev * 1.35), min(hi, m1 + dev * 1.35));
    float keep = 0.90;
    if (prev.x < 0.0 || prev.y < 0.0 || prev.x > 1.0 || prev.y > 1.0 || past.a < 0.5) keep = 0.0;
    vec2 speed = abs(prev - uv) * vec2(viewWidth, viewHeight);
    keep *= 1.0 - 0.25 * smoothstep(0.5, 12.0, length(speed));
#if DETAIL_MODE > 0
    // History alpha stores positive distance plus one. Reject disocclusions and teleports.
    if (!valid || any(isnan(past)) || any(isinf(past)) || (depth>0.56 && depth<1.0 &&
        abs(past.a-1.0-expected)>0.12+0.035*expected)) keep=0.0;
    float change = length(squash(max(past.rgb,0.0))-c);
    keep *= 1.0-0.76*smoothstep(0.07,0.32,change);
    if (keep<=0.0 || isnan(keep)) { keep=0.0; h=c; }
#endif
    now = unsquash(mix(c, h, keep));
    if (any(isnan(now)) || any(isinf(now))) now = vec3(0.0);
#endif
    outColor = vec4(now, 1.0);
#if DETAIL_MODE > 0 && defined TAA
    float distanceNow = depth<1.0 ? min(60000.0,length(viewToPlayer(screenToView(at,depth)))) : 60000.0;
    outHistory = vec4(now,1.0+distanceNow);
#else
    outHistory = vec4(now, 1.0);
#endif
}
