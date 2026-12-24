import SealKit
import Testing
import CoreGraphics
@testable import PhotoDiary

/// 印蜕：同一种子同一张图；左下按得重、右上轻；单色图标只留明度。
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

    /// 印面坐标（0…1，y 朝下）里一块区域的平均不透明度。
    static func coverage(_ bytes: [UInt8], side: Int, u: ClosedRange<Double>, v: ClosedRange<Double>) -> Double {
        let margin = Double(side) * Double(SealInk.margin), face = Double(side) - 2 * margin
        let xs = Int(margin + u.lowerBound * face)..<Int(margin + u.upperBound * face)
        let ys = Int(margin + v.lowerBound * face)..<Int(margin + v.upperBound * face)
        var sum = 0.0
        for y in ys { for x in xs { sum += Double(bytes[(y * side + x) * 4 + 3]) } }
        return sum / Double(xs.count * ys.count * 255)
    }

    @Test func sameSeedGivesTheSameBytes() throws {
        let style = SealInk.Style(seed: 20261218, pressure: 0.7)
        let a = try Self.pixels(try #require(SealInk.impression(pixels: 200, style: style)))
        let b = try Self.pixels(try #require(SealInk.impression(pixels: 200, style: style)))
        #expect(a == b)
        let other = try Self.pixels(try #require(SealInk.impression(pixels: 200, style: .init(seed: 7, pressure: 0.7))))
        #expect(a != other, "换了种子应该是另一枚")
    }

    @Test(arguments: [40, 120, 512])
    func cornersAreTransparent(side: Int) throws {
        for tone in [SealInk.Tone.light, .dark, .tinted] {
            let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init(tone: tone))))
            for (x, y) in [(0, 0), (side - 1, 0), (0, side - 1), (side - 1, side - 1), (1, 1), (side - 2, side - 2)] {
                #expect(bytes[(y * side + x) * 4 + 3] == 0, "\(tone) \(side) px 的角 (\(x), \(y)) 应该透明")
            }
        }
    }

    @Test func heavyCornerHoldsMoreInkThanTheLightOne() throws {
        let side = 512
        let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init())))
        // 印面最外一圈红边：左右、上下两两形状相同，只有压力不同。
        let left = Self.coverage(bytes, side: side, u: 0.015...0.06, v: 0.2...0.8)
        let right = Self.coverage(bytes, side: side, u: 0.94...0.985, v: 0.2...0.8)
        let bottom = Self.coverage(bytes, side: side, u: 0.2...0.8, v: 0.94...0.985)
        let top = Self.coverage(bytes, side: side, u: 0.2...0.8, v: 0.015...0.06)
        #expect(left > right + 0.05, "左 \(left) 右 \(right)")
        #expect(bottom > top + 0.05, "下 \(bottom) 上 \(top)")
    }

    // MARK: - 日期印

    @Test func dateStampIsStableAndDependsOnTheDigits() throws {
        let style = SealInk.Style(seed: 20261218, pressure: 0.8)
        let a = try Self.pixels(try #require(SealInk.dateStamp(pixels: 120, text: "18", style: style, scale: 3)))
        let b = try Self.pixels(try #require(SealInk.dateStamp(pixels: 120, text: "18", style: style, scale: 3)))
        #expect(a == b)
        let other = try Self.pixels(try #require(SealInk.dateStamp(pixels: 120, text: "31", style: style, scale: 3)))
        #expect(a != other, "换了数字应该是另一枚")
    }

    @Test(arguments: [40, 120, 256])
    func dateStampCornersAreTransparent(side: Int) throws {
        for tone in [SealInk.Tone.light, .dark, .tinted] {
            let bytes = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "8", style: .init(tone: tone))))
            for (x, y) in [(0, 0), (side - 1, 0), (0, side - 1), (side - 1, side - 1), (1, 1), (side - 2, side - 2)] {
                #expect(bytes[(y * side + x) * 4 + 3] == 0, "\(tone) \(side) px 的角 (\(x), \(y)) 应该透明")
            }
        }
    }

    /// 数字是刻掉的白文：“8”中腰（两个圈相交处）透明，数字旁边的朱砂是实的。
    @Test func dateStampDigitsAreCarvedOut() throws {
        let side = 240
        let bytes = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "8", style: .init(pressure: 1), scale: 2)))
        let waist = Self.coverage(bytes, side: side, u: 0.47...0.53, v: 0.47...0.53)
        let beside = Self.coverage(bytes, side: side, u: 0.06...0.16, v: 0.40...0.60)
        #expect(waist < 0.15, "数字处 \(waist)")
        #expect(beside > 0.75, "旁边 \(beside)")
    }

    /// 印面坐标里一块区域中刻掉（几乎透明）的像素数。
    static func carved(_ bytes: [UInt8], side: Int, u: ClosedRange<Double>, v: ClosedRange<Double>) -> Int {
        let margin = Double(side) * Double(SealInk.margin), face = Double(side) - 2 * margin
        var count = 0
        for y in Int(margin + v.lowerBound * face)..<Int(margin + v.upperBound * face) {
            for x in Int(margin + u.lowerBound * face)..<Int(margin + u.upperBound * face)
            where bytes[(y * side + x) * 4 + 3] < 64 { count += 1 }
        }
        return count
    }

    /// 数字不能倒、不能反：CoreText 按 y 朝上画，遮罩按 y 朝下存，翻错一次就是转了 180°。
    /// scale 取大，让印面算成不到 28 pt，不做针孔，透明的只有字口。
    @Test func dateStampDigitsAreUprightAndNotMirrored() throws {
        let side = 240
        let seven = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "7", style: .init(pressure: 1), scale: 10)))
        // “7”的横在上：上三分之一刻掉的宽度远大于下三分之一的竖。
        let top = Self.carved(seven, side: side, u: 0.05...0.95, v: 0.24...0.36)
        let bottom = Self.carved(seven, side: side, u: 0.05...0.95, v: 0.64...0.76)
        #expect(top > bottom * 3 / 2, "7 上 \(top) 下 \(bottom)")

        let ten = try Self.pixels(try #require(SealInk.dateStamp(pixels: side, text: "10", style: .init(pressure: 1), scale: 10)))
        // “1”在左、“0”在右：左半边刻掉的少。
        let left = Self.carved(ten, side: side, u: 0.05...0.5, v: 0.2...0.8)
        let right = Self.carved(ten, side: side, u: 0.5...0.95, v: 0.2...0.8)
        #expect(right > left * 5 / 4, "10 左 \(left) 右 \(right)")
    }

    @Test func lightPressureLeavesLessInk() throws {
        let side = 256
        func total(_ pressure: CGFloat) throws -> Double {
            let bytes = try Self.pixels(try #require(SealInk.impression(pixels: side, style: .init(pressure: pressure))))
            return Self.coverage(bytes, side: side, u: 0...1, v: 0...1)
        }
        let soft = try total(0.5), firm = try total(1.0)
        #expect(soft < firm - 0.05, "0.5：\(soft)，1.0：\(firm)")
    }

    @Test func tintedIsGray() throws {
        let bytes = try Self.pixels(try #require(SealInk.impression(pixels: 160, style: .init(tone: .tinted))))
        var inked = 0, colored = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            if bytes[i] != bytes[i + 1] || bytes[i + 1] != bytes[i + 2] { colored += 1 }
            if bytes[i + 3] > 0 { inked += 1 }
        }
        #expect(colored == 0)
        #expect(inked > bytes.count / 4 / 4, "应该有墨")
    }

    /// 性能护栏：SealKit 在 Debug 里也按 -O 编（见 project.yml）。开屏那枚 384 px（128 pt × 3）的印，
    /// 不开优化在模拟器上要一秒多，开了几十毫秒。取三次里最快的一次，别的测试同时在跑也不至于偶发失败。
    @Test func openingSealRendersFastEvenInDebug() throws {
        let clock = ContinuousClock()
        var best = Duration.seconds(60)
        for seed in UInt32(1)...3 {
            let elapsed = try clock.measure {
                _ = try #require(SealInk.impression(pixels: 384, style: .init(seed: seed, pressure: 0.85), scale: 3))
            }
            best = min(best, elapsed)
        }
        #expect(best < .milliseconds(300), "384 px 一枚用了 \(best)：SealKit 是不是又按 -Onone 编了，或者被搬回了 App 目标？")
    }
}
