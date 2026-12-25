import SealKit
import SwiftUI
import Testing
import WatchKit
@testable import PhotoDiaryWatch

/// 手表每一页的画面。设了环境变量 PHOTODIARY_SAMPLES（xcodebuild 前加 TEST_RUNNER_ 前缀）时，顺便把样张写到那个目录。
@Suite(.serialized)
@MainActor
struct WatchPagesTests {
    /// 三种表的屏幕。
    private static let screens: [(name: String, size: CGSize)] = [("41mm", CGSize(width: 176, height: 215)), ("45mm", CGSize(width: 198, height: 242)),
                                                                   ("49mm", CGSize(width: 205, height: 251))]
    private nonisolated static var samples: URL? { ProcessInfo.processInfo.environment["PHOTODIARY_SAMPLES"].map { URL(filePath: $0, directoryHint: .isDirectory) } }

    private func day(_ offset: Int) -> DayStamp { DayStamp(Calendar.diary.date(byAdding: .day, value: offset, to: DayStamp.today.date)!) }

    private func store() throws -> WatchStore {
        for key in ["failedWrites", "sentWrites"] { UserDefaults.standard.removeObject(forKey: key) }
        let store = WatchStore()
        store.haptic = { _ in }
        let today = DayStamp.today, old = DayStamp(year: today.year - 3, month: today.month, day: min(today.day, 28))!
        let entries = [
            WatchEntry(id: "today", caption: "蛋糕切歪了，你说歪的那块归你。 #圣诞#", day: today, placeName: "杉并区", mediaKind: .livePhoto),
            WatchEntry(id: "video", caption: "第一次一起滑雪", day: day(-2), placeName: "汤泽町", mediaKind: .video),
            WatchEntry(id: "cat", caption: "楼下的猫今天肯让摸了", day: day(-5), placeName: nil, mediaKind: .photo),
            WatchEntry(id: "old", caption: "江之岛的傍晚，风大得站不住。你把围巾分我一半，我们一直等到灯塔亮起来才往回走。 #旅行# #江之岛#\n— \(old.captionString)\n\n今天翻到这张，围巾还在。\n— \(today.captionString)",
                       day: old, placeName: "藤泽市", mediaKind: .livePhoto),
        ]
        let start = Calendar.diary.dateInterval(of: .weekOfYear, for: today.date)!.start
        let week = (0..<7).map { i in
            let d = DayStamp(Calendar.diary.date(byAdding: .day, value: i, to: start)!)
            return WatchWeekDay(day: d, wrote: i == 0 || i == 2 && d != today)
        }
        store.apply(WatchSnapshot(generated: .now, today: today, entries: entries, onThisDay: ["old"], week: week, writtenThisWeek: week.count(where: \.wrote),
                                  unwritten: ["u1", "u2", "u3"].map { WatchPhoto(id: $0, day: today) }, firstWeekday: 2))
        for (i, id) in ["today", "video", "cat", "old", "u1", "u2"].enumerated() { store.keep(photo(i), for: id) }
        return store
    }

