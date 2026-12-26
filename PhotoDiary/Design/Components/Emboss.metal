#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// 钢印：不沾墨，底下的东西（邮票、卡纸、照片）自己被压出凹凸。
// relief 是印面的高度图（绿色通道，0…1，边已经柔过），盖在 origin 起、size 大小的方块里。
// SteelSeal.swift 调：embossPress 用 layerEffect，embossLight 用 colorEffect。

namespace {
    // 高度图在 uv 处的坡度：指向高处，每点的高度差乘上 depth（正是凸起来，负是压下去）。
    float2 embossSlope(texture2d<half> relief, float2 uv, float2 size, float depth) {
        constexpr sampler s(filter::linear, address::clamp_to_zero);
        float2 step = 0.6 / size;
        float l = relief.sample(s, uv - float2(step.x, 0.0)).g, r = relief.sample(s, uv + float2(step.x, 0.0)).g;
        float u = relief.sample(s, uv - float2(0.0, step.y)).g, d = relief.sample(s, uv + float2(0.0, step.y)).g;
        return float2(r - l, d - u) / 1.2 * depth;
    }

    // 纸面起伏之后才看得见的那点明暗：朝左上的坡（坡度指向右下）亮，背着的暗。x 是提亮多少，y 是压暗多少。
    float2 embossShade(float2 slope) {
        float lit = (slope.x + slope.y) * 0.7071;
        return float2(clamp(lit * 0.55, 0.0, 0.5), clamp(-lit * 0.6, 0.0, 0.55));
    }
}

// 压在 SwiftUI 自己画的一层上：底下的图顺着坡错开一点（东西本身变了形），再带上明暗。
[[ stitchable ]] half4 embossPress(float2 position, SwiftUI::Layer layer, texture2d<half> relief,
                                   float2 origin, float2 size, float depth) {
    float2 uv = (position - origin) / size;
    if (depth == 0.0 || uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { return layer.sample(position); }

    float2 slope = embossSlope(relief, uv, size, depth);
    half4 color = layer.sample(position - slope * 1.6);
    float2 shade = embossShade(slope);
    color.rgb = color.rgb + (color.a - color.rgb) * half(shade.x);
    color.rgb = color.rgb * half(1.0 - shade.y);
    return color;
}

// 盖在系统画的东西上（实况照片、视频）：那一层的像素拿不到，只能叠一层明暗，底下的图不错开。
// 加在一块和高度图一样大的方块上，position 就是方块里的坐标。
[[ stitchable ]] half4 embossLight(float2 position, half4 color, texture2d<half> relief, float2 size, float depth) {
    float2 shade = embossShade(embossSlope(relief, position / size, size, depth));
    half white = half(shade.x), black = half(shade.y);
    half alpha = white + black - white * black;
    return half4(white * (1.0h - black), white * (1.0h - black), white * (1.0h - black), alpha);
}
