#include <metal_stdlib>
using namespace metal;

// Draws the game texture into the viewport (the picture rectangle) with nearest-neighbour
// sampling: one full-viewport triangle, no vertex buffer.

struct BlitOut {
    float4 position [[position]];
    float2 uv;
};

vertex BlitOut blit_vertex(uint vid [[vertex_id]]) {
    // (0,0) (2,0) (0,2) covers the viewport.
    float2 p = float2((vid << 1) & 2, vid & 2);
    BlitOut out;
    out.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    // Texture row 0 is the top of the picture.
    out.uv = float2(p.x, 1.0 - p.y);
    return out;
}

fragment float4 blit_fragment(BlitOut in [[stage_in]], texture2d<float> picture [[texture(0)]]) {
    constexpr sampler nearest(filter::nearest, address::clamp_to_edge);
    return picture.sample(nearest, in.uv);
}
