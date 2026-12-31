#version 430 compatibility
#include "/lib/common.glsl"
#include "/lib/tiles.glsl"
#if defined AUTO_EXPOSURE && EYE_ADAPT > 0
#include "/lib/eye.glsl"
#endif
const bool colortex0MipmapEnabled = true;
uniform sampler2D colortex0;
layout(rgba16f) uniform image2D colorimg8;
in vec2 uv;
#if LUNA_SR > 0 && LUNA_FX > 0
/* RENDERTARGETS: 12 */
#else
/* RENDERTARGETS: 5 */
#endif
layout(location = 0) out vec4 outBloom;
void main() {
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        vec4 r = tileRect(i);
        vec2 t = (uv - r.xy) / r.zw;
        float px = 2.0 * exp2(float(i)) / viewWidth;
        if (t.x < -4.0 * px || t.y < -4.0 * px * aspectRatio || t.x > 1.0 + 4.0 * px || t.y > 1.0 + 4.0 * px * aspectRatio) continue;
        const float w[5] = float[5](0.227, 0.194, 0.122, 0.054, 0.016);
        for (int k = -4; k <= 4; k++) {
            vec3 c = textureLod(colortex0, clamp(t + vec2(float(k) * px, 0.0), vec2(0.001), vec2(0.999)), float(i + 1)).rgb;
#if DETAIL_MODE > 0
            float light = luma(c);
            float knee = smoothstep(0.24,1.45,light);
            sum += c*w[abs(k)]*(0.16+0.84*knee)/(1.0+0.037*light);
#else
            sum += c * w[abs(k)] / (1.0 + 0.10 * luma(c));
#endif
        }
    }
#if LUNA_SR > 0 && LUNA_FX > 0
    outBloom = vec4(packBloom(sum), 1.0);
#else
    outBloom = vec4(sum, 1.0);
#endif
#ifdef AUTO_EXPOSURE
    if (ivec2(gl_FragCoord.xy) == ivec2(0)) {
        float total = 0.0, ws = 0.0;
        for (int y = 0; y < 5; y++) for (int x = 0; x < 7; x++) {
            vec2 s = (vec2(x, y) + 0.5) / vec2(7.0, 5.0), k = s - vec2(0.5, 0.45);
            float w = exp(-dot(k, k) * 5.0);
            total += log(clamp(luma(textureLod(colortex0, s, 6.0).rgb), 0.004, 12.0)) * w; ws += w;
        }
#if EYE_ADAPT > 0
        vec4 state = imageLoad(colorimg8,ivec2(1,0));
        imageStore(colorimg8,ivec2(1,0),eyeStep(state,clamp(exp(total/ws),0.004,12.0),frameTime,frameCounter));
#else
        float now = exp(total / ws), was = imageLoad(colorimg8, ivec2(1, 0)).r;
        if (!(was > 0.0) || was > 100.0) was = now;
#if DETAIL_MODE > 0
        float stops = log2(max(now,0.004)/max(was,0.004));
        float rate = mix(0.48,stops>0.0?2.25:1.08,smoothstep(0.12,2.7,abs(stops)));
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
        // Windows crossing the meter must not pump the whole room on slow frames.
        // Cap the rate in stops per second and the jump after a single frame stall.
        float dt = clamp(frameTime, 0.0, 0.06);
        float delta = clamp(stops, -4.0, 4.0) * (1.0 - exp(-dt * rate));
        float adapted = was * exp2(clamp(delta, -2.0 * dt, 2.0 * dt));
#else
        float adapted = was*exp2(clamp(stops,-4.0,4.0)*(1.0-exp(-frameTime*rate)));
#endif
        imageStore(colorimg8,ivec2(1,0),vec4(frameCounter<2 ? now : adapted));
#else
        imageStore(colorimg8, ivec2(1, 0), vec4(mix(was, now, 1.0 - exp(-frameTime * (now > was ? 1.8 : 0.9)))));
#endif
#endif
    }
#endif
}
