import Foundation
import CoreGraphics
import CoreText
import ImageIO
import SealKit
import UniformTypeIdentifiers

/// 从仓库根目录执行 Tools/AppIcon/generate.sh，与 App 一起编译同一份图形（SealKit 的印）。
/// `generate.sh --preview <目录>` 另外输出样张，改动图标、印章以后先看样张。
@main
enum IconGenerator {
    static func main() throws {
        let assets = "PhotoDiary/Assets.xcassets"
        let icons = "\(assets)/AppIcon.appiconset"
        for (suffix, palette) in [("", MarkPalette.light), ("-dark", .dark), ("-tinted", .tinted)] {
            let data = try png(icon(size: 1024, palette: palette))
            try data.write(to: URL(filePath: "\(icons)/icon\(suffix).png"))
            if suffix.isEmpty {
                try data.write(to: URL(filePath: "PhotoDiaryWatch/Assets.xcassets/AppIcon.appiconset/icon.png"))
                try png(icon(size: 512, palette: palette)).write(to: URL(filePath: "docs/screenshots/icon.png"))
            }
            guard suffix != "-tinted" else { continue }
            for scale in 2...3 {
                let path = "\(assets)/LaunchMark.imageset/seal\(suffix)@\(scale)x.png"
                try png(launchSeal(scale: CGFloat(scale), dark: palette == .dark)).write(to: URL(filePath: path))
            }
        }
        try Data(launchContents.utf8).write(to: URL(filePath: "\(assets)/LaunchMark.imageset/Contents.json"))
        let shortcut = "\(assets)/ShortcutSeal.imageset"
        for scale in 2...3 {
            try png(shortcutSeal(scale: CGFloat(scale))).write(to: URL(filePath: "\(shortcut)/seal@\(scale)x.png"))
        }
        try Data(shortcutContents.utf8).write(to: URL(filePath: "\(shortcut)/Contents.json"))
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--preview"), flag + 1 < arguments.count {
            try Preview.write(to: URL(filePath: arguments[flag + 1], directoryHint: .isDirectory))
        }
    }

    // MARK: - 图标

    /// 邮票的配色。
    struct Stamp {
        var paper: UInt32, paperEdge: UInt32, hole: UInt32, line: UInt32
        var sky: [(CGFloat, UInt32)], haze: UInt32
        var peak: (top: UInt32, bottom: UInt32), snow: UInt32, snowShade: UInt32
        var ridges: [UInt32], water: (top: UInt32, bottom: UInt32), glint: UInt32, ink: UInt32

        static let day = Stamp(paper: 0xFDFBF6, paperEdge: 0xF1ECE2, hole: 0xCFC9BD, line: 0x1F4A73,
                               sky: [(0, 0x245A8E), (0.45, 0x5C9CCB), (0.78, 0xF3D3AE), (1, 0xF8E3C6)], haze: 0xFFFFFF,
                               peak: (0x2C5F90, 0x5A8FBD), snow: 0xFFFFFF, snowShade: 0xD7E6F3,
                               ridges: [0x4E86B4, 0x2F6895, 0x1C4870], water: (0x3D79A8, 0x1F4F7A), glint: 0xF8E3C6, ink: 0xFFFFFF)
        static let night = Stamp(paper: 0x2B2B2E, paperEdge: 0x222225, hole: 0x000000, line: 0x8FB4D6,
                                 sky: [(0, 0x0B1A2E), (0.5, 0x163553), (0.82, 0x3A5F86), (1, 0x587FA6)], haze: 0xBFD6EA,
                                 peak: (0x10263D, 0x234664), snow: 0xDCE8F2, snowShade: 0x9FB8CF,
                                 ridges: [0x1C3B58, 0x122B43, 0x0A1B2C], water: (0x163553, 0x0B1A2E), glint: 0x9DBAD6, ink: 0xDCE8F2)
    }

    /// 整个图标是一枚邮票：四边齿孔，白边里一圈细线，画里是清晨的富士山——天从深蓝退到暖色，几道霞，雪顶，三重远山，湖面的光。
    /// 太阳是那枚刻着“本”的圆印，盖在山肩上方。左下角是面值“365”：一年的每一天。
    /// 桌面图标由系统裁圆角，四角的齿孔被裁掉一些是正常的。单色图标是深色那张去色。
    static func icon(size: Int, palette: MarkPalette) -> CGImage {
        let cg = context(size, size, opaque: true)
        let S = CGFloat(size), c = palette == .light ? Stamp.day : Stamp.night
        func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor { MarkPalette.rgb(hex).copy(alpha: alpha)! }
        func gradient(_ stops: [(CGFloat, UInt32)], from: CGPoint, to: CGPoint) {
            let g = CGGradient(colorsSpace: MarkPalette.space, colors: stops.map { color($0.1) } as CFArray, locations: stops.map(\.0))!
            cg.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }

        // 纸：中间亮、四边略暗一点。
        fill(cg, CGRect(x: 0, y: 0, width: S, height: S), c.paper)
        let vignette = CGGradient(colorsSpace: MarkPalette.space, colors: [color(c.paper, 0), color(c.paperEdge)] as CFArray, locations: [0.55, 1])!
        cg.drawRadialGradient(vignette, startCenter: CGPoint(x: S / 2, y: S / 2), startRadius: 0,
                              endCenter: CGPoint(x: S / 2, y: S / 2), endRadius: S * 0.74, options: [])
        // 齿孔：圆心在图标的边上，每边 11 个；孔沿上一道浅影，像纸有厚度。
        let radius = S * 0.027
        for i in 0..<11 {
            let t = S * (0.5 + CGFloat(i - 5) * 0.078)
            for center in [CGPoint(x: t, y: 0), CGPoint(x: t, y: S), CGPoint(x: 0, y: t), CGPoint(x: S, y: t)] {
                cg.setFillColor(color(c.paperEdge))
                cg.fillEllipse(in: CGRect(x: center.x - radius * 1.22, y: center.y - radius * 1.22, width: radius * 2.44, height: radius * 2.44))
                cg.setFillColor(color(c.hole))
                cg.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }
        }

        // 画框：外面一道细线，隔一条纸，里面是画。
        let frame = CGRect(x: S * 0.098, y: S * 0.098, width: S * 0.804, height: S * 0.804)
        cg.addPath(CGPath(roundedRect: frame, cornerWidth: S * 0.022, cornerHeight: S * 0.022, transform: nil))
        cg.setStrokeColor(color(c.line))
        cg.setLineWidth(S * 0.006)
        cg.strokePath()
        let window = frame.insetBy(dx: S * 0.022, dy: S * 0.022)
        func X(_ x: CGFloat) -> CGFloat { window.minX + x * window.width }
        func Y(_ y: CGFloat) -> CGFloat { window.minY + y * window.height }
        cg.saveGState()
        cg.addPath(CGPath(roundedRect: window, cornerWidth: S * 0.012, cornerHeight: S * 0.012, transform: nil))
        cg.clip()

        // 天。
        gradient(c.sky, from: CGPoint(x: 0, y: window.minY), to: CGPoint(x: 0, y: Y(0.74)))
        // 霞：几道两头圆的横带，越靠下越长越淡。
        for (x, y, w, h, alpha) in [(0.36, 0.120, 0.26, 0.018, 0.16), (-0.08, 0.250, 0.44, 0.024, 0.20), (0.66, 0.345, 0.46, 0.022, 0.24),
                                    (-0.06, 0.470, 0.30, 0.020, 0.30), (0.78, 0.535, 0.34, 0.018, 0.34)] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] {
            let band = CGRect(x: X(x), y: Y(y), width: w * window.width, height: h * window.height)
            cg.addPath(CGPath(roundedRect: band, cornerWidth: band.height / 2, cornerHeight: band.height / 2, transform: nil))
            cg.setFillColor(color(c.haze, alpha))
            cg.fillPath()
        }
        // 三只飞鸟。
        cg.setStrokeColor(color(c.ink, 0.85))
        cg.setLineWidth(S * 0.005)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        for (x, y, w) in [(0.20, 0.150, 0.034), (0.265, 0.118, 0.026), (0.150, 0.105, 0.022)] as [(CGFloat, CGFloat, CGFloat)] {
            cg.move(to: CGPoint(x: X(x - w), y: Y(y - w * 0.35)))
            cg.addQuadCurve(to: CGPoint(x: X(x), y: Y(y)), control: CGPoint(x: X(x - w * 0.4), y: Y(y - w * 0.75)))
            cg.addQuadCurve(to: CGPoint(x: X(x + w), y: Y(y - w * 0.35)), control: CGPoint(x: X(x + w * 0.4), y: Y(y - w * 0.75)))
            cg.strokePath()
        }

        // 富士山：顶上一小段平，两肩往下越走越缓。
        func mountain() -> CGPath {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: X(-0.08), y: Y(0.78)))
            path.addCurve(to: CGPoint(x: X(0.445), y: Y(0.345)), control1: CGPoint(x: X(0.20), y: Y(0.72)), control2: CGPoint(x: X(0.36), y: Y(0.46)))
            path.addQuadCurve(to: CGPoint(x: X(0.472), y: Y(0.332)), control: CGPoint(x: X(0.456), y: Y(0.326)))
            path.addQuadCurve(to: CGPoint(x: X(0.510), y: Y(0.342)), control: CGPoint(x: X(0.492), y: Y(0.344)))
            path.addQuadCurve(to: CGPoint(x: X(0.548), y: Y(0.330)), control: CGPoint(x: X(0.530), y: Y(0.340)))
            path.addQuadCurve(to: CGPoint(x: X(0.575), y: Y(0.345)), control: CGPoint(x: X(0.565), y: Y(0.326)))
            path.addCurve(to: CGPoint(x: X(1.10), y: Y(0.78)), control1: CGPoint(x: X(0.66), y: Y(0.46)), control2: CGPoint(x: X(0.82), y: Y(0.72)))
            path.closeSubpath()
            return path
        }
        cg.saveGState()
        cg.addPath(mountain())
        cg.clip()
        gradient([(0, c.peak.top), (1, c.peak.bottom)], from: CGPoint(x: 0, y: Y(0.33)), to: CGPoint(x: 0, y: Y(0.78)))
        // 背光的一面：从山顶往右下，整面暗一层。
        cg.move(to: CGPoint(x: X(0.528), y: Y(0.30)))
        cg.addCurve(to: CGPoint(x: X(0.60), y: Y(0.80)), control1: CGPoint(x: X(0.56), y: Y(0.50)), control2: CGPoint(x: X(0.52), y: Y(0.66)))
        cg.addLine(to: CGPoint(x: X(1.12), y: Y(0.80)))
        cg.addLine(to: CGPoint(x: X(1.12), y: Y(0.30)))
        cg.closePath()
        cg.setFillColor(color(c.ridges[2], 0.22))
        cg.fillPath()
        // 山肋：从雪线往下散开的沟，受光面的亮、背光面的暗。
        let ribs: [(CGFloat, CGFloat, CGFloat, CGFloat, Bool)] = [
            (0.385, 0.470, 0.225, 0.700, true), (0.418, 0.490, 0.300, 0.720, true), (0.450, 0.500, 0.380, 0.730, true),
            (0.478, 0.505, 0.452, 0.700, true), (0.545, 0.500, 0.585, 0.720, false), (0.580, 0.490, 0.670, 0.725, false),
            (0.615, 0.480, 0.760, 0.715, false), (0.648, 0.462, 0.850, 0.705, false),
        ]
        for (x0, y0, x1, y1, lit) in ribs {
            cg.move(to: CGPoint(x: X(x0), y: Y(y0)))
            cg.addQuadCurve(to: CGPoint(x: X(x1), y: Y(y1)), control: CGPoint(x: X(x0 + (x1 - x0) * 0.35), y: Y(y0 + (y1 - y0) * 0.62)))
            cg.setStrokeColor(lit ? color(c.snow, 0.20) : color(c.ridges[2], 0.30))
            cg.setLineWidth(S * 0.0042)
            cg.strokePath()
        }
        // 残雪：雪线下面几道细的雪沟，顺着山肋往下淌。
        for (x0, y0, x1, y1) in [(0.397, 0.468, 0.372, 0.535), (0.455, 0.488, 0.447, 0.575), (0.515, 0.510, 0.518, 0.610),
                                 (0.574, 0.488, 0.590, 0.568), (0.640, 0.458, 0.672, 0.528), (0.345, 0.452, 0.318, 0.500)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            cg.move(to: CGPoint(x: X(x0), y: Y(y0)))
            cg.addLine(to: CGPoint(x: X(x1), y: Y(y1)))
            cg.setStrokeColor(color(x0 > 0.528 ? c.snowShade : c.snow, 0.85))
            cg.setLineWidth(S * 0.0048)
            cg.strokePath()
        }
        // 山脚的树海：一条深色的带子，上沿起伏。
        let forest = CGMutablePath()
        forest.move(to: CGPoint(x: X(-0.1), y: Y(0.80)))
        forest.addLine(to: CGPoint(x: X(-0.1), y: Y(0.712)))
        for i in 0...22 {
            let x = -0.1 + CGFloat(i) * 0.055
            forest.addQuadCurve(to: CGPoint(x: X(x + 0.055), y: Y(0.712 + (i % 3 == 0 ? 0.006 : -0.002))),
                                control: CGPoint(x: X(x + 0.0275), y: Y(0.694 + CGFloat(i % 2) * 0.008)))
        }
        forest.addLine(to: CGPoint(x: X(1.12), y: Y(0.80)))
        forest.closeSubpath()
        cg.addPath(forest)
        cg.setFillColor(color(c.ridges[1], 0.55))
        cg.fillPath()
        // 雪顶：下沿是几道长短不一的尖，右半边在背光里。
        let snow = CGMutablePath()
        snow.move(to: CGPoint(x: X(0.30), y: Y(0.30)))
        snow.addLine(to: CGPoint(x: X(0.70), y: Y(0.30)))
        for (x, y) in [(0.700, 0.475), (0.650, 0.430), (0.628, 0.500), (0.588, 0.440), (0.560, 0.520), (0.528, 0.452), (0.502, 0.540),
                       (0.470, 0.455), (0.440, 0.512), (0.410, 0.440), (0.380, 0.495), (0.350, 0.435), (0.300, 0.480)] as [(CGFloat, CGFloat)] {
            snow.addLine(to: CGPoint(x: X(x), y: Y(y)))
        }
        snow.closeSubpath()
        cg.addPath(snow)
        cg.setFillColor(color(c.snow))
        cg.fillPath()
        cg.saveGState()
        cg.addPath(snow)
        cg.clip()
        cg.setFillColor(color(c.snowShade))
        cg.fill(CGRect(x: X(0.528), y: Y(0.30), width: window.width * 0.3, height: window.height * 0.3))
        cg.restoreGState()
        // 登山道：之字形往上，越高越细。
        let trail: [(CGFloat, CGFloat)] = [(0.330, 0.700), (0.455, 0.655), (0.375, 0.615), (0.475, 0.580), (0.410, 0.548), (0.488, 0.522)]
        for i in 1..<trail.count {
            cg.move(to: CGPoint(x: X(trail[i - 1].0), y: Y(trail[i - 1].1)))
            cg.addLine(to: CGPoint(x: X(trail[i].0), y: Y(trail[i].1)))
            cg.setStrokeColor(color(c.glint, 0.95))
            cg.setLineWidth(S * (0.0075 - CGFloat(i) * 0.0007))
            cg.strokePath()
        }
        cg.restoreGState()

        // 山腰的云：平底，上面几团鼓起来；底下压一道淡影。左边一朵大的挂在山肩上，右边一朵小的，都在半山以上。
        func cloud(x: CGFloat, base: CGFloat, width: CGFloat, puffs: [(CGFloat, CGFloat)]) {
            let w = width * window.width, left = X(x), bottom = Y(base)
            let height = w * 0.16
            func shape(_ dy: CGFloat) -> CGPath {
                let path = CGMutablePath()
                path.addPath(CGPath(roundedRect: CGRect(x: left, y: bottom - height + dy, width: w, height: height),
                                    cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
                for (at, radius) in puffs {
                    let r = radius * w
                    path.addEllipse(in: CGRect(x: left + at * w - r, y: bottom - height * 0.55 - r + dy, width: r * 2, height: r * 2))
                }
                return path
            }
            cg.saveGState()
            cg.clip(to: CGRect(x: left - w, y: bottom - w, width: w * 3, height: w + S * 0.008))
            cg.addPath(shape(S * 0.008))
            cg.setFillColor(color(c.snowShade, 0.9))
            cg.fillPath(using: .winding)
            cg.restoreGState()
            cg.saveGState()
            cg.clip(to: CGRect(x: left - w, y: bottom - w, width: w * 3, height: w))
            cg.addPath(shape(0))
            cg.setFillColor(color(c.snow))
            cg.fillPath(using: .winding)
            cg.restoreGState()
        }
        cloud(x: 0.170, base: 0.555, width: 0.240, puffs: [(0.20, 0.10), (0.40, 0.17), (0.62, 0.13), (0.80, 0.085)])
        cloud(x: 0.640, base: 0.535, width: 0.175, puffs: [(0.24, 0.10), (0.48, 0.16), (0.72, 0.11)])

        // 三重远山，近的深。
        func ridge(_ points: [(CGFloat, CGFloat)], _ hex: UInt32) {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: X(-0.02), y: Y(1.02)))
            path.addLine(to: CGPoint(x: X(-0.02), y: Y(points[0].1)))
            var previous = CGPoint(x: X(-0.02), y: Y(points[0].1))
            for point in points {
                let next = CGPoint(x: X(point.0), y: Y(point.1))
                let mid = (previous.x + next.x) / 2
                path.addCurve(to: next, control1: CGPoint(x: mid, y: previous.y), control2: CGPoint(x: mid, y: next.y))
                previous = next
            }
            path.addLine(to: CGPoint(x: X(1.02), y: Y(1.02)))
            path.closeSubpath()
            cg.addPath(path)
            cg.setFillColor(color(hex))
            cg.fillPath()
        }
        ridge([(0.10, 0.690), (0.26, 0.735), (0.44, 0.700), (0.62, 0.745), (0.80, 0.705), (1.02, 0.730)], c.ridges[0])
        ridge([(0.08, 0.770), (0.24, 0.735), (0.42, 0.785), (0.60, 0.750), (0.82, 0.790), (1.02, 0.760)], c.ridges[1])
        // 湖：水平的光一道道。
        let lake = CGRect(x: window.minX, y: Y(0.805), width: window.width, height: window.height * 0.2)
        cg.saveGState()
        cg.clip(to: lake)
        gradient([(0, c.water.top), (1, c.water.bottom)], from: CGPoint(x: 0, y: lake.minY), to: CGPoint(x: 0, y: lake.maxY))
        cg.setStrokeColor(color(c.glint, 0.75))
        cg.setLineWidth(S * 0.0055)
        for (x, y, w) in [(0.40, 0.832, 0.11), (0.72, 0.836, 0.13), (0.43, 0.866, 0.07), (0.74, 0.872, 0.08), (0.46, 0.925, 0.06),
                          (0.71, 0.918, 0.07), (0.50, 0.968, 0.20)] as [(CGFloat, CGFloat, CGFloat)] {
            cg.move(to: CGPoint(x: X(x), y: Y(y)))
            cg.addLine(to: CGPoint(x: X(x + w), y: Y(y)))
        }
        cg.strokePath()
        cg.restoreGState()
        // 白色的鸟居：立在湖水里，正对着富士山。水面上一圈涟漪，水下是断断续续的倒影。两根柱子略往里收，上面笠木两头翘起，下面一道贯，中间一块额束。
        do {
            let cx = X(0.610), ground = Y(0.905), h = window.height * 0.165, w = h * 0.86
            let white = color(c.snow), shade = color(c.snowShade)
            func bar(_ y: CGFloat, half: CGFloat, thickness: CGFloat, _ fill: CGColor) {
                cg.setFillColor(fill)
                cg.fill(CGRect(x: cx - half, y: ground - y - thickness, width: half * 2, height: thickness))
            }
            // 倒影：两根柱子在水里的影子，一截一截的，越往下越短越淡。
            for side in [CGFloat(-1), 1] {
                for (i, (dy, length)) in [(CGFloat(0.06), CGFloat(0.070)), (0.16, 0.050), (0.25, 0.032)].enumerated() {
                    cg.setFillColor(color(c.snow, 0.42 - CGFloat(i) * 0.10))
                    cg.fill(CGRect(x: cx + side * w * 0.36 - w * 0.042, y: ground + h * dy, width: w * 0.084, height: h * length))
                }
            }
            // 涟漪。
            cg.setStrokeColor(color(c.snow, 0.55))
            cg.setLineWidth(S * 0.0045)
            for side in [CGFloat(-1), 1] {
                cg.move(to: CGPoint(x: cx + side * w * 0.36 - w * 0.16, y: ground + h * 0.025))
                cg.addLine(to: CGPoint(x: cx + side * w * 0.36 + w * 0.16, y: ground + h * 0.025))
            }
            cg.strokePath()
            // 柱子：下宽上窄，往里斜。
            for side in [CGFloat(-1), 1] {
                cg.move(to: CGPoint(x: cx + side * w * 0.400, y: ground))
                cg.addLine(to: CGPoint(x: cx + side * w * 0.320, y: ground))
                cg.addLine(to: CGPoint(x: cx + side * w * 0.275, y: ground - h * 0.86))
                cg.addLine(to: CGPoint(x: cx + side * w * 0.335, y: ground - h * 0.86))
                cg.closePath()
                cg.setFillColor(side < 0 ? white : shade)
                cg.fillPath()
            }
            // 贯：穿过两根柱子，两头伸出去一点。
            bar(h * 0.585, half: w * 0.47, thickness: h * 0.062, white)
            // 额束。
            cg.setFillColor(white)
            cg.fill(CGRect(x: cx - w * 0.035, y: ground - h * 0.80, width: w * 0.07, height: h * 0.16))
            // 岛木。
            bar(h * 0.790, half: w * 0.50, thickness: h * 0.060, shade)
            // 笠木：上沿两头翘起。
            let top = CGMutablePath()
            top.move(to: CGPoint(x: cx - w * 0.60, y: ground - h * 1.000))
            top.addQuadCurve(to: CGPoint(x: cx + w * 0.60, y: ground - h * 1.000), control: CGPoint(x: cx, y: ground - h * 0.905))
            top.addLine(to: CGPoint(x: cx + w * 0.565, y: ground - h * 0.905))
            top.addQuadCurve(to: CGPoint(x: cx - w * 0.565, y: ground - h * 0.905), control: CGPoint(x: cx, y: ground - h * 0.835))
            top.closeSubpath()
            cg.addPath(top)
            cg.setFillColor(white)
            cg.fillPath()
        }
        // 右岸。
        let shore = CGMutablePath()
        shore.move(to: CGPoint(x: X(1.02), y: Y(1.02)))
        shore.addLine(to: CGPoint(x: X(1.02), y: Y(0.815)))
        shore.addCurve(to: CGPoint(x: X(0.74), y: Y(1.02)), control1: CGPoint(x: X(0.90), y: Y(0.83)), control2: CGPoint(x: X(0.80), y: Y(0.92)))
        shore.closeSubpath()
        cg.addPath(shore)
        cg.setFillColor(color(c.ridges[2]))
        cg.fillPath()
        // 近处的山坡：从左下往右上爬，到坡顶落进湖里。一对情侣牵着手往上走，朝着富士山。
        func slope(_ x: CGFloat) -> CGFloat { 0.935 - (x + 0.02) * 0.36 }
        let hill = CGMutablePath()
        hill.move(to: CGPoint(x: X(-0.02), y: Y(1.02)))
        hill.addLine(to: CGPoint(x: X(-0.02), y: Y(slope(-0.02))))
        hill.addLine(to: CGPoint(x: X(0.30), y: Y(slope(0.30))))
        hill.addCurve(to: CGPoint(x: X(0.47), y: Y(1.02)), control1: CGPoint(x: X(0.39), y: Y(slope(0.30) - 0.03)), control2: CGPoint(x: X(0.42), y: Y(0.90)))
        hill.closeSubpath()
        cg.addPath(hill)
        cg.setFillColor(color(c.ridges[2]))
        cg.fillPath()
        // 坡上的小路。
        cg.move(to: CGPoint(x: X(-0.02), y: Y(slope(-0.02) + 0.012)))
        cg.addLine(to: CGPoint(x: X(0.31), y: Y(slope(0.31) + 0.012)))
        cg.setStrokeColor(color(c.ridges[1], 0.9))
        cg.setLineWidth(S * 0.006)
        cg.strokePath()

        /// 一个往右上走的人。`foot` 是两脚之间的地面，`h` 是身高（像素）。返回前后两只手的位置。
        func hiker(foot: CGPoint, h: CGFloat, jacket: UInt32, pack: UInt32, hat: UInt32, pole: Bool, ponytail: Bool,
                   frontHand: CGPoint? = nil, backHand: CGPoint? = nil) {
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: foot.x + x * h, y: foot.y + y * h) }
            func limb(_ from: CGPoint, _ to: CGPoint, _ width: CGFloat, _ hex: UInt32) {
                cg.move(to: from)
                cg.addLine(to: to)
                cg.setStrokeColor(color(hex))
                cg.setLineWidth(width * h)
                cg.strokePath()
            }
            let hip = at(0.02, -0.44), shoulder = at(0.09, -0.74)
            let front = frontHand ?? at(0.27, -0.53), back = backHand ?? at(-0.16, -0.47)
            // 登山杖在身后那只手里，先画，被身体挡住一截。
            if pole { limb(at(0.31, -0.60), at(0.36, -0.06), 0.022, 0xF4EDE0) }
            // 腿：前腿抬在坡上，后腿蹬直。
            limb(hip, at(-0.15, 0.03), 0.095, 0x16263A)
            limb(hip, at(0.13, -0.20), 0.095, 0x16263A)
            limb(at(0.13, -0.20), at(0.19, -0.07), 0.090, 0x16263A)
            // 背包。
            cg.addPath(CGPath(roundedRect: CGRect(x: foot.x - 0.13 * h, y: foot.y - 0.80 * h, width: 0.19 * h, height: 0.30 * h),
                              cornerWidth: 0.06 * h, cornerHeight: 0.06 * h, transform: nil))
            cg.setFillColor(color(pack))
            cg.fillPath()
            // 身子、两只胳膊。
            limb(hip, shoulder, 0.19, jacket)
            limb(shoulder, back, 0.075, jacket)
            limb(shoulder, front, 0.075, jacket)
            // 头、帽子。
            let head = at(0.13, -0.90)
            cg.setFillColor(color(0xF1C9A5))
            cg.fillEllipse(in: CGRect(x: head.x - 0.082 * h, y: head.y - 0.082 * h, width: 0.164 * h, height: 0.164 * h))
            cg.saveGState()
            cg.clip(to: CGRect(x: head.x - 0.2 * h, y: head.y - 0.2 * h, width: 0.4 * h, height: 0.185 * h))
            cg.setFillColor(color(hat))
            cg.fillEllipse(in: CGRect(x: head.x - 0.095 * h, y: head.y - 0.095 * h, width: 0.19 * h, height: 0.19 * h))
            cg.restoreGState()
            limb(at(0.06, -0.915), at(0.25, -0.915), 0.03, hat)
            if ponytail { limb(at(0.05, -0.90), at(-0.03, -0.80), 0.05, 0x3A2A22) }
        }
        let tall = window.height * 0.150, small = window.height * 0.136
        let footBehind = CGPoint(x: X(0.118), y: Y(slope(0.118))), footAhead = CGPoint(x: X(0.222), y: Y(slope(0.222)))
        // 牵着的手：前面的人往后伸，后面的人往前伸，握在两人中间。
        let hands = CGPoint(x: (footBehind.x + footAhead.x) / 2 + small * 0.05, y: (footBehind.y + footAhead.y) / 2 - small * 0.56)
        hiker(foot: footBehind, h: small, jacket: 0xF2B84B, pack: 0x2E7D6B, hat: 0xFFFFFF, pole: false, ponytail: true, frontHand: hands)
        hiker(foot: footAhead, h: tall, jacket: 0xD9402E, pack: 0x24415F, hat: 0x24415F, pole: true, ponytail: false, backHand: hands)
        cg.setFillColor(color(0xF1C9A5))
        cg.fillEllipse(in: CGRect(x: hands.x - tall * 0.042, y: hands.y - tall * 0.042, width: tall * 0.084, height: tall * 0.084))
        // 面值。
        number("365", at: CGPoint(x: X(0.815), y: Y(0.955)), size: S * 0.058, color: color(c.ink), in: cg)
        cg.restoreGState()

        // 太阳：右上角的一枚印。和画里别的东西一样平涂：一块朱红，白色的字和联珠，背光的半边压暗一层。
        let diameter = S * 0.185
        let sun = CGRect(x: X(0.845) - diameter / 2, y: Y(0.155) - diameter / 2, width: diameter, height: diameter)
        cg.saveGState()
        cg.translateBy(x: sun.minX, y: sun.minY)
        DiarySeal.draw(in: cg, size: diameter, ink: color((palette == .light ? MarkPalette.light : .dark).vermilion), paper: color(0xFFFFFF))
        cg.restoreGState()
        cg.saveGState()
        cg.addEllipse(in: sun)
        cg.clip()
        cg.setFillColor(color(0x8E1C10, 0.16))
        cg.fill(CGRect(x: sun.midX, y: sun.minY, width: diameter, height: diameter))
        cg.restoreGState()

        // 单色：系统只按亮度着色。
        if palette == .tinted, let data = cg.data?.bindMemory(to: UInt8.self, capacity: cg.bytesPerRow * size) {
            for y in 0..<size {
                for x in 0..<size {
                    let o = y * cg.bytesPerRow + x * 4
                    let luma = 0.299 * Double(data[o]) + 0.587 * Double(data[o + 1]) + 0.114 * Double(data[o + 2])
                    let v = UInt8(max(0, min(255, luma * 1.25)))
                    data[o] = v; data[o + 1] = v; data[o + 2] = v
                }
            }
        }
        return cg.makeImage()!
    }

    /// 面值的数字：系统圆体粗体，左下角对在 `point`。
    static func number(_ text: String, at point: CGPoint, size: CGFloat, color: CGColor, in cg: CGContext) {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil)!
        let traits: [CFString: Any] = [kCTFontWeightTrait: 0.4, "NSCTFontUIFontDesignTrait" as CFString: "NSCTFontUIFontDesignRounded"]
        let font = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base),
                                                  [kCTFontTraitsAttribute: traits] as CFDictionary), size, nil)
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes)!)
        cg.saveGState()
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = point
        CTLineDraw(line, cg)
        cg.restoreGState()
    }

    /// 系统启动屏：正中一枚印，透明底（纸色由启动屏的底色给）。App 的开屏第一帧在同一个位置画同一枚印。
    /// iOS 27 没有 @1x 的设备，只出 @2x、@3x。
    static func launchSeal(scale: CGFloat, dark: Bool) -> CGImage {
        let pixels = Int((DiarySeal.launchSize * scale).rounded(.up))
        return SealInk.impression(pixels: pixels, style: .init(tone: dark ? .dark : .light))!
    }

    static let launchContents = """
    {
      "images" : [
        { "filename" : "seal@2x.png", "idiom" : "universal", "scale" : "2x" },
        { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ], "filename" : "seal-dark@2x.png", "idiom" : "universal", "scale" : "2x" },
        { "filename" : "seal@3x.png", "idiom" : "universal", "scale" : "3x" },
        { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ], "filename" : "seal-dark@3x.png", "idiom" : "universal", "scale" : "3x" }
      ],
      "info" : { "author" : "xcode", "version" : 1 }
    }

    """

    /// 桌面长按图标的快捷操作“写日记”：35×35 pt 的画布，印约 28 pt，字和圈镂空；纯黑加 alpha，系统按模板着色。
    static func shortcutSeal(scale: CGFloat) -> CGImage {
        let canvas = Int((35 * scale).rounded()), face = Int((28 * scale).rounded())
        let cg = context(canvas, canvas, opaque: false)
        if let seal = SealInk.impression(pixels: face, style: .init(tone: .tinted)) {
            let inset = CGFloat(canvas - face) / 2
            put(seal, in: CGRect(x: inset, y: inset, width: CGFloat(face), height: CGFloat(face)), cg)
        }
        return cg.makeImage()!
    }

    static let shortcutContents = """
    {
      "images" : [
        { "filename" : "seal@2x.png", "idiom" : "universal", "scale" : "2x" },
        { "filename" : "seal@3x.png", "idiom" : "universal", "scale" : "3x" }
      ],
      "info" : { "author" : "xcode", "version" : 1 },
      "properties" : { "template-rendering-intent" : "template" }
    }

    """

    // MARK: - 绘图工具

    /// y 朝下的 sRGB 画布。
    static func context(_ width: Int, _ height: Int, opaque: Bool) -> CGContext {
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                           space: MarkPalette.space, bitmapInfo: alpha.rawValue)!
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: 1, y: -1)
        cg.interpolationQuality = .high
        return cg
    }

    static func fill(_ cg: CGContext, _ rect: CGRect, _ hex: UInt32) {
        cg.setFillColor(MarkPalette.rgb(hex))
        cg.fill(rect)
    }

    /// 在 y 朝下的画布上画图（CGContext.draw 按 y 朝上画，这里翻回来）。
    static func put(_ image: CGImage, in rect: CGRect, _ cg: CGContext, smooth: Bool = true) {
        cg.saveGState()
        cg.interpolationQuality = smooth ? .high : .none
        cg.translateBy(x: rect.minX, y: rect.maxY)
        cg.scaleBy(x: 1, y: -1)
        cg.draw(image, in: CGRect(origin: .zero, size: rect.size))
        cg.restoreGState()
    }

    static func png(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }

    static func label(_ text: String, at point: CGPoint, size: CGFloat = 20, gray: CGFloat = 0.45, in cg: CGContext) {
        let font = CTFontCreateWithName("Menlo" as CFString, size, nil)
        let attributes = [kCTFontAttributeName: font,
                          kCTForegroundColorAttributeName: CGColor(gray: gray, alpha: 1)] as CFDictionary
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes)!)
        cg.saveGState()
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = point
        CTLineDraw(line, cg)
        cg.restoreGState()
    }
}

