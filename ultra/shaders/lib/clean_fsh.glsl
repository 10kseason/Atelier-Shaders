// Edge-stopping blur. Four passes with growing gaps remove what is left of the noise.
#include "/lib/common.glsl"
uniform sampler2D colortex9, colortex10, colortex11;
#if defined CLOUD_PASS && CLOUDS == 4
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
uniform sampler2D colortex7, depthtex0;
flat in vec3 sun, L, direct, ambient;
in vec2 uv;
#if LIGHT_SCALE == 2
/* RENDERTARGETS: 11,4 */
layout(location = 0) out vec4 outLight;
layout(location = 1) out vec4 outCloud;
#else
// A pass draws to one size only. Smaller light needs no fourth blur, so the clouds have this pass to themselves.
/* RENDERTARGETS: 4 */
layout(location = 0) out vec4 outCloud;
#endif
// The volumetric clouds, half size, beside the last blur. Only where sky or something behind the layer can be seen.
void cloudPass() {
    outCloud = vec4(0.0);
    if (!realSky()) return;
#if LUNA_SR > 0
    // Cloud coverage must span the full viewport even at quarter-size.
    ivec2 top = ivec2(viewWidth, viewHeight) - 1;
    ivec2 full = min(ivec2(uv * vec2(viewWidth, viewHeight)), top);
    ivec2 stride = max(ivec2(1), ivec2(round(fwidth(uv) * vec2(viewWidth, viewHeight))));
    float deep = 0.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++)
        deep = max(deep, texelFetch(depthtex0, clamp(full + ivec2(x,y) * stride, ivec2(0), top), 0).r);
    vec3 view = screenToView(uv, min(deep, 0.99999)), d = normalize(viewDirToPlayer(view));
#else
    ivec2 full = ivec2(gl_FragCoord.xy) * 2, top = ivec2(viewWidth, viewHeight) - 1;
    float deep = 0.0;                                                               // the farthest pixel around, so edges have a cloud to blend
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) deep = max(deep, texelFetch(depthtex0, clamp(full + ivec2(x, y) * 2, ivec2(0), top), 0).r);
    vec3 view = screenToView((vec2(full) + 1.0) / vec2(viewWidth, viewHeight), min(deep, 0.99999)), d = normalize(viewDirToPlayer(view));
#endif
    float reach = deep >= 1.0 ? 1e6 : length(view);
    if (cameraPosition.y + d.y * min(reach, 1e5) < CUMULUS_LOW && cameraPosition.y < CUMULUS_LOW) return;
    if (cameraPosition.y + d.y * min(reach, 1e5) > cumulusTop() && cameraPosition.y > cumulusTop()) return;
    vec3 haze = textureLod(colortex7, skyUv(vec3(d.x, max(d.y, 0.0), d.z)), 0.0).rgb;
    outCloud = cumulus(d, sun, direct, ambient, haze, reach, ditherIGN(gl_FragCoord.xy), CLOUD_STEPS);
    if (any(isnan(outCloud)) || any(isinf(outCloud))) outCloud = vec4(0.0);
}
#else
in vec2 uv;
/* RENDERTARGETS: 11 */
layout(location = 0) out vec4 outLight;
#endif
#if GAP == 1
#define SRC colortex9
#else
#define SRC colortex11
#endif
void main() {
#if defined CLOUD_PASS && CLOUDS == 4
    cloudPass();
#endif
#if !(defined CLOUD_PASS && CLOUDS == 4) || LIGHT_SCALE == 2
#if LUNA_SR > 0
    ivec2 p = ivec2(gl_FragCoord.xy), top = textureSize(colortex10, 0) - 1;
#else
    ivec2 p = ivec2(gl_FragCoord.xy), top = lightSize() - 1;
#endif
    vec4 c = texelFetch(SRC, p, 0), m = texelFetch(colortex10, p, 0);
    outLight = c;
    if (m.x > 9e4) return;
    vec3 n = octDecode(m.yz), sum = c.rgb * 0.25;
    float ws = 0.25, l0 = luma(c.rgb), len = c.a;
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0) && GAP == 1
    // On the first pass prefer established neighbours of the same surface
    // over one noisy path just uncovered by a pan.
    float trust = mix(0.25, 1.0, smoothstep(1.0, 6.0, len));
    sum *= trust;
    ws *= trust;
#endif
    float loose = mix(12.0, 1.1, sat(len / 24.0));                                // young pixels borrow more
    float reach = float(GAP * LIGHT_SCALE) * (m.x * 0.005 + 0.025);
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        if (x == 0 && y == 0) continue;
        ivec2 q = p + ivec2(x, y) * GAP;
        if (q != clamp(q, ivec2(0), top)) continue;
        vec4 s = texelFetch(SRC, q, 0), k = texelFetch(colortex10, q, 0);
        float w = (x == 0 || y == 0) ? 0.125 : 0.0625;
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0) && GAP == 1
        w *= mix(0.25, 1.0, smoothstep(1.0, 6.0, s.a));
#endif
        w *= pow(sat(dot(n, octDecode(k.yz))), 24.0);
        w *= exp(-abs(k.x - m.x) / reach);
        w *= exp(-abs(luma(s.rgb) - l0) / ((0.02 + l0) * loose));
        sum += s.rgb * w; ws += w;
    }
    outLight = vec4(sum / ws, len);
#endif
}
