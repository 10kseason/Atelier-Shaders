#include "/lib/common.glsl"
#include "/lib/moments.glsl"
#include "/lib/ice.glsl"
uniform sampler2D gtexture;
uniform sampler2D colortex7;
#include "/lib/local.glsl"
#if defined TERRAIN && defined PUDDLES && RAIN_POOLS == 1
#include "/lib/pools.glsl"
#endif
uniform float alphaTestRef;
uniform vec4 entityColor;
uniform int blockEntityId, entityId;
#if defined GEAR_METAL && !defined TERRAIN && !defined UNTEXTURED
uniform int currentRenderedItemId;
uniform sampler2D normals, specular;
#endif
#if defined TERRAIN && (defined SNOW_CAPS || DETAIL_MODE > 0)
#include "/lib/voxel.glsl"
#endif
in vec2 uv, lm;
in vec4 tint;
in vec3 normal, player;
flat in int mat;
flat in float glow;
/* RENDERTARGETS: 0,1,2,12,13 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outData;
layout(location = 2) out vec4 outNormal;
layout(location = 3) out vec4 outRelief;
layout(location = 4) out vec4 outAlbedo;
#ifdef TERRAIN
in vec2 tileMid, tileHalf;
uniform ivec2 atlasSize;
float height(vec2 p) {
    vec2 e = 0.5 / vec2(atlasSize);
    vec4 t = textureLod(gtexture, clamp(p, tileMid - tileHalf + e, tileMid + tileHalf - e), 0.0);
    return mix(0.5, luma(t.rgb), t.a);
}
#ifdef PBR
uniform sampler2D normals, specular;
#endif
// Nothing is drawn behind packed ice, so its depth is painted: cracks reach down like thin sheets, bubbles hang between.
vec3 insideIce(vec3 w, vec3 n, vec3 v, vec3 surface, float metres) {
    vec3 r = refract(v, n, 1.0 / 1.31);
    r /= max(-dot(r, n), 0.35);
    vec3 a = abs(n);
    float white = 0.0, wide = 0.010 + metres * 0.0016;                            // no thinner than a pixel far away
    for (int i = 0; i < 5; i++) {
        float d = 0.02 + 0.09 * float(i);
        vec3 p = mod(w, 4096.0) + r * d;
        vec2 s = a.y > 0.5 ? p.xz : a.x > 0.5 ? p.zy : p.xy;
        float here = smoothstep(0.40, 0.62, cloudy(s * 0.31 + 9.0));              // some spots stay whole
        white += (1.0 - smoothstep(0.0, wide * (1.0 + 1.5 * d), crackEdge(s * 0.55))) * here * (i == 0 ? 0.55 : 0.20) * exp(-d * 3.0);
        vec2 q = s * 6.0 + float(i) * 37.7, cell = floor(q), at = fract(q) - 0.5;
        float size = hash12(cell + 3.0);
        if (size > 0.93) white += (1.0 - smoothstep(0.5, 1.0, length(at) / (0.08 + (size - 0.93) * 3.0))) * 0.24 * exp(-d * 2.0) * (1.0 - smoothstep(8.0, 20.0, metres));
    }
    return mix(surface * vec3(0.34, 0.56, 0.66), vec3(0.62, 0.78, 0.86), sat(white));
}
#if DETAIL_MODE > 0
#include "/lib/snow_detail.glsl"
#endif
// World directions in which the texture runs right and down, and texture units per block.
struct Frame { vec3 t; vec3 b; float scale; bool ok; };
Frame frameOf(vec2 gx, vec2 gy) {
    vec3 px = dFdx(player), py = dFdy(player);
    float det = gx.x * gy.y - gy.x * gx.y;
    Frame f; f.ok = abs(det) > 1e-14 && atlasSize.x >= 16;
    vec3 t = (px * gy.y - py * gx.y) / (f.ok ? det : 1.0), b = (py * gx.x - px * gy.x) / (f.ok ? det : 1.0);
    f.scale = 1.0 / max(length(t), 1e-6);
    f.t = normalize(t + 1e-9); f.b = normalize(b + 1e-9);
    return f;
}
// Fallback for blocks without material maps: reads the picture itself as a height field.
vec3 relief(vec3 n, Frame f, vec2 at, float power, float dist) {
    vec2 e = 0.65 / vec2(atlasSize);
    float x = height(at - vec2(e.x, 0.0)) - height(at + vec2(e.x, 0.0));
    float y = height(at - vec2(0.0, e.y)) - height(at + vec2(0.0, e.y));
    return normalize(n + (f.t * x + f.b * y) * power * (1.0 - smoothstep(14.0, 40.0, dist)));
}
#ifdef PBR
vec2 wrapTile(vec2 p) {
    vec2 s = max(tileHalf * 2.0, vec2(1e-6)), e = 0.02 / vec2(atlasSize);
    return clamp(tileMid + (fract((p - tileMid) / s + 0.5) - 0.5) * s, tileMid - tileHalf + e, tileMid + tileHalf - e);
}
float depthAt(vec2 p) { float h = textureLod(normals, wrapTile(p), 0.0).a; return h < 0.003 ? 0.0 : 1.0 - h; }
// Walks into the height map until the view ray meets the surface. Returns the hit depth, 0 to 1.
float sink(inout vec2 at, vec3 v, float metres, float scale, float dither) {
    int steps = PARALLAX == 2 ? 56 : 26;
    vec2 run = v.xy / max(-v.z, 0.12) * metres * scale / float(steps);
    float d = 0.0, layer = 1.0 / float(steps);
    vec2 p = at + run * dither * 0.6;
    for (int i = 0; i < steps; i++) {
        if (depthAt(p) <= d) break;
        p += run; d += layer;
    }
    vec2 back = -run * 0.5; float bd = -layer * 0.5;                              // close in on the exact spot
    for (int i = 0; i < 5; i++) {
        if (depthAt(p + back) <= d + bd) { p += back; d += bd; }
        back *= 0.5; bd *= 0.5;
    }
    at = wrapTile(p);
    return d;
}
float sinkShadow(vec2 at, float d, vec3 l, float metres, float scale, float dither) {
    if (l.z < 0.03 || d < 0.01) return 1.0;
    float dark = 0.0;
    vec2 run = l.xy / max(l.z, 0.12) * metres * scale * d / 14.0;
    for (int i = 0; i < 14; i++) {
        float k = float(i) + 0.3 + dither * 0.7;
        dark = max(dark, (d * (1.0 - k / 14.0) - depthAt(at + run * k)) * 14.0);
    }
    return 1.0 - sat(dark);
}
#endif
#endif
void main() {
#ifdef UNTEXTURED
    vec4 c = tint; float ao = 1.0;
#else
    vec2 at = uv;
    float ao = 1.0;
  #ifdef TERRAIN
    vec2 gx = dFdx(uv), gy = dFdy(uv);
    Frame fr = frameOf(gx, gy);
    float metres = length(player), groove = 1.0;
    bool mapped = false;
    vec4 nm = vec4(0.5, 0.5, 1.0, 1.0), sm = vec4(0.0);
    #ifdef PBR
    vec4 nMid = textureLod(normals, tileMid, 3.0), sMid = textureLod(specular, tileMid, 3.0);
    mapped = fr.ok && (dot(sMid, vec4(1.0)) > 0.01 || any(greaterThan(abs(nMid - vec4(0.4985, 0.4985, 1.0, 1.0)), vec4(0.03))));
      #if PARALLAX > 0
    if (mapped && metres < 28.0 && mat != M_PLANT && mat != M_LEAVES && mat != M_WATER) {
        vec3 fn = normalize(gl_FrontFacing ? normal : -normal), v = player / metres;
        vec3 vt = vec3(dot(v, fr.t), dot(v, fr.b), dot(v, fn));
        float deep = 0.25 * PARALLAX_DEPTH * (1.0 - smoothstep(16.0, 28.0, metres)), dith = ditherIGN(gl_FragCoord.xy);
        float d = sink(at, vt, deep, fr.scale, dith);
        vec3 l = normalize(viewDirToPlayer(shadowLightPosition));
        groove = sinkShadow(at, d, vec3(dot(l, fr.t), dot(l, fr.b), dot(l, fn)), deep, fr.scale, dith);
    }
      #endif
    if (mapped) { nm = textureGrad(normals, at, gx, gy); sm = textureGrad(specular, at, gx, gy); }
    #endif
    vec4 c = textureGrad(gtexture, at, gx, gy);
  #else
    vec4 c = texture(gtexture, uv);
  #endif
  #ifdef TERRAIN
    c.rgb *= tint.rgb; ao = tint.a;
  #else
    c *= tint;
    c.rgb = mix(c.rgb, entityColor.rgb, entityColor.a);
  #endif
    if (c.a < max(alphaTestRef, 0.02)) discard;
#endif
    vec3 albedo = toLinear(c.rgb);
    vec3 n = normalize(gl_FrontFacing ? normal : -normal);
    if (mat == M_PLANT) n = vec3(0.0, 1.0, 0.0);
    int m = mat;
    float shine = 0.0, emit = 0.0, seep = 0.0;
#ifdef TERRAIN
    float peak = max(c.r, max(c.g, c.b)), low = min(c.r, min(c.g, c.b));
    if (mat == M_SNOW + 1) m = low > 0.72 ? M_SNOW : M_PLAIN;                   // the seasonal meadow turns to snow in winter
    if (glow > 0.0) {
        float warm = smoothstep(0.52, 0.86, peak) * smoothstep(0.30, 0.55, luma(c.rgb));
        emit = warm * (0.35 + 0.65 * glow);
    }
    float smoothness = sm.r, porous = 0.5;
#if SSS_MAP == 1
    if (mapped && sm.b * 255.0 > 64.5) seep = sat((sm.b * 255.0 - 64.0) / 191.0);          // how much light comes through
#endif
    if (mapped) {
        ao *= mix(1.0, nm.b, 0.85);
        float e = sm.a > 0.998 ? 0.0 : sm.a;                                     // 255 is reserved for "no light"
        if (e > 0.02) emit = e;
        porous = sm.b * 255.0 < 64.5 ? sm.b * 255.0 / 64.0 : 0.0;
    }
    vec3 w = player + cameraPosition;
    float open = m == M_INDOOR || underGlass(w) ? 0.0 : smoothstep(0.90, 0.97, lm.y);
    float snowing = texelFetch(colortex7, ivec2(0), 0).a;
#if DETAIL_MODE > 0
    vec2 wind = normalize(vec2(1.0,0.32+0.19*sin(float(worldDay)*0.3)));
    float shelter = 0.0;
    if (n.y>0.9 && open>0.0 && (m==M_SNOW || snowing>0.01) && gridEdge(toGrid(player))>0.0) {
        ivec3 upwind = ivec3(floor(toGrid(player)+vec3(-wind.x,0.15,-wind.y)));
        uint neighbour = texelFetch(voxelTex,upwind,0).r;
        shelter = neighbour!=0u && !voxPartial(neighbour) ? 1.0 : 0.0;
    }
    float warmth = smoothstep(0.68,0.99,lm.x);
#endif
    float film = 0.0, damp = wetness * localWeather();                                       // dry biomes stay dry
    if (m == M_ICE) {
        // Clear lake ice: paler than the block texture, with wind-blown frost.
        float frost = cloudy(w.xz * 0.23) * 0.6 + cloudy(w.xz * vec2(1.3, 0.8) + 21.0) * 0.4;
        float powder = smoothstep(0.56, 0.74, frost) * step(0.9, n.y);
        albedo = mix(albedo, vec3(0.20, 0.42, 0.53) * (0.50 + 0.75 * luma(albedo)), 0.66);
        if (ICE_CLEAR > 0.0) albedo = mix(albedo, insideIce(w, n, normalize(player), albedo, metres), ICE_CLEAR * (1.0 - smoothstep(28.0, 60.0, metres)));
        albedo = mix(albedo, vec3(0.70, 0.80, 0.88), powder * 0.36);
        shine = 0.95 - 0.55 * powder;
    }
    if (m == M_METAL) shine = 0.55;
    if (m == M_POLISHED) shine = 0.22;
    // Depth below the surface in units of three centimetres. Water and snow settle there first.
    float hollow = mapped ? sat((1.0 - nm.a) * 8.3) : 0.0, wetWall = 0.0, covered = 0.0;
    bool fine = fr.ok && fr.scale * float(atlasSize.x) > 24.0;                   // a high resolution texture pack
    if (VARIETY > 0.0 && glow == 0.0 && (m == M_PLAIN || m == M_LEAVES || m == M_PLANT)) {
        float big = cloudy(w.xz * 0.085 + w.y * 0.11) * 0.6 + cloudy(w.xz * 0.31 - w.y * 0.23 + 50.0) * 0.4 - 0.5;
        float own = hash13(mod(floor(w - n * 0.02), 512.0)) - 0.5;
        bool green = m != M_PLAIN;
        albedo *= 1.0 + VARIETY * (big * 0.30 + own * (green ? 0.16 : 0.045));
        if (green) albedo.r *= 1.0 + VARIETY * big * 0.45;
    }
  #ifdef WET_WALLS
    if (damp * (1.0 - snowing) > 0.01 && abs(n.y) < 0.3 && open > 0.0 && m != M_ICE && m != M_SNOW && m != M_PLANT && m != M_LEAVES) {
        float u = abs(n.x) > 0.5 ? w.z : w.x;
        float run = cloudy(vec2(u * 4.0, w.y * 0.33)) * 0.55 + cloudy(vec2(u * 15.0, w.y * 0.8 + frameTimeCounter * 0.9)) * 0.45;
        wetWall = smoothstep(0.40, 0.70, run + 0.12 * hollow) * damp * (1.0 - snowing) * open;
        albedo *= 1.0 - 0.34 * wetWall * (mapped ? 0.5 + porous : 1.0);
        smoothness = mix(smoothness, 0.84, 0.70 * wetWall);
        shine = max(shine, 0.24 * wetWall);
    }
  #endif
  #ifdef PUDDLES
#if RAIN_POOLS == 1
    vec3 storedPool = vec3(0.0);
    if (n.y > 0.9 && open > 0.0 && glow == 0.0 && m != M_ICE && m != M_SNOW &&
        m != M_PLANT && m != M_LEAVES && m != M_METAL && m != M_GLASS)
        storedPool = poolAt(player);
    float pooled = storedPool.x * storedPool.z * localWeather();
    if (max(damp,pooled) * (1.0 - snowing) > 0.01 && n.y > 0.9 && m != M_SNOW && m != M_PLANT && m != M_LEAVES) {
#else
    if (damp * (1.0 - snowing) > 0.01 && n.y > 0.9 && m != M_SNOW && m != M_PLANT && m != M_LEAVES) {
#endif
        float pool = cloudy(w.xz * 0.33) * 0.65 + cloudy(w.xz * 1.1 + 40.0) * 0.35;
        float wet = damp * (1.0 - snowing) * open;
        // As the water level falls the rim dries before the low points.
        float level = pool + 0.15 * hollow - (mapped ? 0.03 : 0.0) - 0.23 * (1.0 - wet);
        float puddle = smoothstep(0.43, 0.69, level) * smoothstep(0.0, 0.85, wet);
#if RAIN_POOLS == 1
        float retained = storedPool.x * (1.0 - snowing) * open * localWeather();
        float contour = 0.65 * pool + 0.21 * hollow + 0.62 * retained - 0.12 * porous;
        float coverage = smoothstep(0.46,0.62,contour) * smoothstep(0.02,0.32,retained);
        puddle = mix(puddle, coverage, storedPool.z);
        wet = max(wet, retained * storedPool.z);
#endif
        albedo *= 1.0 - 0.42 * wet * (0.5 + 0.5 * puddle) * (mapped ? 0.55 + 0.9 * porous : 1.0);
        smoothness = mix(smoothness, 0.84, wet * 0.62 * (1.0 - 0.6 * porous));
        shine = max(shine, 0.34 * wet + 0.62 * puddle);
        if (m != M_ICE && m != M_METAL && (!mapped || sm.g <= 0.9)) film = puddle;
    }
  #endif
  #ifdef SNOW_DUST
    if (damp * snowing > 0.01 && n.y > 0.9 && m != M_SNOW && m != M_ICE && m != M_PLANT && glow == 0.0) {
        float grid = fine ? 64.0 : 16.0;                                          // stays on the pixel grid of the texture pack
        vec2 g = floor(w.xz * grid) / grid;
        float drift = cloudy(g * 0.7) * 0.55 + cloudy(g * 3.1 + 17.0) * 0.30 + (fine ? cloudy(g * 13.0 + 5.0) * 0.11 + hash12(g * 64.0) * 0.04 : hash12(g * 16.0) * 0.15);
        drift -= 0.17 * hollow - (mapped ? 0.03 : 0.0);
        float dust = (1.0 - smoothstep(fine ? 0.44 : 0.40, fine ? 0.57 : 0.62, drift)) * damp * snowing * open * (fine ? 0.90 : 0.82);
#if DETAIL_MODE > 0
        dust = sat(dust + 0.35*shelter*damp*snowing*open) * (1.0-0.72*warmth);
#endif
        covered = dust;
        albedo = mix(albedo, vec3(0.80, 0.86, 0.95), dust);
        if (dust > 0.5) m = M_SNOW;
    }
  #endif
  #ifdef SNOW_CAPS
    if (damp * snowing > 0.01 && abs(n.y) < 0.3 && open > 0.0 && m != M_SNOW && m != M_ICE && m != M_PLANT && m != M_HANGING && glow == 0.0 && metres < 72.0) {
        float drop = 1.0 - fract(w.y - 0.001);
        ivec3 cell = ivec3(floor(toGrid(player - n * 0.02))) + ivec3(0, 1, 0);
        if (drop < 0.36 && all(greaterThanEqual(cell, ivec3(0))) && all(lessThan(cell, VOX)) && texelFetch(voxelTex, cell, 0).r == 0u) {
            float per = fine ? 4.0 : 1.0, g = floor((abs(n.x) > 0.5 ? w.z : w.x) * 16.0 * per) / per;   // a ragged white lip along the top edge
            float lip = 1.2 + 3.2 * cloudy(vec2(g * 0.21, floor(w.y) * 7.3 + dot(floor(w.xz - n.xz * 0.02) * abs(n.xz), vec2(3.1)))) + (fine ? 1.1 * cloudy(vec2(g * 1.3, floor(w.y) * 3.1)) + 0.2 : 1.3) * (fine ? 1.0 : hash12(vec2(g, floor(w.y))));
            if (voxPartial(texelFetch(voxelTex, cell - ivec3(0, 1, 0), 0).r)) lip *= 0.36;   // thin things only carry a dusting
            if (drop * 16.0 < lip * damp * snowing * open) { albedo = vec3(0.80, 0.86, 0.95) * (0.93 + 0.07 * hash12(vec2(g, floor(w.y * 16.0)))); m = M_SNOW; shine = 0.0; }
        }
    }
  #endif
#endif
    vec3 rn = n; float rough = 0.75, f0 = 0.04, sunk = 1.0;
#ifdef TERRAIN
    if (m == M_METAL) f0 = 0.45;
    sunk = groove;
    if (mapped && m != M_PLANT && m != M_WATER) {
        vec2 k = nm.xy * (255.0 / 127.0) - 1.0;
        k *= (1.0 - smoothstep(60.0, 110.0, metres)) * (1.0 - 0.72 * covered);
        rn = normalize(fr.t * k.x + fr.b * k.y + n * sqrt(max(1.0 - dot(k, k), 0.02)));
        if (dot(rn, -normalize(player)) < 0.02) rn = normalize(rn - normalize(player) * 0.15);
        rough = max(1.0 - smoothness, 0.06);
        bool metal = sm.g > 0.9;
        f0 = metal ? 1.0 : clamp(sm.g, 0.02, 0.9);
        if (m != M_ICE) shine = max(shine * 0.4, metal ? 1.0 : smoothstep(0.30, 0.80, smoothness));
        if (m == M_SNOW) { shine = 0.0; rough = max(rough, 0.7); }
    } else if (fr.ok && RELIEF > 0.0 && m != M_PLANT && m != M_WATER) {
        float power = m == M_ICE ? 0.12 : m == M_SNOW ? 0.9 : m == M_LEAVES ? 0.8 : m == M_METAL ? 0.7 : 1.5;
        rn = relief(n, fr, at, power * RELIEF * (1.0 - 0.8 * emit), length(player));
        if (m == M_SNOW) {                                                       // soft wind ripples
            vec3 a = abs(n); vec2 s = a.y > 0.5 ? w.xz : a.x > 0.5 ? w.zy : w.xy;
            float h0 = cloudy(s * 2.3) + 0.5 * cloudy(s * 7.1), hx = cloudy(s * 2.3 + vec2(0.23, 0.0)) + 0.5 * cloudy(s * 7.1 + vec2(0.71, 0.0)), hy = cloudy(s * 2.3 + vec2(0.0, 0.23)) + 0.5 * cloudy(s * 7.1 + vec2(0.0, 0.71));
            vec3 g = a.y > 0.5 ? vec3(h0 - hx, 0.0, h0 - hy) : a.x > 0.5 ? vec3(0.0, h0 - hy, h0 - hx) : vec3(h0 - hx, h0 - hy, 0.0);
            rn = normalize(rn + g * 0.42 * RELIEF * (1.0 - smoothstep(20.0, 60.0, length(player))));
        }
        rough = m == M_INDOOR ? 0.95 : m == M_POLISHED ? 0.34 : m == M_METAL ? 0.28 : m == M_SNOW ? 0.95 : 0.70 - 0.25 * luma(c.rgb);
        rough = mix(rough, 0.20, 0.65 * wetWall);
        rough = mix(rough, 0.22, sat(shine * 1.2) * float(m == M_ICE));
    }
    if (m == M_SNOW) {
        float melt = damp * (1.0 - rainStrength * snowing) * open * smoothstep(0.0, 0.4, n.y);
#if DETAIL_MODE > 0
        melt = max(melt, warmth*0.86*sat(n.y));
        if (n.y > 0.9 && metres < 36.0) {
            vec2 slope;
            float occlusion = snowRelief(w.xz, normalize(player),wind,metres,shelter,slope);
            float track = metres<12.0 ? trackMask(player) : 0.0;
            float fresh = (1.0-melt) * (1.0-track);
            rn = normalize(rn + vec3(slope.x,0.0,slope.y)*fresh);
            ao *= mix(1.0,occlusion,fresh);
            albedo *= 1.0 - track*0.22;
            rough *= 1.0 - track*0.32;
        }
#endif
        rough = mix(rough, 0.33, melt);
        albedo *= 1.0 - 0.10 * melt;
        shine = 0.16 * melt;
    } else if (film > 0.0) {
        // Keep the geometric normal for GI. Specular light and reflections share the same wet normal.
        rn = normalize(mix(rn, n, smoothstep(0.0, 0.94, film)));
        rough = mix(rough, 0.052, film);
        f0 = mix(f0, 0.058, film);
        shine = max(shine, 0.96 * film);
#if defined PUDDLES && RAIN_POOLS == 1 && ENV_RESPONSE > 0
        if (storedPool.y > 0.005) {
            vec2 offset=fract(w.xz)-0.5;
            float radius=length(offset);
            float wave=sin(36.0*radius + 9.0*log(max(storedPool.y,0.005)));
            vec2 slope=offset * (wave * film * storedPool.y * 0.16 * (1.0-smoothstep(0.32,0.50,radius)));
            rn=normalize(rn+vec3(slope.x,0.0,slope.y));
        }
#endif
      #ifdef RAIN_RINGS
        if (rainStrength > 0.05 && metres < 36.0) {
            vec2 g = rainRings(w.xz) * rainStrength * film * (1.0 - smoothstep(18.0, 36.0, metres));
            rn = normalize(rn + vec3(g.x, 0.0, g.y) * 0.17);
        }
      #endif
    }
#endif
#if defined GEAR_METAL && !defined TERRAIN && !defined UNTEXTURED
    vec4 sm = texture(specular, uv);
    float top = max(c.r, max(c.g, c.b)), dull = (top - min(c.r, min(c.g, c.b))) / max(top, 0.01);
    int item = currentRenderedItemId;
    if (sm.g > 0.02 || sm.r > 0.2) {                                             // the resource pack knows best
        f0 = sm.g > 0.9 ? 1.0 : clamp(sm.g, 0.02, 0.9); rough = max(1.0 - sm.r, 0.10); m = M_GEAR;
        if (sm.a > 0.02 && sm.a < 0.998) emit = sm.a;
    } else if (item == 10101 && dull < 0.24 && top > 0.22) { f0 = 1.0; rough = 0.17; m = M_GEAR; }        // iron, chain
    else if (item == 10102 && top > 0.42 && c.r > c.b * 1.35 && c.r > 0.5) { f0 = 1.0; rough = 0.14; m = M_GEAR; } // gold, copper
    else if (item == 10103 && c.g > c.r * 1.12 && c.b > c.r * 1.05) { f0 = 0.20; rough = 0.10; m = M_GEAR; } // diamond
    else if (item == 10104 && dull < 0.34) { f0 = 1.0; rough = 0.24; m = M_GEAR; }                          // netherite
    if (m == M_GEAR) {
        shine = f0 > 0.95 ? 1.0 : smoothstep(0.15, 0.75, 1.0 - rough);
        vec2 gx = dFdx(uv), gy = dFdy(uv), k = texture(normals, uv).xy * (255.0 / 127.0) - 1.0;
        float det = gx.x * gy.y - gy.x * gx.y;
        if (abs(det) > 1e-14 && dot(k, k) > 0.0004 && dot(k, k) < 1.0) {
            vec3 px = dFdx(player), py = dFdy(player);
            rn = normalize(normalize((px * gy.y - py * gx.y) / det + 1e-9) * k.x + normalize((py * gx.x - px * gy.x) / det + 1e-9) * k.y + n * sqrt(1.0 - dot(k, k)));
        }
    }
#endif
    outRelief = vec4(octEncode(rn), rough, packSurface(f0, sunk));
    outAlbedo = vec4(sqrt(albedo), 1.0 - seep);
    outColor = vec4(albedo, 1.0);
    outData = vec4(lm, encodeMaterial(m), emit);
    outNormal = vec4(octEncode(n), shine, ao);
}
