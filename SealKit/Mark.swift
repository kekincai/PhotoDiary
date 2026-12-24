import CoreGraphics

public nonisolated enum MarkPalette: Sendable {
    case light, dark, tinted

    public var paper: UInt32 { self == .light ? 0xFFFCF6 : 0x10111D }
    public var vermilion: UInt32 {
        switch self {
        case .light: 0xE2452F
        case .dark: 0xE65540
        case .tinted: 0x181818
        }
    }
    public var inkTone: SealInk.Tone {
        switch self {
        case .light: .light
        case .dark: .dark
        case .tinted: .tinted
        }
    }

    public static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    public static func rgb(_ hex: UInt32) -> CGColor {
        let components = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
        return CGColor(colorSpace: space, components: components + [1])!
    }
}

/// 品牌标识：一轮朱红的太阳，是一枚圆印，白文篆书“本”（日 + 本）。图标邮票里的太阳、启动屏、App 里的原印共用这一份。
/// 字是自己画的铁线篆：细而匀的圆头线，字形瘦长，不取任何字体的轮廓。印边是一圈联珠加一道细线。
public nonisolated enum DiarySeal {
    /// 启动屏和开屏上那枚印的直径（pt）。
    public static let launchSize: CGFloat = 96

    public static func draw(in cg: CGContext, size: CGFloat, palette: MarkPalette, progress: CGFloat = 1) {
        draw(in: cg, size: size, ink: MarkPalette.rgb(palette.vermilion), paper: MarkPalette.rgb(0xFFFFFF), progress: progress)
    }

    /// `ink` 是印面的底，`paper` 是字和圈。cg 是 y 朝下、原点在印面左上角，`size` 是直径（像素）。
    /// `progress`：首次读取照片库时，字按进度从上往下显出来。
    public static func draw(in cg: CGContext, size: CGFloat, ink: CGColor, paper: CGColor, progress: CGFloat = 1) {
        cg.saveGState()
        defer { cg.restoreGState() }
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        cg.setFillColor(ink)
        cg.fillEllipse(in: bounds)
        cg.setStrokeColor(paper)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        // 印边：一圈联珠（小圆点），里面再一道细线。小到画不清时从细的开始省掉，否则糊成一片。
        let center = CGPoint(x: size / 2, y: size / 2)
        if size * beadRadius >= 1.2 {
            cg.setFillColor(paper)
            for i in 0..<beadCount {
                let angle = CGFloat(i) / CGFloat(beadCount) * 2 * .pi
                let x = center.x + cos(angle) * size * beadOrbit, y = center.y + sin(angle) * size * beadOrbit
                cg.fillEllipse(in: CGRect(x: x - size * beadRadius, y: y - size * beadRadius,
                                          width: size * beadRadius * 2, height: size * beadRadius * 2))
            }
        }
        if size * ring.width >= 0.9 {
            cg.setLineWidth(size * ring.width)
            cg.strokeEllipse(in: bounds.insetBy(dx: size * ring.inset, dy: size * ring.inset))
        }
        cg.clip(to: CGRect(x: 0, y: 0, width: size, height: size * min(1, max(0, progress))))
        cg.addPath(glyph(in: glyphBox(in: bounds)))
        cg.setLineWidth(size * strokeWidth)
        cg.strokePath()
    }

    /// 以下都按印面直径算。
    public static let strokeWidth: CGFloat = 0.042
    /// 联珠：珠子的个数、圆心所在的半径、珠子的半径。
    public static let beadCount = 40
    public static let beadOrbit: CGFloat = 0.432
    public static let beadRadius: CGFloat = 0.0135
    /// 联珠里面那道细线。
    public static let ring = (inset: CGFloat(0.115), width: CGFloat(0.014))

    /// 字的范围：高占直径的 44%，宽是高的 0.64，居中。四周留出一圈红，字不顶着印边。
    public static func glyphBox(in bounds: CGRect) -> CGRect {
        let height = bounds.height * 0.44, width = height * 0.64
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
    }

    /// 篆书“本”的骨架，放进 `rect`（y 朝下）：“木”加根上一横。
    /// 中间一竖到底；上面两枝是向上张开的弧，落在树干三分之一处；下面两根从树干分出去，先平后垂，脚向外撇；一横横在两根之间。
    public static func glyph(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        path.move(to: p(0.5, 0))
        path.addLine(to: p(0.5, 1))
        for side in [CGFloat(-1), 1] {
            path.move(to: p(0.5 + side * 0.46, 0.07))
            path.addCurve(to: p(0.5, 0.37), control1: p(0.5 + side * 0.46, 0.27), control2: p(0.5 + side * 0.26, 0.37))
            path.move(to: p(0.5, 0.50))
            path.addCurve(to: p(0.5 + side * 0.50, 0.97), control1: p(0.5 + side * 0.34, 0.52), control2: p(0.5 + side * 0.40, 0.72))
        }
        path.move(to: p(0.30, 0.80))
        path.addLine(to: p(0.70, 0.80))
        return path
    }
}
