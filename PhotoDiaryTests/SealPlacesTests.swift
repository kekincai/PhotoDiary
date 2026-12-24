import SealKit
import Testing
import SwiftUI
@testable import PhotoDiary

/// App 里的印章落在哪：详情页“今天写的”那一段、分享图的落款。
@MainActor
struct SealPlacesTests {
    let today = DayStamp(year: 2026, month: 12, day: 18)!
    let yesterday = DayStamp(year: 2026, month: 12, day: 17)!

    private func segments(_ caption: String) -> [DiarySegment] {
        CaptionDisplay(caption: caption).displaySegments
    }

    // MARK: 今天写的那一段

    @Test func firstSegmentWrittenTodayIsSealed() {
        // 今天新写的：拍摄日也是今天时详情页不注明“写于”，但说明里照样有日期行。
        let caption = CaptionFormat.appending("晚霞烧了半边天。 #散步#", to: nil, on: today, hidden: { _ in false })
        #expect(SealPlaces.todaySegment(in: segments(caption), today: today) == 0)
    }

    @Test func oldDiaryHasNoSeal() {
        let caption = "寺里的苔藓被雨淋得发亮。\n— 2026.12.06"
        #expect(SealPlaces.todaySegment(in: segments(caption), today: today) == nil)
        // 昨天写的，到了今天也就没了。
        let written = CaptionFormat.appending("昨天写的", to: nil, on: yesterday, hidden: { _ in false })
        #expect(SealPlaces.todaySegment(in: segments(written), today: today) == nil)
    }

    @Test func appendedTodayIsSealedOnThatSegment() {
        let old = "去年今天的咖啡。\n— 2025.12.18"
        let caption = CaptionFormat.appending("一年后再看", to: old, on: today, hidden: { _ in false })
        #expect(SealPlaces.todaySegment(in: segments(caption), today: today) == 1)
    }

    @Test func onlyTheLastSegmentWrittenTodayIsSealed() {
        // 早上写了、晚上又追加：一屏最多一枚，盖在最后写的那段。
        var caption = CaptionFormat.appending("早上", to: nil, on: today, hidden: { _ in false })
        caption = CaptionFormat.appending("晚上", to: caption, on: today, hidden: { _ in false })
        #expect(SealPlaces.todaySegment(in: segments(caption), today: today) == 1)
    }

    @Test func segmentWithoutDateLineIsNeverSealed() {
        // 在“照片”里写的说明没有日期行：判定不了是哪天写的，不拿拍摄日顶替。
        #expect(SealPlaces.todaySegment(in: segments("Sunset at Kamakura beach"), today: today) == nil)
        // 最后一段没有日期行（别处接着写的），前面今天写的那段照样有印。
        let caption = "今天写的\n— 2026.12.18\n\n后来在别处补的一句"
        #expect(SealPlaces.todaySegment(in: segments(caption), today: today) == 0)
    }

    // MARK: 分享图的落款

    /// 分享图用 `ImageRenderer` 同步导出：右下角落款的印必须真的画进图里。
    @Test func shareCardExportContainsTheSeal() async throws {
        let entry = DiaryEntry(id: "seal-share", caption: "晚霞烧了半边天。\n— 2026.12.18", keywords: [],
                               creationDate: today.date, latitude: nil, longitude: nil, mediaKind: .photo,
                               isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
        func export() throws -> (CGImage, [UInt8]) {
            let renderer = ImageRenderer(content: ShareCard(entry: entry, photo: photo))
            renderer.scale = SharePaper.scale
            renderer.proposedSize = ProposedViewSize(width: SharePaper.width, height: nil)
            let image = try #require(renderer.cgImage)
            return (image, try SealInkTests.pixels(image))
        }
        // 模拟器刚抹掉时，第一次用 GPU 要现编管线；机器忙的话超过系统等的两秒，拿到的是一张全透明的空图。
        // 和机型无关，编好以后就正常：空图重新导出，画出来的内容照样逐条查。
        var (image, bytes) = try export()
        for _ in 0..<3 where bytes[(20 * image.width + 20) * 4 + 3] == 0 {
            try await Task.sleep(for: .seconds(1))
            (image, bytes) = try export()
        }
        let s = SharePaper.scale, side = SharePaper.Signature.width, margin = SharePaper.margin + SharePaper.border
        // 相纸是一枚邮票，平放在一层浅蓝上：图比相纸宽出两条边，四个角是底色不是纸。
        #expect(image.width == Int((SharePaper.width + SharePaper.border * 2) * s))
        let center = (20 * image.width + 20) * 4
        #expect(Int(bytes[center + 2]) > Int(bytes[center]) + 8, "分享图的角上应该是浅蓝的底：\(bytes[center]) \(bytes[center + 1]) \(bytes[center + 2])")
        // 落款的印跟在日期后面、右边贴着相纸的边距。
        let corner = CGRect(x: (SharePaper.width + SharePaper.border * 2 - margin - side) * s, y: CGFloat(image.height) - (margin + side + 4) * s,
                            width: side * s, height: (side + 8) * s)
        #expect(try Self.vermilionShare(image, in: corner) > 0.25, "分享图右下角没有印")
        // 别处没有朱砂：印只在落款处（左下角是相纸，日期的字是灰的）。
        let left = CGRect(x: margin * s, y: corner.minY, width: side * s, height: side * s)
        #expect(try Self.vermilionShare(image, in: left) < 0.01)
    }

    /// 一块区域里朱砂色像素的比例。
    static func vermilionShare(_ image: CGImage, in rect: CGRect) throws -> Double {
        let bytes = try SealInkTests.pixels(image)
        let w = image.width
        var red = 0, total = 0
        for y in Int(rect.minY)..<min(Int(rect.maxY), image.height) {
            for x in Int(rect.minX)..<min(Int(rect.maxX), w) {
                let i = (y * w + x) * 4
                let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
                if r > 150, r - g > 70, r - b > 70 { red += 1 }
                total += 1
            }
        }
        return Double(red) / Double(max(total, 1))
    }
}
