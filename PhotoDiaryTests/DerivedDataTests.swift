import Testing
import Foundation
@testable import PhotoDiary

/// 列表、日历、回顾、标签、地点、搜索、导出读的派生数据。“今天”固定为 2026-10-31（周六；一周默认从周一起，本周是 10-26 到 11-01）。
struct DerivedDataTests {
    let library = FakeLibrary()
    let places = FakePlaceNamer()
    let defaults = isolatedDefaults()
    let clock = TestClock()

    init() {
        places.set("镰仓", latitude: 35.32, longitude: 139.55)
        places.set("京都", latitude: 35.01, longitude: 135.77)
        library.seed("a", caption: "海边 #旅行#\n— 2026.10.30", date: date(2026, 10, 30), latitude: 35.32, longitude: 139.55)
        library.seed("b", caption: "一年前\n— 2025.10.31\n\n再看\n— 2026.10.26", date: date(2025, 10, 31))
        library.seed("c", caption: "两年前 #旅行# #日常#", date: date(2024, 10, 31), latitude: 35.32, longitude: 139.55)
        library.seed("d", caption: "九月\n— 2026.09.15", date: date(2026, 9, 15), latitude: 35.01, longitude: 135.77)
        library.seed("e", caption: "导入", date: date(2026, 10, 5))
        defaults.set(["导入"], forKey: CaptionFilter.defaultsKey)
    }

    private func store() async -> DiaryStore {
        let store = await startedStore(library, places: places, defaults: defaults, clock: clock)
        _ = await eventually { store.places.count == 2 }
        return store
    }

