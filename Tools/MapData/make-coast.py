#!/usr/bin/env python3
"""把 Natural Earth 的陆地、湖泊（GeoJSON）压成 App 里自绘地图用的 coast.bin。

用法：python3 -I make-coast.py <ne_10m_land.geojson> <ne_10m_lakes.geojson> <coast.bin>

网页墨卡托的方形世界切成四叉树，第 z 级横竖各 2^z 块。每一级先按那一级的精度抽稀，再按块裁开；
块里的坐标是 0...2048（最细的一级 4096）的整数。App 里一块在屏幕上是 SPAN...SPAN*2 点大，所以一级的误差始终不到一点。

格式（小端）：
  "COA2" | u8 级数 | 每级 { u16 格子数, u32 块数 } | 每块 { u16 x, u16 y, u16 字节数 } | 各块的数据，一块接一块
  一块：varint 圈数，每圈 { varint (点数 << 2 | 是小岛 << 1 | 是湖), 然后每点 zigzag varint 的 dx, dy }，第一点相对 (0, 0)，不重复收尾的点。
  整个文件用 xz（Apple 的 COMPRESSION_LZMA）压过，前面 4 字节是解开后的长度。
"""
import json, lzma, math, struct, sys

LEVELS = 8            # 0...7
GRID = 2048           # 一块里的格子数
GRID_FINEST = 4096    # 最细的一级会放大到快两倍，格子也细一倍
SPAN = 384            # 一块在屏幕上最小多大（点），和 CoastAtlas.swift 的一致
TOLERANCE = 1.0      # 抽稀允许偏多少（点，按一块最大的时候算）
TOLERANCE_FINEST = 0.85 # 最细的一级后面没有更细的了，会一直放大到苹果底图出现
MIN_LAND = 2.2        # 比这还小的岛不要（点，面积开方）
MIN_LAKE = 8.0        # 比这还小的湖不要
# 最细的一级不再丢小岛：放大到苹果底图出现之前一直用它。
MIN_LAND_FINEST = 1.4
# 比这还小的岛只画岛，岸外不画水纹：小岛套两圈像靶子。
SMALL_ISLAND = 18.0
LIMIT = 85.05112878


def project(ring):
    """经纬度 → 0...1 的世界坐标，去掉重复的收尾点。"""
    out = []
    for p in ring:
        lon, lat = float(p[0]), max(-LIMIT, min(LIMIT, float(p[1])))
        s = math.sin(math.radians(lat))
        q = ((lon + 180) / 360, 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi))
        if not out or q != out[-1]:
            out.append(q)
    if len(out) > 1 and out[0] == out[-1]:
        out.pop()
    return out


def area(points):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))) / 2


def simplify(points, eps):
    """Douglas–Peucker，闭合的圈从最远的两点劈开。"""
    n = len(points)
    if n < 5:
        return points
    ax, ay = points[0]
    far = max(range(n), key=lambda i: (points[i][0] - ax) ** 2 + (points[i][1] - ay) ** 2)
    ring = points + [points[0]]
    keep = bytearray(n + 1)
    keep[0] = keep[far] = keep[n] = 1
    stack, eps2 = [(0, far), (far, n)], eps * eps
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        x0, y0 = ring[a]
        dx, dy = ring[b][0] - x0, ring[b][1] - y0
        length = dx * dx + dy * dy
        best, at = eps2, -1
        for i in range(a + 1, b):
            px, py = ring[i][0] - x0, ring[i][1] - y0
            t = 0.0 if length == 0 else max(0.0, min(1.0, (px * dx + py * dy) / length))
            ex, ey = px - t * dx, py - t * dy
            d = ex * ex + ey * ey
            if d > best:
                best, at = d, i
        if at >= 0:
            keep[at] = 1
            stack += [(a, at), (at, b)]
    return [ring[i] for i in range(n) if keep[i]]


def clip(points, axis, limit, above):
    """Sutherland–Hodgman 裁一条边。"""
    out = []
    prev = points[-1]
    pin = prev[axis] >= limit if above else prev[axis] <= limit
    for cur in points:
        cin = cur[axis] >= limit if above else cur[axis] <= limit
        if cin != pin:
            # 两边的块从同一个方向算交点，落在同一个地方。
            a, b = (prev, cur) if prev < cur else (cur, prev)
            t = (limit - a[axis]) / (b[axis] - a[axis])
            other = a[1 - axis] + t * (b[1 - axis] - a[1 - axis])
            out.append((limit, other) if axis == 0 else (other, limit))
        if cin:
            out.append(cur)
        prev, pin = cur, cin
    return out


