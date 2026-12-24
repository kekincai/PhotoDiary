import CoreGraphics
import Foundation

/// 图标邮票里那幅画：清晨的富士山、湖里的鸟居、牵手登山的两个人。图标脚本和 App 共用同一份画法。
/// 图标按原样画；App 里它是活的——天色跟着时间走，今天写了太阳才升起来，两个人在登山道上的位置是今年走到第几天。
public enum StampScene {
    /// 画的配色（连同邮票的纸和框）。
    public struct Look: Sendable {
        public var paper: UInt32, paperEdge: UInt32, hole: UInt32, line: UInt32
        public var sky: [(CGFloat, UInt32)], haze: UInt32
        public var peak: (top: UInt32, bottom: UInt32), snow: UInt32, snowShade: UInt32
        public var ridges: [UInt32], water: (top: UInt32, bottom: UInt32), glint: UInt32, ink: UInt32

        /// 清晨：图标的浅色。
        public static let day = Look(paper: 0xFDFBF6, paperEdge: 0xF1ECE2, hole: 0xCFC9BD, line: 0x1F4A73,
                                     sky: [(0, 0x245A8E), (0.45, 0x5C9CCB), (0.78, 0xF3D3AE), (1, 0xF8E3C6)], haze: 0xFFFFFF,
                                     peak: (0x2C5F90, 0x5A8FBD), snow: 0xFFFFFF, snowShade: 0xD7E6F3,
                                     ridges: [0x4E86B4, 0x2F6895, 0x1C4870], water: (0x3D79A8, 0x1F4F7A), glint: 0xF8E3C6, ink: 0xFFFFFF)
        /// 夜：图标的深色。
        public static let night = Look(paper: 0x2B2B2E, paperEdge: 0x222225, hole: 0x000000, line: 0x8FB4D6,
                                       sky: [(0, 0x0B1A2E), (0.5, 0x163553), (0.82, 0x3A5F86), (1, 0x587FA6)], haze: 0xBFD6EA,
                                       peak: (0x10263D, 0x234664), snow: 0xDCE8F2, snowShade: 0x9FB8CF,
                                       ridges: [0x1C3B58, 0x122B43, 0x0A1B2C], water: (0x163553, 0x0B1A2E), glint: 0x9DBAD6, ink: 0xDCE8F2)
        /// 白天：天整片是蓝的，山和水亮一层。
        public static let noon = Look(paper: 0xFDFBF6, paperEdge: 0xF1ECE2, hole: 0xCFC9BD, line: 0x1F4A73,
                                      sky: [(0, 0x2F74B5), (0.5, 0x6DB0E0), (0.85, 0xBFE0F3), (1, 0xDDEFF8)], haze: 0xFFFFFF,
                                      peak: (0x2F68A0, 0x6A9FCC), snow: 0xFFFFFF, snowShade: 0xD7E6F3,
                                      ridges: [0x5A93C2, 0x35709F, 0x1F4F7C], water: (0x4A8BBD, 0x245A8A), glint: 0xEAF5FB, ink: 0xFFFFFF)
        /// 黄昏：天从暮紫退到橘红。
        public static let dusk = Look(paper: 0xFDFBF6, paperEdge: 0xF1ECE2, hole: 0xCFC9BD, line: 0x1F4A73,
                                      sky: [(0, 0x2B3A73), (0.45, 0x7A5C96), (0.75, 0xEE8E6C), (1, 0xF9C58A)], haze: 0xFFE3C2,
                                      peak: (0x2B3F78, 0x5B6FA6), snow: 0xFFEFE3, snowShade: 0xD9C6D8,
                                      ridges: [0x4F5F9A, 0x34437C, 0x1E2A58], water: (0x56609C, 0x263066), glint: 0xF9C58A, ink: 0xFFF3E6)
    }

    /// App 里才有的那些变化。
    public struct Live {
        /// 太阳升到哪儿：0 还在山后，1 升到位。没写的那天是 0。
        public var rise: CGFloat
        /// 太阳：一枚圆印的印蜕（`SealInk.impression`）。没有（印面是方的）就画一轮朱红的圆。
        public var sun: CGImage?
        /// 朱红。
        public var vermilion: CGColor
        /// 今年走了多少：0 是元旦，1 是除夕。两个人在登山道上的位置。
        public var climb: CGFloat
        /// 夜里出星星；没写的夜里是一弯月。
        public var night: Bool
        /// 往上迈出的一步走到哪儿：0 站着，1 迈到头。点一下画时两个人走一步再回来。
        public var step: CGFloat
        /// 天上飘的樱或雪。
        public var drift: Drift?

        public init(rise: CGFloat, sun: CGImage?, vermilion: CGColor, climb: CGFloat, night: Bool, step: CGFloat = 0, drift: Drift? = nil) {
            self.rise = rise
            self.sun = sun
            self.vermilion = vermilion
            self.climb = climb
            self.night = night
            self.step = step
            self.drift = drift
        }
    }

