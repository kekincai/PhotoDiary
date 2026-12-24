import SealKit
import Testing
import SwiftUI
@testable import PhotoDiary

/// App 里的印章落在哪：详情页“今天写的”那一段、“这周”每天的日期印、分享图的落款。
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

    // MARK: 这周的日期印

    @Test func weekStampIsStableAndVariesByDay() {
        #expect(SealPlaces.stamp(for: today) == SealPlaces.stamp(for: DayStamp(year: 2026, month: 12, day: 18)!))
        var day = DayStamp(year: 2026, month: 12, day: 14)!
        var looks: [SealPlaces.Stamp] = []
        for _ in 0..<7 {
            looks.append(SealPlaces.stamp(for: day))
            day = DayStamp(Calendar.diary.date(byAdding: .day, value: 1, to: day.date)!)
        }
        #expect(Set(looks.map(\.seed)).count == 7, "一周七天的种子各不相同")
        #expect(Set(looks.map(\.degrees)).count >= 4, "角度略有不同")
        for look in looks {
            #expect((-6...6).contains(look.degrees))
            #expect((0.8...0.95).contains(look.pressure))
        }
    }

    // MARK: 分享图的落款

    /// 分享图用 `ImageRenderer` 同步导出：右下角落款的印必须真的画进图里（不是等后台生成的空白）。
    @Test func shareCardExportContainsTheSeal() async throws {
        let entry = DiaryEntry(id: "seal-share", caption: "晚霞烧了半边天。\n— 2026.12.18", keywords: [],
                               creationDate: today.date, latitude: nil, longitude: nil, mediaKind: .photo,
                               isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
        await SharePaper.Signature.prepare(scale: SharePaper.scale, face: .original)
        let renderer = ImageRenderer(content: ShareCard(entry: entry, photo: photo))
        renderer.scale = SharePaper.scale
        renderer.proposedSize = ProposedViewSize(width: SharePaper.width, height: nil)
        let image = try #require(renderer.cgImage)
        let s = SharePaper.scale, side = SharePaper.Signature.width, margin = SharePaper.margin
        // 落款的印骑在日期末尾、右边贴着相纸的边距，上下比日期那一行略出一点。
        let corner = CGRect(x: (SharePaper.width - margin - side) * s, y: CGFloat(image.height) - (margin + side + 4) * s,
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
