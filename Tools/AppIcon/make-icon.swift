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

    typealias Stamp = StampScene.Look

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

        StampScene.draw(in: cg, window: window, unit: S, look: c)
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