def split(points, z, x, y, level, emit):
    """一层一层往下四分，直到要的那一级。"""
    if len(points) < 3:
        return
    size = 1 / (1 << z)
    x0, y0 = min(p[0] for p in points), min(p[1] for p in points)
    x1, y1 = max(p[0] for p in points), max(p[1] for p in points)
    if z == level:
        emit(x, y, points)
        return
    mx, my = (x + 0.5) * size, (y + 0.5) * size
    for i in (0, 1):
        if (i == 0 and x0 >= mx) or (i == 1 and x1 <= mx):
            continue
        half = points if (x1 <= mx if i == 0 else x0 >= mx) else clip(points, 0, mx, i == 1)
        if len(half) < 3:
            continue
        for j in (0, 1):
            if (j == 0 and y0 >= my) or (j == 1 and y1 <= my):
                continue
            part = half if (y1 <= my if j == 0 else y0 >= my) else clip(half, 1, my, j == 1)
            split(part, z + 1, x * 2 + i, y * 2 + j, level, emit)


def varint(out, v):
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    out.append(v)


def zigzag(v):
    return v << 1 if v >= 0 else (-v << 1) - 1


def main(land_path, lakes_path, out_path):
    rings = []
    for path, lake in ((land_path, 0), (lakes_path, 1)):
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for feature in data["features"]:
            g = feature.get("geometry") or {}
            polygons = {"Polygon": [g.get("coordinates")], "MultiPolygon": g.get("coordinates")}.get(g.get("type"), [])
            for polygon in polygons:
                for ring in polygon:
                    points = project(ring)
                    if len(points) >= 3:
                        rings.append((points, lake, area(points) ** 0.5))
    print(len(rings), "圈", sum(len(p) for p, _, _ in rings), "点")

    head, blobs, levels = bytearray(b"COA2"), bytearray(), []
    for z in range(LEVELS):
        world = (1 << z) * SPAN * 2
        eps, tiles, count = (TOLERANCE_FINEST if z == LEVELS - 1 else TOLERANCE) / world, {}, 0
        grid = GRID_FINEST if z == LEVELS - 1 else GRID
        for points, lake, big in rings:
            least = MIN_LAKE if lake else MIN_LAND_FINEST if z == LEVELS - 1 else MIN_LAND
            if big * world / 1.5 < least:
                continue
            simple = simplify(points, eps)
            if len(simple) < 3:
                continue

            small = not lake and big * world / 1.5 < SMALL_ISLAND

            def emit(x, y, part):
                scale, local = (1 << z) * grid, []
                for px, py in part:
                    q = (min(grid, max(0, round(px * scale - x * grid))), min(grid, max(0, round(py * scale - y * grid))))
                    if not local or q != local[-1]:
                        local.append(q)
                if len(local) > 1 and local[0] == local[-1]:
                    local.pop()
                if len(local) >= 3:
                    tiles.setdefault((y, x), []).append((local, 2 if small else lake))

            split(simple, 0, 0, 0, z, emit)
        index, start = [], len(blobs)
        for (y, x), parts in sorted(tiles.items()):
            blob = bytearray()
            varint(blob, len(parts))
            for local, kind in parts:
                varint(blob, len(local) << 2 | kind)
                px = py = 0
                for qx, qy in local:
                    varint(blob, zigzag(qx - px))
                    varint(blob, zigzag(qy - py))
                    px, py = qx, qy
                count += len(local)
            index.append((x, y, len(blob)))
            blobs += blob
        levels.append(index)
        most = max((n for _, _, n in index), default=0)
        print(f"第 {z} 级：{len(index)} 块，{count} 点，{(len(blobs) - start) / 1024:.0f} KB，最大一块 {most / 1024:.0f} KB")

    head.append(LEVELS)
    for z, index in enumerate(levels):
        head += struct.pack("<HI", GRID_FINEST if z == LEVELS - 1 else GRID, len(index))
    for index in levels:
        for item in index:
            head += struct.pack("<HHH", *item)
    raw = bytes(head + blobs)
    packed = lzma.compress(raw, preset=9 | lzma.PRESET_EXTREME)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<I", len(raw)) + packed)
    print(f"解开 {len(raw) / 1024:.0f} KB，文件 {(len(packed) + 4) / 1024:.0f} KB")


if __name__ == "__main__":
    main(*sys.argv[1:4])
