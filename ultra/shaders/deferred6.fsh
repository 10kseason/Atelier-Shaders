#version 430 compatibility
// Restore opaque shading before transparent geometry is drawn into colortex0.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
#include "/lib/lunasr.glsl"
#if LUNA_SR > 0 && LUNA_FX > 0 && FX_ON
#define FX_COLLIDE
#include "/lib/fx.glsl"
#include "/lib/fx_noise.glsl"
#include "/lib/fx_light.glsl"
#if REFLECTIONS > 0
uniform sampler2D colortex12;
#endif
#endif
uniform sampler2D colortex0, colortex1, colortex2, colortex5, depthtex0;
in vec2 uv;
flat in vec3 sun, L, direct, ambient;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

void main() {
#if LUNA_SR == 0
    outColor = texelFetch(colortex0, ivec2(gl_FragCoord.xy), 0);
#else
    ivec2 p = ivec2(gl_FragCoord.xy), size = textureSize(colortex5, 0);
    float z = texelFetch(depthtex0, p, 0).r;
    bool sky = z >= 1.0;
    vec3 albedo = texelFetch(colortex0, p, 0).rgb;
    vec4 data = texelFetch(colortex1, p, 0);
    vec3 n = octDecode(texelFetch(colortex2, p, 0).xy);
    vec3 view = screenToView(uv, z);
    int mat = decodeMaterial(data.b);
    uint guide = sky ? 0u : lunaGuide(n, mat, data.a, view.z, z < 0.56);
    vec2 grid = lunaGrid(uv, size), f = fract(grid);
    vec3 sum = vec3(0.0);
    float weights = 0.0;
    for (int i = 0; i < 4; ++i) {
        ivec2 offset = ivec2(i & 1, i >> 1);
        ivec2 q = clamp(ivec2(floor(grid)) + offset, ivec2(0), size - 1);
        vec4 shade = texelFetch(colortex5, q, 0);
        uint other = packHalf2x16(vec2(shade.a, 0.0));
        vec2 b = mix(1.0 - f, f, vec2(offset));
        float gap = float(abs(int(guide) - int(other)));
        float w = (b.x * b.y + 0.002) * (1.0 - smoothstep(2.0, 7.0, gap));
        if (((guide ^ other) & 0xfc00u) != 0u) w = 0.0;
        sum += w * shade.rgb;
        weights += w;
    }
#if LUNA_FX > 0 && FX_ON
    // Only active effects pay for native surface rays. Apply the mark to
    // the material before restoring lighting, and add its own light once.
    vec3 fxRadiance = vec3(0.0);
    if (!sky && fxLive() != 0u) {
        vec3 player = viewToPlayer(view);
        bool hand = z < 0.56;
        if (!hand) fxRadiance = fxMarks(player, n, albedo);
#if FX_LIGHT > 0
        float ao = texelFetch(colortex2, p, 0).w;
        vec3 normal = hand ? -player / max(length(player), 1e-5) : n;
        fxRadiance += albedo * (1.0 - 0.88 * data.a) * (0.4 + 0.6 * ao)
                    * fxGlow(player, normal, ditherIGN(gl_FragCoord.xy));
#endif
#if REFLECTIONS > 0
        bool metal = unpackSurface(texelFetch(colortex12, p, 0).w).x > 0.95 &&
                     (mat == M_GEAR || (!hand && mat != M_ENTITY));
        if (metal) fxRadiance *= hand ? 0.30 : 0.14;
#endif
    }
#endif
    vec3 colour = (sky ? vec3(1.0) : lunaBase(albedo, mat)) * sum / max(weights, 1e-6);
    // Subpixel leaves, rails and hand edges can have no corresponding tap.
    // Never borrow sky or the far wall to fill those silhouettes.
    if (weights < 0.002) {
        if (sky) colour = skyGradient(normalize(viewDirToPlayer(view)), sun);
        else {
            vec3 player = viewToPlayer(view);
            vec3 fill = lampColor(max(data.x, heldLight(player))) + ambient * sq(data.y) * (0.66 + 0.34 * n.y);
            colour = albedo * (fill + vec3(0.004)) * (1.0 - 0.88 * data.a);
        }
    }
#if LUNA_FX > 0 && FX_ON
    colour += fxRadiance;
#endif
    if (!sky && data.a > 0.0) {
        vec3 hot = albedo * sqrt(max(albedo, 0.0)) * mix(vec3(1.0, 0.72, 0.42), vec3(1.0), sat(1.4 - LAMP_WARMTH * 0.8));
        colour += hot * data.a * (1.15 + 0.35 * (1.0 - dayAmount(sun.y))) * LAMP_I * flicker();
    }
    if (any(isnan(colour)) || any(isinf(colour))) colour = vec3(0.0);
    outColor = vec4(clamp(colour, 0.0, 60000.0), 1.0);
#endif
}
