import CoreGraphics
import CoreText
import Foundation

/// 印蜕：印泥留在纸上的痕迹，见 docs/seal-design.md“印蜕怎么画”。
/// 只用 CoreGraphics 和逐像素计算：图标脚本（macOS 命令行）、iPhone、Watch、小组件共用，Watch 没有 CoreImage。
/// 同一个种子永远得到同一张图。
public nonisolated enum SealInk {
    public enum Tone: Hashable, Sendable {
        case light, dark, tinted
    }

    public struct Style: Hashable, Sendable {
        /// 品牌标识用固定种子；开屏每次落印换一个。
        public var seed: UInt32
        /// 0.5 轻按（飞白多）… 1 按实（墨足）。
        public var pressure: CGFloat
        public var tone: Tone
        /// 印面：原印或用的人自己的字。日期印不看它。
        public var face: SealFace

        public init(seed: UInt32 = 199609, pressure: CGFloat = 0.85, tone: Tone = .light, face: SealFace = .original) {
            self.seed = seed
            self.pressure = pressure
            self.tone = tone
            self.face = face
        }
    }

    /// 图像四周各留的边（占边长的比例），给毛边和油晕；印面占中间。
    public static let margin: CGFloat = 0.06
    public static var faceFraction: CGFloat { 1 - 2 * margin }

    /// 透明底、预乘 alpha 的印蜕，`pixels × pixels`。
    /// `scale` 是每 pt 几个像素：印面显示不到 28 pt 时不做针孔，只留毛边、厚薄和堆墨，否则看着脏。
    public static func impression(pixels: Int, style: Style, scale: CGFloat = 1) -> CGImage? {
        let points = CGFloat(pixels) * faceFraction / max(scale, 0.01)
        return render(pixels: pixels, style: style, shape: .seal(style.face), pinholes: points >= 28)
    }


    /// 日期印：整块朱砂，`text`（一到两位数字）是刻掉的白文，印泥步骤和 `impression` 相同。不画边框线。
    public static func dateStamp(pixels: Int, text: String, style: Style, scale: CGFloat = 1) -> CGImage? {
        let points = CGFloat(pixels) * faceFraction / max(scale, 0.01)
        return render(pixels: pixels, style: style, shape: .date(text), pinholes: points >= 28)
    }

    // MARK: - 配色

    struct Ink: Sendable {
        var thin: SIMD3<Float>, thinAlpha: Float
        var thick: SIMD3<Float>, thickAlpha: Float
        var heap: SIMD3<Float>
    }

    static func ink(_ tone: Tone) -> Ink {
        switch tone {
        case .light, .tinted:
            Ink(thin: rgb(0xDE4A32), thinAlpha: 0.86, thick: rgb(0xC9291C), thickAlpha: 0.97, heap: rgb(0xA81D14))
        case .dark:
            Ink(thin: rgb(0xDA4A33), thinAlpha: 0.90, thick: rgb(0xBE2A1D), thickAlpha: 0.98, heap: rgb(0x9C2016))
        }
    }

    static let halo = rgb(0xE8A070)
    static let haloAlpha: Float = 0.06

    public static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        SIMD3(Float((hex >> 16) & 255), Float((hex >> 8) & 255), Float(hex & 255)) / 255
    }

    // MARK: - 渲染

    private enum Shape: Equatable { case seal(SealFace), date(String) }

    private static func render(pixels: Int, style: Style, shape: Shape, pinholes: Bool) -> CGImage? {
        guard pixels >= 4, pixels <= 4096 else { return nil }
        // 小图先在 2–3 倍大的格子里算再缩小：颗粒仍按输出像素算，但边缘和针孔不会锯齿、发脏。
        let k = pixels < 96 ? 3 : pixels < 256 ? 2 : 1
        let n = pixels * k
        let count = n * n
        let L = Float(n)
        let px = Float(k)
        let seed = style.seed
        let pressure = Float(min(max(style.pressure, 0.3), 1.1))
        let palette = ink(style.tone)
        let margin = Float(Self.margin) * L
        let face = L - 2 * margin

        var thin = false
        if case .seal(let face) = shape, face.cut == .red, !face.isOriginal { thin = true }

        // 1. 印面遮罩：沾墨的地方是 1。
        let m0 = faceMask(n: n, shape: shape)

        // 2. 手刻的边：取样坐标用低频噪声扭一下，直线不再笔直。
        var warpX = [Float](repeating: 0, count: count)
        var warpY = [Float](repeating: 0, count: count)
        let wobble: Float = 0.005
        addNoise(&warpX, n: n, cell: 0.22 * L, seed: seed &+ 11, amplitude: wobble * L)
        addNoise(&warpY, n: n, cell: 0.22 * L, seed: seed &+ 12, amplitude: wobble * L)
        addNoise(&warpX, n: n, cell: 0.05 * L, seed: seed &+ 13, amplitude: 0.0015 * L)
        addNoise(&warpY, n: n, cell: 0.05 * L, seed: seed &+ 14, amplitude: 0.0015 * L)
        // 扭动里的整体斜率会让整枚印看着多转了一两度，去掉，只留局部的不直。
        detrend(&warpX, n: n)
        detrend(&warpY, n: n)
        var m1 = [Float](repeating: 0, count: count)
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                m1[i] = sample(m0, n: n, x: Float(x) + warpX[i], y: Float(y) + warpY[i])
            }
        }
        warpX = []
        warpY = []

        // 3. 墨往外挤：模糊后加高频噪声，阈值略低于 0.5，边缘成毛边、微微鼓出，细字口被糊住一点。
        let spread = blur(m1, n: n, sigma: max(0.006 * L, 0.6 * px))
        var fray = [Float](repeating: 0, count: count)
        addNoise(&fray, n: n, cell: 1.1 * px, seed: seed &+ 21, amplitude: 0.55)
        addNoise(&fray, n: n, cell: 3.2 * px, seed: seed &+ 22, amplitude: 0.45)
        addNoise(&fray, n: n, cell: 7 * px, cellY: 2.4 * px, seed: seed &+ 23, amplitude: 0.30)

        // 4. 压力场：左下重、右上轻，叠两层低频噪声。
        var lump = [Float](repeating: 0, count: count)
        addNoise(&lump, n: n, cell: 0.38 * L, seed: seed &+ 31, amplitude: 0.17)
        addNoise(&lump, n: n, cell: 0.14 * L, seed: seed &+ 32, amplitude: 0.09)

        // 5. 飞白：纸纹，细颗粒加大小不一的纤维团（横向略长）。
        // 值噪声的团都落在格点上，单独取阈值会排成一排排等距的短杠；取样前把坐标扭乱，周期感就没了。
        var paper = [Float](repeating: 0, count: count)
        if pinholes {
            var raw = [Float](repeating: 0, count: count)
            addNoise(&raw, n: n, cell: 4.2 * px, cellY: 3.5 * px, seed: seed &+ 42, amplitude: 0.30)
            addNoise(&raw, n: n, cell: 9 * px, cellY: 7.5 * px, seed: seed &+ 43, amplitude: 0.30)
            addNoise(&raw, n: n, cell: 0.06 * L, seed: seed &+ 44, amplitude: 0.30)
            var twistX = [Float](repeating: 0, count: count)
            var twistY = [Float](repeating: 0, count: count)
            addNoise(&twistX, n: n, cell: 11 * px, seed: seed &+ 45, amplitude: 9 * px)
            addNoise(&twistY, n: n, cell: 11 * px, seed: seed &+ 46, amplitude: 9 * px)
            addNoise(&twistX, n: n, cell: 0.08 * L, seed: seed &+ 47, amplitude: 0.02 * L)
            addNoise(&twistY, n: n, cell: 0.08 * L, seed: seed &+ 48, amplitude: 0.02 * L)
            let shiftX = 4.5 * px + 0.01 * L, shiftY = shiftX
            for y in 0..<n {
                for x in 0..<n {
                    let i = y * n + x
                    paper[i] = sample(raw, n: n, x: Float(x) + twistX[i] - shiftX, y: Float(y) + twistY[i] - shiftY)
                }
            }
            // 细颗粒不扭：扭过的细噪声会变成一条条蠕虫。
            addNoise(&paper, n: n, cell: 1.5 * px, seed: seed &+ 41, amplitude: 0.26)
        }

        // 墨色不匀：薄厚斑驳，不留大片平色。
        var mottle = [Float](repeating: 0, count: count)
        addNoise(&mottle, n: n, cell: 0.09 * L, seed: seed &+ 51, amplitude: 0.55)
        addNoise(&mottle, n: n, cell: max(5 * px, 0.025 * L), seed: seed &+ 52, amplitude: 0.45)

        // 外框朝轻的一侧断几处：缺口垂直于边，从外往里咬。
        var notchX = [Float](repeating: 0, count: count)
        var notchY = [Float](repeating: 0, count: count)
        addNoise(&notchX, n: n, cell: 0.022 * L, cellY: 0.06 * L, seed: seed &+ 61, amplitude: 1)
        addNoise(&notchY, n: n, cell: 0.06 * L, cellY: 0.022 * L, seed: seed &+ 62, amplitude: 1)

        // 6. 堆墨：遮罩减去它的模糊，在沾墨区内缘为正。
        let wide = blur(m1, n: n, sigma: 0.012 * L)

        var coverage = [Float](repeating: 0, count: count)
        var thickness = [Float](repeating: 0, count: count)
        var heaped = [Float](repeating: 0, count: count)
        for y in 0..<n {
            let v = (Float(y) + 0.5 - margin) / face
            for x in 0..<n {
                let i = y * n + x
                let u = (Float(x) + 0.5 - margin) / face
                // 左下 1、右上 0。
                let heavy = clamp(((1 - u) + v) / 2)
                var body = spread[i] + 0.30 * (fray[i] - 0.65)
                // 缺口在阈值之前挖，边缘和别处一样毛。
                let dx = min(u, 1 - u), dy = min(v, 1 - v)
                let d = min(dx, dy)
                if d < 0.085 {
                    let light = min(smoothstep(0.45, 0.85, 1 - heavy) * (1.6 - pressure), 1)
                    let cut = 0.66 + 0.30 * d / 0.085
                    let notch = dy < dx ? notchX[i] : notchY[i]
                    body -= smoothstep(cut, cut + 0.06, notch) * light * 0.8
                }
                // 朱文的墨只在细笔画上：阈值往外挤，笔画略粗，小尺寸也不断。
                let edge = thin ? smoothstep(0.31, 0.43, body) : smoothstep(0.40, 0.52, body)
                if edge <= 0 { continue }
                // 压力低时整体变轻，但一角重一角轻不变：重角仍接近实心，露纸集中在轻角和外沿。
                let rim = max(0, 1 - min(min(u, 1 - u), min(v, 1 - v)) / 0.08)
                let p = 1 - 0.30 * (1 - heavy) + (lump[i] - 0.13) - (1 - pressure) * 0.6 - 0.10 * rim
                var ink = edge
                var soft: Float = 1
                if pinholes {
                    // 重处阈值 0.05（几乎实心），轻处 0.42（斑驳露纸）；深色纸上露出来的是黑洞，减一半。
                    let level = clamp((p - 0.45) / 0.35)
                    let threshold = (0.42 - 0.37 * level) * (style.tone == .light ? 1 : 0.62)
                    let t = clamp(0.5 + (paper[i] - 0.58) * 1.8)
                    // 露纸的地方不全白，留一层极薄的粉。
                    let hole = smoothstep(threshold - 0.05, threshold + 0.05, t)
                    ink *= hole + (1 - hole) * 0.10 * mottle[i]
                    soft = smoothstep(threshold - 0.02, threshold + 0.30, t)
                }
                let heap = smoothstep(0.02, 0.24, m1[i] - wide[i]) * edge
                // 印泥是不透明的膏：厚占主导，薄色只在飞白边上和轻的一角。
                var t = 0.62 + 0.38 * smoothstep(0.45, 0.85, p) + (mottle[i] - 0.5) * 0.30 + (fray[i] - 0.65) * 0.12
                t = clamp(t) * (0.35 + 0.65 * soft) * (0.6 + 0.4 * edge) + 0.2 * heap
                coverage[i] = ink
                thickness[i] = t
                heaped[i] = heap
            }
        }

        // 7. 厚度：只取墨层内部的起伏当高度，左上来光，亮度 ±3%。
        // 不拿覆盖率当高度：那样字口一圈会发亮发暗，白字像压凹的枕头。
        var height = [Float](repeating: 0, count: count)
        for i in 0..<count { height[i] = mottle[i] + (fray[i] - 0.65) * 0.25 }
        height = blur(height, n: n, sigma: 0.8 * px)

        // 9. 油晕（只在浅色纸）：垫在最下面。
        let oil = style.tone == .light ? blur(m1, n: n, sigma: 0.015 * L) : []

        // 8. 上色，再按 k×k 缩回输出尺寸（预乘）。
        var out = [Float](repeating: 0, count: pixels * pixels * 4)
        let thinLuma = luma(palette.thin)
        // 深色纸上同样的明暗显得重，收一点。
        let relief: Float = style.tone == .dark ? 0.02 : 0.03
        let weight = 1 / Float(k * k)
        for y in 0..<n {
            for x in 0..<n {
                let i = y * n + x
                var r: Float = 0, g: Float = 0, b: Float = 0, a: Float = 0
                let c = coverage[i]
                if c > 0 {
                    let t = thickness[i]
                    var color = mix(palette.thin, palette.thick, clamp(t))
                    color = mix(color, palette.heap, clamp(heaped[i] * 0.8 + max(t - 1, 0)))
                    let alpha = c * (palette.thinAlpha + (palette.thickAlpha - palette.thinAlpha) * clamp(t))
                    let xl = height[y * n + max(x - 1, 0)], xr = height[y * n + min(x + 1, n - 1)]
                    let yu = height[max(y - 1, 0) * n + x], yd = height[min(y + 1, n - 1) * n + x]
                    let slope = ((xr - xl) + (yd - yu)) * 0.5 * px
                    // 靠近边缘和飞白处不起伏。
                    let inside = smoothstep(0.6, 0.85, spread[i]) * c
                    let shade = max(-relief, min(relief, slope * 1.5)) * inside
                    let grain = (hash(Int32(x), Int32(y), seed &+ 71) - 0.5) * 0.06
                    color *= 1 + shade + grain
                    if style.tone == .tinted {
                        let v = min(0.55 + 0.45 * luma(color) / thinLuma, 1)
                        color = SIMD3(repeating: v)
                    }
                    color = simd_clamp01(color)
                    r = color.x * alpha; g = color.y * alpha; b = color.z * alpha; a = alpha
                }
                if !oil.isEmpty {
                    let h = min(oil[i] * 1.6, 1) * haloAlpha * (1 - a)
                    r += halo.x * h; g += halo.y * h; b += halo.z * h; a += h
                }
                if a == 0 { continue }
                let o = ((y / k) * pixels + x / k) * 4
                out[o] += r * weight
                out[o + 1] += g * weight
                out[o + 2] += b * weight
                out[o + 3] += a * weight
            }
        }
        return image(out, pixels: pixels)
    }

    // MARK: - 遮罩

    private static func faceMask(n: Int, shape: Shape) -> [Float] {
        guard let cg = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [Float](repeating: 0, count: n * n) }
        cg.setFillColor(gray: 0, alpha: 1)
        cg.fill(CGRect(x: 0, y: 0, width: n, height: n))
        // 和 App 里一样 y 朝下：内存第一行就是图的顶边。
        cg.translateBy(x: 0, y: CGFloat(n))
        cg.scaleBy(x: 1, y: -1)
        let inset = CGFloat(n) * margin
        let side = CGFloat(n) - 2 * inset
        cg.translateBy(x: inset, y: inset)
        let white = CGColor(gray: 1, alpha: 1), black = CGColor(gray: 0, alpha: 1)
        switch shape {
        case .seal(let face) where face.isOriginal:
            DiarySeal.draw(in: cg, size: side, ink: white, paper: black)
        case .seal(let face):
            engrave(face, in: cg, side: side)
        case .date(let text):
            cg.setFillColor(white)
            cg.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: side, height: side),
                              cornerWidth: side * 0.08, cornerHeight: side * 0.08, transform: nil))
            cg.fillPath()
            carve(text, in: cg, side: side)
        }
        guard let data = cg.data else { return [Float](repeating: 0, count: n * n) }
        let bytes = data.bindMemory(to: UInt8.self, capacity: n * n)
        var mask = [Float](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n { mask[y * n + x] = Float(bytes[y * n + x]) / 255 }
        }
        return mask
    }

    /// 刻掉数字：粗圆头字，字高占印面 58%，两位数压窄到占宽 78%。cg 是 y 朝下、原点在印面左上角。
    private static func carve(_ text: String, in cg: CGContext, side: CGFloat) {
        guard !text.isEmpty else { return }
        let font = dateFont(size: 100)
        let attributes = [kCTFontAttributeName: font] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, text as CFString, attributes) else { return }
        let line = CTLineCreateWithAttributedString(string)
        // 按字形本身的墨迹框量，不按行高：数字的上下留白各家字体不一样。
        let ink = CTLineGetImageBounds(line, nil)
        guard ink.width > 0, ink.height > 0 else { return }
        let sy = side * 0.58 / ink.height
        let sx = min(sy, text.count > 1 ? side * 0.78 / ink.width : .infinity)
        cg.saveGState()
        // CoreText 按 y 朝上画：翻回去，再把墨迹框的中心放到印面中心。
        cg.translateBy(x: side / 2, y: side / 2)
        cg.scaleBy(x: sx, y: -sy)
        cg.translateBy(x: -ink.midX, y: -ink.midY)
        cg.textPosition = .zero
        cg.setFillColor(CGColor(gray: 0, alpha: 1))
        CTLineDraw(line, cg)
        cg.restoreGState()
    }

    /// 文字印面：白文是红底（方或圆）减去字，朱文是外框加字。cg 是 y 朝下、原点在印面左上角，沾墨画白。
    private static func engrave(_ face: SealFace, in cg: CGContext, side: CGFloat) {
        let white = CGColor(gray: 1, alpha: 1), black = CGColor(gray: 0, alpha: 1)
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let round = face.layoutShape == .round
        let corner = side * SealFace.corner
        func outline(_ rect: CGRect, corner r: CGFloat) -> CGPath {
            round ? CGPath(ellipseIn: rect, transform: nil) : CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        }
        let ink: CGColor
        if face.cut == .white {
            cg.setFillColor(white)
            cg.addPath(outline(bounds, corner: corner))
            cg.fillPath()
            ink = black
        } else {
            // 外框的外沿就是印面的边。
            let line = side * SealFace.frameWidth
            cg.setStrokeColor(white)
            cg.setLineWidth(line)
            let inset = bounds.insetBy(dx: line / 2, dy: line / 2)
            cg.addPath(outline(inset, corner: max(corner - line / 2, 0)))
            cg.strokePath()
            ink = white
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
        // 不写颜色的话 CoreText 一律画黑；朱文的字要画白（沾墨）。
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

    /// 印面用的字体：宋体最粗一档。宋体在 iOS 上是按需下载的（`DiaryFonts.prepare()` 请求），没到之前用系统衬线体最粗一档，
    /// 汉字接到冬青黑体以外的明朝体（Hiragino Mincho），气质接近宋体，换过去不突兀。字体到了由 `SealMark.fontsDidChange()` 重画。
    public static let songtiBlack = "STSongti-SC-Black"

    /// 测试用：当宋体没装，走回退字体。
    nonisolated(unsafe) public static var ignoresSongtiForTesting = false

    public static var hasSongtiBlack: Bool { installedFont(songtiBlack, size: 12) != nil }

    public static func faceFont(size: CGFloat) -> CTFont {
        if !ignoresSongtiForTesting, let songti = installedFont(songtiBlack, size: size) { return songti }
        return serifFallback(size: size)
    }

    /// `CTFontCreateWithName` 找不到时会悄悄给一个别的字体，所以比对 PostScript 名。
    private static func installedFont(_ name: String, size: CGFloat) -> CTFont? {
        let font = CTFontCreateWithName(name as CFString, size, nil)
        return CTFontCopyPostScriptName(font) as String == name ? font : nil
    }

    /// 系统衬线（New York）最粗一档，汉字先找 Hiragino Mincho W6，再按系统的默认顺序找。
    public static func serifFallback(size: CGFloat) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Times-Bold" as CFString, size, nil)
        // UIFontDescriptor.withDesign(.serif) 用的就是这个属性；CoreText 没有公开常量。
        let traits: [CFString: Any] = [kCTFontWeightTrait: 0.62, "NSCTFontUIFontDesignTrait" as CFString: "NSCTFontUIFontDesignSerif"]
        let mincho = CTFontDescriptorCreateWithNameAndSize("HiraMinProN-W6" as CFString, size)
        let attributes: [CFString: Any] = [kCTFontTraitsAttribute: traits, kCTFontCascadeListAttribute: [mincho]]
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base), attributes as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    /// SF Rounded Heavy；系统没有圆体时退回系统粗体。
    private static func dateFont(size: CGFloat) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        // UIFontDescriptor.withDesign(.rounded) 用的就是这个属性；CoreText 没有公开常量。
        let traits: [CFString: Any] = [kCTFontWeightTrait: 0.56, "NSCTFontUIFontDesignTrait" as CFString: "NSCTFontUIFontDesignRounded"]
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base),
                                                                  [kCTFontTraitsAttribute: traits] as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    private static func image(_ rgba: [Float], pixels: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                 space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = cg.data else { return nil }
        let bytes = data.bindMemory(to: UInt8.self, capacity: pixels * pixels * 4)
        for i in 0..<(pixels * pixels * 4) {
            bytes[i] = UInt8(max(0, min(255, (rgba[i] * 255).rounded())))
        }
        return cg.makeImage()
    }

    // MARK: - 噪声和模糊

    /// 整数格点上的哈希，0…1。
    @inline(__always)
    static func hash(_ x: Int32, _ y: Int32, _ seed: UInt32) -> Float {
        var h = UInt32(bitPattern: x) &* 0x8DA6_B343 ^ UInt32(bitPattern: y) &* 0xD816_3841 ^ (seed &* 0xCB1A_B31F &+ 0x9E37_79B9)
        h ^= h >> 15
        h = h &* 0x2C1B_3C6D
        h ^= h >> 12
        h = h &* 0x297A_2D39
        h ^= h >> 15
        return Float(h & 0xFF_FFFF) / Float(0xFF_FFFF)
    }

    /// 值噪声（格点上随机，平滑插值），把 `amplitude × 噪声（0…1）` 叠进 `field`。
    public static func addNoise(_ field: inout [Float], n: Int, cell: Float, cellY: Float? = nil, seed: UInt32, amplitude: Float) {
        let cx = max(cell, 0.5), cy = max(cellY ?? cell, 0.5)
        let gw = Int(Float(n) / cx) + 3, gh = Int(Float(n) / cy) + 3
        var lattice = [Float](repeating: 0, count: gw * gh)
        for j in 0..<gh {
            for i in 0..<gw { lattice[j * gw + i] = hash(Int32(i), Int32(j), seed) }
        }
        let ox = hash(-17, 3, seed), oy = hash(5, -29, seed)
        var xi = [Int](repeating: 0, count: n), xf = [Float](repeating: 0, count: n)
        for x in 0..<n {
            let f = Float(x) / cx + ox
            xi[x] = Int(f)
            let t = f - Float(xi[x])
            xf[x] = t * t * (3 - 2 * t)
        }
        field.withUnsafeMutableBufferPointer { out in
            lattice.withUnsafeBufferPointer { grid in
                for y in 0..<n {
                    let f = Float(y) / cy + oy
                    let j = Int(f)
                    var t = f - Float(j)
                    t = t * t * (3 - 2 * t)
                    let row0 = j * gw, row1 = (j + 1) * gw
                    for x in 0..<n {
                        let i = xi[x], s = xf[x]
                        let a = grid[row0 + i] + (grid[row0 + i + 1] - grid[row0 + i]) * s
                        let b = grid[row1 + i] + (grid[row1 + i + 1] - grid[row1 + i]) * s
                        out[y * n + x] += amplitude * (a + (b - a) * t)
                    }
                }
            }
        }
    }

    /// 减去最小二乘拟合的平面。
    private static func detrend(_ field: inout [Float], n: Int) {
        let c = Float(n - 1) / 2
        var sum: Float = 0, sx: Float = 0, sy: Float = 0, xx: Float = 0
        for y in 0..<n {
            let dy = Float(y) - c
            for x in 0..<n {
                let dx = Float(x) - c, v = field[y * n + x]
                sum += v; sx += v * dx; sy += v * dy; xx += dx * dx
            }
        }
        let mean = sum / Float(n * n), ax = sx / xx, ay = sy / xx
        for y in 0..<n {
            let dy = Float(y) - c
            for x in 0..<n { field[y * n + x] -= mean + ax * (Float(x) - c) + ay * dy }
        }
    }

    /// 近似高斯：三遍盒式模糊。半径不到一个像素时用三点核。
    public static func blur(_ source: [Float], n: Int, sigma: Float) -> [Float] {
        var a = source
        let r = Int((sqrt(sigma * sigma + 0.25) - 0.5).rounded())
        if r == 0 {
            let w = min(0.25, sigma * sigma / 2)
            guard w > 0.001 else { return a }
            var b = a
            for y in 0..<n {
                for x in 0..<n {
                    b[y * n + x] = a[y * n + x] * (1 - 2 * w) + (a[y * n + max(x - 1, 0)] + a[y * n + min(x + 1, n - 1)]) * w
                }
            }
            for y in 0..<n {
                for x in 0..<n {
                    a[y * n + x] = b[y * n + x] * (1 - 2 * w) + (b[max(y - 1, 0) * n + x] + b[min(y + 1, n - 1) * n + x]) * w
                }
            }
            return a
        }
        var b = [Float](repeating: 0, count: n * n)
        for _ in 0..<3 {
            boxPass(a, &b, n: n, r: r, stride: 1, lines: n, lineStride: n)
            boxPass(b, &a, n: n, r: r, stride: n, lines: n, lineStride: 1)
        }
        return a
    }

    private static func boxPass(_ src: [Float], _ dst: inout [Float], n: Int, r: Int, stride: Int, lines: Int, lineStride: Int) {
        let scale = 1 / Float(2 * r + 1)
        src.withUnsafeBufferPointer { s in
            dst.withUnsafeMutableBufferPointer { d in
                for line in 0..<lines {
                    let base = line * lineStride
                    @inline(__always) func at(_ i: Int) -> Float { s[base + max(0, min(n - 1, i)) * stride] }
                    var sum: Float = 0
                    for i in -r...r { sum += at(i) }
                    for i in 0..<n {
                        d[base + i * stride] = sum * scale
                        sum += at(i + r + 1) - at(i - r)
                    }
                }
            }
        }
    }

    @inline(__always)
    private static func sample(_ m: [Float], n: Int, x: Float, y: Float) -> Float {
        let fx = max(0, min(Float(n - 1), x)), fy = max(0, min(Float(n - 1), y))
        let x0 = min(Int(fx), n - 2), y0 = min(Int(fy), n - 2)
        let sx = fx - Float(x0), sy = fy - Float(y0)
        let a = m[y0 * n + x0] + (m[y0 * n + x0 + 1] - m[y0 * n + x0]) * sx
        let b = m[(y0 + 1) * n + x0] + (m[(y0 + 1) * n + x0 + 1] - m[(y0 + 1) * n + x0]) * sx
        return a + (b - a) * sy
    }

    @inline(__always) private static func clamp(_ v: Float) -> Float { max(0, min(1, v)) }

    @inline(__always)
    private static func smoothstep(_ a: Float, _ b: Float, _ v: Float) -> Float {
        let t = clamp((v - a) / (b - a))
        return t * t * (3 - 2 * t)
    }

    @inline(__always)
    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }

    @inline(__always)
    private static func luma(_ c: SIMD3<Float>) -> Float { 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z }

    @inline(__always)
    private static func simd_clamp01(_ c: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(clamp(c.x), clamp(c.y), clamp(c.z))
    }
}
