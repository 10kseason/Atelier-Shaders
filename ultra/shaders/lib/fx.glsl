// Magic effects: sparks, smoke, light and drawn shapes that live on the GPU.
// One integer image holds everything, so no storage buffers and no colour-buffer images are needed.
//   signals 0..63 | effects 64.. (64 each) | who is alive 640, weather 641.. | puffs 1024.. | sparks 8192.. | pieces 532480.. (16 words each)
//   rings on water 652800.. | weather and the whirlwind 652900.. | places 653312..
#include "/lib/wind.glsl"
const int FX_SLOTS = 8;
const int FX_BURST = 32;
const int FX_PUFFS = 56;
const int FX_SPARK_ROOM = 4096;
const int FX_GRID = 64;
const int FX_LIVE = 640;
const int FX_AIRY = 641;         // last frame that had spray or driving snow in the air
const int FX_SNOWY = 642;        // last frame that drew falling snow
const int FX_STORM = 643;        // how hard the snow is driven, 0 to 1
const int FX_COUNT = 644;        // how many places around the camera can shed leaves, embers or spray: two frames in turn
const int FX_PLACE = 653312;     // 64 of those places of each sort, two frames in turn
const int FX_RING = 652800;      // 32 rings on water: place and strength, then when it began
const int FX_RING_AT = 652900;
const int FX_RING_LAST = 652901;
const int FX_RAINY = 652902;     // how hard squalls drive the rain, 0 to 1
const int FX_SANDY = 652903;     // how much sand is in the air, 0 to 1
const int FX_HOT = 652904;       // last frame with hot air near
const int FX_DEVIL = 652912;     // the small whirlwind: place, age, life, drift, ground colour, seed
#define FN_LEAF 0
#define FN_LAVA 1
#define FN_FALL 2
#define FN_PLANT 3
#define FN_POOL 4
#define FN_EAVE 5

// What an effect is. Same order as MagicSignal.Effect in the mod.
#define FK_BLAST 0
#define FK_FIREBALL 1
#define FK_LIGHTNING 2
#define FK_ICE 3
#define FK_CIRCLE 4
#define FK_SHIELD 5
#define FK_VOID 6
#define FK_WHIRL 7
#define FK_BEAM 8
#define FK_PORTAL 9
#define FK_HEAL 10
#define FK_METEOR 11
#define FK_SLASH 12
#define FK_LEVITATE 13
#define FK_SHATTER 14
#define FK_SHOCK 15
#define FK_SPLASH 16
#define FK_FIREWORK 17
#define FK_ERUPTION 18
#define FK_LEAVES 19
const int FX_KINDS = 20;
#define IS(kind, set) (((set) >> (kind) & 1) != 0)
const int FX_SMOKY = 1 << FK_BLAST | 1 << FK_FIREBALL | 1 << FK_LIGHTNING | 1 << FK_ICE | 1 << FK_WHIRL | 1 << FK_BEAM | 1 << FK_METEOR | 1 << FK_SHATTER | 1 << FK_SHOCK | 1 << FK_SPLASH | 1 << FK_FIREWORK | 1 << FK_ERUPTION;
const int FX_PIECED = 1 << FK_METEOR | 1 << FK_LEVITATE | 1 << FK_SHATTER | 1 << FK_SPLASH | 1 << FK_ERUPTION | 1 << FK_LEAVES;
const int FX_MARKED = 1 << FK_BLAST | 1 << FK_FIREBALL | 1 << FK_LIGHTNING | 1 << FK_ICE | 1 << FK_BEAM | 1 << FK_METEOR | 1 << FK_SLASH | 1 << FK_SPLASH | 1 << FK_ERUPTION;
const int FX_THROWN = 1 << FK_FIREBALL | 1 << FK_METEOR | 1 << FK_SLASH;

