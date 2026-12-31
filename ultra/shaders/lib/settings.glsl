// Luna's Atelier Shader Ultra — user options. Labels live in lang/.
#define SHADOWS // Sun and moon shadows
const int shadowMapResolution = 4096; // [2048 3072 4096 6144 8192]
const float shadowDistance = 160.0; // [128.0 160.0 192.0 256.0]
const float voxelDistance = 128.0;
#define SHADOW_SAMPLES 14 // [6 10 14 20 32]
#define SUN_SIZE 1.0 // [0.0 0.5 1.0 1.6 2.5]
#define AO_SAMPLES 8 // [0 4 8 12]

#define VOXEL_XZ 192 // [128 192 256]
#define GI_RAYS 2 // [1 2 3 4 6 8]
#define GI_STEPS 40 // [24 40 64]
#define GI_I 1.0 // [0.6 0.8 1.0 1.25 1.5]
#define GI_HISTORY 40 // [16 28 40 64]
// Max. Every lamp, bounce and sky ray is followed instead of read from the light grid.
#define PATH_TRACE 0 // [0 1]
#define PT_RAYS 3 // [1 2 3 4 8]
#define PT_BOUNCES 4 // [2 3 4 6 8]
#define PT_STILL 2 // [1 2 4 8]
#define PT_HOLD 256 // [64 128 256 512 1024 2000]
#define LIGHT_SCALE 2 // [2 3 4]
#define RT_REFLECT // Trace reflections beyond the screen
#define PBR // Read normal and specular maps from the resource pack
#define PARALLAX 1 // [0 1 2]
#define PARALLAX_DEPTH 1.0 // [0.5 1.0 1.5 2.0 3.0]
#define VARIETY 1.0 // [0.0 0.5 1.0 1.6]
#define ICE_CLEAR 0.75 // [0.0 0.25 0.5 0.75 1.0]
#define RELIEF 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define LAMP_MIST 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define AUTO_EXPOSURE // Eyes adapt to the scene
#define DOF 0 // [0 1 2 3]

#define REFLECTIONS 2 // [0 1 2]
#define LIGHTSHAFTS 20 // [10 20 32]
#define SHAFT_I 1.0 // [0.4 0.7 1.0 1.4 2.0]
#define MIST_I 1.0 // [0.0 0.5 1.0 1.5 2.0]

// 1 and 2 select identical code. Distinct values keep both names selectable in Iris.
#define DETAIL_MODE 0 // [0 1 2]
#define SKY_MIRROR 1 // [0 1]
#define HIGH_CLOUDS 1 // [0 1]
#define SUNSET_I 1.0 // [0.0 0.5 1.0 1.5]
#define RAINBOW_I 1.0 // [0.0 0.5 1.0 1.5]
#define TRANSLUCENCE 1.0 // [0.0 0.5 1.0 1.5]
#define WATER_BEND 1.0 // [0.0 0.5 1.0 1.5]
#define AIR_MOTES 1 // [0 1 2]
#define GROUND_MIST 1 // [0 1]
#define EDGE_MIST 1 // [0 1]
#define EXTRA_BOUNCE 0 // [0 1]
#define LAMP_RAYS 0 // [0 1]

#define CLOUDS 3 // [0 1 2 3 4]
#define CLOUD_SHAPE 0 // [0 1]
#define CLOUD_STEPS 40 // [24 40 64]
#define CLOUD_COVER 1.0 // [0.6 0.8 1.0 1.2 1.4]
#define WATER_SIM 0 // [0 1]
#define WAVE_I 1.0 // [0.5 0.75 1.0 1.5 2.0]
#define AURORA_I 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define STARS_I 1.0 // [0.0 0.5 1.0 1.5]

#define CLOUD_SHADOWS // Cloud shadows drift over the land
#define METEORS 1 // [0 1 2 3]
#define MILKY_WAY 1.0 // [0.0 0.5 1.0 1.6]

#define LAMP_I 1.0 // [0.6 0.8 1.0 1.25 1.5]
#define LAMP_WARMTH 1.0 // [0.0 0.5 1.0 1.4]
#define LAMP_FLICKER // Candle flicker
#define HELD_LIGHT // Light from the held item
#define NIGHT_I 1.0 // [0.6 0.8 1.0 1.3 1.7]

