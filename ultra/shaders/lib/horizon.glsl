// Shared by the full-resolution sky and the reflection panorama.
// Alpha carries visibility of the celestial disc, separate from precipitation in buffer 7.
vec4 horizon(vec3 d, vec3 sun, vec3 direct, vec3 ambient, vec3 background, vec3 bodies, float liquid) {
    vec3 c = background + bodies;
#if DETAIL_MODE > 0
    c += winterOptics(d,sun);
#endif
    float visible = 1.0;
    float dusk = SUNSET_I * duskAmount(sun.y) * (1.0 - rainStrength);
    float toward = sat(dot(d, sun));
#if CLOUDS > 0
  #if HIGH_CLOUDS == 1
    // A thin second deck moves independently above the block clouds.
    if (d.y > 0.035 && cameraPosition.y < 360.0) {
        vec2 p = (cameraPosition.xz + d.xz * ((360.0 - cameraPosition.y) / d.y)
                  + frameTimeCounter * vec2(0.23, -0.42)) * vec2(0.004, 0.015);
        float veil = smoothstep(0.52, 0.79, cloudy(p) * 0.7 + cloudy(p * 2.7) * 0.3);
        veil *= 0.31 * smoothstep(0.035, 0.28, d.y) * (1.0 - smoothstep(325.0, 360.0, cameraPosition.y));
        c = mix(c, ambient + direct * 0.31 + vec3(0.8, 0.26, 0.15) * dusk, veil);
        visible *= 1.0 - veil;
    }
  #endif
  #if CLOUDS == 4
    #ifdef CLOUD_LAYER
    vec4 cl = CLOUD_LAYER;                                                          // marched at half size by an earlier pass
    #else
    vec4 cl = cumulus(d, sun, direct, ambient, background, 1e6, 0.5, CLOUD_STEPS / 2);
    #endif
    c = c * (1.0 - cl.a) + cl.rgb;
    visible *= pow(1.0 - cl.a, 1.5);
  #else
    float dist;
  #if CLOUDS == 3
    vec4 cl = thickClouds(d, sun, direct, ambient, dist);
  #else
    vec4 cl = clouds(d, sun, direct, ambient, dist);
  #endif
    // Thin edges transmit more warm light than dense interiors.
    float rim = 4.0 * cl.a * (1.0 - cl.a);
    cl.rgb += vec3(1.0, 0.40, 0.16) * dusk * (0.12 * cl.a + rim * (0.09 + 0.82 * pow(toward, 7.0)));
    c = mix(c * (1.0 - cl.a) + cl.rgb, background, cl.a * smoothstep(500.0, 2200.0, dist) * 0.6);
    visible *= 1.0 - cl.a;
  #endif
#endif
    // The primary bow is centred on the antisolar point. Lingering dampness keeps it briefly after rain.
    float shower = liquid * wetness * (1.0 - rainStrength) * smoothstep(0.04, 0.22, sun.y)
                 * (1.0 - smoothstep(0.53, 0.71, sun.y)) * smoothstep(0.0, 0.12, d.y);
    if (shower * RAINBOW_I > 0.002) {
        vec3 band = (vec3(dot(d, -sun)) - vec3(0.7431, 0.7547, 0.7660)) * 94.0;
        c += exp(-band * band) * shower * RAINBOW_I * 0.21;
    }
    return vec4(c, visible);
}