// Effect words
#define FE_ORIGIN 0      // block position, modulo 256
#define FE_AGE 3
#define FE_SERIAL 4
#define FE_POWER 5
#define FE_CENTRE 6      // smoke box, relative to the origin
#define FE_HALF 9        // 0 while there is no smoke
#define FE_ALIVE 10
#define FE_DEMO 11
#define FE_MAGIC 12
#define FE_NORMAL 13     // which way the surface it sits on faces
#define FE_KIND 16
#define FE_HUE 17        // 0 keeps the effect's own colour
#define FE_LAST 18       // when the main part ends; what is left over fades after it
#define FE_FLIGHT 19     // seconds before a thrown effect lands
#define FE_FROM 20       // where it was thrown from, relative to the origin
#define FE_LIGHT 23      // colour and strength of its light, then where that light is
#define FE_LIGHT_AT 26
#define FE_GOAL 29       // an effect that follows someone eases towards this
#define FE_HITS 32       // four blows on a shield: direction and time
#define FE_HIT_TAG 48
#define FE_HIT_COUNT 52
#define FE_HIT_SEEN 53
#define FE_AUTO 54
#define FE_TIP 55        // far end of a beam, top of a firework's climb, relative to the origin
#define FE_AIM 58        // which way the caster looked
#define FE_SKIN 61       // colour of the block it hit
#define FX_DEAD 90.0     // bounce count that marks a spark as gone
const uint FX_MAGIC = 0x4c554e43u;

ivec2 fxCell(int a) { return ivec2(a & 1023, a >> 10); }
int fxEmitter(int e) { return 64 + e * 64; }
int fxPuff(int e, int i) { return 1024 + (e * FX_PUFFS + i) * 16; }
int fxSpark(int e, int i) { return 8192 + (e * FX_SPARK_ROOM + i) * 16; }

#ifdef FX_WRITER
layout(r32ui) uniform uimage2D fxStateImg;
uint fxGetU(int a) { return imageLoad(fxStateImg, fxCell(a)).r; }
void fxPutU(int a, uint v) { imageStore(fxStateImg, fxCell(a), uvec4(v)); }
#else
uniform usampler2D fxStateTex;
uint fxGetU(int a) { return texelFetch(fxStateTex, fxCell(a), 0).r; }
#endif
float fxGet(int a) { return uintBitsToFloat(fxGetU(a)); }
vec3 fxGet3(int a) { return vec3(fxGet(a), fxGet(a + 1), fxGet(a + 2)); }
#ifdef FX_WRITER
void fxPut(int a, float v) { fxPutU(a, floatBitsToUint(v)); }
void fxPut3(int a, vec3 v) { fxPut(a, v.x); fxPut(a + 1, v.y); fxPut(a + 2, v.z); }
#endif

float fxStep() { return clamp(frameTime, 0.0, 0.05); }
// Positions are kept modulo 256 blocks, so they stay sharp far from the world origin.
vec3 fxFromCamera(vec3 origin) { return mod(origin - mod(cameraPosition, 256.0) + 128.0, 256.0) - 128.0; }
vec3 fxOrigin(int e) { return fxFromCamera(fxGet3(fxEmitter(e) + FE_ORIGIN)); }
// One look tells which effects are running, so a pixel pays almost nothing while none are.
uint fxLive() { return fxGetU(FX_LIVE); }
bool fxAlive(int e) { return (fxLive() & (1u << e)) != 0u; }
int fxKind(int e) { return int(fxGetU(fxEmitter(e) + FE_KIND)); }

uvec4 fxPcg(uvec4 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.w; v.y += v.z * v.x; v.z += v.x * v.y; v.w += v.y * v.z;
    v ^= v >> 16u;
    v.x += v.y * v.w; v.y += v.z * v.x; v.z += v.x * v.y; v.w += v.y * v.z;
    return v;
}
// Many cells compete for one entry of the place table. Shuffled numbers let a random one win, whatever order the GPU works in.
uint fxShuffle(uint at, uint frame) { return (at * 0x3779B1u + fxPcg(uvec4(frame, 3u, 5u, 7u)).x) & 0xFFFFFFu; }
uint fxUnshuffle(uint key, uint frame) { return ((key - fxPcg(uvec4(frame, 3u, 5u, 7u)).x) * 0x8B2F51u) & 0xFFFFFFu; }
vec4 fxRandom(int a, int b, uint serial) { return vec4(fxPcg(uvec4(uint(a), uint(b), serial, 77u)) >> 8u) / 16777216.0; }

