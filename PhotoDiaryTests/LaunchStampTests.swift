import Testing
import CoreGraphics
import UIKit
import SealKit
@testable import PhotoDiary

/// 第一次打开的盖章：按住多久墨有多足、取哪一档；印落在年月字幕末尾的位置。
nonisolated struct LaunchStampTests {
    @Test func pressureGrowsWithHoldAndStaysInRange() {
        #expect(LaunchStamp.pressure(held: 0) == 0.55)
        #expect(LaunchStamp.pressure(held: -1) == 0.55)
        #expect(abs(LaunchStamp.pressure(held: 0.25) - 0.775) < 0.0001)
        #expect(LaunchStamp.pressure(held: 0.5) == 1)
        #expect(LaunchStamp.pressure(held: 3) == 1)
        #expect(LaunchStamp.pressure(held: 0.1) < LaunchStamp.pressure(held: 0.3))
    }

    /// 松手时取最近的一档预先画好的压力；一样近取重的；只有画好的档可选。
    @Test func pressureSnapsToNearestPreparedTier() {
        #expect(LaunchStamp.tier(for: 0.55) == 0.55)
        #expect(LaunchStamp.tier(for: 0.60) == 0.55)
        #expect(LaunchStamp.tier(for: 0.66) == 0.70)
        #expect(LaunchStamp.tier(for: 0.80) == 0.85)
        #expect(LaunchStamp.tier(for: 0.95) == 1.0)
        #expect(LaunchStamp.tier(for: 0.775) == 0.85)
        #expect(LaunchStamp.tier(for: LaunchStamp.pressure(held: 0.6)) == 1.0)
        #expect(LaunchStamp.tier(for: 1.0, among: [0.70, 0.55]) == 0.70)
        #expect(LaunchStamp.tier(for: 0.7, among: []) == nil)
    }

    /// 竖屏：印的左边三成压住字幕最后一个字，其余在字的右边，和字幕同一条中线；印面边长夹在 60…76。
    @Test func sealSitsOnTheEndOfTheCaption() {
        let size = CGSize(width: 440, height: 956)
        let caption = CGRect(x: 135, y: 800, width: 170, height: 41)
        let layout = LaunchStamp.Layout(size: size, caption: caption)
        #expect(abs(layout.side - 440 * 0.16) < 0.001)
        let overlap = caption.maxX - (layout.seal.x - layout.side / 2)
        #expect(abs(overlap - 0.3 * layout.side) < 0.001)
        #expect(layout.seal.y == caption.midY)
        #expect(layout.seal.x + layout.side / 2 <= size.width - LaunchStamp.Layout.margin)
    }

    /// 字幕很长、窗口很窄时，印不出窗口：右边留 12。
    @Test func sealStaysInsideANarrowWindow() {
        let size = CGSize(width: 320, height: 568)
        let caption = CGRect(x: 20, y: 470, width: 280, height: 41)
        let layout = LaunchStamp.Layout(size: size, caption: caption)
        #expect(layout.side == 60)
        #expect(abs(layout.seal.x + layout.side / 2 - (320 - LaunchStamp.Layout.margin)) < 0.001)
        #expect(layout.seal.x - layout.side / 2 < caption.maxX)
        let wide = LaunchStamp.Layout(size: CGSize(width: 1366, height: 1024), caption: caption)
        #expect(wide.side == 76)
    }
}

