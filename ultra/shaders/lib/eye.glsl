// colortex8[1,0] contains the adapted luminance, filtered meter, and the
// transient light and dark responses. Integrate in stops and bound each step.
vec4 eyeStep(vec4 old, float measurement, float seconds, int frame) {
    if (!(measurement>=0.004 && measurement<=12.01)) measurement=clamp(old.r,0.004,12.0);
    if (isnan(measurement) || isinf(measurement)) measurement=0.23;
    if (frame<2 || any(isnan(old)) || any(isinf(old)) ||
        min(old.r,old.g)<0.003 || max(old.r,old.g)>12.1 ||
        any(lessThan(old.ba,vec2(0))) || any(greaterThan(old.ba,vec2(1))))
        return vec4(measurement,measurement,0,0);
    float dt=clamp(seconds,0.0,0.06);
    float target=mix(log2(old.g),log2(measurement),1.0-exp(-dt*8.0));
    float stops=target-log2(old.r);
    float pace=EYE_ADAPT==2 ? 0.62 : 1.0;
    float speed=mix(0.75,stops>0.0 ? 3.4 : 1.35,smoothstep(0.2,1.8,abs(stops)));
    float shift=clamp(stops*(1.0-exp(-dt*pace*speed)),-1.22*dt*pace,2.0*dt*pace);
    vec2 impulse=smoothstep(vec2(0.9),vec2(3.8),vec2(stops,-stops));
    vec2 response=mix(old.ba,impulse,1.0-exp(-dt*mix(vec2(4.5,2.8)*pace,vec2(8.0),greaterThan(impulse,old.ba))));
    return vec4(clamp(old.r*exp2(shift),0.004,12.0),exp2(target),response);
}
