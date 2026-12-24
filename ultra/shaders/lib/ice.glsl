// Distance to the nearest edge between scattered cells: straight cracks that meet at corners.
float crackEdge(vec2 p) {
    p += (vec2(cloudy(p * 1.7), cloudy(p * 1.7 + 31.0)) - 0.5) * 0.22;
    vec2 cell = floor(p), f = p - cell;
    float one = 9.0, two = 9.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 o = vec2(x, y), k = mod(cell + o, 1024.0);
        float d = length(o + vec2(hash12(k), hash12(k + 57.0)) - f);
        if (d < one) { two = one; one = d; } else two = min(two, d);
    }
    return two - one;
}
