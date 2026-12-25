import SealKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 回顾、一年回顾、分享图里能单独算、单独画的部分。
@Suite(.serialized)
@MainActor
struct ReviewViewsTests {
    // MARK: 那幅画：樱、雪、点一下

    @Test func driftFollowsTheSeason() {
        for month in 1...12 {
            let drift = StampScene.Drift(year: 2026, month: month, day: 10)
            switch month {
            case 3...5: #expect(drift?.kind == .blossom, "\(month) 月")
            case 12, 1, 2: #expect(drift?.kind == .snow, "\(month) 月")
            default: #expect(drift == nil, "\(month) 月不该飘东西")
            }
        }
    }

    /// 同一天每次打开都一样，换一天就换位置；六片，不盖住太阳，也不出画。
    @Test func driftIsFixedForTheDay() throws {
        let today = try #require(StampScene.Drift(year: 2026, month: 12, day: 25))
        #expect(today == StampScene.Drift(year: 2026, month: 12, day: 25))
        #expect(today.pieces != StampScene.Drift(year: 2026, month: 12, day: 26)?.pieces)
        // 一天里不管几点都是同一份。
        #expect(SceneCard.Moment(date(2026, 12, 25)).drift == today)
        #expect(SceneCard.Moment(Calendar.diary.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 23))!).drift == today)
        for month in [12, 1, 2, 3, 4, 5] {
            for day in 1...28 {
                let drift = try #require(StampScene.Drift(year: 2026, month: month, day: day))
                #expect(drift.pieces.count == StampScene.Drift.count)
                for piece in drift.pieces {
                    let p = piece.center
                    #expect(p.x > 0 && p.x < 1 && p.y > StampScene.liveTop && p.y < 0.7, "\(month)/\(day)：飘出画了 \(p)")
                    #expect(hypot(p.x - StampScene.sunCenter.x, p.y - StampScene.sunCenter.y) > StampScene.sunDiameter / 2 + piece.radius,
                            "\(month)/\(day)：盖住太阳了")
                }
            }
        }
    }

    /// 点一下两个人真的动了，樱和雪真的画上去了：山脚、半山、山顶都是。
    @Test func driftAndStepAreDrawn() throws {
        func draw(_ live: StampScene.Live) throws -> [UInt8] {
            let side = 200
            var bytes = [UInt8](repeating: 0, count: side * side * 4)
            try bytes.withUnsafeMutableBytes { buffer in
                let cg = try #require(CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                cg.translateBy(x: 0, y: CGFloat(side))
                cg.scaleBy(x: 1, y: -1)
                StampScene.draw(in: cg, window: CGRect(x: 0, y: 0, width: side, height: side), unit: CGFloat(side) / 0.76, look: .noon, live: live)
            }
            return bytes
        }
        let red = MarkPalette.rgb(MarkPalette.light.vermilion)
        for climb in [CGFloat(0), 0.5, 1] {
            func live(step: CGFloat = 0, drift: StampScene.Drift? = nil) -> StampScene.Live {
                StampScene.Live(rise: 0, sun: nil, vermilion: red, climb: climb, night: false, step: step, drift: drift)
            }
            let still = try draw(live())
            #expect(try draw(live(step: 1)) != still, "走到 \(climb)：点一下两个人没有动")
            #expect(try draw(live(drift: StampScene.Drift(year: 2026, month: 4, day: 1))) != still)
            #expect(try draw(live(drift: StampScene.Drift(year: 2026, month: 1, day: 1))) != still)
        }
    }

    /// 元旦两个人在山脚的坡上；除夕在山顶，没有上去的余地，先退一步再回来，不会走出山顶。
    @Test func climbersStepAndComeBack() {
        #expect(SceneCard.Moment(date(2027, 1, 1)).yearProgress <= StampScene.foothill)
        for t in [CGFloat(0.05), 0.4, 0.9, 1] {
            let peak = StampScene.climb(t, step: 1)
            #expect(peak != t && peak <= 1 && peak >= 0, "\(t) → \(peak)")
            #expect(StampScene.climb(t, step: 0) == t)
        }
        #expect(StampScene.climb(0.4, step: 1) > 0.4)
    }

    /// 点一下的小动画：开头结尾都是原样，中间太阳沉下去过；没写的那天点了太阳也不升。
    @Test func replaySinksAndRisesTheSun() {
        typealias Replay = SceneCard.Replay
        #expect(Replay.duration == 0.6)
        #expect(Replay.rise(1, at: 0) == 1)
        #expect(abs(Replay.rise(1, at: 1) - 1) < 0.001)
        #expect(Replay.rise(1, at: 0.25) < 0.01)
        var last: CGFloat = 0
        for i in 25...100 {
            let now = Replay.rise(1, at: CGFloat(i) / 100)
            #expect(now >= last - 0.001)
            last = now
        }
        for i in 0...20 { #expect(Replay.rise(0, at: CGFloat(i) / 20) == 0) }
        #expect(Replay.step(at: 0) == 0 && Replay.step(at: 1) == 0)
        #expect(Replay.step(at: 0.5) > 0.99)
    }

    @Test func replayIgnoresTapsWhilePlaying() {
        var replay = SceneCard.Replay()
        let reduced = replay.tap(reduceMotion: true)
        #expect(!reduced && replay == SceneCard.Replay(), "减少动态效果时不该动")
        let first = replay.tap(reduceMotion: false)
        replay.start()
        #expect(first && replay.isPlaying && replay.count == 1)
        let during = replay.tap(reduceMotion: false)
        #expect(!during, "还在放，不接第二下")
        replay.finish()
        let again = replay.tap(reduceMotion: false)
        #expect(again)
    }

    /// 今天没写，左下那行字后面多一个箭头；写了就没有。按画自己的位置取样。
    @Test func arrowShowsOnlyBeforeWriting() async throws {
        func lineEnd(wrote: Bool) async throws -> CGFloat {
            let library = FakeLibrary()
            library.seed("a", caption: "写了\n— \(wrote ? "2026.10.31" : "2026.10.30")", date: date(2026, 10, 30))
            let store = await startedStore(library)
            #expect(store.wroteToday == wrote)
            var frame = CGRect.zero
            let card = SceneCard().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            let host = try await Host(ZStack { Color.white; card }
                .environment(store).environment(Router()).environment(\.locale, AppLanguage.current.locale))
            defer { host.close() }
            // 左下角、近坡上那一条里只有这行字是白的（水纹偏黄，鸟居在右半边）。
            let line = CGRect(x: frame.minX + Metrics.page + 12, y: frame.maxY - 34, width: 140, height: 22)
            let text = try #require(host.shot().bounds(in: line) { r, g, b in r > 235 && g > 235 && b > 235 }, "左下没有字")
            return text.maxX - frame.minX
        }
        let written = try await lineEnd(wrote: true), unwritten = try await lineEnd(wrote: false)
        #expect(unwritten > written + 6, "没写的那天行末没有箭头（\(written) → \(unwritten)）")
    }

    // MARK: 一年的封面

    private func review(_ days: [(Int, Int)], year: Int = 2025) throws -> YearInReview {
        let entries = days.enumerated().map { i, day in
            DiaryEntry(id: "e\(i)", caption: "第 \(i) 篇 #散步#", keywords: [], creationDate: date(year, day.0, day.1), latitude: nil, longitude: nil,
                       mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "京都")
        }
        return try #require(YearInReview.make(entries: entries, year: year))
    }

    /// 够四张排四方连，不够就一张；第一格总是封面那张。
    @Test func yearStampPhotos() throws {
        let one = try review([(1, 1)]), three = try review([(1, 1), (2, 1), (3, 1)]), many = try review((1...12).map { ($0, 3) })
        #expect(YearStamp<EmptyView>.photos(in: one) == [one.cover])
        #expect(YearStamp<EmptyView>.photos(in: three) == [three.cover])
        let four = YearStamp<EmptyView>.photos(in: many)
        #expect(four.count == 4 && Set(four).count == 4 && four.first == many.cover)
    }

    /// 两处是同一枚：按宽度放大以后，照片、格线、纸边上的字都在同样的地方。
    @Test func yearStampIsTheSameAtBothSizes() async throws {
        let many = try review((1...12).map { ($0, 3) })
        let isBlue: (Int, Int, Int) -> Bool = { r, _, b in b > 180 && r < 120 }
        for width in [CGFloat(166), 260] {
            let k = width / 166
            let stamp = YearStamp(review: many, width: width) { _, _ in Color.blue }.environment(\.locale, AppLanguage.current.locale)
            let shot = try await Shot(stamp, size: width)
            // 只看到照片那一版的下沿：再往下的纸边上是十二个月的圆，也是蓝的。
            let photos = try #require(shot.bounds(in: CGRect(x: 0, y: 0, width: width, height: 195 * k), where: isBlue))
            #expect(abs(photos.minX - 12 * k) < 0.7 && abs(photos.maxX - 154 * k) < 0.7, "\(photos)")
            #expect(abs(photos.minY - 45 * k) < 0.7 && abs(photos.maxY - 187 * k) < 0.7, "\(photos)")
            // 四格之间留着纸。
            #expect(shot.pixels(in: CGRect(x: 82 * k, y: 46 * k, width: 2 * k, height: 140 * k), where: isBlue).isEmpty)
            // 照片上面左边是年份（墨色），右边是篇数。
            let year = shot.darkest(in: CGRect(x: 12 * k, y: 8 * k, width: 60 * k, height: 32 * k))
            #expect(year.r < 60 && year.b > year.r, "年份不是墨色：\(year)")
            #expect(shot.darkest(in: CGRect(x: 110 * k, y: 8 * k, width: 44 * k, height: 32 * k)).r < 160, "右边没有篇数")
        }
    }

    // MARK: 十二个圆

    @Test func circlesGrowWithCount() {
        let sizes = MonthCircles.diameters([1, 0, 9, 4, 0, 9, 0, 0, 0, 0, 0, 100], largest: 40)
        #expect(sizes.count == 12)
        #expect(sizes[11] == 40)
        #expect(sizes[1] == MonthCircles.dot)
        // 面积跟篇数走：9 篇的直径是 100 篇的十分之三。
        #expect(abs(sizes[2] - 12) < 0.001 && sizes[2] == sizes[5])
        #expect(sizes[2] > sizes[3] && sizes[3] >= sizes[0] && sizes[0] > MonthCircles.dot)
        #expect(MonthCircles.diameters(Array(repeating: 0, count: 12), largest: 40) == Array(repeating: MonthCircles.dot, count: 12))
    }

    // MARK: 按住

    /// 按住时表停着，松手从停的地方接着走，总时长不变。
    @Test func developmentPausesAndResumes() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var development = Development()
        #expect(development.progress(at: start) == 0 && !development.isRunning)
        development.resume(at: start)
        #expect(!development.isRunning, "还没开始，松手不该让它走起来")
        development.begin(at: start)
        let half = development.progress(at: start + 1.3)
        #expect(half > 0 && half < 1)
        development.pause(at: start + 1.3)
        #expect(!development.isRunning)
        #expect(development.progress(at: start + 60) == half, "按住时还在显")
        #expect(abs(development.remaining(at: start + 60) - 1.3) < 0.001)
        development.resume(at: start + 60)
        #expect(development.isRunning && abs(development.progress(at: start + 60) - half) < 0.001)
        #expect(development.progress(at: start + 61.31) > 0.999)
        development.finish()
        #expect(development.progress(at: start) == 1 && !development.isRunning)
        // 显完了按住、松手都不再动。
        development.pause(at: start)
        development.resume(at: start)
        #expect(development.progress(at: start) == 1)
    }

    @Test func releasingAHoldIsNotATap() {
        var hold = HoldStill()
        let now = Date.now
        #expect(!hold.swallowsTap(at: now))
        hold.press()
        #expect(hold.isHeld && hold.swallowsTap(at: now))
        hold.release(at: now)
        #expect(!hold.isHeld && hold.swallowsTap(at: now + 0.05))
        #expect(!hold.swallowsTap(at: now + 0.5), "松手半秒以后的点按还被吞掉")
    }

    // MARK: 分享图

    /// 面值：当年第几篇，按时间从早到晚数；跨年重新数，同一天的按时刻。
    @Test func faceValueIsTheOrderWithinTheYear() async {
        let library = FakeLibrary()
        library.seed("old", caption: "前一年\n— 2025.12.31", date: date(2025, 12, 31))
        library.seed("jan", caption: "一月\n— 2026.01.02", date: date(2026, 1, 2))
        library.seed("morning", caption: "早上\n— 2026.05.01", date: date(2026, 5, 1).addingTimeInterval(-3 * 3600))
        library.seed("noon", caption: "中午\n— 2026.05.01", date: date(2026, 5, 1))
        library.seed("oct", caption: "十月\n— 2026.10.30", date: date(2026, 10, 30))
        let store = await startedStore(library)
        #expect(store.numberInYear("old") == 1)
        #expect(store.numberInYear("jan") == 1)
        #expect(store.numberInYear("morning") == 2)
        #expect(store.numberInYear("noon") == 3)
        #expect(store.numberInYear("oct") == 4)
        #expect(store.numberInYear("没有这张") == nil)
        #expect(SharePaper.Signature.value(number: 1234) == "No. 1234")
        #expect(SharePaper.Signature.value(number: nil) == nil)
    }

    private static func solid(_ alpha: CGFloat) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 60, height: 90), format: format).image { context in
            UIColor.systemBlue.withAlphaComponent(alpha).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 90))
        }.cgImage!
    }

    /// 导出拿到空图：重画一次；两次都空就报没导出来，不把白纸交出去。一次就好的不重画。
    @Test func blankExportIsDrawnAgain() async throws {
        let blank = Self.solid(0), good = Self.solid(1)
        #expect(SharePaper.isBlank(blank) && !SharePaper.isBlank(good))

        var results: [CGImage?] = [good], draws = 0
        func draw() -> CGImage? {
            draws += 1
            return results.isEmpty ? nil : results.removeFirst()
        }
        #expect(try await SharePaper.redrawingBlank(after: .zero, draw) === good)
        #expect(draws == 1)

        for first in [blank, nil] {
            (results, draws) = ([first, good], 0)
            #expect(try await SharePaper.redrawingBlank(after: .zero, draw) === good)
            #expect(draws == 2)
        }

        (results, draws) = ([blank, blank, good], 0)
        await #expect(throws: CocoaError.self) { try await SharePaper.redrawingBlank(after: .zero, draw) }
        #expect(draws == 2, "只重画一次")
    }

    /// 齿孔里是干净的底色，投影只在相纸下边以外；左下角印着面值。
    @Test func shareCardHolesAreCleanAndCarryTheFaceValue() async throws {
        let entry = DiaryEntry(id: "holes", caption: "晚霞烧了半边天。\n— 2026.12.18", keywords: [], creationDate: date(2026, 12, 18),
                               latitude: nil, longitude: nil, mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
        func export(_ number: Int?) async throws -> (CGImage, [UInt8]) {
            let renderer = ImageRenderer(content: ShareCard(entry: entry, photo: UIImage(cgImage: Self.solid(1)), number: number))
            renderer.scale = SharePaper.scale
            renderer.proposedSize = ProposedViewSize(width: SharePaper.width, height: nil)
            let image = try await SharePaper.redrawingBlank { renderer.cgImage }
            return (image, try SealInkTests.pixels(image))
        }
        let (image, bytes) = try await export(15)
        let s = SharePaper.scale, border = SharePaper.border, width = image.width, height = CGFloat(image.height) / s - border * 2
        func rgb(_ x: CGFloat, _ y: CGFloat) -> [Int] {
            let i = (Int(y * s) * width + Int(x * s)) * 4
            return (0..<3).map { Int(bytes[i + $0]) }
        }
        let ground = rgb(3, 3)
        /// 一条边上第 i 个孔的圆心（和 StampEdge 一样匀开）。
        func hole(_ length: CGFloat, _ i: Int) -> CGFloat {
            let count = max(2, Int((length / (4.5 * 3.2)).rounded()))
            return length / CGFloat(count) * (CGFloat(i) + 0.5)
        }
        for i in [1, 5, 12] {
            let along = hole(SharePaper.width, i), down = hole(height, i)
            #expect(rgb(border + along, border + 2) == ground, "上边的齿孔里不干净")
            #expect(rgb(border + 2, border + down) == ground, "左边的齿孔里不干净")
            #expect(rgb(border + SharePaper.width - 2, border + down) == ground, "右边的齿孔里不干净")
            #expect(rgb(border + along, border + height - 2) == ground, "下边的齿孔里不干净")
        }
        // 上边、两侧以外没有影子，下边以外有一层很淡的。
        #expect(rgb(border + 195, border - 3) == ground && rgb(border - 3, border + height / 2) == ground)
        let shadow = rgb(border + 195, border + height + 2)
        #expect(shadow[0] < ground[0] - 2 && shadow[0] > ground[0] - 30, "相纸下边没有投影或太重：\(shadow) \(ground)")

        // 面值在落款那一行的最左边：没有面值的那张同一块地方是空的。
        func dark(_ bytes: [UInt8]) -> Int {
            let left = border + SharePaper.margin, bottom = border + height - SharePaper.margin
            var n = 0
            for y in Int((bottom - 22) * s)..<Int(bottom * s) {
                for x in Int(left * s)..<Int((left + 50) * s) where bytes[(y * width + x) * 4] < 180 { n += 1 }
            }
            return n
        }
        #expect(dark(bytes) > 300, "左下角没有面值")
        #expect(dark(try await export(nil).1) == 0)
    }

    /// 回顾（有那年今日、有封面）和一年回顾都排得出来。
    @Test func reviewPagesRender() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "去年今天 #旅行#\n— 2025.10.31", date: date(2025, 10, 31))
        library.seed("b", caption: "三月\n— 2025.03.02", date: date(2025, 3, 2))
        let store = await startedStore(library)
        let review = try #require(store.yearReviews(today: DayStamp(fixedNow)).first)
        #expect(review.year == 2025)
        for page in [AnyView(NavigationStack { ReviewView() }), AnyView(YearReviewView(review: review))] {
            let host = try await Host(page.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(600))
            #expect(host.shot().darkest(in: host.window.bounds).r < 90)
            host.close()
        }
    }
}

