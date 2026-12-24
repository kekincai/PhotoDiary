import CoreLocation
import MapKit
import SwiftUI
import Testing
@testable import PhotoDiary

/// 日记的四个视图、某一天、长按菜单里能单独算的部分。改界面语言的测试在 AppLanguageTests（全局状态，要排队）。
@MainActor
struct JournalViewsTests {
    static func entry(_ caption: String, on date: Date? = PhotoDiaryTests.date(2026, 12, 25), timeZone: String? = nil,
                      place: String? = nil, latitude: Double? = nil, longitude: Double? = nil) -> DiaryEntry {
        DiaryEntry(id: "e", caption: caption, keywords: [], creationDate: date, latitude: latitude, longitude: longitude,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: place, timeZoneID: timeZone)
    }

    // MARK: 今天的印

    @Test func onlyPhotosTakenTodayAreSealed() throws {
        let today = try #require(DayStamp(year: 2026, month: 12, day: 25))
        #expect(SealPlaces.sealsDate(of: Self.entry("晚霞"), today: today))
        // 今天给去年的照片写：那一行是去年的日期，不能盖成今天。
        #expect(!SealPlaces.sealsDate(of: Self.entry("一年后\n— 2026.12.25", on: date(2025, 12, 25)), today: today))
        #expect(!SealPlaces.sealsDate(of: Self.entry("昨天的\n— 2026.12.25", on: date(2026, 12, 24)), today: today))
        // 没有拍摄日期的，日期就是写作日期。
        #expect(SealPlaces.sealsDate(of: Self.entry("没有日期\n— 2026.12.25", on: nil), today: today))
    }

    /// 印只换掉数字，星期和地点照旧；地点里的数字不会被认成日期。
    @Test func sealReplacesOnlyTheDayNumber() throws {
        let entry = Self.entry("晚霞", place: "25 号码头"), today = entry.day
        let parts = try #require(EntryMeta.sealed(entry, today: today))
        #expect(parts.day == "25")
        #expect(!parts.after.hasPrefix("25"))
        #expect(parts.after.hasSuffix("· 25 号码头"))
        let squeeze: (String) -> String = { $0.filter { !$0.isWhitespace } }
        #expect(squeeze(parts.before + parts.day + parts.after) == squeeze(EntryMeta.line(entry)))
        #expect(EntryMeta.sealed(entry, today: DayStamp(year: 2026, month: 12, day: 26)!) == nil)
    }

    // MARK: 某一天的时间

    @Test func timeIsLocalToWhereThePhotoWasTaken() throws {
        // 世界时 0:30：东京是 9:30，纽约是前一天 19:30。
        let taken = Date(timeIntervalSince1970: 1_798_158_600)
        let tokyo = try #require(DiaryDates.time(of: Self.entry("a", on: taken, timeZone: "Asia/Tokyo")))
        let newYork = try #require(DiaryDates.time(of: Self.entry("a", on: taken, timeZone: "America/New_York")))
        #expect(tokyo.contains("9:30"), "\(tokyo)")
        #expect(newYork.contains("7:30") || newYork.contains("19:30"), "\(newYork)")
        #expect(tokyo != newYork)
        // 带时区的格式器不能弄脏不带时区的缓存。
        #expect(DiaryDates.time(taken) == DiaryDates.time(of: Self.entry("a", on: taken)))
        #expect(DiaryDates.time(of: Self.entry("没有拍摄时间\n— 2026.12.25", on: nil)) == nil)
    }

    @Test func dayRangeIsMidnightToMidnight() throws {
        let day = try #require(DayStamp(year: 2026, month: 12, day: 25))
        let range = DayPhotos.range(of: day)
        #expect(DayStamp(range.lowerBound) == day)
        #expect(DayStamp(range.upperBound.addingTimeInterval(-1)) == day)
        #expect(DayStamp(range.upperBound) == DayStamp(year: 2026, month: 12, day: 26))
    }

    // MARK: 照片视图的月份

    @Test func gridRowTellsWhichEntryIsOnTop() {
        // 390 宽 3 列：格宽 128.67，一行连间距 130.67。
        func first(_ y: CGFloat, count: Int = 20) -> Int? { MediaGridRows.firstIndex(at: y, width: 390, wide: false, count: count) }
        #expect(first(0) == 0)
        #expect(first(130) == 0)
        #expect(first(131) == 3)
        #expect(first(262) == 6)
        // 拉过头：停在头尾。
        #expect(first(-80) == 0)
        #expect(first(99_999) == 18)
        #expect(first(99_999, count: 18) == 15)
        #expect(first(0, count: 0) == nil)
        #expect(MediaGridRows.firstIndex(at: 0, width: 0, wide: false, count: 5) == nil)
    }

    @Test func wideGridFitsAsManyColumnsAsItCan() {
        #expect(MediaGridRows.columns(width: 390, wide: false) == 3)
        #expect(MediaGridRows.columns(width: 454, wide: true) == 3)   // 150×3 + 2×2
        #expect(MediaGridRows.columns(width: 453, wide: true) == 2)
        #expect(MediaGridRows.columns(width: 1024, wide: true) == 6)
    }

