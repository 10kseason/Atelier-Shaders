#version 430 compatibility
// Lights the solid world and paints the sky behind it.
#include "/lib/common.glsl"
#include "/lib/palette.glsl"
#include "/lib/sky.glsl"
#if CLOUDS == 4
uniform sampler2D colortex4;
vec4 cloudLayer;
#define CLOUD_LAYER cloudLayer
#endif
#include "/lib/horizon.glsl"
#include "/lib/moments.glsl"
#define PRISM_RECEIVER
#include "/lib/shadow.glsl"
#include "/lib/voxel.glsl"
#include "/lib/light.glsl"
uniform sampler2D colortex0, colortex1, colortex2, colortex7, colortex10, colortex11, colortex12, depthtex0;
#include "/lib/bounce.glsl"
#if SSS_MAP == 1
uniform sampler2D colortex13;
#include "/lib/through.glsl"
#endif
#if PATH_TRACE == 1
uniform sampler2D ptStill;
#endif
#if FX_ON
#define FX_COLLIDE
#include "/lib/fx.glsl"
#include "/lib/fx_noise.glsl"
#include "/lib/fx_light.glsl"
#include "/lib/fx_smoke.glsl"
uniform usampler2D fxShade;
#endif
#if LUNA_SR > 0
#include "/lib/lunasr.glsl"
in vec2 lunaCoord;
vec2 uv;
ivec2 nativePixel;
/* RENDERTARGETS: 5 */
#else
in vec2 uv;
/* RENDERTARGETS: 0 */
#endif
flat in vec3 sun, L, direct, ambient;
layout(location = 0) out vec4 outColor;

