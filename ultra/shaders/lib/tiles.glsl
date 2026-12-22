// Six shrinking copies of the picture packed into one buffer.
vec4 tileRect(int i) {
    float s = exp2(-float(i + 1));
    return vec4(i == 0 ? vec2(0.0) : vec2(0.52, 1.02 - 2.04 * s + 0.0), vec2(s));
}
