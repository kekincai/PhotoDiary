import CoreGraphics
import CoreText
import Foundation

/// 印：平涂的朱红，字是白的，和图标那枚邮票同一种画法。没有毛边、飞白、做旧，边是干净的几何线，见 docs/seal-design.md。
/// 只用 CoreGraphics、CoreText：图标脚本（macOS 命令行）、iPhone、Watch、小组件共用。
public nonisolated enum SealInk {
    public enum Tone: Hashable, Sendable {
        /// 浅色界面、深色界面、单色（锁屏小组件，交给系统着色）。
        case light, dark, tinted
    }

    public struct Style: Hashable, Sendable {
        public var tone: Tone
        /// 印面：原印或用的人自己的字。日期印不看它。
        public var face: SealFace

        public init(tone: Tone = .light, face: SealFace = .original) {
            self.tone = tone
            self.face = face
        }
    }

    /// 透明底的印，`pixels × pixels`，印面占满。
    public static func impression(pixels: Int, style: Style) -> CGImage? {
        render(pixels: pixels) { cg, side in
            let red = color(style.tone), white = paper(style.tone)
            if style.face.isOriginal { DiarySeal.draw(in: cg, size: side, ink: red, paper: white) }
            else { engrave(style.face, in: cg, side: side, ink: red, paper: white) }
        }
    }

    /// 日期印：一轮朱红的圆，`text`（一到两位数字）是白字。写了的那天是一个小太阳。
    public static func dateStamp(pixels: Int, text: String, style: Style) -> CGImage? {
        render(pixels: pixels) { cg, side in
            cg.setFillColor(color(style.tone))
            cg.fillEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
            carve(text, in: cg, side: side, color: paper(style.tone))
        }
    }

    // MARK: - 配色

    /// 朱红。深色界面上亮一点；单色时是一块近黑，字是透出来的。
    public static func color(_ tone: Tone) -> CGColor {
        switch tone {
        case .light: MarkPalette.rgb(MarkPalette.light.vermilion)
        case .dark: MarkPalette.rgb(MarkPalette.dark.vermilion)
        case .tinted: MarkPalette.rgb(MarkPalette.tinted.vermilion)
        }
    }

    static func paper(_ tone: Tone) -> CGColor {
        tone == .tinted ? CGColor(colorSpace: MarkPalette.space, components: [0, 0, 0, 0])! : MarkPalette.rgb(0xFFFFFF)
    }

    // MARK: - 渲染

    /// `draw` 里 y 朝下、原点在印面左上角。单色的字是挖空的：用 copy 混合把底色换成透明。
    private static func render(pixels: Int, draw: (CGContext, CGFloat) -> Void) -> CGImage? {
        guard pixels >= 4, pixels <= 4096,
              let cg = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                 space: MarkPalette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        cg.translateBy(x: 0, y: CGFloat(pixels))
        cg.scaleBy(x: 1, y: -1)
        cg.setBlendMode(.copy)
        draw(cg, CGFloat(pixels))
        return cg.makeImage()
    }

    /// 刻掉数字：粗圆头字，字高占印面 46%，两位数压窄到占宽 60%。cg 是 y 朝下、原点在印面左上角。
    private static func carve(_ text: String, in cg: CGContext, side: CGFloat, color: CGColor) {
        guard !text.isEmpty else { return }
        let font = dateFont(size: 100)
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true] as [CFString: Any] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, text as CFString, attributes) else { return }
        let line = CTLineCreateWithAttributedString(string)
        // 按字形本身的墨迹框量，不按行高：数字的上下留白各家字体不一样。
        let ink = CTLineGetImageBounds(line, nil)
        guard ink.width > 0, ink.height > 0 else { return }
        let sy = side * 0.46 / ink.height
        let sx = min(sy, text.count > 1 ? side * 0.60 / ink.width : .infinity)
        cg.saveGState()
        // CoreText 按 y 朝上画：翻回去，再把墨迹框的中心放到印面中心。
        cg.translateBy(x: side / 2, y: side / 2)
        cg.scaleBy(x: sx, y: -sy)
        cg.translateBy(x: -ink.midX, y: -ink.midY)
        cg.textPosition = .zero
        cg.setFillColor(color)
        CTLineDraw(line, cg)
        cg.restoreGState()
    }

    /// 文字印面：白文是实底（方或圆）上的白字，朱文是外框加同色的字。cg 是 y 朝下、原点在印面左上角。
    private static func engrave(_ face: SealFace, in cg: CGContext, side: CGFloat, ink red: CGColor, paper white: CGColor) {
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let round = face.layoutShape == .round
        let corner = side * SealFace.corner
        func outline(_ rect: CGRect, corner r: CGFloat) -> CGPath {
            round ? CGPath(ellipseIn: rect, transform: nil) : CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        }
        let ink: CGColor
        if face.cut == .white {
            cg.setFillColor(red)
            cg.addPath(outline(bounds, corner: corner))
            cg.fillPath()
            ink = white
        } else {
            // 外框的外沿就是印面的边。
            let line = side * SealFace.frameWidth
            cg.setStrokeColor(red)
            cg.setLineWidth(line)
            let inset = bounds.insetBy(dx: line / 2, dy: line / 2)
            cg.addPath(outline(inset, corner: max(corner - line / 2, 0)))
            cg.strokePath()
            ink = red
        }
        let font = faceFont(size: 100)
        for (character, cell) in zip(face.characters, face.cells()) {
            let rect = CGRect(x: cell.rect.minX * side, y: cell.rect.minY * side,
                              width: cell.rect.width * side, height: cell.rect.height * side)
            glyph(character, font: font, in: rect, stretch: cell.stretch, color: ink, cg)
        }
    }

    /// 一个字压到格子的 86%；不够方的字横向拉到格宽的 80%；`stretch` 时纵横都拉满。
    private static func glyph(_ text: String, font: CTFont, in cell: CGRect, stretch: Bool, color: CGColor, _ cg: CGContext) {
        // 不写颜色的话 CoreText 一律画黑。
        let attributes = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true] as [CFString: Any] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, text as CFString, attributes) else { return }
        let line = CTLineCreateWithAttributedString(string)
        let ink = CTLineGetImageBounds(line, nil)
        guard ink.width > 0, ink.height > 0 else { return }
        let fit = 0.86
        var sx = min(fit * cell.width / ink.width, fit * cell.height / ink.height), sy = sx
        if stretch {
            sx = fit * cell.width / ink.width
            sy = fit * cell.height / ink.height
        } else if ink.width * sx < 0.80 * cell.width {
            // 拉宽最多 1.5 倍：上下排的两字印格子是扁的，窄字（“日”）拉满会成一块砖。
            sx = min(0.80 * cell.width / ink.width, sx * 1.5)
        }
        cg.saveGState()
        cg.translateBy(x: cell.midX, y: cell.midY)
        cg.scaleBy(x: sx, y: -sy)
        cg.translateBy(x: -ink.midX, y: -ink.midY)
        cg.textPosition = .zero
        cg.setFillColor(color)
        CTLineDraw(line, cg)
        cg.restoreGState()
    }

    /// 文字印面用的字：系统圆体最粗一档，汉字接到系统的黑体。不用下载的字体，画出来就是最终的样子。
    public static func faceFont(size: CGFloat) -> CTFont { rounded(size: size, weight: 0.56) }

    /// 日期印的数字：SF Rounded Heavy。
    private static func dateFont(size: CGFloat) -> CTFont { rounded(size: size, weight: 0.56) }

    private static func rounded(size: CGFloat, weight: CGFloat) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        // UIFontDescriptor.withDesign(.rounded) 用的就是这个属性；CoreText 没有公开常量。
        let traits: [CFString: Any] = [kCTFontWeightTrait: weight, "NSCTFontUIFontDesignTrait" as CFString: "NSCTFontUIFontDesignRounded"]
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base),
                                                                  [kCTFontTraitsAttribute: traits] as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }
}
