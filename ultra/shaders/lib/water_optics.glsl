// A refraction ray begins at the front surface and tests the opaque depth.
// Reject occluders in front of the interface and fade at the viewport edge.
vec3 throughSurface(vec3 c, vec3 v, vec3 dir, vec3 n, int mat, float path) {
    bool ice = mat == M_ICE;
    if (path<0.025 || (ice && ICE_CLEAR<=0.0)) return c;
    float amount = ice ? ICE_CLEAR : min(WATER_BEND,1.0);
    vec3 t = refract(dir,n,ice ? 1.0/1.31 : 0.75);
    if (ice) {
        // A second, slightly rougher interface inside the ice.
        vec3 w = mod(viewToPlayer(v) + cameraPosition,4096.0);
        vec2 plane = abs(n.y)>0.5 ? w.xz : (abs(n.x)>0.5 ? w.zy : w.xy);
        vec3 facet = normalize(n + (vec3(cloudy(plane*4.1),cloudy(plane*3.0+31.0),cloudy(plane*3.5+57.0))-0.5)*0.11);
        vec3 outRay = refract(t,facet,1.31);
        float slab = min(path,1.0/max(0.22,-dot(t,n)));
        if (dot(outRay,outRay)>0.5) t = normalize(t*slab+outRay*max(0.0,path-slab));
        c *= exp(-vec3(0.15,0.060,0.024)*slab*amount);
    }
    vec3 ray = mat3(gbufferModelView) * t;
    float start=0.0, reach=min(path*1.6+0.45,18.0);
    for (int i=1;i<=24;++i) {
        float endT = reach*sq(float(i)/24.0);
        vec3 p = v+ray*endT;
        if (p.z >= -near) break;
        vec4 clip = gbufferProjection*vec4(p,1.0);
        vec2 st = 0.5+0.5*(clip.xy/clip.w+jitterOffset());
        if (any(lessThanEqual(st,vec2(0.001))) || any(greaterThanEqual(st,vec2(0.999)))) break;
        float z = screenToView(st,textureLod(depthtex1,st,0.0).r).z;
        if (z > p.z) {
            if (z>=v.z-0.005 || z-p.z>0.16+endT-start) break;
            for (int j=0;j<4;++j) {
                float mid = 0.5*(start+endT);
                vec3 q = v+ray*mid;
                vec4 proj = gbufferProjection*vec4(q,1.0);
                st = 0.5+0.5*(proj.xy/proj.w+jitterOffset());
                if (screenToView(st,textureLod(depthtex1,st,0.0).r).z>q.z) endT=mid; else start=mid;
            }
            ivec2 px = clamp(ivec2(st*vec2(viewWidth,viewHeight)),ivec2(0),textureSize(colortex1,0)-1);
            if (decodeMaterial(texelFetch(colortex1,px,0).b)!=mat) break;
            vec2 border = min(st,1.0-st);
            float edge = smoothstep(0.0,0.045,min(border.x,border.y));
            float weight = amount*edge*(ice ? 0.24 : 0.84)*exp(-0.12*endT);
            return mix(c,textureLod(colortex0,st,0.0).rgb,weight);
        }
        start=endT;
    }
    return c;
}

vec3 waterParticles(vec3 dir, float dist, vec3 illumination) {
    vec3 sum = vec3(0.0);
    for (int i=0;i<8;++i) {
        float radius = 0.60*pow(1.45,float(i)), scale=radius*0.26;
        if (radius-scale>dist) break;
        vec3 offset = mod((cameraPosition-vec3(0.018,0.115,0.009)*frameTimeCounter)/scale,256.0);
        vec3 cell = floor(offset + dir*(radius/scale));
        vec3 rnd = hash33(mod(cell,256.0)+float(i)*43.1);
        vec3 pt = (cell + 0.22 + 0.56*rnd - offset)*scale;
        float t = dot(pt,dir);
        if (t<=0.0 || t>=dist) continue;
        float r = length(pt-dir*t) / (0.003 + rnd.z*0.009 + 0.0006*t);
        float bubble = rnd.x>0.87 ? exp(-sq((r-0.75)*5.0))*0.62 : exp(-r*r*1.75)*0.18;
        sum += illumination*bubble*(1.0-smoothstep(0.21,0.5,abs(t-radius)/scale))*exp(-t*0.18);
    }
    return sum;
}
