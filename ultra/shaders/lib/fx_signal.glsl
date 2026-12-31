// The mod sends an effect as eight invisible particles. Their colour carries 16 bits each, their alpha says which slot,
// and alphas eight steps higher carry the seventeenth bit. All stay under 0.1, so the game and other packs throw them away.
layout(r32ui) uniform uimage2D fxStateImg;
bool fxSignal(vec4 colour) {
    uvec4 c = uvec4(colour * 255.0 + 0.5);
    if ((c.r & 0xF8u) != 0xB0u || c.a < 4u || c.a > 19u) return false;
    uint slot = c.a - 4u;
    imageStore(fxStateImg, ivec2(int(slot & 7u) * 8 + int(c.r & 7u), 0), uvec4((c.g << 8) | c.b | 0x10000u | (slot >> 3) << 17));
    return true;
}