// The colour an effect glows in. Every part of it, light included, starts from this one.
vec3 fxTint(int kind, uint hue) {
    if (hue > 0u) return mix(vec3(0.035), vec3(1.0), pow(sat(abs(fract((float(hue) - 1.0) / 254.0 + vec3(0.0, 2.0, 1.0) / 3.0) * 6.0 - 3.0) - 1.0), vec3(1.8)));
    if (kind == FK_LIGHTNING) return vec3(0.34, 0.52, 1.00);
    if (kind == FK_ICE) return vec3(0.24, 0.72, 1.00);
    if (kind == FK_CIRCLE) return vec3(0.46, 0.20, 1.00);
    if (kind == FK_SHIELD) return vec3(0.08, 0.56, 1.00);
    if (kind == FK_VOID) return vec3(1.00, 0.38, 0.10);
    if (kind == FK_WHIRL) return vec3(0.42, 1.00, 0.72);
    if (kind == FK_BEAM) return vec3(1.00, 0.10, 0.32);
    if (kind == FK_PORTAL) return vec3(0.16, 0.44, 1.00);
    if (kind == FK_HEAL) return vec3(0.42, 1.00, 0.30);
    if (kind == FK_SLASH) return vec3(0.18, 0.86, 1.00);
    if (kind == FK_LEVITATE) return vec3(0.72, 0.30, 1.00);
    if (kind == FK_FIREWORK) return vec3(1.00, 0.24, 0.36);
    return vec3(1.00, 0.34, 0.07);
}
vec3 fxTintOf(int e) { int a = fxEmitter(e); return fxTint(int(fxGetU(a + FE_KIND)), fxGetU(a + FE_HUE)); }

