// Single scattering along a curved atmospheric column, lengths in km.
// Integrate the view direction and approximate the secondary path to the sun.
vec3 singleScatter(vec3 ray, vec3 sun) {
    const float R = 6371.0;
    const vec3 rayleigh = vec3(0.0058, 0.0135, 0.0331), mie = vec3(0.005);
    float mu = clamp(dot(ray,sun),-1.0,1.0);
    float pr = 0.05968 * (1.0 + mu*mu);
    float pm = 0.07958 * (1.0 - 0.76*0.76) / pow(max(1.5776 - 1.52*mu,0.05),1.5);
    float start = max(0.01, (cameraPosition.y - 64.0) * 0.001);
    float endT = min(770.0, 64.0 / max(ray.y,0.001));
    vec2 column = vec2(0.0);
    vec3 sum = vec3(0.0);
    for (int i=0; i<12; ++i) {
        float a = sq(float(i)/12.0), b = sq(float(i+1)/12.0);
        float t = (a+b)*0.5*endT;
        float height = start + t*ray.y + t*t*(1.0-ray.y*ray.y)/(2.0*R);
        vec2 density = exp(-height / vec2(8.0,1.2));
        vec2 dv = density * ((b-a)*endT);
        float elev = sun.y + t/R*(mu-ray.y*sun.y);
        vec2 light = density * vec2(8.0,1.2) / sqrt(sq(max(elev,0.0)) + vec2(0.0011,0.00022));
        vec2 optical = column + 0.5*dv + light;
        float lit = smoothstep(-0.012,0.014,elev + sqrt(2.0*height/R));
        sum += exp(-rayleigh * optical.x - mie * 1.1 * optical.y)
             * (rayleigh*dv.x*pr + mie*dv.y*pm) * lit;
        column += dv;
    }
    return min(sum * 25.0, vec3(6.0));
}

// The 22-degree ice halo has two bright lobes at the elevation of the sun.
vec3 winterOptics(vec3 d, vec3 sun) {
    float moon = nightAmount(sun.y);
    float cosine = dot(d, moon > 0.5 ? -sun : sun);
    float ring = exp(-sq((cosine - 0.92718) / 0.008));
    float clear = sq(1.0-rainStrength) * smoothstep(0.0,0.14,d.y);
    if (moon > 0.5) {
        float phase = abs(float(moonPhase) - 4.0) * 0.25;
        return vec3(0.48,0.72,1.0) * ring * 0.083 * clear * sq(phase) * moon * NIGHT_I;
    }
    vec3 bands = (vec3(cosine)-vec3(0.931,0.927,0.923)) * 180.0;
    float spot = exp(-sq((d.y-sun.y)*28.0));
    return clear * smoothstep(0.0,0.08,sun.y) * (1.0-smoothstep(0.22,0.52,sun.y))
         * (vec3(0.048) * ring + 0.63 * spot * exp(-bands*bands));
}