#define SNOW_GLITTER 1.0 // [0.0 0.5 1.0 1.6]
#define SNOW_DUST // Powder on paths while it snows
#define PUDDLES // Puddles while it rains
#define WET_WALLS // Rain runs down walls
#define RAIN_RINGS // Rings on puddles and water
#define WINDOW_FX // Drops and frost on windows
#define SNOWFALL 2 // [0 1 2]
#define SNOW_GUST 1.0 // [0.0 0.5 1.0 1.6]
#define SNOW_CAPS // Snow piles up on edges and roofs
#define CAUSTICS // Moving light under water
#define GEAR_METAL // Armour and tools reflect like metal
#define SWAY // Leaves, grass, garlands and chimes
#define VILLAGE_TOUCH // Hot spring water and shrine-path mist of the atelier map

// Magic effects. The mod's /ateliermagic command sets them off. The demo needs no mod.
#define FX_SPARKS 2048 // [0 1024 2048 4096]
#define FX_SMOKE 28 // [0 16 28 44]
#define FX_SHADOW 1 // [0 1]
#define FX_LIGHT 1 // [0 1]
#define FX_DEMO 0 // [0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21]
// These come by themselves wherever the place and the weather fit.
#define FX_LEAVES 1 // [0 1 2]
#define FX_BLIZZARD 1 // [0 1 2]
#define FX_SPRAY 1 // [0 1]
#define FX_EMBERS 1 // [0 1]
#define FX_WHIRLS 1 // [0 1 2]
#define FX_SAND 1 // [0 1]
#define FX_SQUALL 1 // [0 1 2]
#define FX_DRIPS 1 // [0 1]
#define FX_VAPOUR 1 // [0 1]
#define FX_SEEDS 1 // [0 1]
#define FX_LIFE 1 // [0 1]
#define FX_RINGS 1 // [0 1]
#define FX_HAZE 1 // [0 1]
// The pack's own textures. 0 goes back to patterns made from the game's noise.
#define TEX_WATER 1 // [0 1]
#define TEX_SMOKE 1 // [0 1]
#define TEX_MARKS 1 // [0 1]
#define FX_ON (FX_SPARKS > 0 || FX_SMOKE > 0)

#define BLOOM_I 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define LENS_FLARE 1.0 // [0.0 0.5 1.0 1.5]
#define TAA // Temporal antialiasing
#define LUNA_SR 0 // [0 1 2 3 4]
#define LUNA_FX 1 // [0 1 2]
#define LUNA_SR_SHARP 0.35 // [0.0 0.15 0.25 0.35 0.5 0.65 0.8]
#define STILL_AA 0 // [0 1]
#define SHARPEN 0.35 // [0.0 0.2 0.35 0.5 0.8]
#define EXPOSURE 1.0 // [0.7 0.8 0.9 1.0 1.1 1.25 1.4]
#define SATURATION 1.08 // [0.8 0.9 1.0 1.08 1.16 1.25]
#define VIGNETTE // Soft dark corners

const float sunPathRotation = -32.0;
const float ambientOcclusionLevel = 1.0;
const float wetnessHalflife = 90.0;
const float drynessHalflife = 60.0;
const float eyeBrightnessHalflife = 4.0;
const float centerDepthHalflife = 0.15;
const int noiseTextureResolution = 256;

#ifdef SHADOWS
#endif
#ifdef LAMP_FLICKER
#endif
#ifdef HELD_LIGHT
#endif
#ifdef SNOW_DUST
#endif
#ifdef PUDDLES
#endif
#ifdef SWAY
#endif
#ifdef VILLAGE_TOUCH
#endif
#ifdef TAA
#endif
#ifdef VIGNETTE
#endif
#ifdef RT_REFLECT
#endif
#ifdef PBR
#endif
#ifdef AUTO_EXPOSURE
#endif
#ifdef CLOUD_SHADOWS
#endif
#ifdef WET_WALLS
#endif
#ifdef RAIN_RINGS
#endif
#ifdef WINDOW_FX
#endif
#ifdef SNOW_CAPS
#endif
#ifdef CAUSTICS
#endif
#ifdef GEAR_METAL
#endif

// Max. Grass, branches and cloth keep their own motion.
#define GRASS_BEND 0 // [0 1]
#define GRASS_RISE 7.0 // [2.0 4.0 7.0 12.0 25.0 60.0]
#define LEAF_SPRING 0 // [0 1]
#define LEAF_SWING 1.0 // [0.5 0.75 1.0 1.4 2.0]
#define FLAG_CLOTH 0 // [0 1]
#define FLAG_WIND 1.0 // [0.4 0.7 1.0 1.4 2.0]
#define LEAF_ART 0 // [0 1]
#define SSS_MAP 1 // [0 1]

// Elements. Zero selects the corresponding Motion + LunaSR behaviour.
#define PRISM_LIGHT 1 // [0 1 2]
#define ENV_RESPONSE 1 // [0 1 2]
#define EYE_ADAPT 1 // [0 1 2]
#define RAIN_POOLS 1 // [0 1]