/// 样张：给人眼看的，不进工程。
enum Preview {
    static func write(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try IconGenerator.png(icons()).write(to: dir.appending(path: "icons.png"))
        try IconGenerator.png(seals()).write(to: dir.appending(path: "seals.png"))
    }

    /// 三种图标（浅、深、单色），各带 120、60、40 px 的小样；用连续曲率的圆角裁一下，接近桌面上的样子。
    static func icons() -> CGImage {
        let cg = IconGenerator.context(1500, 560, opaque: true)
        IconGenerator.fill(cg, CGRect(x: 0, y: 0, width: 1500, height: 560), 0x8E9AA8)
        for (i, palette) in [MarkPalette.light, .dark, .tinted].enumerated() {
            let image = IconGenerator.icon(size: 1024, palette: palette)
            var x = 40 + CGFloat(i) * 490
            for (side, y) in [(CGFloat(360), CGFloat(40)), (120, 420), (60, 420), (40, 420)] {
                let rect = CGRect(x: side == 360 ? x : x, y: y, width: side, height: side)
                cg.saveGState()
                cg.addPath(squircle(rect))
                cg.clip()
                IconGenerator.put(image, in: rect, cg)
                cg.restoreGState()
                if side != 360 { x += side + 20 }
            }
        }
        return cg.makeImage()!
    }