    @Test func timelineAndMonthGroups() async {
        let store = await store()
        #expect(store.diaries.map(\.id) == ["a", "d", "b", "c"])
        #expect(store.months.map(\.id) == ["2026-10", "2026-9", "2025-10", "2024-10"])
        #expect(store.months.map { $0.entries.map(\.id) } == [["a"], ["d"], ["b"], ["c"]])
        #expect(store.calendarMonths == [date(2026, 10, 1), date(2026, 9, 1), date(2025, 10, 1), date(2024, 10, 1)]
            .map { Calendar.diary.dateInterval(of: .month, for: $0)!.start })
        #expect(store.entries(on: DayStamp(year: 2026, month: 10, day: 30)!).map(\.id) == ["a"])
    }

    /// 拍摄地在东边一个时区的凌晨照片，时刻比本地前一天深夜的照片还早：月份照样连在一起，不出现两个同 id 的月份。
    @Test func monthsStayContiguousAcrossTimeZones() async {
        let local = FakeLibrary()
        let places = FakePlaceNamer()
        let east = TimeZone(secondsFromGMT: TimeZone.current.secondsFromGMT() + 3600)!.identifier
        places.set("东边", timeZone: east, latitude: 35.68, longitude: 139.77)
        var eastCalendar = Calendar.diary
        eastCalendar.timeZone = TimeZone(identifier: east)!
        let lateNight = Calendar.diary.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 23, minute: 45))!
        let earlyMorning = eastCalendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0, minute: 30))!
        #expect(earlyMorning < lateNight)
        local.seed("十一月", caption: "十一月", date: date(2026, 11, 2))
        local.seed("深夜", caption: "十月最后", date: lateNight)
        local.seed("东边凌晨", caption: "十一月第一张", date: earlyMorning, latitude: 35.68, longitude: 139.77)
        local.seed("十月", caption: "十月", date: date(2026, 10, 30))
        let store = await startedStore(local, places: places, clock: TestClock(date(2026, 11, 3)))
        #expect(await eventually { store.entry("东边凌晨")?.timeZoneID == east })
        #expect(store.months.map(\.id) == ["2026-11", "2026-10"])
        #expect(store.diaries.map(\.id) == ["十一月", "东边凌晨", "深夜", "十月"])
    }

    /// 按日期筛的是显示的那一天：拍摄地在东边的凌晨照片，卡片上写的是 11 月 1 日（本地还是 10 月 31 日深夜），
    /// 筛 11 月 1 日有它，筛 10 月 31 日没有。字面搜索和模型拆出来的条件是同一个口径。
    @Test func searchByDaysUsesTheDisplayedDay() async {
        let local = FakeLibrary()
        let places = FakePlaceNamer()
        let east = TimeZone(secondsFromGMT: TimeZone.current.secondsFromGMT() + 3600)!.identifier
        places.set("东边", timeZone: east, latitude: 35.68, longitude: 139.77)
        var eastCalendar = Calendar.diary
        eastCalendar.timeZone = TimeZone(identifier: east)!
        local.seed("深夜", caption: "十月最后", date: Calendar.diary.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 23, minute: 45))!)
        local.seed("东边凌晨", caption: "十一月第一张", date: eastCalendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0, minute: 30))!,
                   latitude: 35.68, longitude: 139.77)
        let store = await startedStore(local, places: places, clock: TestClock(date(2026, 11, 3)))
        #expect(await eventually { store.entry("东边凌晨")?.timeZoneID == east })
        let october = stamp(2026, 10, 31), november = stamp(2026, 11, 1)
        #expect(store.entry("东边凌晨")?.day == november)
        #expect(store.search(text: "", tags: [], days: november...november).map(\.id) == ["东边凌晨"])
        #expect(store.search(text: "", tags: [], days: october...october).map(\.id) == ["深夜"])
        #expect(store.search(SearchFilter(days: november...november)).map(\.id) == ["东边凌晨"])
        #expect(store.search(SearchFilter(days: october...october)).map(\.id) == ["深夜"])
        #expect(store.search(text: "", tags: [], days: october...november).map(\.id) == ["东边凌晨", "深夜"])
    }

    private func stamp(_ year: Int, _ month: Int, _ day: Int) -> DayStamp { DayStamp(year: year, month: month, day: day)! }

    /// 列表的顺序只有一条：先照片日期，再时刻，同一刻按 id。搜索把两路结果并起来以后也按这条重排，月份不会被拆成两段。
    @Test func newestFirstPutsTheDayBeforeTheMoment() {
        func entry(_ id: String, _ utc: (Int, Int, Int, Int, Int), zone: String?) -> DiaryEntry {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "UTC")!
            let moment = cal.date(from: DateComponents(year: utc.0, month: utc.1, day: utc.2, hour: utc.3, minute: utc.4))!
            return DiaryEntry(id: id, caption: id, keywords: [], creationDate: moment, latitude: nil, longitude: nil, mediaKind: .photo,
                              isCloudShared: false, pixelWidth: 4, pixelHeight: 3, timeZoneID: zone)
        }
        // 东京 12 月 1 日 00:30、洛杉矶 11 月 30 日中午、东京 12 月 1 日中午：按时刻排是 c、b、a，十二月被十一月隔开。
        let a = entry("a", (2026, 11, 30, 15, 30), zone: "Asia/Tokyo")
        let b = entry("b", (2026, 11, 30, 20, 0), zone: "America/Los_Angeles")
        let c = entry("c", (2026, 12, 1, 3, 0), zone: "Asia/Tokyo")
        let months: [Int] = [a, b, c].map { $0.day.month }
        #expect(months == [12, 11, 12])
        #expect([a, b, c].sorted { $0.sortDate > $1.sortDate }.map(\.id) == ["c", "b", "a"])
        for shuffled in [[a, b, c], [c, b, a], [b, c, a]] {
            #expect(shuffled.sorted(by: DiaryEntry.newestFirst).map(\.id) == ["c", "a", "b"])
        }
        // 同一天同一刻按 id，自己不排在自己前面。
        let twin = entry("0", (2026, 12, 1, 3, 0), zone: "Asia/Tokyo")
        #expect(DiaryEntry.newestFirst(twin, c) && !DiaryEntry.newestFirst(c, twin) && !DiaryEntry.newestFirst(c, c))
    }

    @Test func calendarAlwaysIncludesThisMonth() async {
        clock.now = date(2026, 12, 3)
        let store = await store()
        #expect(store.calendarMonths.first == Calendar.diary.dateInterval(of: .month, for: date(2026, 12, 3))!.start)
        #expect(store.calendarMonths.count == 5)
    }

    @Test func reviewCounts() async {
        let store = await store()
        #expect(store.onThisDay.map(\.id) == ["b", "c"])
        // 一周默认从周一开始：2026-10-26（一）… 11-01（日）。
        #expect(store.weekWriting.map(\.day.day) == [26, 27, 28, 29, 30, 31, 1])
        #expect(store.weekWriting.filter(\.wrote).map(\.day.day) == [26, 30])
        #expect(store.writtenThisWeek == 2)
        #expect(store.writtenThisMonth == 2)
        // 回顾页那幅画：今年写了几天（一天写几段只算一天），今天写了没有。
        let days = Set(store.diaries.flatMap(\.writingDays).filter { $0.year == 2026 })
        #expect(store.daysWrittenThisYear == days.count)
        #expect(store.daysWrittenThisYear > 0)
        #expect(store.wroteToday == days.contains(DayStamp(year: 2026, month: 10, day: 31)!))
    }

    @Test func tagsAndPlaces() async {
        let store = await store()
        #expect(store.tagCounts == [.init(name: "旅行", count: 2), .init(name: "日常", count: 1)])
        #expect(store.allTags == ["旅行", "日常"])
        #expect(store.entries(tagged: "旅行").map(\.id) == ["a", "c"])
        #expect(store.places == [.init(name: "镰仓", count: 2, cover: "a"), .init(name: "京都", count: 1, cover: "d")])
        #expect(store.entries(at: "镰仓").map(\.id) == ["a", "c"])
    }

    /// 从照片进编辑器：写过的追加感想，没写过的、被过滤规则藏起来的、库里没有的都当新写。
    @Test func writeModeAppendsOnlyToDiaries() async {
        let store = await store()
        #expect(store.writeMode(for: "a") == .append && store.writeMode(for: "b") == .append)
        #expect(store.writeMode(for: "e") == .new, "被藏起来的说明当成日记追加了")
        #expect(store.writeMode(for: "没有这张") == .new)
    }

    @Test func captionFilterHidesAndCanBeLifted() async {
        let store = await store()
        #expect(store.entry("e") == nil)
        #expect(!store.diaries.contains { $0.id == "e" })

        defaults.set([String](), forKey: CaptionFilter.defaultsKey)
        store.captionFilterChanged()
        #expect(store.entry("e")?.caption == "导入")
        #expect(store.diaries.map(\.id) == ["a", "e", "d", "b", "c"])
    }

    @Test func newDayRecomputesOnForeground() async {
        let store = await store()
        #expect(!store.onThisDay.isEmpty)

        clock.now = date(2026, 11, 1)
        store.refreshAuthorization() // 回到前台时调用
        #expect(store.onThisDay.isEmpty)
        // 11 月 1 日是周日，仍属于 10 月 26 日开始的那一周。
        #expect(store.weekWriting.first?.day == DayStamp(year: 2026, month: 10, day: 26))
        #expect(store.writtenThisMonth == 0)
        #expect(!store.wroteToday)
    }

    // MARK: 搜索

    @Test func searchByTextPlaceTagsAndRange() async {
        let store = await store()
        #expect(store.search(text: "海边", tags: [], days: nil).map(\.id) == ["a"])
        #expect(store.search(text: " 镰仓 ", tags: [], days: nil).map(\.id) == ["a", "c"])
        #expect(store.search(text: "", tags: ["旅行", "日常"], days: nil).map(\.id) == ["c"])
        // 两头的日子都算在内：9 月 15 日到 10 月 30 日，正好是 d 和 a 的日子。
        #expect(store.search(text: "", tags: [], days: stamp(2026, 9, 15)...stamp(2026, 10, 30)).map(\.id) == ["a", "d"])
        #expect(store.search(text: "", tags: [], days: stamp(2026, 9, 16)...stamp(2026, 10, 29)).isEmpty)
        #expect(store.search(SearchFilter(days: stamp(2026, 9, 15)...stamp(2026, 9, 15))).map(\.id) == ["d"])
        #expect(store.search(text: "", tags: [], days: nil).count == 4)
        #expect(store.search(text: "导入", tags: [], days: nil).isEmpty) // 被隐藏的不出现
    }

    @Test func searchIgnoresCaseAndWidth() async {
        let library = FakeLibrary()
        library.seed("a", caption: "Sunset at Kamakura", date: date(2026, 10, 1))
        let store = await startedStore(library)
        #expect(store.search(text: "sunset", tags: [], days: nil).map(\.id) == ["a"])
        #expect(store.search(text: "ＫＡＭＡＫＵＲＡ", tags: [], days: nil).map(\.id) == ["a"])
    }

    // MARK: 设置里的建议与导出

    @Test func frequentShortCaptionsSuggestsRepeatedNonDiaryText() async {
        let library = FakeLibrary()
        for i in 0..<3 { library.seed("img\(i)", caption: "IMG", date: date(2026, 10, i + 1)) }
        library.seed("x1", caption: "导入", date: date(2026, 9, 1))
        library.seed("x2", caption: "导入", date: date(2026, 9, 2))
        library.seed("once", caption: "只有一次", date: date(2026, 9, 3))
        library.seed("dated1", caption: "好\n— 2026.09.04", date: date(2026, 9, 4))
        library.seed("dated2", caption: "好\n— 2026.09.04", date: date(2026, 9, 5))
        library.seed("long1", caption: String(repeating: "长", count: 13), date: date(2026, 9, 6))
        library.seed("long2", caption: String(repeating: "长", count: 13), date: date(2026, 9, 7))
        let store = await startedStore(library)

        let suggestions = store.frequentShortCaptions()
        #expect(suggestions.map(\.caption) == ["IMG", "导入"])
        #expect(suggestions.map(\.count) == [3, 2])
    }

    /// 大小写、首尾空白不同的同一段短说明会被同一条隐藏规则命中：建议里合成一行，张数是合计，显示最常见的写法。
    @Test func frequentShortCaptionsMergesCaseVariants() async {
        let library = FakeLibrary()
        library.seed("a", caption: "IMG", date: date(2026, 10, 1))
        library.seed("b", caption: "img", date: date(2026, 10, 2))
        library.seed("c", caption: " img ", date: date(2026, 10, 3))
        library.seed("d", caption: "Scan", date: date(2026, 10, 4))
        library.seed("e", caption: "scan", date: date(2026, 10, 5))
        let store = await startedStore(library)

        let suggestions = store.frequentShortCaptions()
        // 一样多时取排序靠前的写法，结果固定。
        #expect(suggestions.map(\.caption) == ["img", "Scan"])
        #expect(suggestions.map(\.count) == [3, 2])
    }

    @Test func markdownExportIsOldestFirstWithPlace() async {
        let store = await store()
        let text = store.markdownExport()
        // 标题和日期跟随界面语言。
        let first = DiaryDates.fullWithWeekday(DayStamp(year: 2024, month: 10, day: 31)!.date)
        let last = DiaryDates.fullWithWeekday(DayStamp(year: 2026, month: 10, day: 30)!.date)
        #expect(text.hasPrefix("# \(String(localized: "照片日记"))\n\n## \(first) · 镰仓\n\n两年前 #旅行# #日常#\n\n"))
        #expect(text.hasSuffix("## \(last) · 镰仓\n\n海边 #旅行#\n— 2026.10.30\n\n"))
        #expect(!text.contains("导入"))
    }
}
