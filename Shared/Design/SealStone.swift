import CoreGraphics
import Foundation

/// 印石：一方田黄的素方章。竖长的方柱斜看三个面；正面有上下、左右两层深浅，几条石纹，左上角刻着边款“丙午冬”，
/// 棱上一道亮，底下一截沾着印泥。见 docs/seal-design.md“印石怎么画”。
/// 同一份代码画进 App（先画成位图缓存，见 `SealStone.image`），也由图标脚本画进启动屏的 PNG。
///
/// 单位是印面边长：印蜕方块是 (0, 0)–(1, 1)，y 朝下。按到底时正面比印蜕每边宽 0.01，把印蜕完整盖住。
nonisolated enum SealStone {
    // MARK: - 几何

    /// 柱身高。
    static let columnHeight: CGFloat = 1.90
    /// 正面：x −0.01…1.01，y `top`…1.01。
    static let left: CGFloat = -0.01, right: CGFloat = 1.01, bottom: CGFloat = 1.01
    static var top: CGFloat { bottom - columnHeight }
    /// 斜投影：侧面、顶面往右 0.20、往上 0.13。
    static let dx: CGFloat = 0.20, dy: CGFloat = 0.13

    /// lift 0 时整块石头（三个面连棱上的亮线）的范围，留一点余量。位图缓存按它画。
    static var outline: CGRect { CGRect(x: left - 0.01, y: top - dy - 0.01, width: right + dx - left + 0.02, height: bottom - top + dy + 0.02) }

    // MARK: - 抬起

    /// 抬到最高时上移的量：lift 1 时石头底边刚离开印蜕的上沿。
    static let liftRise: CGFloat = 0.96
    /// 抬到最高时以底边中点为轴放大到的倍数。
    static let liftGrow: CGFloat = 0.04
    /// 抬到最高时绕底边中点转的角度（弧度；y 朝下的坐标里负数是逆时针，石头顶往左倒，像手里拿着）。
    static let liftTilt: CGFloat = -5 * .pi / 180

    /// lift 时石头的变换（单位坐标）：以底边中点 (0.5, 1) 为轴放大到 `1 + liftGrow·l`、转 `liftTilt·l`，再整体上移 `liftRise·l`。
    static func transform(lift: CGFloat) -> CGAffineTransform {
        let l = min(max(lift, 0), 1)
        let grow = 1 + liftGrow * l
        return CGAffineTransform(translationX: -0.5, y: -1)
            .concatenating(CGAffineTransform(scaleX: grow, y: grow))
            .concatenating(CGAffineTransform(rotationAngle: liftTilt * l))
            .concatenating(CGAffineTransform(translationX: 0.5, y: 1 - liftRise * l))
    }

    /// 外轮廓的六个角（lift 0）：正面左下、左上，顶面左后、右后，侧面右下，正面右下。
    private static var silhouette: [CGPoint] {
        [P(left, bottom), P(left, top), P(left + dx, top - dy), P(right + dx, top - dy), P(right + dx, bottom - dy), P(right, bottom)]
    }

    /// 抬到 `lift` 时石头的范围（单位坐标），外面留 0.01 给描边和抗锯齿。
    static func bounds(lift: CGFloat) -> CGRect {
        let t = transform(lift: lift)
        let points = silhouette.map { $0.applying(t) }
        let xs = points.map(\.x), ys = points.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!).insetBy(dx: -0.01, dy: -0.01)
    }

    /// 画到 `maxLift` 为止需要的范围，以印蜕中心对称（上下左右都对称，哪怕下面是空的）：
    /// SwiftUI 里和印蜕叠放靠中心对齐。宽高取整到偶数个点。坐标同 `draw`：印蜕方块是 (0, 0, side, side)，y 朝下。
    static func canvas(side: CGFloat, maxLift: CGFloat = 1) -> CGRect {
        let m = min(max(maxLift, 0), 1)
        var halfWidth: CGFloat = 0, halfHeight: CGFloat = 0
        // 0…maxLift 之间取样（转角时两端不一定是最远的）。
        for i in 0...40 {
            let b = bounds(lift: m * CGFloat(i) / 40)
            halfWidth = max(halfWidth, 0.5 - b.minX, b.maxX - 0.5)
            halfHeight = max(halfHeight, 0.5 - b.minY, b.maxY - 0.5)
        }
        let w = (halfWidth * side).rounded(.up), h = (halfHeight * side).rounded(.up)
        return CGRect(x: side / 2 - w, y: side / 2 - h, width: 2 * w, height: 2 * h)
    }

    // MARK: - 每天启动的首页

    /// 首页（印已盖好、石头在 lift 1）“石头 + 印”整组的范围，单位坐标。
    static var homeGroup: CGRect { bounds(lift: 1).union(CGRect(x: 0, y: 0, width: 1, height: 1)) }

    /// 首页整组的中心对屏幕中心：印蜕中心在屏幕中心下方这么多（单位 S）。
    static var homeDrop: CGFloat { 0.5 - homeGroup.midY }

    /// 首页上印蜕中心在屏幕中心下方多少 pt，取整到整点：启动图和 App 用同一个数，印落在同一个像素上。
    static func homeOffset(side: CGFloat) -> CGFloat { (homeDrop * side).rounded() }

    // MARK: - 画

    /// `lift` 0 是按在纸上（正面把印蜕完整盖住），1 是首页上刚抬起的位置。深色模式不换色（`dark` 留着给调用方统一传）。
    /// 路径多、带渐变：App 里别每帧调它，用 `image(side:scale:)` 画一次的位图。
    static func draw(in cg: CGContext, side s: CGFloat, lift: CGFloat, dark: Bool) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.scaleBy(x: s, y: s)
        cg.concatenate(transform(lift: lift))
        drawStone(cg)
    }

    /// lift 0 的石头画成位图，覆盖 `outline` 的范围（印面边长 `side` pt，每 pt `scale` 像素）。
    /// 位图的左上角是 `outline` 的左上角；`y` 朝下画好，CGImage 照常是正的。
    static func image(side: CGFloat, scale: CGFloat) -> CGImage? {
        let width = Int((outline.width * side * scale).rounded(.up)), height = Int((outline.height * side * scale).rounded(.up))
        guard width > 0, height > 0,
              let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: 1, y: -1)
        cg.scaleBy(x: side * scale, y: side * scale)
        cg.translateBy(x: -outline.minX, y: -outline.minY)
        drawStone(cg)
        return cg.makeImage()
    }

    private static func drawStone(_ cg: CGContext) {
        drawColumn(cg)
    }

    // MARK: - 柱身

    // 田黄的中间色、刻线；印泥
    private static let cMid: UInt32 = 0xE8A04E, cLine: UInt32 = 0x7A3A18
    private static let cInk: UInt32 = 0xD4321F, cInkDark: UInt32 = 0xA82417, cInkLight: UInt32 = 0xE85A40

    private static func drawColumn(_ cg: CGContext) {
        let T = top, L = left, R = right, B = bottom
        let front = poly([P(L, T), P(R, T), P(R, B), P(L, B)])
        let side = poly([P(R, T), P(R + dx, T - dy), P(R + dx, B - dy), P(R, B)])
        let topFace = poly([P(L, T), P(L + dx, T - dy), P(R + dx, T - dy), P(R, T)])
        // 侧面
        gradient(cg, side, [(0, 0xCE8140), (0.75, 0xBE6F34), (1, 0xB06430)], from: P(R, T), to: P(R, B))
        // 正面：上亮下深，左边再亮一点
        gradient(cg, front, [(0, 0xF0B366), (0.55, cMid), (1, 0xDF9443)], from: P(L, T), to: P(L, B))
        clipped(cg, front) {
            // 左亮右暗的一层薄的
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                               colors: [col(0xFFF0C8, 0.30), col(0xFFF0C8, 0.0), col(0x8A4A1E, 0.10)] as CFArray, locations: [0, 0.45, 1])!
            gradient(cg, front, [(0, 0xF0B366), (0.55, cMid), (1, 0xDF9443)], from: P(L, T), to: P(L, B))
            cg.drawLinearGradient(g, start: P(L, 0), end: P(R, 0), options: [])
            // 石纹：几条半透明的斜纹
            let veins: [([CGPoint], CGFloat, UInt32, CGFloat)] = [
                ([P(-0.05, -0.20), P(0.25, -0.02), P(0.55, 0.10), P(1.05, 0.42)], 0.050, 0xFFE9BE, 0.22),
                ([P(-0.05, 0.02), P(0.30, 0.16), P(0.62, 0.36), P(1.05, 0.52)], 0.018, 0xFFE9BE, 0.30),
                ([P(0.30, T - 0.02), P(0.42, -0.30), P(0.70, -0.12), P(1.05, 0.05)], 0.028, 0xB96A2C, 0.16),
                ([P(-0.05, 0.46), P(0.22, 0.50), P(0.52, 0.66), P(0.80, 0.84)], 0.012, 0xB96A2C, 0.20),
                ([P(0.55, T), P(0.66, -0.36), P(0.90, -0.26), P(1.05, -0.24)], 0.010, 0xFFE9BE, 0.35),
            ]
            for v in veins { stroke(cg, smooth(v.0, closed: false), v.2, v.1, v.3) }
        }
        // 边款：正面左上一列刻字“丙午冬”（手写的折线），刻口带一道亮边
        clipped(cg, front) {
            let x0: CGFloat = 0.085, y0: CGFloat = T + 0.12, cell: CGFloat = 0.105
            let glyphs: [[[CGPoint]]] = [
                // 丙
                [[P(0.0, 0.06), P(1.0, 0.06)], [P(0.12, 0.34), P(0.12, 1.0)], [P(0.12, 0.34), P(0.88, 0.34), P(0.88, 0.94), P(0.76, 0.98)],
                 [P(0.5, 0.06), P(0.5, 0.52), P(0.28, 0.80)], [P(0.5, 0.52), P(0.72, 0.80)]],
                // 午
                [[P(0.34, 0.0), P(0.12, 0.30)], [P(0.24, 0.22), P(0.92, 0.22)], [P(0.0, 0.58), P(1.0, 0.58)], [P(0.5, 0.22), P(0.5, 1.0)]],
                // 冬
                [[P(0.42, 0.0), P(0.14, 0.36)], [P(0.36, 0.13), P(0.76, 0.13), P(0.12, 0.66)], [P(0.42, 0.33), P(0.94, 0.66)],
                 [P(0.42, 0.70), P(0.60, 0.78)], [P(0.36, 0.90), P(0.62, 1.0)]],
            ]
            for (i, g) in glyphs.enumerated() {
                for s in g {
                    let p = CGMutablePath()
                    p.addLines(between: s.map { P(x0 + $0.x * cell * 0.82, y0 + CGFloat(i) * cell * 1.32 + $0.y * cell) })
                    var t = CGAffineTransform(translationX: 0.006, y: 0.006)
                    stroke(cg, p.copy(using: &t)!, 0xFFF0C8, 0.011, 0.55)   // 刻口的亮边
                    stroke(cg, p, cLine, 0.012, 0.80)
                }
            }
        }
        // 印泥：正面一截，上沿不齐，往上蹭了几处
        clipped(cg, front) {
            let h: CGFloat = 0.19, b = B - h
            let band = CGMutablePath()
            band.move(to: P(L - 0.05, B + 0.05)); band.addLine(to: P(L - 0.05, b + 0.01))
            band.addCurve(to: P(0.22, b - 0.015), control1: P(0.04, b + 0.02), control2: P(0.12, b - 0.035))
            band.addCurve(to: P(0.48, b + 0.012), control1: P(0.32, b + 0.005), control2: P(0.38, b + 0.03))
            band.addCurve(to: P(0.74, b - 0.02), control1: P(0.58, b - 0.006), control2: P(0.64, b - 0.045))
            band.addCurve(to: P(R + 0.05, b + 0.0), control1: P(0.86, b + 0.008), control2: P(0.94, b + 0.02))
            band.addLine(to: P(R + 0.05, B + 0.05)); band.closeSubpath()
            gradient(cg, band, [(0, cInkLight), (0.35, cInk), (1, cInkDark)], from: P(0, b - 0.04), to: P(0, B))
            // 蹭上去的几点
            for (x, y, r) in [(0.16, b - 0.05, 0.016), (0.20, b - 0.085, 0.009), (0.70, b - 0.06, 0.013), (0.90, b - 0.035, 0.010),
                              (0.42, b - 0.03, 0.008)] as [(CGFloat, CGFloat, CGFloat)] {
                fill(cg, CGPath(ellipseIn: CGRect(x: x - r, y: y - r * 1.5, width: 2 * r, height: 3 * r), transform: nil), cInk, 0.85)
            }
            // 印泥上的一道亮
            stroke(cg, smooth([P(0.06, b + 0.05), P(0.3, b + 0.04), P(0.6, b + 0.06), P(0.94, b + 0.045)], closed: false), 0xFF8A70, 0.012, 0.5)
        }
        clipped(cg, side) {
            let h: CGFloat = 0.19
            fill(cg, poly([P(R, B - h), P(R + dx, B - h - dy - 0.02), P(R + dx, B + 0.1), P(R, B + 0.1)]), 0x9A2114)
        }
        // 顶面
        gradient(cg, topFace, [(0, 0xF8D596), (1, 0xF1BE72)], from: P(L, T - dy), to: P(R + dx, T))
        // 棱：正面上沿和左右两条棱的亮线，倒角的感觉
        stroke(cg, line([P(L, T + 0.008), P(R - 0.004, T + 0.008)]), 0xFFF0C8, 0.014, 0.75)
        stroke(cg, line([P(R - 0.005, T + 0.01), P(R - 0.005, B - 0.2)]), 0xFFE9BE, 0.010, 0.55)
        stroke(cg, line([P(L + 0.006, T + 0.01), P(L + 0.006, B - 0.2)]), 0xFFF0C8, 0.008, 0.35)
    }
}

