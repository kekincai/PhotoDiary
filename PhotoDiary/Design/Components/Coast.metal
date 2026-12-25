#include <metal_stdlib>
using namespace metal;

// 自己画的地图（CoastView.swift）。海岸线是一段一段的线段，每段是一个实例；坐标是块里的格子，这里换成屏幕上的点。
//
// 一帧两遍：第一遍在一张小图里记下“离岸多远”，第二遍铺海和水纹、填陆地、描海岸线。

// 这两个放在匿名命名空间外面：用它们做参数的入口函数不然不导出，运行时找不到。
struct CoastTile {
    /// 这一块在屏幕上占的方框：左、上、右、下（点）。
    float4 box;
    /// 画面多大（点）。
    float2 view;
    /// 一块里的格子数。
    float grid;
    /// 线的一半有多粗（点）。
    float half_width;
    /// 一点有几个像素。
    float scale;
};

struct CoastInks {
    float4 sea, ripple, land, coast;
    /// 两道水纹：第一道离岸多远、一半多粗；第二道的。
    float4 rings;
    /// 两道水纹各有多浓：缩得很小时先淡掉外面一道，再淡掉里面一道。
    float2 strength;
};

namespace {
    // 两头分开乘再加：格子落在 0 和 grid 时正好是方框的边，相邻的两块不差一丝。
    float2 place(float2 cell, constant CoastTile &tile) {
        float2 t = cell / tile.grid;
        return tile.box.xy * (1 - t) + tile.box.zw * t;
    }

    float4 clip(float2 p, constant CoastTile &tile) {
        return float4(p.x / tile.view.x * 2 - 1, 1 - p.y / tile.view.y * 2, 0, 1);
    }

    float toSegment(float2 p, float2 a, float2 b) {
        float2 ap = p - a, ab = b - a;
        float t = saturate(dot(ap, ab) / max(dot(ab, ab), 1e-6));
        return length(ap - ab * t);
    }
}

struct CoastStroke {
    float4 position [[position]];
    float2 at;
    float2 a [[flat]];
    float2 b [[flat]];
    float half_width [[flat]];
    float scale [[flat]];
};

vertex CoastStroke coastStrokeVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                     const device ushort4 *segments [[buffer(0)]], constant CoastTile &tile [[buffer(1)]]) {
    ushort4 s = segments[iid];
    float2 a = place(float2(s.xy), tile), b = place(float2(s.zw), tile);
    float2 along = b - a;
    float len = length(along);
    along = len > 1e-4 ? along / len : float2(1, 0);
    float2 across = float2(-along.y, along.x);
    float reach = tile.half_width + 1 / tile.scale;
    float2 corner = float2((vid & 1) ? 1 : -1, (vid & 2) ? 1 : -1);
    float2 p = (corner.x > 0 ? b : a) + along * corner.x * reach + across * corner.y * reach;
    return { clip(p, tile), p, a, b, tile.half_width, tile.scale };
}

/// 离岸多远；和已经写进去的取近的（混合方式是取小）。
fragment float4 coastDistance(CoastStroke in [[stage_in]]) {
    return float4(toSegment(in.at, in.a, in.b), 0, 0, 0);
}

/// 海岸线。
fragment float4 coastStroke(CoastStroke in [[stage_in]], constant float4 &color [[buffer(0)]]) {
    float d = toSegment(in.at, in.a, in.b) - in.half_width;
    return float4(color.rgb, 1) * saturate(0.5 - d * in.scale);
}

/// 填陆地：每段边往下拉到块的底边，拉出的梯形在模板里翻转一次，翻了单数次的就是里面。
vertex float4 coastFillVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                              const device ushort4 *segments [[buffer(0)]], constant CoastTile &tile [[buffer(1)]]) {
    ushort4 s = segments[iid];
    float2 p = place(float2((vid & 1) ? s.zw : s.xy), tile);
    if (vid & 2) { p.y = tile.box.w; }
    return clip(p, tile);
}

struct CoastSheet {
    float4 position [[position]];
    float2 uv;
};

vertex CoastSheet coastSheetVertex(uint vid [[vertex_id]]) {
    float2 uv = float2((vid << 1) & 2, vid & 2);
    return { float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1), uv };
}

/// 海，和岸边的两道水纹。
fragment float4 coastSea(CoastSheet in [[stage_in]], texture2d<float> distance [[texture(0)]],
                         constant CoastInks &inks [[buffer(0)]], constant float &scale [[buffer(1)]]) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float d = distance.sample(smooth, in.uv).r;
    float far = saturate(0.5 - (abs(d - inks.rings.x) - inks.rings.y) * scale);
    float near = saturate(0.5 - (abs(d - inks.rings.z) - inks.rings.w) * scale);
    return float4(mix(inks.sea.rgb, inks.ripple.rgb, max(far * 0.8 * inks.strength.x, near * inks.strength.y)), 1);
}

fragment float4 coastFlat(CoastSheet in [[stage_in]], constant float4 &color [[buffer(0)]]) {
    return float4(color.rgb, 1);
}