float contactShade(vec3 view, vec3 nView, float dither) {
#if AO_SAMPLES > 0
    float dist = -view.z, occ = 0.0;
    float r = 0.55 * (1.0 + dist * 0.02);
    vec2 scale = vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * 0.5 * r / max(dist, 0.3);
    scale = min(scale, vec2(0.12, 0.12 * aspectRatio));
    for (int i = 0; i < AO_SAMPLES; i++) {
        float q = (float(i) + dither) / float(AO_SAMPLES), a = (float(i) + dither) * 2.39996323;
        vec2 s = uv + vec2(cos(a), sin(a)) * scale * (0.12 + 0.88 * q);
        vec3 p = screenToView(s, texture(depthtex0, s).r) - view;
        float l2 = dot(p, p);
        occ += sat(dot(p, nView) / sqrt(l2 + 1e-4) - 0.10) * sat(1.0 - l2 / (r * r * 2.2));
    }
    return 1.0 - sat(occ / float(AO_SAMPLES) * 1.75) * (1.0 - smoothstep(50.0, 90.0, dist));
#else
    return 1.0;
#endif
}
// Bring the light grid back up without crossing edges.
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
vec3 tracedLight(vec3 n, float dist, vec2 lm, vec3 player) {
    vec2 res = vec2(textureSize(colortex10, 0));
    float centre = viewStill() && frameCounter >= 2 ? 0.5 * float(LIGHT_SCALE) : float(LIGHT_SCALE / 2) + 0.5;
    vec2 f = (gl_FragCoord.xy - centre) / float(LIGHT_SCALE);
#else
vec3 tracedLight(vec3 n, float dist) {
#if LUNA_SR > 0
    vec2 res = vec2(textureSize(colortex10, 0)), f = uv * res - 0.5;
#else
    vec2 res = vec2(lightSize()), f = uv * res - 0.5;
#endif
#endif
    ivec2 b = ivec2(floor(f)); f = fract(f);
    vec3 sum = vec3(0.0); float ws = 0.0;
    for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) {
        ivec2 q = clamp(b + ivec2(x, y), ivec2(0), ivec2(res) - 1);
        vec4 m = texelFetch(colortex10, q, 0);
        float w = (x == 0 ? 1.0 - f.x : f.x) * (y == 0 ? 1.0 - f.y : f.y) + 0.02;
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
        if (m.w < 0.5) continue;
        w *= pow(sat(dot(n, octDecode(m.yz))), 8.0) * exp(-abs(m.x - dist) * 3.0 / (0.2 + dist * 0.04));
#else
        w *= pow(sat(dot(n, octDecode(m.yz))), 8.0) * exp(-abs(m.x - dist) * 3.0 / (0.2 + dist * 0.04)) + 1e-4;
#endif
        sum += texelFetch(colortex11, q, 0).rgb * w; ws += w;
    }
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
    // A thin door frame can miss all four taps. Never normalize rejected
    // samples into full-strength light from the far side of the door.
    if (ws < 0.02) {
        vec3 local = lampColor(max(lm.x, heldLight(player))) * gridEdge(toGrid(player))
                   + ambient * sq(lm.y) * (0.66 + 0.34 * n.y);
        return mix(local, sum / max(ws, 1e-6), smoothstep(0.001, 0.02, ws));
    }
#endif
    return sum / ws;
}
// Short march through the depth buffer towards the lamps: table legs, eaves and garlands get their own shadow.
float lampShadow(vec3 view, vec3 nView, vec3 dirView, float dither, float reach) {
    float hit = 0.0;
    vec3 o = view + nView * (0.02 + 0.0015 * length(view));
    for (int i = 0; i < 14; i++) {
        float t = reach * pow((float(i) + dither) / 14.0, 1.4) + 0.02;
        vec3 p = o + dirView * t;
        if (p.z > -0.06) break;
        vec4 c = gbufferProjection * vec4(p, 1.0);
        vec2 s = c.xy / c.w * 0.5 + 0.5;
        if (s != clamp(s, 0.0, 1.0)) break;
        float z = screenToView(s, textureLod(depthtex0, s, 0.0).r).z, gap = z - p.z;
        if (gap > 0.02 && gap < 0.45 + 0.02 * length(view)) { hit = 1.0 - 0.55 * t / reach; break; }
    }
    return 1.0 - 0.80 * hit * (1.0 - smoothstep(24.0, 44.0, length(view)));
}
#if LAMP_RAYS == 1
// Resolve close, competing lamps separately. The highest quality presets use area samples.
// Preserve the propagated field as fill light where an emitter is occluded.
vec3 localVisibility(vec3 grid, vec3 n, vec3 view, float dither) {
    vec3 o = grid + n * 0.045;
    ivec3 centre = ivec3(floor(o));
    if (any(lessThan(centre, ivec3(2))) || any(greaterThanEqual(centre, VOX - 2))) return vec3(1.0);
    vec3 total = vec3(0.06), seen = total;
    int count = 0;
    for (int y = -2; y <= 2; ++y) for (int z = -2; z <= 2; ++z) for (int x = -2; x <= 2; ++x) {
        ivec3 cell = centre + ivec3(x, y, z);
        uint v = texelFetch(voxelTex, cell, 0).r;
        if (voxLevel(v) == 0u || voxLava(v)) continue;
        vec3 delta = vec3(cell) + 0.5 - o;
        float r = length(delta);
        if (r < 0.15 || r > 2.5 || dot(n, delta) <= 0.0) continue;
        vec3 dir = delta / r;
        vec3 flux = lampHue(voxKind(v)) * pow(LAMP_FALL, 15.0 - float(voxLevel(v)))
                  * (1.0 - smoothstep(1.7, 2.5, r)) * sat(dot(dir, n)) / (0.4 + r * r);
#if DETAIL_MODE > 0
        vec3 visibility = vec3(0.0);
        for (int sampleId=0; sampleId<4; ++sampleId) {
            float angle = (float(sampleId)+dither) * 1.570796;
            vec3 axis = abs(dir.y)<0.95 ? vec3(0,1,0) : vec3(1,0,0);
            vec3 u = normalize(cross(axis,dir)), b = cross(dir,u);
            vec3 ray = normalize(delta + (u*cos(angle)+b*sin(angle)) * (voxPartial(v)?0.13:0.36));
            Hit occ = walk(o,ray,8,dither);
            bool blocked = occ.solid && occ.t < r && ivec3(floor(o + ray * occ.t - occ.n*0.001)) != cell;
            visibility += 0.25 * occ.tint * (blocked ? 0.16 : 1.0);
        }
        if (r > 0.68) visibility *= lampShadow(view, mat3(gbufferModelView)*n, mat3(gbufferModelView)*dir, dither, min(r-0.55,1.9));
#else
        Hit occ = walk(o, dir, 8, dither);
        vec3 visibility = occ.tint;
        if (occ.solid && ivec3(floor(o + dir * occ.t - occ.n * 0.001)) != cell) visibility *= 0.16;
        else if (r > 0.68) visibility *= lampShadow(view, mat3(gbufferModelView) * n,
                                                   mat3(gbufferModelView) * dir, dither, min(r - 0.55, 1.9));
#endif
        total += flux;
        seen += visibility * flux;
        if (++count == 6) return seen / total;
    }
    return seen / total;
}
#endif
vec3 shineSpec(vec3 n, vec3 v, vec3 l, float rough, vec3 f0) {
    float a = rough * rough, a2 = a * a;
    vec3 h = normalize(l - v);
    float nh = sat(dot(n, h)), d = nh * nh * (a2 - 1.0) + 1.0;
    vec3 f = f0 + (1.0 - f0) * pow(1.0 - sat(dot(l, h)), 5.0);
    return min(a2 / (PI * d * d) * f * 0.25 / max(0.25, sq(sat(dot(l, h)))), vec3(8.0));
}
float glitter(vec3 w, vec3 n, vec3 view, float dist) {
    // Fixed crystals on a two centimetre grid. Each one flashes from its own narrow angle.
    float scale = 22.0 / max(1.0, exp2(floor(log2(max(dist, 1.0) / 5.0))));
    vec3 cell = floor(w * scale + n * 0.02);
    vec3 r = hash33(cell);
    vec3 facet = normalize(n * 0.7 + (r - 0.5) * 1.5);
    float f = sat(dot(reflect(view, facet), L));
    vec3 g = abs(fract(w * scale + n * 0.02) - 0.5);
    float dotShape = step(max(g.x, max(g.y, g.z) * step(0.0, 1.0)), 0.5);
    return smoothstep(0.985, 0.999, f) * step(0.72, fract(r.x * 37.3)) * dotShape * (1.0 - smoothstep(26.0, 60.0, dist));
}
#if defined CAUSTICS && WATER_SIM == 1
#include "/lib/waves.glsl"
float waveFloor;                                                                  // which water surface the light of this pixel came through
vec2 waveTilt(vec2 at) { return waveAt(vec3(at.x, 0.0, at.y), waveFloor).yz; }
// How the simulated waves push light aside on its way down, and in z how much they gather it.
vec3 waveFocus(vec2 at, float deep) {
    float bend = 0.42 * min(deep, 3.0); const float e = 0.11;
    vec2 a = waveTilt(at) * bend, x = (waveTilt(at + vec2(e, 0.0)) * bend - a) / e, y = (waveTilt(at + vec2(0.0, e)) * bend - a) / e;
    return vec3(a, clamp(1.0 / max(abs((1.0 - x.x) * (1.0 - y.y) - x.y * y.x), 0.40), 0.55, 2.2));
}
#endif
#ifdef CAUSTICS
// Depth below the nearest water surface overhead, or a negative number when dry.
float waterAbove(vec3 g) {
    ivec3 c = ivec3(floor(g));
    for (int i = 0; i < 6; i++) {
        ivec3 q = c + ivec3(0, i, 0);
        if (any(lessThan(q, ivec3(0))) || any(greaterThanEqual(q, VOX))) return -1.0;
        uint v = texelFetch(voxelTex, q, 0).r;
        if (voxWater(v)) return float(q.y) + 0.88 - g.y;
        if (v != 0u && !voxPartial(v)) return -1.0;
    }
    return -1.0;
}
#if DETAIL_MODE > 0 && TEX_WATER == 0
// Refract parallel rays through neighbouring wave normals. A smaller projected
// surface patch concentrates more light on the submerged receiver.
vec2 poolRay(vec2 p, vec3 light, float depth) {
    float t = frameTimeCounter;
    vec2 n = vec2(cloudy(p*1.9+vec2(t*0.3,-t*0.52)),cloudy(p*0.9-vec2(t*0.45,t*0.22)))-0.5;
#if WATER_SIM == 1
    n -= waveTilt(mod(p - cameraPosition.xz + 128.0, 256.0) - 128.0) * 1.7;       // the simulated waves gather light too
#endif
    vec3 r = refract(-light,normalize(vec3(n.x*0.37,1.0,n.y*0.37)),0.75);
    return p + r.xz*min(depth,5.0)/max(0.30,-r.y);
}
float focusPool(vec2 p, vec3 light, float depth) {
    vec2 a=poolRay(p,light,depth), x=poolRay(p+vec2(0.065,0),light,depth)-a;
    vec2 y=poolRay(p+vec2(0,0.065),light,depth)-a;
    float area=abs(x.x*y.y-x.y*y.x)/0.004225;
    return smoothstep(0.0,0.2,light.y)*clamp(1.0/max(area,0.26)-0.95,0.0,2.2);
}
#endif
float caustic(vec2 p) {
    float t = frameTimeCounter * 0.55;
    p += 0.35 * (vec2(cloudy(p * 1.1 + t), cloudy(p * 1.1 - t + 31.0)) - 0.5);
    float a = 1.0 - abs(cloudy(p * 1.9 + vec2(t, -t * 0.7)) - 0.5) * 2.0, b = 1.0 - abs(cloudy(p * 2.3 - vec2(t * 0.8, -t) + 17.0) - 0.5) * 2.0;
    return pow(a, 9.0) * 0.9 + pow(b, 9.0) * 0.9 + 2.2 * pow(a * b, 7.0);
}
#endif
void main() {
#if LUNA_SR > 0
    nativePixel = lunaPixel(lunaCoord);
    uv = lunaUV(nativePixel);
#endif
    float depth = texture(depthtex0, uv).r;
    float dither = ditherIGN(gl_FragCoord.xy);
    vec3 view = screenToView(uv, depth);
    vec3 dir = normalize(viewDirToPlayer(view));
#if CLOUDS == 4
    cloudLayer = textureLod(colortex4, uv, 0.0);
#endif
    if (depth >= 1.0) {
        vec3 c = dir.y > 0.0 ? textureLod(colortex7, skyUv(dir), 0.0).rgb : skyGradient(dir, sun);
        if (realSky()) {
            float liquid = texelFetch(colortex7, ivec2(1, 0), 0).a * (1.0 - texelFetch(colortex7, ivec2(0), 0).a);
            vec3 bodies = celestialBodies(dir, sun) + meteor(dir) * nightAmount(sun.y);
            c = horizon(dir, sun, direct, ambient, c, bodies, liquid).rgb;
        }
#if LUNA_SR > 0
        outColor = vec4(c, 0.0);
#else
        outColor = vec4(c, 1.0);
#endif
        return;
    }
    vec3 player = viewToPlayer(view);
#if LUNA_SR > 0
    vec4 data = texelFetch(colortex1, nativePixel, 0), nd = texelFetch(colortex2, nativePixel, 0);
#else
    vec4 data = texelFetch(colortex1, ivec2(gl_FragCoord.xy), 0), nd = texture(colortex2, uv);
#endif
    vec3 albedo = texture(colortex0, uv).rgb, n = octDecode(nd.xy);
    int mat = decodeMaterial(data.b);
#if LUNA_SR > 0
    vec3 nativeBase = lunaBase(albedo, mat);
#endif
    bool hand = depth < 0.56;
#if FX_ON && (LUNA_SR == 0 || LUNA_FX == 0)
    vec3 embers = hand ? vec3(0.0) : fxMarks(player, n, albedo);
#endif

#if PATH_TRACE == 1
    // The paths darken corners themselves. Only what is finer than the grid is added.
    float ao = mix(1.0, nd.w, hand ? 0.85 : 0.35);
    if (!hand) ao *= mix(1.0, contactShade(view, mat3(gbufferModelView) * n, dither), 0.45);
#else
    float ao = mix(1.0, nd.w, 0.85);
    if (!hand) ao *= contactShade(view, mat3(gbufferModelView) * n, dither);
#endif
    float ndl = dot(n, L); vec3 sh = vec3(1.0);
    bool foliage = mat == M_LEAVES || mat == M_PLANT;
    // Offset a two-sided leaf toward the light so its own shadow does not erase transmission.
    if (foliage) sh = shadowSoft(player, ndl < 0.0 ? -n : n, abs(ndl), data.y, dither);
    else if (ndl > -0.25 || mat == M_SNOW) sh = shadowSoft(player, n, max(ndl, 0.0), data.y, dither);
    if (!hand) sh *= cloudShade(player + cameraPosition, L, dither, 4);
#if FX_SMOKE > 0 && FX_SHADOW > 0
    // A share of the light that is left, like the clouds' share, so nothing is darkened twice.
    vec2 smoke = hand ? vec2(1.0) : fxCover(player + n * 0.03, L);
    sh *= smoke.x;
#endif
#if FX_ON && FX_SHADOW > 0
#if LUNA_SR > 0
    uint spot = texelFetch(fxShade, nativePixel, 0).r;
#else
    uint spot = texelFetch(fxShade, ivec2(gl_FragCoord.xy), 0).r;                 // rubble and leaves
#endif
    if (spot != 0u && !hand && abs(exp2(float(65535u - (spot >> 16)) / 65535.0 * 9.0) - 1.0 - length(player)) < 0.12 + 0.02 * length(player)) sh *= 1.0 - float(spot & 255u) / 255.0;
#endif
    float dist = length(player);
#if LUNA_SR > 0
    vec4 rel = texelFetch(colortex12, nativePixel, 0);
#else
    vec4 rel = texelFetch(colortex12, ivec2(gl_FragCoord.xy), 0);
#endif
    vec2 surf = unpackSurface(rel.w);
    bool gear = mat == M_GEAR, metal = surf.x > 0.95 && (gear || !hand && mat != M_ENTITY);
    vec3 f0 = metal ? metalTint(albedo) : vec3(min(surf.x, 0.45));
    if (!hand && mat != M_ENTITY) sh *= surf.y;
    vec3 rn = hand && !gear ? n : octDecode(rel.xy);
    float rndl = dot(rn, L), diffuse = sat(rndl) * smoothstep(-0.02, 0.10, ndl);
    if (mat == M_SNOW) diffuse = sat((rndl + 0.20) / 1.20) * 0.94;
#if SSS_MAP == 1
#if LUNA_SR > 0
    float seep = hand || mat == M_ENTITY ? 0.0 : 1.0 - texelFetch(colortex13, nativePixel, 0).a;
#else
    float seep = hand || mat == M_ENTITY ? 0.0 : 1.0 - texelFetch(colortex13, ivec2(gl_FragCoord.xy), 0).a;
#endif
#endif
    // dir points away from the eye. Forward scattering peaks when looking at the sun.
    if (foliage) diffuse = diffuse * 0.62 + 0.26;
#if PATH_TRACE == 1 && (LIGHT_SCALE > 2 || LUNA_SR > 0)
    vec3 traced = hand ? ambient * sq(data.y) * (0.66 + 0.34 * n.y) : tracedLight(n, dist, data.xy, player);
#else
    vec3 traced = hand ? ambient * sq(data.y) * (0.66 + 0.34 * n.y) : tracedLight(n, dist);
#endif
#if PATH_TRACE == 1
    if (!hand && viewStill()) {                                                    // standing still: hand over to the pixel's own sum as it clears up
#if LUNA_SR > 0
        ivec2 slot = ivec2(gl_FragCoord.xy);
        ivec2 covered = min(textureSize(ptStill, 0), textureSize(colortex10, 0) * LIGHT_SCALE);
        vec4 own = all(lessThan(slot, covered)) ? texelFetch(ptStill, slot, 0) : vec4(0.0);
#else
        vec4 own = texelFetch(ptStill, ivec2(gl_FragCoord.xy), 0);
#endif
#if LIGHT_SCALE > 2 || LUNA_SR > 0
        // Tiles at the right and top can leave one or more pixels uncovered.
        float seen = floor(own.a / 2048.0);
        float code = floor(clamp(log2(1.0 + dist) * 204.0, 0.0, 2047.0));
#if LUNA_SR > 0
        if (all(lessThan(slot, covered)) &&
#else
        if (all(lessThan(ivec2(gl_FragCoord.xy), lightSize() * LIGHT_SCALE)) &&
#endif
            seen > 0.0 && seen <= float(PT_HOLD + 1) && abs(own.a - seen * 2048.0 - code) <= 2.5 &&
            !any(isnan(own.rgb)) && !any(isinf(own.rgb))) {
            traced = mix(traced, own.rgb, smoothstep(24.0, 160.0, seen * float(PT_RAYS * PT_STILL)));
        }
#elif GRASS_BEND == 1 || LEAF_SPRING == 1 || FLAG_CLOTH == 1
        // A blade or a fold can cross this pixel between two of its turns. Only take the sum if it was gathered at this distance.
        float seen = floor(own.a / 2048.0), code = floor(clamp(log2(1.0 + dist) * 204.0, 0.0, 2047.0));
        if (abs(own.a - seen * 2048.0 - code) <= 2.5) traced = mix(traced, own.rgb, smoothstep(24.0, 160.0, seen * float(PT_RAYS * PT_STILL)));
#else
        traced = mix(traced, own.rgb, smoothstep(24.0, 160.0, floor(own.a / 2048.0) * float(PT_RAYS * PT_STILL)));
#endif
    }
#endif
    traced *= 1.0 + 0.55 * dot(rn - n, vec3(0.0, 1.0, 0.0)) + 0.35 * dot(rn - n, L);
#if FX_SMOKE > 0 && FX_SHADOW > 0
    traced *= mix(1.0, smoke.y, 0.55);
#endif
    vec3 grid = toGrid(player), lampDir = lampSlope(grid + n * 0.6, data.x);
    vec3 lamps = lampAt(player, n, data.x);
    float turn = 1.0;
    if (dot(lampDir, lampDir) > 0.5) turn = sat((0.55 + 0.45 * dot(rn, lampDir)) / max(0.55 + 0.45 * dot(n, lampDir), 0.3)) * (0.78 + 0.22 * dot(n, lampDir));
    lamps *= mix(1.0, turn, gridEdge(grid));
    if (!hand && dot(lampDir, lampDir) > 0.5 && luma(lamps) > 0.002) {
        vec3 wob = normalize(lampDir + 0.35 * (hash33(vec3(gl_FragCoord.xy, float(frameCounter % 64))) - 0.5));
        float shade = dot(wob, n) > 0.02 ? lampShadow(view, mat3(gbufferModelView) * n, mat3(gbufferModelView) * wob, dither, 1.9) : 1.0;
        lamps *= shade;
    }
#if LAMP_RAYS == 1 && PATH_TRACE == 0
    if (!hand && dist < 20.0 && luma(lamps) > 0.04 && gridEdge(grid) > 0.0)
        lamps *= mix(vec3(1.0), localVisibility(grid, n, view, dither), 0.76 * (1.0 - smoothstep(12.0, 20.0, dist)));
#endif
    if (mat == M_LEAVES || mat == M_PLANT) traced *= 1.35;
#ifdef CAUSTICS
    float deep = hand ? -1.0 : waterAbove(grid + n * 0.03);
    if (deep > 0.0) {
#if WATER_SIM == 1
        waveFloor = floor(grid.y + n.y * 0.03 + deep - 0.80) - float(VOXEL_Y / 2) + floor(cameraPosition.y) + 65.0;
#endif
        vec2 on = player.xz + fract(cameraPosition.xz / 256.0) * 256.0 + L.xz / max(L.y, 0.25) * deep;
#if TEX_WATER == 1
#if WATER_SIM == 1
        vec3 gather = waveFocus(player.xz + L.xz / max(L.y, 0.25) * deep, deep);   // the pond's own waves move and gather the threads
        vec3 k = (packCaustic(on + gather.xy, normalize(L.xz + 1e-4), deep) * gather.z + max(gather.z - 1.0, 0.0) * 0.30) * smoothstep(0.0, 0.35, deep) * exp(-deep * 0.18);
#else
        vec3 k = packCaustic(on, normalize(L.xz + 1e-4), deep) * smoothstep(0.0, 0.35, deep) * exp(-deep * 0.18);
#endif
#else
        float k = caustic(on) * smoothstep(0.0, 0.35, deep) * exp(-deep * 0.22);
#endif
#if DETAIL_MODE > 0 && TEX_WATER == 0
        k += 0.53 * focusPool(mod(player.xz+cameraPosition.xz,256.0),L,deep)*exp(-0.17*deep);
#endif
        sh *= 0.62 + 1.5 * k; lamps *= 0.8 + 0.9 * k; traced *= 0.85 + 0.6 * k;
    }
#endif
    vec3 light = traced * GI_I * ao + direct * diffuse * sh;
#if PATH_TRACE == 1
    // Lamps inside the grid are already in the paths.
    light += lamps * ao * mix(1.0, 0.42, dayAmount(sun.y) * sq(data.y)) * (hand ? 1.0 : 1.0 - gridEdge(grid));
#else
    light += lamps * ao * mix(1.0, 0.42, dayAmount(sun.y) * sq(data.y));
#endif
    light += vec3(0.0035, 0.0042, 0.0065) * (1.0 + 60.0 * nightVision);

#if SSS_MAP == 1
    if (seep > 0.004 && TRANSLUCENCE > 0.0) {
        float veil = cloudShade(player + cameraPosition, L, dither, 4);
#if FX_SMOKE > 0 && FX_SHADOW > 0
        veil *= smoke.x;
#endif
        light += direct * throughLight(mat, seep, player, dir, L, n, rn, albedo, veil, data.y, ao, dither) * TRANSLUCENCE;
    }
    if (foliage && TRANSLUCENCE > 0.0 && seep <= 0.004) {
#else
    if (foliage && TRANSLUCENCE > 0.0) {
#endif
        float through = pow(sat(dot(dir, L)), 4.0) * (0.42 + 0.58 * sat(-rndl));
        float thin = mix(0.42, 1.0, smoothstep(0.025, 0.36, luma(albedo))) * (0.5 + 0.5 * ao);
        light += direct * sh * vec3(1.16, 1.04, 0.68) * (1.25 * through * thin * TRANSLUCENCE);
    }
    if (mat == M_SNOW && TRANSLUCENCE > 0.0) {
        // Wrapped irradiance approximates scattering through the top layer of snow.
        float wrap = sat((rndl + 0.48) / 1.48);
        float glint = pow(sat(dot(dir, L)), 5.0);
        vec3 scatter = direct * sh * wrap * (0.065 + 0.29 * glint);
        scatter += vec3(0.035, 0.062, 0.115) * ambient * sq(data.y) * (1.0 - sat(ndl));
        scatter += lamps * vec3(0.21, 0.16, 0.12) * (1.0 - 0.45 * sat(dot(n, lampDir)));
        light += scatter * TRANSLUCENCE * ao;
    }
#if FX_ON && FX_LIGHT > 0 && (LUNA_SR == 0 || LUNA_FX == 0)
    light += fxGlow(player, hand ? normalize(-player) : n, dither) * (0.4 + 0.6 * ao);
#endif
    vec3 c = albedo * light * (1.0 - 0.88 * data.a);
#if FX_ON && (LUNA_SR == 0 || LUNA_FX == 0)
    c += embers;
#endif
#if REFLECTIONS > 0
    if (gear && hand) {                                                         // held tools: one mirror ray of their own
        vec3 r = reflect(dir, normalize(rn + (hash33(vec3(gl_FragCoord.xy, float(frameCounter % 64))) - 0.5) * min(rel.z, 0.35) * 0.10)), o = toGrid(vec3(0.0, -0.1, 0.0));
        Hit h = walk(o, r, 48, 0.9);
        vec3 seen = h.solid ? landed(h, o + r * h.t, L, direct, ambient, sq(data.y)) : realSky() ? skySeen(r) * smoothstep(0.02, 0.5, data.y) + 0.5 * lamps : ambient;
        seen = seen * h.tint + (traced + lamps) * 0.30;
        vec3 f = f0 + (1.0 - f0) * pow(1.0 - sat(-dot(dir, rn)), 5.0) * (1.0 - rel.z);
        c = c * (metal ? 0.30 : 1.0) + seen * f;
    } else if (metal) c *= 0.14;                                                       // bare metal is almost all reflection
#endif
    if ((!hand || gear) && mat != M_LEAVES && mat != M_PLANT) {
        vec3 spec = shineSpec(rn, dir, L, rel.z, f0);
        c += direct * sh * spec * step(0.0, ndl) * (mat == M_SNOW ? 0.4 : 1.0);
        if (dot(lampDir, lampDir) > 0.5) c += lamps * shineSpec(rn, dir, lampDir, max(rel.z, 0.3), f0) * 0.8;
    }
    if (mat == M_SNOW && SNOW_GLITTER > 0.0) {
        vec3 g = vec3(1.0) * glitter(player + cameraPosition, n, dir, dist);
#if DETAIL_MODE > 0
        if (dist<14.0 && n.y>0.8) {
            vec2 p = mod(player.xz+cameraPosition.xz,256.0)*48.0;
            vec3 facet = hash33(vec3(floor(p),5.0));
            vec3 micro = normalize(rn + (facet-0.5)*0.72);
            float diamond = pow(sat(dot(reflect(dir,micro),L)),96.0);
            float lamp = pow(sat(dot(reflect(dir,micro),lampDir)),72.0);
            vec2 xy = abs(fract(p)-0.5);
            float hexagon = 1.0-smoothstep(0.19,0.36,max(xy.y,dot(xy,vec2(0.866,0.5))));
            c += (diamond*direct*sh + lamp*lamps) * hexagon * SNOW_GLITTER * (1.0-smoothstep(4.0,14.0,dist))*0.90;
        }
#endif
        float night = nightAmount(sun.y);
        c += g * SNOW_GLITTER * (direct * sh * (3.0 + 16.0 * night) + lamps * 0.9);
        float graze = pow(1.0 - sat(-dot(dir, n)), 4.0);
        c += (ambient * sq(data.y) * 0.22 + direct * sh * 0.05) * graze;
    }
#if LUNA_SR == 0
    // Lamps, froglight and lit windows keep their own texture colour and only gain power.
    vec3 hot = albedo * sqrt(albedo) * mix(vec3(1.0, 0.72, 0.42), vec3(1.0), sat(1.4 - LAMP_WARMTH * 0.8));
    c += hot * data.a * (1.15 + 0.35 * (1.0 - dayAmount(sun.y))) * LAMP_I * flicker();
#endif
#if CLOUDS == 4
    // Seen from inside or above the layer, clouds also stand in front of the land.
    if (!hand && realSky() && max(player.y, 0.0) + cameraPosition.y > CUMULUS_LOW) c = c * (1.0 - cloudLayer.a) + cloudLayer.rgb;
#endif
#if LUNA_SR > 0
    uint guide = lunaGuide(n, mat, data.a, view.z, hand);
    outColor = vec4(clamp(c / nativeBase, 0.0, 60000.0), unpackHalf2x16(guide).x);
#else
    outColor = vec4(c, 1.0);
#endif
}
