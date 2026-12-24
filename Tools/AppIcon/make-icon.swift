import Foundation
import CoreGraphics
import CoreText
import ImageIO
import SealKit
import UniformTypeIdentifiers

/// 从仓库根目录执行 Tools/AppIcon/generate.sh，与 App 一起编译同一份图形（印面、印蜕、印石）。
/// `generate.sh --preview <目录>` 另外输出样张，改动印章以后先看样张。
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
                let path = "\(assets)/LaunchSeal.imageset/home\(suffix)@\(scale)x.png"
                try png(launchSeal(scale: CGFloat(scale), dark: palette == .dark)).write(to: URL(filePath: path))
                // 首页动起来以后的和纸：App 里不画两千多根线，直接用这张（和启动图里那一层同一张位图）。
                let paper = "\(assets)/LaunchPaper.imageset/paper\(suffix)@\(scale)x.png"
                try png(Washi.image(scale: CGFloat(scale), dark: palette == .dark)!).write(to: URL(filePath: paper))
            }
        }
        try Data(launchContents.utf8).write(to: URL(filePath: "\(assets)/LaunchSeal.imageset/Contents.json"))
        try Data(launchContents.replacingOccurrences(of: "home", with: "paper").utf8)
            .write(to: URL(filePath: "\(assets)/LaunchPaper.imageset/Contents.json"))
        let shortcut = "\(assets)/ShortcutSeal.imageset"
        try FileManager.default.createDirectory(atPath: shortcut, withIntermediateDirectories: true)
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

    /// 纸上的一枚印蜕：印面占宽度的 74%，居中，转 −2°。纸色带一点点纸纹。
    static func icon(size: Int, palette: MarkPalette) -> CGImage {
        let cg = context(size, size, opaque: true)
        let paper: UInt32 = palette == .tinted ? 0x000000 : palette.paper
        if palette == .tinted {
            cg.setFillColor(CGColor(gray: 0, alpha: 1))
            cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
        } else {
            paperTexture(cg, width: size, height: size, color: paper, seed: 7)
        }
        let face = CGFloat(size) * 0.74
        // 浅色按得稍轻一点留些飞白；深色、单色按实，小尺寸下干净。
        let style = SealInk.Style(pressure: palette == .light ? 0.95 : 1.0, tone: palette.inkTone)
        if let ink = SealInk.impression(pixels: Int((face / SealInk.faceFraction).rounded()), style: style) {
            put(ink, faceCenter: CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2), face: face, rotation: -2, in: cg)
        }
        // 每个通道按离纸色的差取到 4 的倍数：纸色不变，肉眼看不出，PNG 小三成。
        if let data = cg.data?.bindMemory(to: UInt8.self, capacity: cg.bytesPerRow * size) {
            let base = [Int((paper >> 16) & 255), Int((paper >> 8) & 255), Int(paper & 255)]
            for y in 0..<size {
                for x in 0..<size {
                    for k in 0..<3 {
                        let o = y * cg.bytesPerRow + x * 4 + k
                        let d = Int(data[o]) - base[k]
                        let q = base[k] + (d >= 0 ? (d + 2) / 4 : -((-d + 2) / 4)) * 4
                        data[o] = UInt8(max(0, min(255, q)))
                    }
                }
            }
        }
        return cg.makeImage()!
    }

    /// 系统启动屏：每天启动首页的第一帧。和纸、盖好的“記”印（默认印面）、刚抬起的石头（lift 1），透明底（纸色由启动屏的底色给）。
    /// 图和纸面一样大（`Washi.size`），以屏幕中心居中；“石头 + 印”整组的中心对屏幕中心，印落在中心下方 `homeOffset`。
    /// 纸面和印用 App 里同一份位图（同样的像素数、种子），App 第一帧直接显示这张图，动起来再换成分开画的。
    /// iOS 27 没有 @1x 的设备，只出 @2x、@3x。
    static func launchSeal(scale: CGFloat, dark: Bool) -> CGImage {
        let size = Washi.size, side = DiarySeal.launchSize
        let cg = context(Int((size.width * scale).rounded()), Int((size.height * scale).rounded()), opaque: false)
        if let washi = Washi.image(scale: scale, dark: dark) {
            put(washi, in: CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale), cg)
        }
        cg.scaleBy(x: scale, y: scale)
        let mark = CGPoint(x: size.width / 2, y: size.height / 2 + SealStone.homeOffset(side: side))
        // 和 SealMark 一样：印面外留白的整块按 ceil(外框 × 倍率) 个像素画，再摆进外框。
        let pixels = Int((side / SealInk.faceFraction * scale).rounded(.up))
        if let ink = SealInk.impression(pixels: pixels, style: .init(tone: dark ? .dark : .light), scale: scale) {
            put(ink, faceCenter: mark, face: side, in: cg)
        }
        cg.translateBy(x: mark.x - side / 2, y: mark.y - side / 2)
        SealStone.draw(in: cg, side: side, lift: 1, dark: dark)
        return cg.makeImage()!
    }

    static let launchContents = """
    {
      "images" : [
        { "filename" : "home@2x.png", "idiom" : "universal", "scale" : "2x" },
        { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ], "filename" : "home-dark@2x.png", "idiom" : "universal", "scale" : "2x" },
        { "filename" : "home@3x.png", "idiom" : "universal", "scale" : "3x" },
        { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ], "filename" : "home-dark@3x.png", "idiom" : "universal", "scale" : "3x" }
      ],
      "info" : { "author" : "xcode", "version" : 1 }
    }

    """

    /// 桌面长按图标的快捷操作“写日记”：35×35 pt 的画布，平涂的“記”印约 28 pt，字口镂空；纯黑加 alpha，系统按模板着色。
    static func shortcutSeal(scale: CGFloat) -> CGImage {
        let canvas = Int((35 * scale).rounded()), face = 28 * scale
        // 先画灰度遮罩（沾墨 1、字口 0），再变成黑色的 alpha：DiarySeal 的字口是用纸色盖上去的，直接画会是实心黑块。
        let mask = CGContext(data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: canvas,
                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        mask.translateBy(x: 0, y: CGFloat(canvas))
        mask.scaleBy(x: 1, y: -1)
        let inset = (CGFloat(canvas) - face) / 2
        mask.translateBy(x: inset, y: inset)
        DiarySeal.draw(in: mask, size: face, ink: CGColor(gray: 1, alpha: 1), paper: CGColor(gray: 0, alpha: 1))
        let cg = context(canvas, canvas, opaque: false)
        let gray = mask.data!.bindMemory(to: UInt8.self, capacity: canvas * canvas)
        let rgba = cg.data!.bindMemory(to: UInt8.self, capacity: cg.bytesPerRow * canvas)
        for y in 0..<canvas {
            for x in 0..<canvas { rgba[y * cg.bytesPerRow + x * 4 + 3] = gray[y * canvas + x] }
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

    static func paperTexture(_ cg: CGContext, width: Int, height: Int, color: UInt32, seed: UInt32) {
        let n = max(width, height)
        var grain = [Float](repeating: 0, count: n * n)
        // 只要粗一点的纤维和大片的深浅：细到几个像素的随机纹 PNG 压不动，一张图要 1 MB 以上。
        SealInk.addNoise(&grain, n: n, cell: 9, cellY: 5, seed: seed, amplitude: 0.35)
        SealInk.addNoise(&grain, n: n, cell: 24, cellY: 10, seed: seed &+ 1, amplitude: 0.45)
        SealInk.addNoise(&grain, n: n, cell: 90, seed: seed &+ 2, amplitude: 0.20)
        grain = SealInk.blur(grain, n: n, sigma: 2)
        let base = SealInk.rgb(color)
        let data = cg.data!.bindMemory(to: UInt8.self, capacity: cg.bytesPerRow * height)
        for y in 0..<height {
            for x in 0..<width {
                // 亮度 ±1.5%
                let c = base * (1 + (grain[y * n + x] - 0.5) * 0.06)
                let o = y * cg.bytesPerRow + x * 4
                data[o] = UInt8(max(0, min(255, c.x * 255)))
                data[o + 1] = UInt8(max(0, min(255, c.y * 255)))
                data[o + 2] = UInt8(max(0, min(255, c.z * 255)))
                data[o + 3] = 255
            }
        }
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

    /// 让印蜕的印面中心落在 `faceCenter`，印面边长 `face`。
    static func put(_ ink: CGImage, faceCenter c: CGPoint, face: CGFloat, rotation degrees: CGFloat = 0, in cg: CGContext) {
        let outer = face / SealInk.faceFraction
        cg.saveGState()
        cg.translateBy(x: c.x, y: c.y)
        cg.rotate(by: degrees * .pi / 180)
        put(ink, in: CGRect(x: -outer / 2, y: -outer / 2, width: outer, height: outer), cg)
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
    static let lightPaper: UInt32 = 0xFFFCF6
    static let darkPaper: UInt32 = 0x10111D

    static func write(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func save(_ image: CGImage, _ name: String) throws {
            try IconGenerator.png(image).write(to: dir.appending(path: name))
            print("样张 \(dir.appending(path: name).path)")
        }
        try save(single(tone: .light), "ink-1024-light.png")
        try save(single(tone: .dark), "ink-1024-dark.png")
        try save(sizes(), "ink-sizes.png")
        try save(faces(), "faces.png")
        try save(pressures(), "ink-pressure.png")
        try save(stones(), "stone.png")
        try save(homes(), "home.png")
        try save(icons(), "icons.png")
        timing()
    }

    /// 1024 px 的印蜕，旁边是平涂的印面直出，方便对比。
    static func single(tone: SealInk.Tone) -> CGImage {
        let dark = tone == .dark
        let w = 2 * 1100, h = 1160
        let cg = IconGenerator.context(w, h, opaque: true)
        IconGenerator.paperTexture(cg, width: w, height: h, color: dark ? darkPaper : lightPaper, seed: 3)
        let ink = SealInk.impression(pixels: 1024, style: .init(tone: tone))!
        IconGenerator.put(ink, in: CGRect(x: 38, y: 38, width: 1024, height: 1024), cg)
        let face = 1024 * SealInk.faceFraction
        cg.saveGState()
        cg.translateBy(x: 1100 + 38 + 1024 * SealInk.margin, y: 38 + 1024 * SealInk.margin)
        DiarySeal.draw(in: cg, size: face, palette: dark ? .dark : .light)
        cg.restoreGState()
        let gray: CGFloat = dark ? 0.6 : 0.45
        IconGenerator.label("SealInk.impression 1024 px  pressure 0.85  seed 199609", at: CGPoint(x: 40, y: 1120), gray: gray, in: cg)
        IconGenerator.label("DiarySeal.draw（旧的平涂印面）", at: CGPoint(x: 1140, y: 1120), gray: gray, in: cg)
        return cg.makeImage()!
    }

    /// 同一枚印蜕在各尺寸（印面像素，按 1x 算是否做针孔），浅、深两行；
    /// 下面是日期印 44 / 34 / 26 / 20 pt 的“8”“18”“31”，按 @3x 生成、以 @2x 大小摆出来，浅、深两行。
    static func sizes() -> CGImage {
        let faces: [CGFloat] = [120, 84, 60, 40, 30, 22]
        let w = 1400, row = 200, dateRow = 130
        let h = row * 2 + dateRow * 2 + 40
        let cg = IconGenerator.context(w, h, opaque: true)
        IconGenerator.fill(cg, CGRect(x: 0, y: 0, width: w, height: h), lightPaper)
        IconGenerator.fill(cg, CGRect(x: 0, y: row, width: w, height: row), darkPaper)
        IconGenerator.fill(cg, CGRect(x: 0, y: 2 * row + dateRow, width: w, height: dateRow), darkPaper)
        for (r, tone) in [SealInk.Tone.light, .dark].enumerated() {
            var x: CGFloat = 30
            for face in faces {
                let pixels = Int((face / SealInk.faceFraction).rounded())
                let ink = SealInk.impression(pixels: pixels, style: .init(tone: tone))!
                let y = CGFloat(r * row) + 20
                IconGenerator.put(ink, in: CGRect(x: x, y: y + (140 - CGFloat(pixels)) / 2, width: CGFloat(pixels), height: CGFloat(pixels)), cg)
                IconGenerator.label("\(Int(face))", at: CGPoint(x: x, y: y + 165), size: 16, gray: r == 0 ? 0.45 : 0.6, in: cg)
                x += max(CGFloat(pixels), 60) + 40
            }
            // 4 倍放大的 40 和 22，看颗粒。
            for face: CGFloat in [40, 22] {
                let pixels = Int((face / SealInk.faceFraction).rounded())
                let ink = SealInk.impression(pixels: pixels, style: .init(tone: tone))!
                let y = CGFloat(r * row) + 10
                let side = min(CGFloat(pixels * 4), 180)
                IconGenerator.put(ink, in: CGRect(x: x, y: y, width: side, height: side), cg, smooth: false)
                IconGenerator.label("\(Int(face))×4", at: CGPoint(x: x, y: y + 190), size: 14, gray: r == 0 ? 0.45 : 0.6, in: cg)
                x += side + 30
            }
        }
        for (r, tone) in [SealInk.Tone.light, .dark].enumerated() {
            var x: CGFloat = 30
            let top = CGFloat(2 * row + r * dateRow)
            for face: CGFloat in [44, 34, 26, 20] {
                for (i, text) in ["8", "18", "31"].enumerated() {
                    let pixels = Int((face * 3 / SealInk.faceFraction).rounded())
                    let style = SealInk.Style(seed: UInt32(i + 1) &* 7919, tone: tone)
                    let ink = SealInk.dateStamp(pixels: pixels, text: text, style: style, scale: 3)!
                    let side = CGFloat(pixels) * 2 / 3
                    IconGenerator.put(ink, in: CGRect(x: x, y: top + 10 + (100 - side) / 2, width: side, height: side), cg)
                    x += side + 8
                }
                IconGenerator.label("\(Int(face)) pt", at: CGPoint(x: x - 60, y: top + CGFloat(dateRow) - 10), size: 14, gray: r == 0 ? 0.45 : 0.6, in: cg)
                x += 36
            }
        }
        IconGenerator.label("日期印 @3x 生成、按 @2x 摆", at: CGPoint(x: 30, y: CGFloat(h) - 12), size: 14, in: cg)
        return cg.makeImage()!
    }

    /// 印面：四个预设和几枚自己的字（含横排的 KC、ABC、2026），各 120 / 56 / 26 pt（@2x 生成、按 @2x 摆），左边浅纸、右边深纸。每行两枚。
    static func faces() -> CGImage {
        var faces = SealFace.presets
        for text in ["晴", "小满", "林深处", "一期一会", "KC", "ABC", "2026"] {
            for cut in [SealFace.Cut.white, .red] {
                faces.append(SealFace(text: text, cut: cut))
                if text.count <= 2 { faces.append(SealFace(text: text, cut: cut, shape: .round)) }
            }
        }
        let points: [CGFloat] = [120, 56, 26]
        let scale: CGFloat = 2
        let sides = points.map { Int(($0 * scale / SealInk.faceFraction).rounded()) }
        let half = sides.reduce(0, +) + 3 * 14 + 10      // 一种纸
        let cellW = 2 * half + 40, rowH = sides[0] + 44
        let perRow = 2
        let rows = (faces.count + perRow - 1) / perRow
        let w = cellW * perRow, h = rows * rowH
        let cg = IconGenerator.context(w, h, opaque: true)
        for column in 0..<perRow {
            IconGenerator.fill(cg, CGRect(x: column * cellW, y: 0, width: half + 20, height: h), lightPaper)
            IconGenerator.fill(cg, CGRect(x: column * cellW + half + 20, y: 0, width: cellW - half - 20, height: h), darkPaper)
        }
        for (index, face) in faces.enumerated() {
            let ox = CGFloat((index % perRow) * cellW), oy = CGFloat((index / perRow) * rowH)
            for (p, tone) in [SealInk.Tone.light, .dark].enumerated() {
                var x = ox + 10 + CGFloat(p * (half + 20))
                for side in sides {
                    let ink = SealInk.impression(pixels: side, style: .init(seed: UInt32(index + 1) &* 104729, tone: tone, face: face), scale: scale)!
                    IconGenerator.put(ink, in: CGRect(x: x, y: oy + 8 + CGFloat(sides[0] - side) / 2, width: CGFloat(side), height: CGFloat(side)), cg)
                    x += CGFloat(side) + 14
                }
            }
            let name = face.isOriginal ? "原印" : "\(face.text!) \(face.cut == .white ? "白文" : "朱文") \(face.shape == .round ? "圆" : "方")"
            IconGenerator.label(name, at: CGPoint(x: ox + 14, y: oy + CGFloat(rowH) - 12), size: 16, in: cg)
        }
        return cg.makeImage()!
    }

    /// 压力 0.55 / 0.7 / 0.85 / 1.0（开屏用的范围），第二行同一压力不同种子和 0.5。
    static func pressures() -> CGImage {
        let cell = 560
        let w = cell * 4, h = cell * 2
        let cg = IconGenerator.context(w, h, opaque: true)
        IconGenerator.paperTexture(cg, width: w, height: h, color: lightPaper, seed: 5)
        for (i, p) in [0.55, 0.7, 0.85, 1.0].enumerated() {
            let ink = SealInk.impression(pixels: 512, style: .init(pressure: p))!
            IconGenerator.put(ink, in: CGRect(x: i * cell + 24, y: 10, width: 512, height: 512), cg)
            IconGenerator.label("pressure \(p)", at: CGPoint(x: i * cell + 30, y: 545), size: 18, in: cg)
        }
        for (i, seed) in [UInt32(199609), 42, 20261218].enumerated() {
            let ink = SealInk.impression(pixels: 512, style: .init(seed: seed))!
            IconGenerator.put(ink, in: CGRect(x: i * cell + 24, y: cell + 10, width: 512, height: 512), cg)
            IconGenerator.label("seed \(seed)  pressure 0.85", at: CGPoint(x: i * cell + 30, y: cell + 545), size: 18, in: cg)
        }
        // 开屏用不到的下限，看它是不是还认得出字。
        let soft = SealInk.impression(pixels: 512, style: .init(pressure: 0.5))!
        IconGenerator.put(soft, in: CGRect(x: 3 * cell + 24, y: cell + 10, width: 512, height: 512), cg)
        IconGenerator.label("pressure 0.5", at: CGPoint(x: 3 * cell + 30, y: cell + 545), size: 18, in: cg)
        return cg.makeImage()!
    }

    /// 印石大样（印面 256 px）：按着（lift 0）、抬到一半、首页上的 lift 1，底下都有它盖好的印蜕（按着时被完整盖住）；
    /// 最后一格是首页（启动图）的样子，缩到 0.75 倍。浅纸、深纸各一行。
    static func stones() -> CGImage {
        let side: CGFloat = 256
        let canvas = SealStone.canvas(side: side)
        let cellW = Int(canvas.width) + 20, cellH = Int(canvas.height) + 20
        let homeScale: CGFloat = 0.75
        let homeW = Int(Washi.size.width * 3 * homeScale / 2) + 20       // @3x 的启动图缩一半再乘 0.75
        let w = cellW * 3 + homeW, h = cellH * 2
        let cg = IconGenerator.context(w, h, opaque: true)
        IconGenerator.fill(cg, CGRect(x: 0, y: 0, width: w, height: cellH), lightPaper)
        IconGenerator.fill(cg, CGRect(x: 0, y: cellH, width: w, height: cellH), darkPaper)
        for (r, dark) in [false, true].enumerated() {
            let ink = SealInk.impression(pixels: Int(side / SealInk.faceFraction), style: .init(tone: dark ? .dark : .light))!
            for (i, lift) in [CGFloat(0), 0.5, 1].enumerated() {
                let origin = CGPoint(x: CGFloat(i * cellW) + 10 - canvas.minX, y: CGFloat(r * cellH) + 10 - canvas.minY)
                IconGenerator.put(ink, faceCenter: CGPoint(x: origin.x + side / 2, y: origin.y + side / 2), face: side, rotation: 0, in: cg)
                cg.saveGState()
                cg.translateBy(x: origin.x, y: origin.y)
                SealStone.draw(in: cg, side: side, lift: lift, dark: dark)
                cg.restoreGState()
                IconGenerator.label("lift \(lift)", at: CGPoint(x: CGFloat(i * cellW) + 20, y: CGFloat((r + 1) * cellH) - 16),
                                    size: 16, gray: dark ? 0.6 : 0.45, in: cg)
            }
            // 首页（启动图本身，@3x），铺在纸色上。
            let home = IconGenerator.launchSeal(scale: 3, dark: dark)
            let hw = CGFloat(home.width) * homeScale / 2, hh = CGFloat(home.height) * homeScale / 2
            let rect = CGRect(x: CGFloat(3 * cellW) + 10, y: CGFloat(r * cellH) + (CGFloat(cellH) - hh) / 2, width: hw, height: hh)
            IconGenerator.put(home, in: rect, cg)
            IconGenerator.label("启动图", at: CGPoint(x: CGFloat(3 * cellW) + 20, y: CGFloat((r + 1) * cellH) - 16),
                                size: 16, gray: dark ? 0.6 : 0.45, in: cg)
        }
        return cg.makeImage()!
    }

    /// 启动图（每天启动首页的第一帧）原大 @2x，铺在启动屏的纸色上：浅、深并排。
    static func homes() -> CGImage {
        let size = Washi.size, scale: CGFloat = 2
        let cellW = Int(size.width * scale), cellH = Int(size.height * scale)
        let cg = IconGenerator.context(cellW * 2, cellH, opaque: true)
        for (i, dark) in [false, true].enumerated() {
            let rect = CGRect(x: i * cellW, y: 0, width: cellW, height: cellH)
            IconGenerator.fill(cg, rect, dark ? darkPaper : lightPaper)
            IconGenerator.put(IconGenerator.launchSeal(scale: scale, dark: dark), in: rect, cg)
        }
        return cg.makeImage()!
    }

    /// 三个图标并排（512），各附缩到 120 和 60 并套上 iOS 圆角的样子。
    static func icons() -> CGImage {
        let w = 3 * 740, h = 600
        let cg = IconGenerator.context(w, h, opaque: true)
        IconGenerator.fill(cg, CGRect(x: 0, y: 0, width: w, height: h), 0xE9E6E1)
        for (i, palette) in [MarkPalette.light, .dark, .tinted].enumerated() {
            let icon = IconGenerator.icon(size: 1024, palette: palette)
            let x = CGFloat(i * 740) + 20
            IconGenerator.put(icon, in: CGRect(x: x, y: 20, width: 512, height: 512), cg)
            for (j, size) in [CGFloat(120), 60].enumerated() {
                let rect = CGRect(x: x + 532, y: 20 + CGFloat(j) * 150, width: size, height: size)
                cg.saveGState()
                cg.addPath(CGPath(roundedRect: rect, cornerWidth: size * 0.2237, cornerHeight: size * 0.2237, transform: nil))
                cg.clip()
                IconGenerator.put(icon, in: rect, cg)
                cg.restoreGState()
            }
            IconGenerator.label(["light", "dark", "tinted"][i], at: CGPoint(x: x, y: 570), size: 18, in: cg)
        }
        return cg.makeImage()!
    }

    static func timing() {
        for pixels in [96, 256, 512, 1024] {
            let start = Date()
            _ = SealInk.impression(pixels: pixels, style: .init(), scale: 3)
            print("印蜕 \(pixels) px：\(Int(Date().timeIntervalSince(start) * 1000)) ms（macOS -O）")
        }
    }
}
