import CoreGraphics
import Foundation

/// 每天启动首页的和纸。不画长线：几十团很淡的云状厚薄，很密很短的细纤维（四分之一偏竖），零星几点楮皮屑；往边上淡出到纯底色（纸纹本身离边 30% 淡出，整张图再乘一层边缘蒙版）。
/// 底色不在这里画（启动屏的纯色、App 的纸色给）。随机数种子固定。两千多根线 Debug 下要画一秒多，App 里不画：图标脚本把它导出成 `LaunchPaper`（只有纸）和 `LaunchSeal`（纸、印、石头）两套 PNG。
/// 见 docs/seal-design.md“启动屏和开屏”。
nonisolated enum Washi {
    /// 纸面的范围（以屏幕中心为原点，pt）。启动图就是这么大：宽比支持的最小 iPhone（375 pt）窄一点，
    /// 启动屏按原尺寸居中时不会超出屏幕，也就不用管系统会不会缩放它；纸纹在边上已经淡到 0。
    static let halfWidth: CGFloat = 187
    static let halfHeight: CGFloat = 330
    static var size: CGSize { CGSize(width: 2 * halfWidth, height: 2 * halfHeight) }

    /// 原点在纸面中心，单位 pt，y 朝下。深色纸上同一套参数换成浅的米色，云晕和纤维都压淡，白色的几乎不画。
    static func draw(in cg: CGContext, dark: Bool) {
        let halfW = halfWidth, halfH = halfHeight
        var r = RNG(state: 20261218)
        func fade(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let d = max(abs(x) / halfW, abs(y) / halfH)
            return max(0, min(1, (1 - d) / 0.30))
        }
        // 深色纸：暖色换成浅的米色、透明度压到三成多，白色的压到一成以下。
        func tone(_ color: UInt32, _ alpha: CGFloat) -> (UInt32, CGFloat) {
            guard dark else { return (color, alpha) }
            return color == 0xFFFFFF ? (0xE8DFCF, alpha * 0.08) : (0xD8CAB0, alpha * 0.35)
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // 云状的厚薄：几十团很淡的暖色 / 白色晕，横向拉长
        for i in 0..<46 {
            let x = (r.next() * 2 - 1) * halfW * 0.9, y = (r.next() * 2 - 1) * halfH * 0.9, rad = 26 + r.next() * 60
            var (c, a) = tone(i % 2 == 0 ? 0xE9DDC4 : 0xFFFFFF, i % 2 == 0 ? 0.05 : 0.55)   // 暖色再浓就像污渍
            if dark { a *= 0.5 }          // 深色纸上一团团的亮比浅色纸上显眼，再压一半
            let g = CGGradient(colorsSpace: space, colors: [SealStone.col(c, a * fade(x, y)), SealStone.col(c, 0)] as CFArray, locations: [0, 1])!
            cg.saveGState()
            cg.translateBy(x: x, y: y)
            cg.scaleBy(x: 1.6, y: 1)
            cg.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rad, options: [])
            cg.restoreGState()
        }
        // 细纤维：很短、很密，四分之一偏竖
        for i in 0..<2600 {
            let x = (r.next() * 2 - 1) * halfW, y = (r.next() * 2 - 1) * halfH
            let len = 2.5 + r.next() * 7, a = (r.next() - 0.5) * 1.5 + (i % 4 == 0 ? .pi / 2 : 0), bend = (r.next() - 0.5) * 0.9
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x + cos(a + bend) * len, y: y + sin(a + bend) * len),
                           control: CGPoint(x: x + cos(a) * len * 0.5, y: y + sin(a) * len * 0.5))
            let light = i % 3 == 0
            let width = 0.35 + r.next() * 0.25
            let (c, al) = tone(light ? 0xFFFFFF : 0xC9B690, light ? 0.8 : 0.22 + r.next() * 0.14)
            SealStone.stroke(cg, p, c, width, al * fade(x, y))
        }
        // 楮皮屑：零星几点
        for _ in 0..<34 {
            let x = (r.next() * 2 - 1) * halfW, y = (r.next() * 2 - 1) * halfH, s = 0.7 + r.next() * 1.3, a = r.next() * .pi
            let (c, al) = tone(0x9C8257, 0.42)
            cg.saveGState()
            cg.translateBy(x: x, y: y)
            cg.rotate(by: a)
            SealStone.fill(cg, CGPath(ellipseIn: CGRect(x: 0, y: 0, width: s * 2.6, height: s * 0.8), transform: nil), c, al * fade(x, y))
            cg.restoreGState()
        }
    }

    /// 纸面画成透明底的位图，`size` 那么大（pt），每 pt `scale` 像素。超出范围的部分裁掉，启动图和 App 一样裁。
    static func image(scale: CGFloat, dark: Bool) -> CGImage? {
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        guard let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: scale, y: -scale)
        cg.translateBy(x: halfWidth, y: halfHeight)
        draw(in: cg, dark: dark)
        fadeEdges(cg, width: width, height: height)
        return cg.makeImage()
    }

    /// 整张纸面最后再乘一层边缘蒙版：四边各在最外 30% 里 smoothstep 淡到 0，最外一圈像素 alpha 为 0。
    /// 云晕半径比边上留的余量大，不这样在图边会被硬裁出一条竖边。
    private static func fadeEdges(_ cg: CGContext, width: Int, height: Int) {
        guard let data = cg.data else { return }
        let bytes = data.bindMemory(to: UInt8.self, capacity: cg.bytesPerRow * height)
        func ramp(_ i: Int, _ n: Int) -> CGFloat {
            let band = CGFloat(n) * 0.30
            let t = min(1, CGFloat(min(i, n - 1 - i)) / band)
            return t * t * (3 - 2 * t)
        }
        let columns = (0..<width).map { ramp($0, width) }
        for y in 0..<height {
            let row = ramp(y, height)
            let base = y * cg.bytesPerRow
            for x in 0..<width {
                let m = row * columns[x]
                guard m < 1 else { continue }
                for k in 0..<4 {     // 预乘 alpha：四个通道一起乘
                    let i = base + x * 4 + k
                    bytes[i] = UInt8((CGFloat(bytes[i]) * m).rounded())
                }
            }
        }
    }

    private struct RNG {
        var state: UInt64
        mutating func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
        }
    }
}