    @Test func monthPillStaysWhileScrollingAndLeavesAfterward() async throws {
        let month = MediaMonth()
        month.look(at: try #require(DayStamp(year: 2026, month: 12, day: 25)))
        let shown = month.month
        month.look(at: try #require(DayStamp(year: 2026, month: 12, day: 3)))
        #expect(month.month == shown, "同一个月里不该换")
        #expect(!month.shown, "没滚动就出现了")
        month.phaseChanged(to: .interacting)
        #expect(month.shown)
        month.phaseChanged(to: .idle)
        #expect(month.shown, "刚停下就没了")
        // 停下又接着滚：不能在滚的时候消失。
        month.phaseChanged(to: .interacting)
        try await Task.sleep(for: MediaMonth.linger + .milliseconds(300))
        #expect(month.shown)
        month.phaseChanged(to: .idle)
        #expect(await eventually(timeout: .seconds(4)) { !month.shown })
    }

    // MARK: 下拉写今天

    @Test func pullingPastTheThresholdFromTheTopWrites() {
        let pull = PullToWrite()
        #expect(!pull.phaseChanged(from: .idle, to: .interacting, offset: 0))
        pull.pulled(79)
        #expect(!pull.armed)
        pull.pulled(80)
        pull.pulled(96)
        #expect(pull.armed && pull.arrivals == 1)
        #expect(pull.phaseChanged(from: .interacting, to: .decelerating, offset: -96))
        #expect(!pull.armed && !pull.pulling)
        // 松手后的回弹不会再来一次。
        pull.pulled(90)
        #expect(pull.arrivals == 1)
        #expect(!pull.phaseChanged(from: .decelerating, to: .idle, offset: 0))
    }

    @Test func pullingBackBeforeReleaseCancels() {
        let pull = PullToWrite()
        _ = pull.phaseChanged(from: .idle, to: .tracking, offset: 0)
        _ = pull.phaseChanged(from: .tracking, to: .interacting, offset: 0)
        pull.pulled(100)
        pull.pulled(40)
        #expect(!pull.phaseChanged(from: .interacting, to: .decelerating, offset: -40))
    }

    @Test func scrollingUpFromTheMiddleNeverWrites() {
        let pull = PullToWrite()
        _ = pull.phaseChanged(from: .idle, to: .interacting, offset: 300)
        pull.pulled(120)
        #expect(!pull.armed && pull.arrivals == 0)
        #expect(!pull.phaseChanged(from: .interacting, to: .decelerating, offset: -120))
    }

    @Test func pullIsOnlyOfferedOnThePlainPhoneList() {
        func offered(_ mode: JournalMode = .list, wide: Bool = false, still: Bool = false, assistive: Bool = false) -> Bool {
            PullToWrite.isAvailable(mode: mode, wide: wide, reduceMotion: still, assistive: assistive)
        }
        #expect(offered())
        #expect(!offered(.calendar) && !offered(.media) && !offered(.map))
        #expect(!offered(wide: true) && !offered(still: true) && !offered(assistive: true))
    }

    // MARK: 长按菜单

    @Test func copyTextIsWhatTheDetailPageShows() {
        #expect(Self.entry("银杏开始黄了。 #散步#\n— 2026.12.25").copyText == "银杏开始黄了。")
        #expect(Self.entry("去年的咖啡。 #咖啡#\n— 2025.12.25\n\n一年后再看\n— 2026.12.25").copyText == "去年的咖啡。\n\n一年后再看")
        // 正文里的标签是句子的一部分，照拷；只有标签的拷标签。
        #expect(Self.entry("和 #阿明# 去爬山").copyText == "和 #阿明# 去爬山")
        #expect(Self.entry("#散步#").copyText == "#散步#")
    }

    @Test func showOnMapGoesBackToTheJournalRoot() {
        let router = Router()
        router.tab = .search
        router.journalPath = [.entry("别的")]
        router.showOnMap("e")
        #expect(router.tab == .journal)
        #expect(router.journalPath.isEmpty)
        #expect(router.mapFocus == "e")
    }

    @Test func mapFocusIsAboutAKilometreAroundTheEntry() throws {
        for (latitude, longitude) in [(35.0116, 135.7681), (64.2508, -14.9744)] {
            let rect = try #require(MapClustering.focusRect(Self.entry("a", latitude: latitude, longitude: longitude)))
            let center = MKMapPoint(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
            #expect(abs(rect.midX - center.x) < 1 && abs(rect.midY - center.y) < 1)
            let metres = MKMapPoint(x: rect.minX, y: rect.midY).distance(to: MKMapPoint(x: rect.maxX, y: rect.midY))
            #expect((900...1100).contains(metres), "\(metres) 米")
        }
        #expect(MapClustering.focusRect(Self.entry("没有位置")) == nil)
    }

    /// 日历空日子、“从照片写”带着那一天打开；关掉就忘，下次点“+”不会又停在那天。
    @Test func addFromPhotosForgetsTheDayWhenClosed() throws {
        let router = Router(), day = try #require(DayStamp(year: 2026, month: 12, day: 20))
        router.addFromPhotos(on: day)
        #expect(router.showAddFromPhotos && router.addFromPhotosDay == day)
        router.showAddFromPhotos = false
        #expect(router.addFromPhotosDay == nil)
        router.showAddFromPhotos = true
        #expect(router.addFromPhotosDay == nil)
    }
}