    /// 春天飘樱，冬天飘雪：静态的六片，位置由那一天定，同一天每次打开都一样。
    public struct Drift: Equatable, Sendable {
        public enum Kind: Sendable { case blossom, snow }
        public struct Piece: Equatable, Sendable {
            /// 画里的比例坐标。
            public var center: CGPoint
            /// 半径，占画宽。
            public var radius: CGFloat
            public var angle: CGFloat
        }

        public static let count = 6
        public let kind: Kind
        public let pieces: [Piece]

        /// 3–5 月是樱，12–2 月是雪，别的月份什么都不飘。
        public init?(year: Int, month: Int, day: Int) {
            switch month {
            case 3...5: kind = .blossom
            case 12, 1, 2: kind = .snow
            default: return nil
            }
            // SplitMix64：种子就是日期，不用系统的随机数。
            var state = UInt64(year * 10_000 + month * 100 + day)
            func next() -> CGFloat {
                state &+= 0x9E37_79B9_7F4A_7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
                z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
                return CGFloat((z ^ (z >> 31)) >> 11) / CGFloat(1 << 53)
            }
            // 一片占一竖条，横着匀开；太阳（月亮）、云、雪顶和两个人走的那条道上不落：别盖住日和人，白的落在白的上也看不见。
            pieces = (0..<Self.count).map { i in
                func place() -> CGPoint { CGPoint(x: (CGFloat(i) + 0.15 + 0.7 * next()) / CGFloat(Self.count), y: 0.25 + 0.44 * next()) }
                var center = place()
                for _ in 0..<200 where !Self.isClear(center) { center = place() }
                return Piece(center: center, radius: 0.0125 + 0.006 * next(), angle: 2 * .pi * next())
            }
        }

        /// 这一点不在太阳、飞鸟、云、雪顶和登山道（两个人在那儿）上。
        static func isClear(_ p: CGPoint) -> Bool {
            hypot(p.x - StampScene.sunCenter.x, p.y - StampScene.sunCenter.y) > StampScene.sunDiameter / 2 + 0.03
                && !CGRect(x: 0.15, y: 0.46, width: 0.28, height: 0.12).contains(p)
                && !CGRect(x: 0.62, y: 0.46, width: 0.22, height: 0.10).contains(p)
                && !CGRect(x: 0.33, y: 0.30, width: 0.35, height: 0.21).contains(p)
                && !CGRect(x: 0.30, y: 0.50, width: 0.21, height: 0.20).contains(p)
                && !CGRect(x: 0.10, y: 0.25, width: 0.21, height: 0.10).contains(p)
        }
    }

    /// 一年的头几天，两个人还在近处的山坡上（就是图标上的样子），之后才上了登山道。
    public static let foothill: CGFloat = 0.04
    /// 太阳升到位时的圆心（画里的比例坐标）和直径（占画宽）。
    public static let sunCenter = CGPoint(x: 0.815, y: 0.335), sunDiameter: CGFloat = 0.20
    /// App 里只露出画的下面这一截：上面一段天裁掉，画成横的。
    public static let liveTop: CGFloat = 0.20

    /// 点一下画时往上走的那一步：登山道上走多远（占全程），山脚的坡上往前挪多少（占画宽）。
    static let trailStep: CGFloat = 0.035, foothillStep: CGFloat = 0.03

    /// 迈出一步时在登山道上的位置。快到山顶没有上去的余地了，就先退一步再走回来。
    public static func climb(_ t: CGFloat, step: CGFloat) -> CGFloat {
        t + (t + trailStep <= 1 ? trailStep : -trailStep) * step
    }

    static let trail: [(CGFloat, CGFloat)] = [(0.330, 0.700), (0.455, 0.655), (0.375, 0.615), (0.475, 0.580), (0.410, 0.548), (0.488, 0.522)]
    static let summitTrail: [(CGFloat, CGFloat)] = [(0.488, 0.522), (0.452, 0.490), (0.506, 0.458), (0.470, 0.424), (0.512, 0.388), (0.500, 0.350)]

    /// 登山道上走了 `t`（0…1）的那一点。
    public static func climbPoint(_ t: CGFloat) -> CGPoint {
        let points = trail + summitTrail.dropFirst()
        var lengths: [CGFloat] = []
        for i in 1..<points.count { lengths.append(hypot(points[i].0 - points[i - 1].0, points[i].1 - points[i - 1].1)) }
        var left = max(0, min(1, t)) * lengths.reduce(0, +)
        for (i, length) in lengths.enumerated() {
            if left <= length || i == lengths.count - 1 {
                let f = length > 0 ? min(1, left / length) : 0
                return CGPoint(x: points[i].0 + (points[i + 1].0 - points[i].0) * f, y: points[i].1 + (points[i + 1].1 - points[i].1) * f)
            }
            left -= length
        }
        return CGPoint(x: points[0].0, y: points[0].1)
    }

