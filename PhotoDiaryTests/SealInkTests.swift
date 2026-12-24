import SealKit
import Testing
import CoreGraphics
@testable import PhotoDiary

/// 印：平涂的朱红和白字。同样的输入同一张图；原印和日期印是圆的；字不倒不反；单色只留明度、字是挖空的。
nonisolated struct SealInkTests {
    /// 预乘 RGBA，y 朝下（第一行是顶边）。
    static func pixels(_ image: CGImage) throws -> [UInt8] {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let cg = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            cg.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        try #require(drawn)
        return bytes
    }

    /// 印面坐标（0…1，y 朝下，印面占满整张图）里一块区域中满足条件的像素占比。
    static func share(_ bytes: [UInt8], side: Int, u: ClosedRange<Double>, v: ClosedRange<Double>,
                      where matches: (_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8) -> Bool) -> Double {
        let xs = Int(u.lowerBound * Double(side))..<min(side, Int(u.upperBound * Double(side)))
        let ys = Int(v.lowerBound * Double(side))..<min(side, Int(v.upperBound * Double(side)))
        var count = 0
        for y in ys {
            for x in xs {
                let o = (y * side + x) * 4
                if matches(bytes[o], bytes[o + 1], bytes[o + 2], bytes[o + 3]) { count += 1 }
            }
        }
        return Double(count) / Double(max(xs.count * ys.count, 1))
    }

    /// 一块区域的平均不透明度。
    static func coverage(_ bytes: [UInt8], side: Int, u: ClosedRange<Double>, v: ClosedRange<Double>) -> Double {
        let xs = Int(u.lowerBound * Double(side))..<min(side, Int(u.upperBound * Double(side)))
        let ys = Int(v.lowerBound * Double(side))..<min(side, Int(v.upperBound * Double(side)))
        var sum = 0.0
        for y in ys { for x in xs { sum += Double(bytes[(y * side + x) * 4 + 3]) } }
        return sum / Double(max(xs.count * ys.count, 1) * 255)
    }

    /// 白字占一块区域的比例。
    static func white(_ bytes: [UInt8], side: Int, u: ClosedRange<Double>, v: ClosedRange<Double>) -> Double {
        share(bytes, side: side, u: u, v: v) { r, g, b, a in a > 200 && r > 225 && g > 225 && b > 225 }
    }

    /// 朱红占一块区域的比例。
    static func red(_ bytes: [UInt8], side: Int, u: ClosedRange<Double>, v: ClosedRange<Double>) -> Double {
        share(bytes, side: side, u: u, v: v) { r, g, b, a in a > 200 && r > 180 && g < 130 && b < 110 }
    }

    @Test func sameInputGivesTheSameBytes() throws {
        let a = try Self.pixels(try #require(SealInk.impression(pixels: 200, style: .init())))
        let b = try Self.pixels(try #require(SealInk.impression(pixels: 200, style: .init())))
        #expect(a == b)
        let dark = try Self.pixels(try #require(SealInk.impression(pixels: 200, style: .init(tone: .dark))))
        #expect(a != dark, "深色界面上的朱红亮一点")
    }

    @Test func sizesOutOfRangeGiveNoImage() {
        #expect(SealInk.impression(pixels: 0, style: .init()) == nil)
        #expect(SealInk.impression(pixels: 5000, style: .init()) == nil)
        #expect(SealInk.dateStamp(pixels: 2, text: "8", style: .init()) == nil)
    }

    /// 原印是圆的：四角透明，四条边的中点贴着朱红。
    @Test(arguments: [40, 120, 512])
    func originalSealIsRound(side: Int) throws {
        for tone in [SealInk.Tone.light, .dark, .tinted] {
            let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init(tone: tone))))
            for (x, y) in [(0, 0), (side - 1, 0), (0, side - 1), (side - 1, side - 1), (1, 1), (side - 2, side - 2)] {
                #expect(bytes[(y * side + x) * 4 + 3] == 0, "\(tone) \(side) px 的角 (\(x), \(y)) 应该透明")
            }
            #expect(Self.coverage(bytes, side: side, u: 0.47...0.53, v: 0.0...0.03) > 0.6, "\(tone) \(side) px 顶边中点")
            #expect(Self.coverage(bytes, side: side, u: 0.0...0.03, v: 0.47...0.53) > 0.6, "\(tone) \(side) px 左边中点")
        }
    }

    /// 原印：朱红的圆，正中是篆书“本”的白字（中竖穿过圆心），联珠和细线在外圈，字和细线之间是一圈实的红。
    @Test func originalSealIsARedDiscWithAWhiteCharacter() throws {
        let side = 512
        let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init())))
        #expect(Self.white(bytes, side: side, u: 0.49...0.51, v: 0.40...0.60) > 0.9, "中竖")
        #expect(Self.red(bytes, side: side, u: 0.14...0.22, v: 0.46...0.54) > 0.95, "字和细线之间")
        #expect(Self.red(bytes, side: side, u: 0.46...0.54, v: 0.01...0.04) > 0.9, "最外一圈")
        // 联珠：外圈一环里有白点，但大部分还是红。
        let beads = Self.white(bytes, side: side, u: 0.0...1.0, v: 0.055...0.085)
        #expect(beads > 0.01 && beads < 0.3, "联珠 \(beads)")
        // 字左右对称。
        let left = Self.white(bytes, side: side, u: 0.25...0.5, v: 0.25...0.75)
        let right = Self.white(bytes, side: side, u: 0.5...0.75, v: 0.25...0.75)
        #expect(abs(left - right) < 0.01, "左 \(left) 右 \(right)")
    }

    /// 小到看不清的时候不画联珠：一团糊不如一块干净的红。
    @Test func tinySealDropsTheBeads() throws {
        let side = 40
        let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init())))
        #expect(Self.white(bytes, side: side, u: 0.0...1.0, v: 0.03...0.10) < 0.02)
        #expect(Self.white(bytes, side: side, u: 0.3...0.7, v: 0.25...0.75) > 0.05, "字还在")
    }

    // MARK: - 日期印

    @Test func dateStampIsStableAndDependsOnTheDigits() throws {
        let a = try Self.pixels(try #require(SealInk.dateStamp(pixels: 120, text: "18", style: .init())))
        let b = try Self.pixels(try #require(SealInk.dateStamp(pixels: 120, text: "18", style: .init())))
        #expect(a == b)
        let other = try Self.pixels(try #require(SealInk.dateStamp(pixels: 120, text: "31", style: .init())))
        #expect(a != other, "换了数字应该是另一枚")
    }

    /// 日期印是一轮圆：四角透明，四边中点是红。
    @Test(arguments: [40, 120, 256])
    func dateStampIsRound(side: Int) throws {
        for tone in [SealInk.Tone.light, .dark, .tinted] {
            let bytes = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "8", style: .init(tone: tone))))
            for (u, v) in [(0.0...0.1, 0.0...0.1), (0.9...1.0, 0.0...0.1), (0.0...0.1, 0.9...1.0), (0.9...1.0, 0.9...1.0)] {
                #expect(Self.coverage(bytes, side: side, u: u, v: v) < 0.05, "\(tone) \(side) px 的角 \(u) \(v)")
            }
            #expect(Self.coverage(bytes, side: side, u: 0.45...0.55, v: 0.0...0.05) > 0.7, "\(tone) \(side) px 顶边中点")
            #expect(Self.coverage(bytes, side: side, u: 0.0...0.05, v: 0.45...0.55) > 0.7, "\(tone) \(side) px 左边中点")
        }
    }

    /// 数字是白的：“8”中腰（两个圈相交处）是白，数字旁边是实的红。
    @Test func dateStampDigitsAreWhiteOnRed() throws {
        let side = 240
        let bytes = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "8", style: .init())))
        #expect(Self.white(bytes, side: side, u: 0.47...0.53, v: 0.47...0.53) > 0.85, "中腰")
        #expect(Self.red(bytes, side: side, u: 0.06...0.16, v: 0.40...0.60) > 0.95, "旁边")
    }

    /// 数字不能倒、不能反：CoreText 按 y 朝上画，画布按 y 朝下，翻错一次就是转了 180°。
    @Test func dateStampDigitsAreUprightAndNotMirrored() throws {
        let side = 240
        let seven = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "7", style: .init())))
        // “7”的横在上：上面一条里的白远多于下面一条里的竖。
        let top = Self.white(seven, side: side, u: 0.05...0.95, v: 0.27...0.37)
        let bottom = Self.white(seven, side: side, u: 0.05...0.95, v: 0.62...0.72)
        #expect(top > bottom * 1.5, "7 上 \(top) 下 \(bottom)")

        let ten = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "10", style: .init())))
        // “1”在左、“0”在右：左半边的白少。
        let left = Self.white(ten, side: side, u: 0.05...0.5, v: 0.2...0.8)
        let right = Self.white(ten, side: side, u: 0.5...0.95, v: 0.2...0.8)
        #expect(right > left * 1.25, "10 左 \(left) 右 \(right)")
    }

    /// 两位数压窄了也不出圆。
    @Test func twoDigitsStayInsideTheDisc() throws {
        let side = 240
        let bytes = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "28", style: .init())))
        #expect(Self.white(bytes, side: side, u: 0.0...0.16, v: 0.0...1.0) == 0)
        #expect(Self.white(bytes, side: side, u: 0.84...1.0, v: 0.0...1.0) == 0)
        #expect(Self.white(bytes, side: side, u: 0.2...0.8, v: 0.25...0.75) > 0.2)
    }

    // MARK: - 单色

    /// 单色（锁屏小组件、桌面快捷操作）：只有明度，字是挖空的，交给系统着色。
    @Test func tintedIsGrayWithTheCharacterCutOut() throws {
        let side = 160
        let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init(tone: .tinted))))
        var inked = 0, colored = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            if bytes[i] != bytes[i + 1] || bytes[i + 1] != bytes[i + 2] { colored += 1 }
            if bytes[i + 3] > 0 { inked += 1 }
        }
        #expect(colored == 0)
        #expect(inked > bytes.count / 4 / 4, "应该有墨")
        #expect(Self.coverage(bytes, side: side, u: 0.49...0.51, v: 0.40...0.60) < 0.1, "中竖是透明的")

        let date = try Self.pixels(try #require(SealInk.dateStamp(pixels: 240, text: "8", style: .init(tone: .tinted))))
        #expect(Self.coverage(date, side: 240, u: 0.47...0.53, v: 0.47...0.53) < 0.15, "数字是透明的")
        #expect(Self.coverage(date, side: 240, u: 0.06...0.16, v: 0.40...0.60) > 0.95)
    }

    /// 性能护栏：印在主线程上同步画（`SealImage`），开屏那枚 288 px（96 pt × 3）要快到察觉不到。
    /// SealKit 在 Debug 里也按 -O 编（见 project.yml）。取三次里最快的一次，别的测试同时在跑也不至于偶发失败。
    @Test func openingSealRendersFastEvenInDebug() throws {
        let clock = ContinuousClock()
        var best = Duration.seconds(60)
        for _ in 0..<3 {
            let elapsed = try clock.measure {
                _ = try #require(SealInk.impression(pixels: Int(DiarySeal.launchSize) * 3, style: .init()))
            }
            best = min(best, elapsed)
        }
        #expect(best < .milliseconds(50), "开屏那枚印用了 \(best)")
    }
}