@MainActor
@Suite("一年回顾的下拉关闭")
struct PullDownTests {
    @Test("过了 120 点松手才关，刚好 120 和往回推都弹回")
    func threshold() {
        #expect(!PullDown(distance: 70).closes)
        #expect(!PullDown(distance: 120).closes)
        #expect(PullDown(distance: 121).closes)
        var pull = PullDown()
        pull.distance = -50
        #expect(pull.distance == 0 && pull.scale == 1 && !pull.closes)
    }

    @Test("越往下拉越小，但不会缩没")
    func scaleFollowsTheFinger() {
        let scales = stride(from: 0, through: 1000, by: 50).map { PullDown(distance: CGFloat($0)).scale }
        #expect(scales.first == 1)
        #expect(zip(scales, scales.dropFirst()).allSatisfy { $0 > $1 })
        #expect(scales.allSatisfy { $0 > 0.7 })
    }

    @Test("以纵向为主、往下才算下拉，横的斜的留给翻页")
    func direction() {
        #expect(PullDown.begins(velocity: CGPoint(x: 50, y: 400)))
        #expect(!PullDown.begins(velocity: CGPoint(x: 400, y: 50)))
        #expect(!PullDown.begins(velocity: CGPoint(x: -400, y: 400)))
        #expect(!PullDown.begins(velocity: CGPoint(x: 0, y: -400)))
    }
}