// MARK: - 画图的小工具（印石、和纸共用）

/// 小工具都挂在这里，免得和别的文件里的同名函数撞上。
nonisolated extension SealStone {
    static func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    static func col(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
    }

    /// 过一串点的光滑曲线（Catmull-Rom）。
    static func smooth(_ pts: [CGPoint], closed: Bool = true, tension: CGFloat = 0.5) -> CGPath {
        let p = CGMutablePath(), n = pts.count
        func at(_ i: Int) -> CGPoint { closed ? pts[(i % n + n) % n] : pts[min(max(i, 0), n - 1)] }
        p.move(to: pts[0])
        for i in 0..<(closed ? n : n - 1) {
            let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2)
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) * tension / 3, y: p1.y + (p2.y - p0.y) * tension / 3)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) * tension / 3, y: p2.y - (p3.y - p1.y) * tension / 3)
            p.addCurve(to: p2, control1: c1, control2: c2)
        }
        if closed { p.closeSubpath() }
        return p
    }

    static func poly(_ pts: [CGPoint]) -> CGPath { let p = CGMutablePath(); p.addLines(between: pts); p.closeSubpath(); return p }
    static func line(_ pts: [CGPoint]) -> CGPath { let p = CGMutablePath(); p.addLines(between: pts); return p }
    static func fill(_ cg: CGContext, _ p: CGPath, _ c: UInt32, _ a: CGFloat = 1) {
        cg.addPath(p); cg.setFillColor(col(c, a)); cg.fillPath()
    }

    static func stroke(_ cg: CGContext, _ p: CGPath, _ c: UInt32, _ w: CGFloat, _ a: CGFloat = 1) {
        cg.addPath(p); cg.setStrokeColor(col(c, a)); cg.setLineWidth(w); cg.setLineCap(.round); cg.setLineJoin(.round); cg.strokePath()
    }

    static func clipped(_ cg: CGContext, _ clip: CGPath, _ body: () -> Void) {
        cg.saveGState(); cg.addPath(clip); cg.clip(); body(); cg.restoreGState()
    }

    static func gradient(_ cg: CGContext, _ clip: CGPath, _ stops: [(CGFloat, UInt32)], from: CGPoint, to: CGPoint) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map { col($0.1) } as CFArray,
                           locations: stops.map { $0.0 })!
        clipped(cg, clip) { cg.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    }
}

/// `SealStone.image` 的缓存：按印面边长和每 pt 像素数各画一次。线程安全，后台可以先画好。
nonisolated final class SealStoneCache: @unchecked Sendable {
    static let shared = SealStoneCache()
    private let lock = NSLock()
    private var images: [Key: CGImage] = [:]

    private struct Key: Hashable {
        var side: CGFloat
        var scale: CGFloat
    }

    /// 位图每 pt 的像素：屏幕的 1.5 倍，石头放大到 1.04 × 1.16、转过角度以后也不糊。
    static func pixelScale(display: CGFloat) -> CGFloat { display * 1.5 }

    func image(side: CGFloat, displayScale: CGFloat) -> CGImage? {
        let key = Key(side: side, scale: Self.pixelScale(display: displayScale))
        lock.lock()
        if let image = images[key] { lock.unlock(); return image }
        lock.unlock()
        guard let image = SealStone.image(side: key.side, scale: key.scale) else { return nil }
        lock.lock()
        images[key] = image
        lock.unlock()
        return image
    }
}