    /// 在 `window` 里画这幅画（y 朝下，调用的人先裁好圆角）。`S` 是线宽的单位：图标的边长；App 里是 `window.width / 0.76`。
    public static func draw(in cg: CGContext, window: CGRect, unit S: CGFloat, look c: Look, live: Live? = nil) {
        func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor { MarkPalette.rgb(hex).copy(alpha: alpha)! }
        func gradient(_ stops: [(CGFloat, UInt32)], from: CGPoint, to: CGPoint) {
            let g = CGGradient(colorsSpace: MarkPalette.space, colors: stops.map { color($0.1) } as CFArray, locations: stops.map(\.0))!
            cg.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        func X(_ x: CGFloat) -> CGFloat { window.minX + x * window.width }
        func Y(_ y: CGFloat) -> CGFloat { window.minY + y * window.height }
        // App 里上面一截天裁掉了，飞鸟往下挪进来。
        let lift: CGFloat = live == nil ? 0 : 0.17

        /// 星星、月亮和太阳：都在山的后面，先画。
        func skyDetails(_ live: Live) {
            if live.night {
                cg.setFillColor(color(0xFFFFFF, 0.85))
                for (x, y, r) in [(0.08, 0.27, 0.0034), (0.19, 0.42, 0.0026), (0.31, 0.25, 0.0030), (0.43, 0.30, 0.0022), (0.58, 0.24, 0.0034),
                                  (0.69, 0.40, 0.0024), (0.93, 0.27, 0.0030), (0.87, 0.50, 0.0022), (0.05, 0.52, 0.0024), (0.52, 0.215, 0.0020)] as [(CGFloat, CGFloat, CGFloat)] {
                    cg.fillEllipse(in: CGRect(x: X(x) - S * r, y: Y(y) - S * r, width: S * r * 2, height: S * r * 2))
                }
                if live.rise <= 0.01 {
                    // 没写的夜里是一弯月。
                    let r = window.width * 0.055, center = CGPoint(x: X(sunCenter.x), y: Y(sunCenter.y))
                    let moon = CGPath(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2), transform: nil)
                        .subtracting(CGPath(ellipseIn: CGRect(x: center.x - r * 0.45, y: center.y - r * 1.25, width: r * 2, height: r * 2), transform: nil))
                    cg.addPath(moon)
                    cg.setFillColor(color(0xF4EDE0))
                    cg.fillPath()
                }
            }
            guard live.rise > 0.01 else { return }
            // 太阳是那枚印：从山肩后面升起来。
            let diameter = window.width * sunDiameter
            let center = CGPoint(x: X(sunCenter.x), y: Y(sunCenter.y + (1 - live.rise) * 0.46))
            let disc = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
            if let sun = live.sun {
                cg.saveGState()
                cg.translateBy(x: disc.minX, y: disc.maxY)
                cg.scaleBy(x: 1, y: -1)
                cg.draw(sun, in: CGRect(x: 0, y: 0, width: diameter, height: diameter))
                cg.restoreGState()
            } else {
                cg.setFillColor(live.vermilion)
                cg.fillEllipse(in: disc)
            }
        }

        /// 飘在最前面的樱或雪。樱是一片顶上有缺口的花瓣；雪是六出的一朵，和夜里的星星分得开。
        func flakes(_ drift: Drift) {
            for piece in drift.pieces {
                let r = piece.radius * window.width
                cg.saveGState()
                cg.translateBy(x: X(piece.center.x), y: Y(piece.center.y))
                cg.rotate(by: piece.angle)
                switch drift.kind {
                case .blossom:
                    let petal = CGMutablePath()
                    petal.move(to: CGPoint(x: 0, y: r))
                    petal.addCurve(to: CGPoint(x: -r * 0.30, y: -r), control1: CGPoint(x: -r * 0.95, y: r * 0.45), control2: CGPoint(x: -r * 0.85, y: -r * 0.70))
                    petal.addLine(to: CGPoint(x: 0, y: -r * 0.62))
                    petal.addLine(to: CGPoint(x: r * 0.30, y: -r))
                    petal.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: r * 0.85, y: -r * 0.70), control2: CGPoint(x: r * 0.95, y: r * 0.45))
                    petal.closeSubpath()
                    cg.addPath(petal)
                    cg.setFillColor(color(live?.night == true ? 0xE3A9BA : 0xF7C3D1))
                    cg.fillPath()
                case .snow:
                    cg.setStrokeColor(color(c.snow))
                    cg.setLineCap(.round)
                    cg.setLineWidth(r * 0.26)
                    for arm in 0..<3 {
                        let a = CGFloat(arm) * .pi / 3
                        cg.move(to: CGPoint(x: cos(a) * r, y: sin(a) * r))
                        cg.addLine(to: CGPoint(x: -cos(a) * r, y: -sin(a) * r))
                    }
                    cg.strokePath()
                }
                cg.restoreGState()
            }
        }

        /// 登山道上的两个人：远，所以小。
        func climbers(_ t: CGFloat) {
            func figure(_ t: CGFloat, jacket: UInt32, pack: UInt32, hat: UInt32, h: CGFloat) {
                let p = climbPoint(t), foot = CGPoint(x: X(p.x), y: Y(p.y))
                cg.setLineCap(.round)
                func limb(_ a: CGPoint, _ b: CGPoint, _ w: CGFloat, _ hex: UInt32) {
                    cg.move(to: a); cg.addLine(to: b); cg.setStrokeColor(color(hex)); cg.setLineWidth(w * h); cg.strokePath()
                }
                func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: foot.x + x * h, y: foot.y + y * h) }
                limb(at(0.02, -0.42), at(-0.12, 0), 0.13, 0x16263A)
                limb(at(0.02, -0.42), at(0.16, -0.04), 0.13, 0x16263A)
                cg.setFillColor(color(pack))
                cg.fillEllipse(in: CGRect(x: foot.x - 0.20 * h, y: foot.y - 0.80 * h, width: 0.24 * h, height: 0.32 * h))
                limb(at(0.02, -0.44), at(0.08, -0.74), 0.24, jacket)
                cg.setFillColor(color(0xF1C9A5))
                cg.fillEllipse(in: CGRect(x: foot.x + 0.02 * h, y: foot.y - 1.02 * h, width: 0.20 * h, height: 0.20 * h))
                cg.setFillColor(color(hat))
                cg.fill(CGRect(x: foot.x + 0.0 * h, y: foot.y - 1.05 * h, width: 0.26 * h, height: 0.07 * h))
            }
            let h = window.height * 0.062
            figure(max(0, t - 0.035), jacket: 0xF2B84B, pack: 0x2E7D6B, hat: 0xFFFFFF, h: h * 0.92)
            figure(t, jacket: 0xD9402E, pack: 0x24415F, hat: 0x24415F, h: h)
        }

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
            cg.move(to: CGPoint(x: X(x - w), y: Y(y + lift - w * 0.35)))
            cg.addQuadCurve(to: CGPoint(x: X(x), y: Y(y + lift)), control: CGPoint(x: X(x - w * 0.4), y: Y(y + lift - w * 0.75)))
            cg.addQuadCurve(to: CGPoint(x: X(x + w), y: Y(y + lift - w * 0.35)), control: CGPoint(x: X(x + w * 0.4), y: Y(y + lift - w * 0.75)))
            cg.strokePath()
        }
        if let live { skyDetails(live) }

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
        if live != nil {
            // App 里登山道一直通到山顶：雪线以上的一段画在雪上。
            for i in 1..<Self.summitTrail.count {
                cg.move(to: CGPoint(x: X(Self.summitTrail[i - 1].0), y: Y(Self.summitTrail[i - 1].1)))
                cg.addLine(to: CGPoint(x: X(Self.summitTrail[i].0), y: Y(Self.summitTrail[i].1)))
                cg.setStrokeColor(color(c.ridges[0], 0.55))
                cg.setLineWidth(S * 0.0036)
                cg.strokePath()
            }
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
        if let live, live.climb > Self.foothill {
            climbers(Self.climb(live.climb, step: live.step))
        } else {
            let tall = window.height * 0.150, small = window.height * 0.136
            let dx = Self.foothillStep * (live?.step ?? 0)
            let footBehind = CGPoint(x: X(0.118 + dx), y: Y(slope(0.118 + dx))), footAhead = CGPoint(x: X(0.222 + dx), y: Y(slope(0.222 + dx)))
            // 牵着的手：前面的人往后伸，后面的人往前伸，握在两人中间。
            let hands = CGPoint(x: (footBehind.x + footAhead.x) / 2 + small * 0.05, y: (footBehind.y + footAhead.y) / 2 - small * 0.56)
            hiker(foot: footBehind, h: small, jacket: 0xF2B84B, pack: 0x2E7D6B, hat: 0xFFFFFF, pole: false, ponytail: true, frontHand: hands)
            hiker(foot: footAhead, h: tall, jacket: 0xD9402E, pack: 0x24415F, hat: 0x24415F, pole: true, ponytail: false, backHand: hands)
            cg.setFillColor(color(0xF1C9A5))
            cg.fillEllipse(in: CGRect(x: hands.x - tall * 0.042, y: hands.y - tall * 0.042, width: tall * 0.084, height: tall * 0.084))
        }
        if let drift = live?.drift { flakes(drift) }
    }
}
