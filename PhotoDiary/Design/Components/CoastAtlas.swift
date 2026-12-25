import Foundation
import Metal
import simd

/// 自绘地图的海岸线（`Resources/Map/coast.bin`，Natural Earth 1:10m 的陆地和湖泊，做法见 `Tools/MapData/README.md`）。
///
/// 世界是网页墨卡托的一个方块，切成四叉树：第 z 级横竖各 2^z 块，每一级按自己的精度抽稀过。
/// 用到哪一块才解开哪一块，解开后是一段一段的线段，直接给显卡。
nonisolated final class CoastAtlas: Sendable {
    /// 一块在屏幕上最小多大（点）；大到两倍就换下一级。和 `make-coast.py` 里的 SPAN 一致。
    static let span: Double = 384

    struct Key: Hashable { let z: Int, x: Int, y: Int }

    /// 一块里的线段（两头的坐标都是格子），陆地的在前、湖的在后；各自描线的排在前头，块边上裁出来的不描。
    /// 最前面的 `rippled` 段岸外画水纹：小岛只画岛，套两圈像靶子。
    struct Segments: Sendable {
        var all: [SIMD4<UInt16>] = []
        var rippled = 0, landStroked = 0, land = 0, lakeStroked = 0
        var lake: Int { all.count - land }
    }

    private struct Level { let grid: Int; let tiles: [UInt32: Range<Int>] }
    private let levels: [Level]
    private let bytes: Data

    var deepest: Int { levels.count - 1 }
    func grid(_ z: Int) -> Int { levels[z].grid }

    /// 解开要一百来毫秒，在后台做；只做一次。
    static let shared = Task.detached(priority: .userInitiated) { CoastAtlas(url: Bundle.main.url(forResource: "coast", withExtension: "bin")) }

    init?(url: URL?) {
        guard let url, let file = try? Data(contentsOf: url), file.count > 4,
              let raw = try? (file.dropFirst(4) as NSData).decompressed(using: .lzma) as Data else { return nil }
        var levels: [Level] = []
        let ok = raw.withUnsafeBytes { p -> Bool in
            guard p.count > 5, p.prefix(4).elementsEqual("COA2".utf8) else { return false }
            func u16(_ at: Int) -> Int { Int(p.loadUnaligned(fromByteOffset: at, as: UInt16.self)) }
            let count = Int(p[4])
            var at = 5, sizes: [(grid: Int, tiles: Int)] = []
            for _ in 0..<count { sizes.append((u16(at), Int(p.loadUnaligned(fromByteOffset: at + 2, as: UInt32.self)))); at += 6 }
            var start = at + sizes.reduce(0) { $0 + $1.tiles } * 6
            for size in sizes {
                var tiles: [UInt32: Range<Int>] = [:]
                tiles.reserveCapacity(size.tiles)
                for _ in 0..<size.tiles {
                    let length = u16(at + 4)
                    tiles[UInt32(u16(at)) << 16 | UInt32(u16(at + 2))] = start..<start + length
                    start += length
                    at += 6
                }
                levels.append(Level(grid: size.grid, tiles: tiles))
            }
            return start == p.count
        }
        guard ok else { return nil }
        self.levels = levels
        bytes = raw
    }

    /// 全是海的块是 nil。
    func segments(_ key: Key) -> Segments? {
        guard let range = levels[key.z].tiles[UInt32(key.x) << 16 | UInt32(key.y)] else { return nil }
        let grid = levels[key.z].grid
        // 短到这么多格的边不修圆，本来就看不出角（大约两点）。
        let rounded = grid / 384
        var landLine: [SIMD4<UInt16>] = [], isletLine: [SIMD4<UInt16>] = [], landCut: [SIMD4<UInt16>] = [], lakeLine: [SIMD4<UInt16>] = [], lakeCut: [SIMD4<UInt16>] = []
        bytes.withUnsafeBytes { p in
            var at = range.lowerBound
            func varint() -> Int {
                var v = 0, shift = 0
                while true {
                    let b = Int(p[at]); at += 1
                    v |= (b & 127) << shift
                    if b < 128 { return v }
                    shift += 7
                }
            }
            func delta() -> Int { let v = varint(); return v & 1 == 0 ? v >> 1 : -((v + 1) >> 1) }
            for _ in 0..<varint() {
                let head = varint(), count = head >> 2, lake = head & 1 == 1, islet = head & 2 == 2
                var x = 0, y = 0, ring: [SIMD2<Int>] = []
                ring.reserveCapacity(count)
                for _ in 0..<count {
                    x += delta()
                    y += delta()
                    ring.append(SIMD2(x, y))
                }
                func add(_ a: SIMD2<Int>, _ b: SIMD2<Int>, cut: Bool) {
                    guard a != b else { return }
                    let segment = SIMD4(UInt16(a.x), UInt16(a.y), UInt16(b.x), UInt16(b.y))
                    switch (lake, cut) {
                    case (false, false): if islet { isletLine.append(segment) } else { landLine.append(segment) }
                    case (false, true): landCut.append(segment)
                    case (true, false): lakeLine.append(segment)
                    case (true, true): lakeCut.append(segment)
                    }
                }
                // 沿着块的边走的是裁出来的，不是岸。
                let cuts = ring.indices.map { i in
                    let a = ring[i], b = ring[i + 1 == count ? 0 : i + 1]
                    return (a.x == b.x && (a.x == 0 || a.x == grid)) || (a.y == b.y && (a.y == 0 || a.y == grid))
                }
                // 岸上的拐角用一小段弧代替，像手画的线；块边上的点不动，和隔壁那块接得上。
                var last: SIMD2<Int>?, start: SIMD2<Int>?
                for i in ring.indices {
                    let before = cuts[i == 0 ? count - 1 : i - 1], here = ring[i]
                    var arc = [here]
                    if !before, !cuts[i] {
                        let a = ring[i == 0 ? count - 1 : i - 1], b = ring[i + 1 == count ? 0 : i + 1]
                        if max(abs(a.x - here.x), abs(a.y - here.y)) > rounded, max(abs(b.x - here.x), abs(b.y - here.y)) > rounded {
                            // 控制点是拐角，两头在两条边的四成处，取三段。
                            let p = SIMD2<Double>(Double(here.x), Double(here.y)), u = SIMD2(Double(a.x), Double(a.y)), v = SIMD2(Double(b.x), Double(b.y))
                            let from = p + (u - p) * 0.4, to = p + (v - p) * 0.4
                            arc = [0, 1.0 / 3, 2.0 / 3, 1].map { t in
                                let q = from * ((1 - t) * (1 - t)) + p * (2 * t * (1 - t)) + to * (t * t)
                                return SIMD2(Int(q.x.rounded()), Int(q.y.rounded()))
                            }
                        }
                    }
                    if let last { add(last, arc[0], cut: before) } else { start = arc[0] }
                    for (a, b) in zip(arc, arc.dropFirst()) { add(a, b, cut: false) }
                    last = arc[arc.count - 1]
                }
                if let last, let start { add(last, start, cut: cuts[count - 1]) }
            }
        }
        let stroked = landLine.count + isletLine.count
        return Segments(all: landLine + isletLine + landCut + lakeLine + lakeCut, rippled: landLine.count, landStroked: stroked, land: stroked + landCut.count, lakeStroked: lakeLine.count)
    }
}
