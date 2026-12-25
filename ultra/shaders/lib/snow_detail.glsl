// Camera-relative approximation of recent steps, limited to upward snow surfaces.
float trackMask(vec3 pos) {
    if (frameCounter<3) return 0.0;
    float result = 0.0;
    for (int i=1; i<12; ++i) {
        ivec2 at = ivec2(2+i*6,0);
        float life = texelFetch(colortex7,at+ivec2(4,0),0).a;
        if (!(life > 0.0 && life <= 1.0)) continue;
        vec3 delta = pos - vec3(texelFetch(colortex7,at,0).a,texelFetch(colortex7,at+ivec2(1,0),0).a,
                                texelFetch(colortex7,at+ivec2(2,0),0).a);
        if (abs(delta.y)>0.21 || dot(delta.xz,delta.xz)>0.13) continue;
        float angle = texelFetch(colortex7,at+ivec2(3,0),0).a;
        float signFoot = texelFetch(colortex7,at+ivec2(5,0),0).a;
        vec2 axis = vec2(cos(angle),sin(angle));
        vec2 p = vec2(dot(delta.xz,axis),dot(delta.xz,vec2(-axis.y,axis.x))-0.115*signFoot);
        float heel = length((p+vec2(0.115,0.0))/vec2(0.079,0.082));
        float toe = length((p-vec2(0.075,0.0))/vec2(0.117,0.098));
        result = max(result,smoothstep(0.0,0.52,life)*(1.0-smoothstep(0.74,1.1,min(heel,toe))));
    }
    return result;
}

float snowBank(vec2 p, vec2 wind) {
    vec2 u = vec2(dot(p,wind),dot(p,vec2(-wind.y,wind.x)));
    return 0.63*cloudy(u*vec2(1.2,3.4))+0.27*cloudy(u*8.0)+0.10*cloudy(u*29.0);
}
// March through a local height field. The block silhouette and collision stay unchanged.
float snowRelief(vec2 p, vec3 eye, vec2 wind, float dist, float lee, out vec2 slope) {
    float fade = 1.0-smoothstep(12.0,36.0,dist);
    vec2 stepUV = eye.xz/max(-eye.y,0.28) * (0.055+0.05*lee) * fade/9.0;
    vec2 q = mod(p,4096.0);
    for (int i=0; i<9; ++i) {
        if (snowBank(q,wind) >= 1.0-float(i)/9.0) break;
        q += stepUV;
    }
    float h = snowBank(q,wind);
    slope = (vec2(h)-vec2(snowBank(q+vec2(0.025,0),wind),snowBank(q+vec2(0,0.025),wind)))*fade*(1.3+0.8*lee);
    vec3 l = normalize(viewDirToPlayer(shadowLightPosition));
    float coverage = 0.0;
    for (int j=1;j<=4;++j) {
        float s = float(j)*0.036;
        coverage = max(coverage, snowBank(q+l.xz*s,wind)-h-s*max(l.y,0.0)*6.0);
    }
    return 1.0 - 0.30 * fade * smoothstep(0.03,0.29,coverage);
}
