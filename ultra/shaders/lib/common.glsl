#include "/lib/settings.glsl"

uniform mat4 gbufferModelView, gbufferModelViewInverse, gbufferProjection, gbufferProjectionInverse;
uniform mat4 gbufferPreviousModelView, gbufferPreviousProjection;
uniform mat4 shadowModelView, shadowProjection;
uniform vec3 cameraPosition, previousCameraPosition, sunPosition, moonPosition, shadowLightPosition;
uniform vec3 fogColor, skyColor;
uniform ivec2 eyeBrightnessSmooth;
uniform float viewWidth, viewHeight, aspectRatio, far, near, frameTimeCounter, frameTime;
uniform float rainStrength, wetness, sunAngle, nightVision, blindness, darknessFactor;
uniform int frameCounter, isEyeInWater, moonPhase, heldBlockLightValue, heldBlockLightValue2, worldDay;
uniform bool hasSkylight;
uniform int biome_category;
uniform sampler2D noisetex;

const float PI = 3.14159265;
#define sat(x) clamp(x, 0.0, 1.0)

// The End reports sky light too, so check the biome as well.
bool realSky() {
#ifdef CAT_THE_END
    if (biome_category == CAT_THE_END) return false;
#endif
    return hasSkylight;
}

// Materials stored in colortex1.b
#define BLOCK_LAVA 10028
#define M_LAVA 12
#define M_PLAIN 0
#define M_WATER 1
#define M_ICE 2
#define M_SNOW 3
#define M_LEAVES 5
#define M_PLANT 6
#define M_GLASS 7
#define M_METAL 8
#define M_HANGING 9
#define M_POLISHED 11
#define M_INDOOR 10
#define M_ENTITY 20
#define M_GEAR 22
#define M_ONSEN 21

// colortex1 is RGBA8. Write exact UNORM values, then round only on read.
float encodeMaterial(int m) { return float(m) / 255.0; }
int decodeMaterial(float b) { return int(b * 255.0 + 0.5); }

vec3 toLinear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 toSrgb(vec3 c) { return max(1.055 * pow(max(c, 0.0), vec3(0.416666667)) - 0.055, 0.0); }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float sq(float x) { return x * x; }

float hash12(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float hash13(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}
vec3 hash33(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yxx) * p.zyx);
}
// Smooth value noise from the shared noise texture, one fetch.
float cloudy(vec2 p) {
    vec2 i = floor(p), f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return textureLod(noisetex, (i + f + 0.5) / 256.0, 0.0).r;
}
float ditherIGN(vec2 px) {
#ifdef TAA
    px += 5.588238 * float(frameCounter % 32);
#endif
    return fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
}

// Reflectance and the self shadow of deep textures share one 16 bit channel. 255 means bare metal.
float packSurface(float f0, float sun) { return (floor(sat(f0) * 255.0 + 0.5) + 256.0 * floor(sat(sun) * 255.0 + 0.5)) / 65535.0; }
vec2 unpackSurface(float v) { float k = floor(v * 65535.0 + 0.5); return vec2(mod(k, 256.0), floor(k / 256.0)) / 255.0; }

// Painted metals are more saturated than real ones, which turns gold green under a blue sky.
vec3 metalTint(vec3 a) { return mix(a, vec3(max(a.r, max(a.g, a.b))), 0.07); }

