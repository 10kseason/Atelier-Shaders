// The page on which the shadow pass notes what moves: quarter blocks, 32 steps of half a block in height each.
uniform usampler2D waveTouch;
uint touchBits(ivec2 quarter) { return texelFetch(waveTouch, (quarter & 255) + ivec2(0, (frameCounter & 1) * 256), 0).r; }
float touchFloor() { return floor(cameraPosition.y) - 12.0; }                       // world height of the lowest step
// The bits between two world heights.
uint touchSpan(float low, float high) {
    int a = int(floor((low - touchFloor()) * 2.0)), b = int(floor((high - touchFloor()) * 2.0));
    if (b < 0 || a > 31) return 0u;
    a = max(a, 0); b = min(b, 31);
    return (0xFFFFFFFFu >> (31 - (b - a))) << a;
}