    /// App 里的印：原印、四个预设印面、日期印，浅色纸和深色纸，从 96 到 20 pt（@3x）。
    static func seals() -> CGImage {
        let cg = IconGenerator.context(1500, 1080, opaque: true)
        for (row, tone) in [SealInk.Tone.light, .dark].enumerated() {
            let top = CGFloat(row) * 540
            IconGenerator.fill(cg, CGRect(x: 0, y: top, width: 1500, height: 540), row == 0 ? 0xFFFCF6 : 0x10111D)
            var x: CGFloat = 40
            for points in [CGFloat(96), 64, 30, 22] {
                let pixels = Int(points * 3)
                if let image = SealInk.impression(pixels: pixels, style: .init(tone: tone)) {
                    IconGenerator.put(image, in: CGRect(x: x, y: top + 40, width: CGFloat(pixels), height: CGFloat(pixels)), cg)
                }
                x += CGFloat(pixels) + 30
            }
            x = 40
            for face in SealFace.presets.dropFirst() + [SealFace(text: "KC"), SealFace(text: "照片日記", cut: .red)] {
                if let image = SealInk.impression(pixels: 150, style: .init(tone: tone, face: face)) {
                    IconGenerator.put(image, in: CGRect(x: x, y: top + 360, width: 150, height: 150), cg)
                }
                x += 180
            }
            for text in ["7", "24"] {
                if let image = SealInk.dateStamp(pixels: 102, text: text, style: .init(tone: tone)) {
                    IconGenerator.put(image, in: CGRect(x: x, y: top + 384, width: 102, height: 102), cg)
                }
                x += 130
            }
        }
        return cg.makeImage()!
    }

    static func squircle(_ rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        for i in 0...240 {
            let t = Double(i) / 240 * 2 * .pi, c = cos(t), s = sin(t)
            let x = pow(abs(c), 0.4) * (c < 0 ? -1 : 1), y = pow(abs(s), 0.4) * (s < 0 ? -1 : 1)
            let point = CGPoint(x: rect.midX + CGFloat(x) * rect.width / 2, y: rect.midY + CGFloat(y) * rect.height / 2)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