// Life plans are functions of the index, so nothing has to be stored for them.
// tag tells a spark that is due again from the one that used its place before.
struct FxSparkPlan { float delay; float life; uint tag; };
FxSparkPlan fxSparkPlan(int e, int i, uint serial) {
    vec4 r = fxRandom(i, e + 10, serial);
    int a = fxEmitter(e), kind = int(fxGetU(a + FE_KIND));
    FxSparkPlan p;
    p.tag = serial + 1u;
    p.delay = r.x < 0.72 ? 0.0 : (r.x - 0.72) * 3.4;                             // most at once, the rest sputter
    p.life = 0.45 + 2.6 * r.y * r.y + 0.5 * r.z;
    if (kind == FK_BLAST) return p;
    float last = fxGet(a + FE_LAST), flight = fxGet(a + FE_FLIGHT);
    if (kind == FK_FIREBALL) {
        if (flight > 0.02 && i % 7 < 2) { p.delay = r.x * flight; p.life = 0.30 + 0.9 * r.y * r.y; }
        else { p.delay = flight + (r.x < 0.80 ? 0.0 : (r.x - 0.80) * 9.0); p.life = 0.40 + 1.9 * r.y * r.y + 0.4 * r.z; }
    } else if (kind == FK_LIGHTNING) {
        p.delay = r.x < 0.55 ? 0.05 : (r.x < 0.80 ? 0.21 : 0.05 + (r.x - 0.80) * 4.0);
        p.life = 0.16 + 1.25 * r.y * r.y * r.y + 0.15 * r.z;
    } else if (kind == FK_ICE) {
        if (i % 6 == 0) { p.delay = 0.30 * r.x; p.life = 0.35 + 0.7 * r.y; }
        else { p.delay = last + 0.07 * r.x; p.life = 0.9 + 1.7 * r.y; }
    } else if (kind == FK_CIRCLE) {
        p.life = 1.1 + 1.4 * r.y;
        p.delay = 0.5 + r.x * max(last - 1.5, 0.1);
    } else if (kind == FK_SHIELD) {
        if (i % 3 == 0) { p.delay = last - 0.45 + 0.5 * r.x; p.life = 0.5 + 0.9 * r.y; }
        else {
            int k = (i / 3) % 4;                                                 // each blow has its own share of the sparks
            p.delay = fxGet(a + FE_HITS + k * 4 + 3);
            p.life = p.delay < 0.0 ? -1.0 : 0.18 + 0.75 * r.y * r.y;
            p.tag += fxGetU(a + FE_HIT_TAG + k) << 16;
        }
    } else if (kind == FK_VOID) {
        if (i % 4 == 0) { p.delay = last + 0.02 * r.x; p.life = 0.35 + 1.0 * r.y * r.y; }
        else { p.delay = 0.35 + r.x * max(last - 1.0, 0.1); p.life = min(1.4 + 1.6 * r.y, last - p.delay); }
    } else if (kind == FK_WHIRL) { p.delay = r.x * max(last - 1.0, 0.1); p.life = 1.1 + 1.4 * r.y; }
    else if (kind == FK_BEAM) { p.delay = 0.28 + r.x * max(last - 0.3, 0.1); p.life = 0.15 + 0.9 * r.y * r.y; }
    else if (kind == FK_PORTAL) { p.delay = 0.1 + r.x * max(last - 0.4, 0.1); p.life = 0.30 + 0.7 * r.y; }
    else if (kind == FK_HEAL) { p.delay = i % 4 == 0 ? 0.1 + r.x * max(last - 0.9, 0.1) : 1e6; p.life = 0.9 + 1.0 * r.y; }
    else if (kind == FK_METEOR) {
        if (i % 4 == 0) { p.delay = r.x * flight; p.life = 0.35 + 0.9 * r.y; }
        else { p.delay = flight + (r.x < 0.85 ? 0.0 : (r.x - 0.85) * 12.0); p.life = 0.6 + 2.4 * r.y * r.y + 0.5 * r.z; }
    } else if (kind == FK_SLASH) {
        if (i % 8 == 0) { p.delay = r.x * flight; p.life = 0.12 + 0.35 * r.y; }
        else { p.delay = i < FX_SPARK_ROOM / 5 ? flight : 1e6; p.life = 0.15 + 0.8 * r.y * r.y; }
    } else if (kind == FK_FIREWORK) {
        if (i % 6 == 0) { p.delay = r.x * flight; p.life = 0.25 + 0.5 * r.y; }
        else { p.delay = flight + 0.012 * r.x; p.life = 1.0 + 1.3 * r.y; }
    } else if (kind == FK_ERUPTION) { p.delay = r.x * last; p.life = 0.8 + 1.9 * r.y; }
    else if (kind == FK_LEVITATE) { p.delay = i % 3 == 0 ? r.x * max(last - 0.8, 0.1) : 1e6; p.life = 0.7 + 0.7 * r.y; }
    else if (kind >= FK_SHATTER) p.delay = 1e6;
    return p;
}
struct FxPuffPlan { float delay; float life; float size; float heat; float cool; float thick; };
FxPuffPlan fxPuffPlan(int e, int i, uint serial) {
    vec4 r = fxRandom(i, e + 20, serial);
    int a = fxEmitter(e), kind = int(fxGetU(a + FE_KIND));
    FxPuffPlan p;
    p.cool = 2.7; p.thick = 1.0;
    bool burst = i < FX_BURST;                                                          // a burst first, then a column from the crater
    p.delay = burst ? 0.05 * r.x : 0.15 + 2.6 * (float(i - FX_BURST) + r.x) / float(FX_PUFFS - FX_BURST);
    p.life = burst ? 5.0 + 4.0 * r.y : 6.0 + 4.5 * r.y;
    p.size = burst ? 0.70 + 0.75 * r.z * r.z : 0.62 + 0.60 * r.z;
    p.heat = burst ? 0.55 + 0.45 * r.w : 0.50 * exp(-p.delay * 1.2);
    if (kind == FK_BLAST) return p;
    float last = fxGet(a + FE_LAST), flight = fxGet(a + FE_FLIGHT);
    if (kind == FK_FIREBALL) {
        if (i < 28) { p.delay = flight + 0.05 * r.x; p.life = 1.7 + 1.9 * r.y; p.size = 0.48 + 0.62 * r.z * r.z; p.heat = 0.60 + 0.28 * r.w; p.cool = 1.25; }
        else { p.delay = flight + 0.15 + 2.9 * (float(i - 28) + r.x) / 28.0; p.life = 0.75 + 0.55 * r.y; p.size = 0.24 + 0.16 * r.z; p.heat = 0.86; p.cool = 0.75; p.thick = 0.75; }
    } else if (kind == FK_LIGHTNING) {
        p.delay = i < 14 ? 0.05 + 0.03 * r.x : 99.0; p.life = 1.8 + 1.8 * r.y; p.size = 0.34 + 0.34 * r.z; p.heat = 0.0; p.thick = 0.5;
    } else if (kind == FK_ICE) {
        p.heat = 0.0; p.thick = 0.30;
        if (i < 34) { p.delay = 0.02 + 0.22 * r.x; p.life = 3.0 + 2.6 * r.y; p.size = 0.46 + 0.36 * r.z; }
        else { p.delay = last + 0.05 * r.x; p.life = 1.4 + 1.3 * r.y; p.size = 0.44 + 0.40 * r.z; }
    } else if (kind == FK_WHIRL) {
        p.heat = 0.0; p.thick = 1.7; p.delay = 0.9 * r.x; p.life = last - p.delay + 0.6; p.size = 0.42 + 0.22 * r.z;
    } else if (kind == FK_BEAM) {
        p.delay = i < 26 ? 0.35 + last * (float(i) + r.x) / 26.0 : 1e6; p.life = 0.9 + 1.0 * r.y; p.size = 0.20 + 0.22 * r.z; p.heat = 0.55; p.thick = 0.6; p.cool = 2.0;
    } else if (kind == FK_METEOR) {
        if (i < 18) { p.delay = flight * (float(i) + r.x) / 18.0; p.life = 0.42 + 0.2 * r.y; p.size = 0.70 + 0.35 * r.z; p.heat = 0.55; p.thick = 0.8; }
        else if (i < 44) { p.delay = flight + 0.05 * r.x; p.life = 4.0 + 4.0 * r.y; p.size = 1.00 + 0.95 * r.z * r.z; p.heat = 0.72 + 0.3 * r.w; p.cool = 1.3; }
        else { p.delay = flight + 0.3 + 3.6 * (float(i - 44) + r.x) / 12.0; p.life = 1.1 + 0.7 * r.y; p.size = 0.42 + 0.26 * r.z; p.heat = 0.95; p.cool = 0.7; p.thick = 0.8; }
    } else if (kind == FK_SHATTER) {
        p.delay = i < 20 ? 0.03 * r.x : 1e6; p.life = 1.1 + 1.5 * r.y; p.size = 0.34 + 0.40 * r.z; p.heat = 0.0; p.thick = 0.085;
    } else if (kind == FK_SHOCK) {
        p.delay = i < 48 ? 0.02 * r.x : 1e6; p.life = 1.3 + 1.6 * r.y; p.size = 0.40 + 0.34 * r.z; p.heat = 0.0; p.thick = 0.20;
    } else if (kind == FK_SPLASH) {
        p.delay = i < 22 ? 0.06 * r.x : 1e6; p.life = 0.9 + 1.2 * r.y; p.size = 0.40 + 0.40 * r.z; p.heat = 0.0; p.thick = 0.016;
    } else if (kind == FK_FIREWORK) {
        p.delay = i < 16 ? flight + 0.02 * r.x : 1e6; p.life = 1.6 + 1.6 * r.y; p.size = 0.60 + 0.5 * r.z; p.heat = 0.0; p.thick = 0.22;
    } else if (kind == FK_ERUPTION) {
        p.delay = 0.05 + last * (float(i) + r.x) / float(FX_PUFFS); p.life = 2.6 + 1.8 * r.y; p.size = 0.55 + 0.55 * r.z; p.heat = 0.62; p.cool = 1.9; p.thick = 0.9;
    } else p.delay = 1e6;
    return p;
}
bool fxSmoky(int kind) { return IS(kind, FX_SMOKY); }
bool fxDesert() {                                                                // sand lies about here
#ifdef CAT_DESERT
    if (biome_category == CAT_DESERT) return realSky();
#endif
#ifdef CAT_MESA
    if (biome_category == CAT_MESA) return realSky();
#endif
    return false;
}
// A small whirlwind that wanders over open ground on fair days. How strong it is now:
float fxDevilPower() {
    float age = fxGet(FX_DEVIL + 3), life = fxGet(FX_DEVIL + 4);
    return life > 0.0 && life < 60.0 && age >= 0.0 && age < life ? smoothstep(0.0, 2.5, age) * smoothstep(life, life - 3.0, age) : 0.0;
}
vec3 fxLinear(uint rgb) { return toLinear(vec3((rgb >> 16) & 255u, (rgb >> 8) & 255u, rgb & 255u) / 255.0); }
vec3 fxDevilAt() { return fxFromCamera(fxGet3(FX_DEVIL)); }
vec3 fxWind(float t) { return vec3(0.42 + 0.16 * sin(t * 0.31), 0.0, 0.20 + 0.14 * sin(t * 0.23 + 1.3)); }

