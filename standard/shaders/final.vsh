#version 330 compatibility
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
uniform sampler2D depthtex1;
out vec2 uv;
flat out vec2 sunUv;
flat out float flare, sunH;
void main() {
    gl_Position = ftransform();
    uv = gl_MultiTexCoord0.xy;
    sunH = sunDirection().y;
    vec4 c = gbufferProjection * vec4(sunPosition, 1.0);
    sunUv = c.xy / c.w * 0.5 + 0.5;
    flare = 0.0;
    if (sunPosition.z < 0.0 && isEyeInWater == 0 && realSky()) {
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
            vec2 s = sunUv + vec2(x, y) * vec2(0.012 / aspectRatio, 0.012);
            if (s == clamp(s, 0.0, 1.0)) flare += textureLod(depthtex1, s, 0.0).r >= 1.0 ? 1.0 / 9.0 : 0.0;
        }
        flare *= smoothstep(-0.02, 0.06, sunH) * (1.0 - rainStrength) * LENS_FLARE;
        vec2 e = abs(sunUv - 0.5) * 2.0;
        flare *= smoothstep(1.0, 0.75, max(e.x, e.y));
    }
}