    /// 样张用真照片裁出来的几块；没有就画一块渐变。
    private func photo(_ i: Int) -> Data {
        if let url = Self.samples?.appending(path: "photo.jpg"), let image = UIImage(contentsOfFile: url.path)?.cgImage {
            let side = min(image.width, image.height), free = max(image.width, image.height) - side, shift = free * i / 5
            let small = i == 3 ? side : side * 2 / 3
            if let part = image.cropping(to: image.width > image.height ? CGRect(x: shift, y: 0, width: small, height: small) : CGRect(x: 0, y: shift, width: small, height: small)) {
                UIGraphicsBeginImageContextWithOptions(CGSize(width: 256, height: 256), true, 1)
                defer { UIGraphicsEndImageContext() }
                UIImage(cgImage: part).draw(in: CGRect(x: 0, y: 0, width: 256, height: 256))
                return UIGraphicsGetImageFromCurrentImageContext()!.jpegData(compressionQuality: 0.8)!
            }
        }
        UIGraphicsBeginImageContextWithOptions(CGSize(width: 64, height: 64), true, 1)
        defer { UIGraphicsEndImageContext() }
        UIColor(hue: 0.45 + CGFloat(i) * 0.04, saturation: 0.45, brightness: 0.75, alpha: 1).setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: 64, height: 64))
        return UIGraphicsGetImageFromCurrentImageContext()!.jpegData(compressionQuality: 0.8)!
    }

    private func image(_ view: some View, store: WatchStore, width: CGFloat, height: CGFloat? = nil) throws -> CGImage {
        let page = view.frame(width: width).frame(minHeight: height).background(Color.canvas)
            .environment(store).watchBrand(store.brand).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        return try #require(renderer.cgImage)
    }

    private func count(_ image: CGImage, where match: (Int, Int, Int) -> Bool) -> Int {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let cg = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            cg.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return stride(from: 0, to: bytes.count, by: 4).reduce(0) { $0 + (match(Int(bytes[$1]), Int(bytes[$1 + 1]), Int(bytes[$1 + 2])) ? 1 : 0) }
    }
    private let isSun: (Int, Int, Int) -> Bool = { r, g, b in abs(r - 0xE6) < 12 && abs(g - 0x55) < 14 && abs(b - 0x40) < 14 }

    // MARK: 画面

    /// 写过几天就有几枚朱红的小日；今天没写不是朱红的。
    @Test func weekHasOneSunPerWrittenDay() throws {
        let store = try store(), monday = DayStamp(year: 2026, month: 12, day: 21)!
        func suns(_ written: Set<Int>) throws -> Int {
            let week = (0..<7).map { i in WatchWeekDay(day: DayStamp(Calendar.diary.date(byAdding: .day, value: i, to: monday.date)!), wrote: written.contains(i)) }
            return count(try image(WeekStrip(week: week, written: written.count, today: week[4].day), store: store, width: 170), where: isSun)
        }
        let one = try suns([0]), three = try suns([0, 1, 4])
        let none = try suns([])
        #expect(none == 0)
        #expect(one > 400 && abs(three - one * 3) < one / 4)
    }

    /// 41 毫米上，那年今日和本周一起放得进第一屏。
    @Test func memoryAndWeekFitTheFirstScreen() throws {
        let store = try store(), memory = try #require(store.onThisDay().first), week = store.week()
        for (_, size) in Self.screens {
            let shot = try image(VStack(spacing: 6) { MemoryCard(entry: memory); WeekStrip(week: week.days, written: week.written) }, store: store, width: size.width - 6)
            #expect(shot.height <= Int((size.height - 54) * 2), "\(shot.height / 2) 点高")
        }
    }

    /// 列表里只有今天的那篇盖日期印。
    @Test func onlyTodaysRowIsSealed() throws {
        let store = try store(), entries = store.entries
        let sealed = try image(EntryRowWatch(entry: entries[0]), store: store, width: 170), plain = try image(EntryRowWatch(entry: entries[2]), store: store, width: 170)
        #expect(count(sealed, where: isSun) > 200)
        #expect(count(plain, where: isSun) < 20)
    }

    /// 写进去了，邮票才盖上邮戳：白的线多出来一圈。
    @Test func stampIsCancelledOnceWritten() throws {
        let store = try store()
        func white(_ state: SentState.Kind) throws -> Int {
            count(try image(PostcardBack(assetID: "u3", day: .today, text: "一句", state: state), store: store, width: 170)) { r, g, b in r > 225 && g > 225 && b > 225 }
        }
        let sent = try white(.sent), confirmed = try white(.confirmed)
        #expect(confirmed > sent + 200)
    }

    /// 三种尺寸上每一页都画得出来。
    @Test(arguments: [0, 1, 2]) func everyPage(_ index: Int) throws {
        let store = try store(), (name, size) = Self.screens[index], entry = try #require(store.entry("old"))
        let write = WatchWrite(assetID: "u1", text: "在表上说的一段话，照片在手机上删掉了，所以写不进去。", mode: .new)
        func save(_ view: some View, _ page: String, fill: Bool = false) throws {
            let shot = try image(view, store: store, width: size.width, height: fill ? size.height - 34 : nil)
            #expect(shot.width == Int(size.width * 2))
            guard let folder = Self.samples else { return }
            try #require(UIImage(cgImage: shot).pngData()).write(to: folder.appending(path: "watch-\(name)-\(page)-v2.png"))
        }
        try save(WatchHomeContent(), "home")
        // 第一屏：标题栏下面看得到的那一截。另一种排法（七联票在上）只留图。
        let bar: CGFloat = 54, memory = try #require(store.onThisDay().first), week = store.week()
        let strip = WeekStrip(week: week.days, written: week.written)
        try save(VStack(spacing: 6) { MemoryCard(entry: memory); strip }.padding(.horizontal, 3).frame(height: size.height - bar, alignment: .top).clipped(), "first-screen-A-card-first")
        try save(VStack(spacing: 6) { strip; MemoryCard(entry: memory) }.padding(.horizontal, 3).frame(height: size.height - bar, alignment: .top).clipped(), "first-screen-B-week-first")
        // ImageRenderer 画不出横着滚的那一排，单独画。
        try save(UnwrittenPrints(photos: store.unwritten).fixedSize().frame(width: size.width, alignment: .leading), "home-unwritten")
        try save(ReturnedSlip(write: write).padding(3), "home-returned")
        try save(WaitingTicket(), "waiting", fill: true)
        try save(WatchEntryContent(entry: entry), "entry")
        try save(MissingEntry(), "missing", fill: true)
        for (state, page) in [(nil, "compose"), (.sent, "compose-sent"), (.confirmed, "compose-written"), (.failed, "compose-failed")] as [(SentState.Kind?, String)] {
            try save(VStack(spacing: 10) {
                PostcardBack(assetID: "u1", day: .today, text: state == nil ? nil : "灯一亮，整条街都安静了。你说这才像冬天。", state: state)
                if let state {
                    SentState(state: state)
                    Button("完成") {}.buttonStyle(SlipButton())
                } else {
                    Button {} label: { DictateLabel(mode: .new) }.buttonStyle(BrandButton())
                }
            }.padding(.horizontal, 3), page)
        }
        for confirming in [false, true] {
            try save(FailedWriteContent(write: write, confirming: .constant(confirming), dismiss: {}), confirming ? "returned-confirm" : "returned")
        }
    }
}