vec2 octEncode(vec3 n) {
    n /= abs(n.x) + abs(n.y) + abs(n.z);
    vec2 e = n.y >= 0.0 ? n.xz : (1.0 - abs(n.zx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
    return e * 0.5 + 0.5;
}
vec3 octDecode(vec2 e) {
    e = e * 2.0 - 1.0;
    vec3 n = vec3(e.x, 1.0 - abs(e.x) - abs(e.y), e.y);
    if (n.y < 0.0) n.xz = (1.0 - abs(n.zx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
    return normalize(n);
}

#if defined TAA && STILL_AA == 1
// Fade in the sampling pattern as the view moves. All passes must use the
// same offset for rasterization, depth reconstruction and refraction.
float cameraMotion() {
    vec3 turn = abs(gbufferModelView[0].xyz - gbufferPreviousModelView[0].xyz)
              + abs(gbufferModelView[1].xyz - gbufferPreviousModelView[1].xyz)
              + abs(gbufferModelView[2].xyz - gbufferPreviousModelView[2].xyz);
    // Estimate translation at eight blocks and ignore tiny camera noise.
    float pixels = 0.5 * viewHeight * abs(gbufferProjection[1][1])
                 * max(length(turn), length(cameraPosition - previousCameraPosition) / 8.0);
    return smoothstep(0.1, 1.5, pixels);
}
#endif
// Bounce light is found on a smaller picture and fills in over the frames. shaders.properties sets the same sizes.
ivec2 lightSize() { return ivec2(floor(vec2(viewWidth, viewHeight) / float(LIGHT_SCALE))); }
#if PATH_TRACE == 1
// True while nothing about the view changes, which lets a picture add up for as long as it likes.
bool viewStill() {
    vec4 d = vec4(0.0);
    for (int i = 0; i < 4; i++) d = max(d, max(abs(gbufferModelView[i] - gbufferPreviousModelView[i]), abs(gbufferProjection[i] - gbufferPreviousProjection[i])));
    return max(max(d.x, d.y), max(d.z, d.w)) < 1e-6 && all(lessThan(abs(cameraPosition - previousCameraPosition), vec3(1e-5)));
}
#endif
vec2 jitterOffset() {
#ifdef TAA
    int i = frameCounter % 8;
    const vec2 h[8] = vec2[8](vec2(0.5, 0.333), vec2(0.25, 0.667), vec2(0.75, 0.111), vec2(0.125, 0.444),
                              vec2(0.625, 0.778), vec2(0.375, 0.222), vec2(0.875, 0.556), vec2(0.0625, 0.889));
    vec2 offset = (h[i] * 2.0 - 1.0) / vec2(viewWidth, viewHeight);
#if STILL_AA == 1
    offset *= cameraMotion();
#endif
    return offset;
#else
    return vec2(0.0);
#endif
}
vec3 screenToView(vec2 uv, float depth) {
    vec4 v = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0 - jitterOffset(), depth * 2.0 - 1.0, 1.0);
    return v.xyz / v.w;
}
vec3 viewToPlayer(vec3 v) { return mat3(gbufferModelViewInverse) * v + gbufferModelViewInverse[3].xyz; }
vec3 viewDirToPlayer(vec3 v) { return mat3(gbufferModelViewInverse) * v; }

// Two gentle corners of the authored map. Tiny areas elsewhere, and one option turns both off.
bool inOnsen(vec3 w) {
#ifdef VILLAGE_TOUCH
    return w.y > 78.5 && w.y < 82.0 && w.x > 79.0 && w.x < 99.0 && w.z > 16.0 && w.z < 33.0;
#else
    return false;
#endif
}
// The chalet has a glass roof, which the light map cannot tell from open sky.
bool underGlass(vec3 w) {
#ifdef VILLAGE_TOUCH
    return w.x > -17.0 && w.x < 17.0 && w.z > -63.0 && w.z < -38.5 && w.y > 91.0 && w.y < 103.0;
#else
    return false;
#endif
}
float shrineMist(vec3 w) {
#ifdef VILLAGE_TOUCH
    vec2 d = abs(w.xz - vec2(66.0, 6.0)) - vec2(30.0, 26.0);
    float edge = 1.0 - smoothstep(-6.0, 14.0, max(d.x, d.y));
    return edge * exp(-max(w.y - 81.0, 0.0) * 0.28);
#else
    return 0.0;
#endif
}
#include "/lib/textures.glsl"