/// 开屏的印石（`SealStone`）：画布以印蜕中心对称，石头画出来全落在画布里；按着时把印蜕完整盖住。
/// 真的画进位图数像素，不只算公式。
nonisolated struct SealStoneTests {
    /// 在比画布大一圈的位图里画石头，记下每个像素的 alpha。坐标同 `SealStone.draw`：印蜕方块是 (0, 0, side, side)。
    private struct Drawing {
        let origin: CGPoint      // 印蜕方块左上角在位图里的位置
        let width: Int, height: Int
        let alpha: [UInt8]

        init(side: CGFloat, lift: CGFloat) {
            let pad = side * 3
            origin = CGPoint(x: pad, y: pad)
            width = Int((side + 2 * pad).rounded(.up))
            height = Int((side + 2 * pad).rounded(.up))
            let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            // 位图的 y 朝下，和 draw 的坐标一致。
            cg.translateBy(x: 0, y: CGFloat(height))
            cg.scaleBy(x: 1, y: -1)
            cg.translateBy(x: origin.x, y: origin.y)
            SealStone.draw(in: cg, side: side, lift: lift, dark: false)
            let bytes = cg.data!.bindMemory(to: UInt8.self, capacity: width * height * 4)
            alpha = (0..<(width * height)).map { bytes[$0 * 4 + 3] }
        }

        /// 不透明像素（alpha > 0）的范围，坐标换回印蜕方块的。
        var inked: CGRect {
            var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
            for y in 0..<height {
                for x in 0..<width where alpha[y * width + x] > 0 {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            }
            guard minX <= maxX else { return .null }
            return CGRect(x: CGFloat(minX) - origin.x, y: CGFloat(minY) - origin.y,
                          width: CGFloat(maxX - minX + 1), height: CGFloat(maxY - minY + 1))
        }

        /// `rect` 里完全不透明的像素数。
        func solid(in rect: CGRect) -> Int {
            var n = 0
            for y in max(0, Int(rect.minY + origin.y))..<min(height, Int(rect.maxY + origin.y)) {
                for x in max(0, Int(rect.minX + origin.x))..<min(width, Int(rect.maxX + origin.x)) where alpha[y * width + x] == 255 {
                    n += 1
                }
            }
            return n
        }
    }

    @Test(arguments: [CGFloat(84), 60, 70.4, 76])
    func canvasIsCenteredOnTheImpressionAndHoldsTheStone(side: CGFloat) {
        for maxLift in [CGFloat(0), 1] {
            let canvas = SealStone.canvas(side: side, maxLift: maxLift)
            #expect(abs(canvas.midX - side / 2) < 0.0001)
            #expect(abs(canvas.midY - side / 2) < 0.0001)
            // 宽高是偶数个点：启动屏和 App 里居中时都落在整点上。
            #expect(canvas.width.truncatingRemainder(dividingBy: 2) == 0)
            #expect(canvas.height.truncatingRemainder(dividingBy: 2) == 0)
            for lift in maxLift == 0 ? [CGFloat(0)] : [0, 0.35, 0.5, 1] {
                let inked = Drawing(side: side, lift: lift).inked
                #expect(!inked.isNull)
                #expect(canvas.contains(inked), "side \(side) lift \(lift)：\(inked) 出了画布 \(canvas)")
            }
        }
        // 画布连石头顶也包住，没有多出一大截。
        let top = Drawing(side: side, lift: 0).inked.minY
        let canvas = SealStone.canvas(side: side, maxLift: 0)
        #expect(top - canvas.minY < 0.03 * side + 2)
    }

    /// 按到底：正面把印蜕完整盖住（每边宽出 0.01，不漏边）；顶面的后棱在印蜕上方 1.02 S，右边多出侧面 0.20 S。
    @Test func restingStoneCoversTheWholeImpression() {
        let side: CGFloat = 200
        let drawing = Drawing(side: side, lift: 0)
        let square = CGRect(x: 0, y: 0, width: side, height: side)
        #expect(drawing.solid(in: square) == Int(side) * Int(side))
        let inked = drawing.inked
        #expect(abs(inked.maxY - 1.01 * side) <= 1)
        #expect(abs(inked.minY - (-1.02 * side)) <= 1)
        // 左棱的刻线和亮线描边往外压出一点，画出来的左沿在 −0.018。
        #expect(abs(inked.minX - (-0.018 * side)) <= 1)
        #expect(abs(inked.maxX - 1.21 * side) <= 1)
        // 位图缓存按 `outline` 画：整块石头都在里面。
        let outline = SealStone.outline
        let scaled = CGRect(x: outline.minX * side, y: outline.minY * side, width: outline.width * side, height: outline.height * side)
        #expect(scaled.contains(inked))
    }

    /// 抬到 1：上移 0.96 S、绕底边中点逆时针转 5°（顶往左倒），底边离开印蜕方块的大半，印蜕中心露出来。
    @Test func liftedStoneTiltsLeftAndRises() {
        let side: CGFloat = 200
        let resting = Drawing(side: side, lift: 0).inked
        let lifted = Drawing(side: side, lift: 1).inked
        // 顶往左倒：外接框的左边比按着时靠左得多。
        #expect(lifted.minX < resting.minX - 0.15 * side)
        // 底边中点上移 0.96 S；转了以后最低的是右下角，也在印蜕方块的上沿附近。
        let bottomCenter = CGPoint(x: 0.5, y: 1.01).applying(SealStone.transform(lift: 1))
        #expect(abs(bottomCenter.y - (1.01 - 0.96)) < 0.02)
        #expect(lifted.maxY < 0.15 * side)
        // `bounds(lift:)` 包住画出来的石头，也没多出一大截。
        for lift in [CGFloat(0), 0.5, 1] {
            let inked = Drawing(side: side, lift: lift).inked
            let b = SealStone.bounds(lift: lift)
            let est = CGRect(x: b.minX * side, y: b.minY * side, width: b.width * side, height: b.height * side)
            #expect(est.insetBy(dx: -1, dy: -1).contains(inked), "lift \(lift)：\(inked) 出了 \(est)")
            #expect(inked.minY - est.minY < 0.03 * side)
        }
        // 印蜕方块的中心不再被盖住。
        #expect(Drawing(side: side, lift: 1).solid(in: CGRect(x: 0.45 * side, y: 0.45 * side, width: 0.1 * side, height: 0.1 * side)) == 0)
    }

    /// 首页：“石头（lift 1）+ 印”整组的中心对屏幕中心，印落在中心下方 `homeOffset`。
    @Test func homeGroupIsCenteredOnTheScreen() {
        let side = DiarySeal.launchSize
        let offset = SealStone.homeOffset(side: side)
        #expect(offset == offset.rounded())
        let stone = Drawing(side: side, lift: 1).inked
        let group = stone.union(CGRect(x: 0, y: 0, width: side, height: side))
        // 以印蜕中心为原点：整组中心在它上方 offset（取整差半点以内，加量像素的 1 pt）。
        let lift: CGFloat = group.midY - side / 2
        #expect(abs(lift + offset) <= 1.5, "\(group) offset \(offset)")
        // 整组放得进启动图（纸面）里。
        let size = Washi.size
        #expect(group.height < size.height && group.width < size.width)
        // 启动图不比支持的最小 iPhone（375 × 667 pt）大，按原尺寸居中不出屏幕。
        #expect(size.width <= 375 && size.height <= 667)
        #expect(size.width.truncatingRemainder(dividingBy: 2) == 0 && size.height.truncatingRemainder(dividingBy: 2) == 0)
    }

    /// 启动图（Tools/AppIcon/generate.sh 生成的 LaunchSeal）和 App 第一帧的几何一致：
    /// 大小等于纸面，石头和印（不透明的部分）落在 App 算出来的位置。改了石头或首页布局没重新生成启动图，这里会失败。
    @Test @MainActor func launchImageMatchesTheHomeLayout() throws {
        let image = try #require(UIImage(named: "LaunchSeal", in: .main, compatibleWith: UITraitCollection(displayScale: 3)))
        #expect(image.size == Washi.size)
        // App 里动起来以后的和纸（同一张位图，只有纸）也一样大，居中时和启动图里那一层重合。
        let paper = try #require(UIImage(named: "LaunchPaper", in: .main, compatibleWith: UITraitCollection(displayScale: 3)))
        #expect(paper.size == Washi.size)
        let cgImage = try #require(image.cgImage)
        let scale = CGFloat(cgImage.width) / image.size.width
        let w = cgImage.width, h = cgImage.height
        let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytes = cg.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
        // 纸面最浓的地方也不到 0.9；石头和印是不透明的。位图第 0 行在最上面。
        var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
        for y in 0..<h {
            for x in 0..<w where bytes[(y * w + x) * 4 + 3] >= 250 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        let opaque = CGRect(x: CGFloat(minX) / scale, y: CGFloat(minY) / scale,
                            width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)
        let side = DiarySeal.launchSize
        let seal = CGPoint(x: Washi.size.width / 2 - side / 2, y: Washi.size.height / 2 + SealStone.homeOffset(side: side) - side / 2)
        let group = Drawing(side: side, lift: 1).inked.union(CGRect(x: 0, y: 0, width: side, height: side))
            .offsetBy(dx: seal.x, dy: seal.y)
        #expect(abs(opaque.minX - group.minX) <= 2 && abs(opaque.maxX - group.maxX) <= 2, "\(opaque) vs \(group)")
        #expect(abs(opaque.minY - group.minY) <= 2 && abs(opaque.maxY - group.maxY) <= 2, "\(opaque) vs \(group)")
    }
}