// Turns a direction made for flat ground so that it leaves a surface facing n.
mat3 fxFrame(vec3 n) {
    if (n.y > 0.99) return mat3(1.0);
    vec3 x = normalize(abs(n.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : cross(vec3(0.0, 1.0, 0.0), n));
    return mat3(x, n, cross(x, n));
}
vec3 fxOrient(vec3 v, vec3 n) { return fxFrame(n) * v; }

// Where the parts of an effect are. Shared by the passes that move, light and draw it.
vec3 fxThrown(int a, float age) {                                                // a thrown effect, on its way
    float flight = fxGet(a + FE_FLIGHT);
    if (flight <= 0.0) return vec3(0.0);
    float k = sat(age / flight);
    if (int(fxGetU(a + FE_KIND)) == FK_FIREWORK) return fxGet3(a + FE_TIP) * (1.0 - sq(1.0 - k)) + vec3(sin(k * 9.0), 0.0, cos(k * 7.0) - 1.0) * 0.22 * k;
    return fxGet3(a + FE_FROM) * (1.0 - k);
}
float fxCircleSize(float power) { return 2.7 * sqrt(power); }
float fxShieldSize(float power) { return 2.4 * sqrt(power); }
float fxVoidSize(float power) { return 0.42 * sqrt(power); }                     // the black part
vec2 fxPortalSize(float power) { return vec2(1.05, 1.62) * sqrt(power); }        // half width and half height
float fxPortalOpen(float age, float last) { return smoothstep(0.0, 0.7, age) * (1.0 - smoothstep(last - 0.35, last, age)); }
mat3 fxPortalFrame(int a) {                                                      // x along the door, y up, z towards the caster
    vec3 z = -fxGet3(a + FE_AIM);
    z = normalize(vec3(z.x, 0.0, z.z) + vec3(1e-4, 0.0, 0.0));
    return mat3(vec3(z.z, 0.0, -z.x), vec3(0.0, 1.0, 0.0), z);
}
vec3 fxSlashSide(int a, vec3 way) {                                              // which way the blade was held
    vec3 x = normalize(cross(way, vec3(0.0, 1.0, 0.0)) + vec3(1e-4, 0.0, 0.0));
    float roll = 0.55 * (fxGetU(a + FE_SERIAL) % 2u == 0u ? 1.0 : -1.0);
    return x * cos(roll) + cross(x, way) * sin(roll);
}
float fxShockSize(float t, float power) { return 9.0 * sqrt(power) * (1.0 - exp(-t * 2.3)); }
vec3 fxVoidAt(vec3 n, float power) { return n * 2.1 * sqrt(power); }
float fxFlash(float t) {                                                         // a strike and its three return strokes
    const vec2 s[4] = vec2[4](vec2(0.04, 1.0), vec2(0.13, 0.45), vec2(0.21, 0.85), vec2(0.36, 0.35));
    float f = 0.0;
    for (int i = 0; i < 4; i++) if (t >= s[i].x) f = max(f, s[i].y * exp(-(t - s[i].x) * 15.0));
    return f;
}
// Lightning. A path is a line pushed sideways by ever finer kinks, so any piece can be found without the others.
vec3 kinks(vec3 a, vec3 b, float t, float seed, float amount) {
    vec3 d = b - a;
    float len = max(length(d), 1e-3), wild = amount * len, often = 3.0;
    vec3 x = normalize(abs(d.y) > 0.9 * len ? cross(d, vec3(1.0, 0.0, 0.0)) : cross(d, vec3(0.0, 1.0, 0.0))), y = cross(d / len, x), off = vec3(0.0);
    for (int k = 0; k < 6; k++) {
        float at = t * often, c = floor(at);
        vec2 u = hash33(vec3(c, seed, float(k) * 7.0)).xy, w = hash33(vec3(c + 1.0, seed, float(k) * 7.0)).xy;
        vec2 q = mix(u, w, at - c) - 0.5;
        off += (x * q.x + y * q.y) * wild;
        wild *= 0.56; often *= 2.0;
    }
    return a + d * t + off * smoothstep(0.0, 0.10, t) * smoothstep(1.0, 0.94, t);
}
// One ice crystal, in the frame of the surface: foot, direction, half width, length.
const int FX_CRYSTALS = 22;
struct FxCrystal { vec3 foot; vec3 axis; float wide; float tall; float turn; };
FxCrystal fxCrystal(int i, uint serial, float age, float power) {
    vec4 r = fxRandom(i, 60, serial), q = fxRandom(i, 61, serial);
    float k = (float(i) + 0.35) / float(FX_CRYSTALS), out2 = 1.75 * pow(k, 0.62), turn = float(i) * 2.39996 + r.x * 0.7;
    vec3 side = vec3(cos(turn), 0.0, sin(turn));
    float up = (age - 0.03 - 0.20 * k) / 0.17;                                   // the middle breaks through first
    float grown = up <= 0.0 ? 0.0 : 1.0 - exp(-up * 2.4) * cos(up * 2.1);
    FxCrystal c;
    float s = sqrt(power);
    c.foot = side * out2 * s;
    c.axis = normalize(vec3(0.0, 1.0, 0.0) + side * (0.10 + 0.72 * k + 0.25 * (r.y - 0.5)) + (q.xyz - 0.5) * 0.22);
    c.tall = mix(3.1, 0.85, pow(k, 0.75)) * (0.72 + 0.5 * r.z) * grown * s;
    c.wide = mix(0.36, 0.15, k) * (0.75 + 0.5 * r.w) * min(grown * 1.4, 1.0) * s;
    c.turn = q.w * 6.3;
    return c;
}
#ifdef FX_WRITER
void fxRing(vec3 p, float strength) {                                             // something met the water here
    uint i = imageAtomicAdd(fxStateImg, fxCell(FX_RING_AT), 1u) & 31u;
    uvec2 q = uvec2(mod(p.xz + mod(cameraPosition.xz, 256.0), 256.0) * 64.0) & 16383u;
    fxPutU(FX_RING + int(i) * 2, q.x | q.y << 14 | uint(clamp(strength, 0.0, 1.0) * 15.0) << 28);
    fxPut(FX_RING + int(i) * 2 + 1, frameTimeCounter); fxPut(FX_RING_LAST, frameTimeCounter);
}
#endif
#ifdef FX_COLLIDE
#include "/lib/fx_collide.glsl"
// Effects push loose things about: explosions once, whirlwinds and black holes for as long as they last.
vec3 fxPush(vec3 at, float dt) {
    uint live = fxLive();
    vec3 sum = vec3(0.0);
    if (live != 0u) for (int e = 0; e < FX_SLOTS; e++) {
        if ((live & (1u << e)) == 0u) continue;
        int a = fxEmitter(e), kind = int(fxGetU(a + FE_KIND));
        float age = fxGet(a + FE_AGE), power = fxGet(a + FE_POWER), after = age - fxGet(a + FE_FLIGHT);
        vec3 way = at - fxOrigin(e);
        float far2 = length(way);
        if (far2 > 14.0) continue;
        float blow = kind == FK_BLAST || kind == FK_FIREBALL ? 9.0 : kind == FK_METEOR ? 17.0 : 0.0;
        if (blow > 0.0 && after >= 0.0 && after < 0.12) sum += normalize(way + vec3(0.0, 0.5, 0.0)) * blow * power * 8.0 * dt * smoothstep(9.0 * sqrt(power), 1.0, far2);
        if (kind == FK_SHOCK) {
            float front = fxShockSize(age, power);
            if (abs(far2 - front) < 0.9 && age < 1.0) sum += (way / max(far2, 0.1) + vec3(0.0, 0.45, 0.0)) * 75.0 * dt * exp(-age * 1.8);
        } else if (kind == FK_WHIRL && age < fxGet(a + FE_LAST) && far2 < 5.5) {
            vec3 side = vec3(way.x, 0.0, way.z);
            sum += (cross(vec3(0.0, 1.0, 0.0), side / max(length(side), 0.2)) * -22.0 - side * 5.0 + vec3(0.0, 17.0, 0.0)) * dt * smoothstep(5.5, 1.5, far2);
        } else if (kind == FK_VOID && age < fxGet(a + FE_LAST)) {
            vec3 to = fxOrigin(e) + fxVoidAt(fxGet3(a + FE_NORMAL), power) - at;
            float r = max(length(to), 0.4);
            if (r < 9.0) sum += to / r * dt * 46.0 / (0.8 + r * r * 0.35);
        }
    }
    return sum;
}
vec3 fxDevilPush(vec3 at, float dt) {
    float power = fxDevilPower();
    if (power <= 0.0) return vec3(0.0);
    vec3 way = at - fxDevilAt();
    float r = length(way.xz);
    if (r > 3.4 || way.y < -0.6 || way.y > 7.0) return vec3(0.0);
    vec3 side = vec3(way.x, 0.0, way.z) / max(r, 0.15);
    return (vec3(-side.z, 0.0, side.x) * 9.0 - side * (r - 0.30 - 0.15 * way.y) * 9.0 + vec3(0.0, 6.5 * (1.0 - way.y / 7.0), 0.0)) * power * dt * smoothstep(3.4, 1.0, r);
}
#endif
