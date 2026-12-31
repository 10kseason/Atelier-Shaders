// Short RGB paths through the same pane. Keep the green ray from the
// regular refraction pass, with red and blue bending by different amounts.
vec3 prismView(vec3 c, vec2 st, float z, vec3 eyeRay, vec3 normal, int mat) {
    float cosine=clamp(abs(dot(eyeRay,normal)),0.0,1.0);
    float back=textureLod(depthtex1,st,0.0).r;
    if (back<=z || cosine>0.9999) return c;
    float reach=abs(screenToView(st,back).z-screenToView(st,z).z);
    vec3 tangent=eyeRay-normal*dot(eyeRay,normal);
    vec2 orient=(mat3(gbufferModelView)*tangent).xy;
    float amount=smoothstep(0.025,1.6,reach)*sqrt(max(1.0-cosine*cosine,0.0));
    float width=(PRISM_LIGHT==2 ? 3.4 : 1.8)*(mat==M_ICE ? 1.3 : 1.0);
    vec2 offset=orient/max(length(orient),1e-4)*width*amount/vec2(viewWidth,viewHeight);
    vec2 red=st-offset*0.82, blue=st+offset;
    vec2 border=min(min(red,blue),1.0-max(red,blue));
    if (min(border.x,border.y)<0.001) return c;
    vec2 res=vec2(viewWidth,viewHeight);
    if (decodeMaterial(texelFetch(colortex1,ivec2(red*res),0).b)!=mat ||
        decodeMaterial(texelFetch(colortex1,ivec2(blue*res),0).b)!=mat ||
        min(textureLod(depthtex1,red,0.0).r,textureLod(depthtex1,blue,0.0).r)<=z) return c;
    vec3 centre=textureLod(colortex0,st,0.0).rgb;
    vec2 rays=vec2(textureLod(colortex0,red,0.0).r,textureLod(colortex0,blue,0.0).b);
    vec2 delta=rays-centre.rb;
    float contrast=max(abs(delta.x),abs(delta.y));
    float weight=smoothstep(0.012,0.15,contrast)*(PRISM_LIGHT==2 ? 0.63 : 0.38);
    if (mat==M_ICE) weight*=ICE_CLEAR;
    c.rb=max(c.rb+weight*delta,vec2(0.0));
    return c;
}
