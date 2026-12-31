#version 430 compatibility
// A thin film on exposed block tops. Never writes blocks or save data.
#include "/lib/common.glsl"
layout(local_size_x=8,local_size_y=4,local_size_z=8) in;
#if defined PUDDLES && RAIN_POOLS == 1
const ivec3 workGroups = ivec3(8,6,8);
#include "/lib/voxel.glsl"
#define POOL_WRITER
#include "/lib/pools.glsl"
#if FX_ON && ENV_RESPONSE > 0
#include "/lib/fx.glsl"
#include "/lib/shove.glsl"
#endif
#if ENV_RESPONSE > 0 && (WATER_SIM == 1 || GRASS_BEND == 1 || LEAF_SPRING == 1 || FLAG_CLOTH == 1)
#include "/lib/touch.glsl"
#endif
uniform int biome_precipitation;
bool poolFloor(uint v) {
    return v != 0u && !voxPartial(v) && voxLevel(v)==0u &&
           (voxKind(v)==0u || voxKind(v)==4u);
}
void main() {
    ivec3 rel=ivec3(gl_GlobalInvocationID)-POOL_HALF;
    ivec3 world=ivec3(floor(cameraPosition))+rel, cell=VOX/2+rel;
    ivec3 dst=poolAddress(world,frameCounter & 1);
    uint base=texelFetch(voxelTex,cell,0).r;
    if (!realSky() || !poolFloor(base)) { imageStore(rainPoolImg,dst,vec4(0.0)); return; }
    // The terrain shader also rejects indoor, snowy or low-skylight surfaces.
    for (int i=1;i<=10;i++) {
        uint above=texelFetch(voxelTex,cell+ivec3(0,i,0),0).r;
        if (above!=0u && !(voxKind(above)==3u && !voxWater(above) && voxLevel(above)==0u)) {
            imageStore(rainPoolImg,dst,vec4(0.0)); return;
        }
    }
    vec4 old=previousPool(world);
    float dt=clamp(frameTime,0.0,0.10);
    float rain=biome_precipitation==1 ? sat(rainStrength) : 0.0;
    float depth=old.a>0.5 ? old.r : 0.16*wetness*rain;
    float bed=0.22 * hash13(mod(vec3(world),512.0));
    float flux=0.0, drains=0.0, rims=0.0, heat=0.0;
    const ivec3 step4[4]=ivec3[4](ivec3(1,0,0),ivec3(-1,0,0),ivec3(0,0,1),ivec3(0,0,-1));
    // Opposite faces exchange the same signed amount on a level surface.
    // Open sides spill; the cell one step below receives that runoff.
    for (int k=0;k<4;k++) {
        ivec3 q=cell+step4[k], other=world+step4[k];
        uint side=texelFetch(voxelTex,q,0).r;
        uint top=texelFetch(voxelTex,q+ivec3(0,1,0),0).r;
        heat=max(heat,float(max(voxLevel(top),voxLevel(side)))/15.0);
        if (poolFloor(top)) {
            rims+=1.0;
            flux+=0.48*previousPool(other+ivec3(0,1,0)).r;
        } else if (poolFloor(side)) {
            vec4 next=previousPool(other);
            if (next.a>0.5) flux+=0.55*clamp(next.r+next.g-depth-bed,-depth,next.r);
        } else if (side==0u || voxWater(side)) drains+=1.0;
    }
    float sun=sat(normalize(viewDirToPlayer(sunPosition)+vec3(1e-6)).y);
    float loss=(0.018+0.044*sun+0.085*heat)*(1.0-0.68*rain);
    float fill=rain*(0.17+0.02*rims)*(voxKind(base)==4u ? 1.15 : 1.0);
    depth=sat(depth+dt*(fill+flux-loss-0.48*drains*depth));
    float ripple=old.b*exp(-4.0*dt);
#if ENV_RESPONSE > 0
    if (depth>0.02) {
#if FX_ON
        vec3 p=vec3(rel)+vec3(0.5,1.0,0.5)-fract(cameraPosition);
        ripple=max(ripple,sat(fxShove(p).w*frontStrength()));
#endif
#if WATER_SIM == 1 || GRASS_BEND == 1 || LEAF_SPRING == 1 || FLAG_CLOTH == 1
        uint body=touchBits(world.xz*4+ivec2(2));
        if ((body & touchSpan(float(world.y)+0.9,float(world.y)+1.4))!=0u) ripple=max(ripple,0.52);
#endif
    }
#endif
    imageStore(rainPoolImg,dst,vec4(depth,bed,ripple,1.0));
}
#else
const ivec3 workGroups=ivec3(1,1,1);
void main() {}
#endif
